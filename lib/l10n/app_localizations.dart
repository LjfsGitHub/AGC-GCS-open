import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_en.dart';
import 'app_localizations_zh.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'l10n/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
      : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations? of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations);
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegate, GlobalCupertinoLocalizations.delegate,
  /// and GlobalWidgetsLocalizations.delegate.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
    delegate,
    GlobalMaterialLocalizations.delegate,
    GlobalCupertinoLocalizations.delegate,
    GlobalWidgetsLocalizations.delegate,
  ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('en'),
    Locale('zh'),
    Locale('zh', 'TW')
  ];

  /// The application name
  ///
  /// In en, this message translates to:
  /// **'AGC GCS'**
  String get appName;

  /// No description provided for @navHome.
  ///
  /// In en, this message translates to:
  /// **'Home'**
  String get navHome;

  /// No description provided for @navTelemetry.
  ///
  /// In en, this message translates to:
  /// **'Telemetry'**
  String get navTelemetry;

  /// No description provided for @navTutorial.
  ///
  /// In en, this message translates to:
  /// **'Tutorial'**
  String get navTutorial;

  /// No description provided for @navTools.
  ///
  /// In en, this message translates to:
  /// **'Tools'**
  String get navTools;

  /// No description provided for @startFlight.
  ///
  /// In en, this message translates to:
  /// **'Start Flight'**
  String get startFlight;

  /// No description provided for @startFlightSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Ready to fly. Start your mission'**
  String get startFlightSubtitle;

  /// No description provided for @goAction.
  ///
  /// In en, this message translates to:
  /// **'GO'**
  String get goAction;

  /// No description provided for @videoTransmission.
  ///
  /// In en, this message translates to:
  /// **'Video'**
  String get videoTransmission;

  /// No description provided for @dataAnalysis.
  ///
  /// In en, this message translates to:
  /// **'Data Analysis'**
  String get dataAnalysis;

  /// No description provided for @connectDeviceFirst.
  ///
  /// In en, this message translates to:
  /// **'Please connect a device first'**
  String get connectDeviceFirst;

  /// No description provided for @returnToHub.
  ///
  /// In en, this message translates to:
  /// **'Hub'**
  String get returnToHub;

  /// No description provided for @points.
  ///
  /// In en, this message translates to:
  /// **'Points'**
  String get points;

  /// No description provided for @login.
  ///
  /// In en, this message translates to:
  /// **'Login / Account'**
  String get login;

  /// No description provided for @loginToUseCloudFeatures.
  ///
  /// In en, this message translates to:
  /// **'Sign in to use cloud config & points'**
  String get loginToUseCloudFeatures;

  /// No description provided for @firmwareVersion.
  ///
  /// In en, this message translates to:
  /// **'Firmware'**
  String get firmwareVersion;

  /// No description provided for @armStatus.
  ///
  /// In en, this message translates to:
  /// **'Arm Status'**
  String get armStatus;

  /// No description provided for @battery.
  ///
  /// In en, this message translates to:
  /// **'Battery'**
  String get battery;

  /// No description provided for @hubConnectSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Connect flight controller & devices'**
  String get hubConnectSubtitle;

  /// No description provided for @hubFlightControlSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Parameters & tuning'**
  String get hubFlightControlSubtitle;

  /// No description provided for @hubMissionSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Waypoints & routes'**
  String get hubMissionSubtitle;

  /// No description provided for @hubVideoSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Live video & FPV'**
  String get hubVideoSubtitle;

  /// No description provided for @hubDataSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Logs & replay'**
  String get hubDataSubtitle;

  /// No description provided for @hubSystemSubtitle.
  ///
  /// In en, this message translates to:
  /// **'General settings & tools'**
  String get hubSystemSubtitle;

  /// No description provided for @settings.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get settings;

  /// No description provided for @systemSettings.
  ///
  /// In en, this message translates to:
  /// **'System Settings'**
  String get systemSettings;

  /// No description provided for @connectionSettings.
  ///
  /// In en, this message translates to:
  /// **'Connection Settings'**
  String get connectionSettings;

  /// No description provided for @flightControlSettings.
  ///
  /// In en, this message translates to:
  /// **'Flight Control Settings'**
  String get flightControlSettings;

  /// No description provided for @parameterSettings.
  ///
  /// In en, this message translates to:
  /// **'Parameter Settings'**
  String get parameterSettings;

  /// No description provided for @language.
  ///
  /// In en, this message translates to:
  /// **'Language'**
  String get language;

  /// No description provided for @languageSettings.
  ///
  /// In en, this message translates to:
  /// **'Language Settings'**
  String get languageSettings;

  /// No description provided for @darkMode.
  ///
  /// In en, this message translates to:
  /// **'Dark Mode'**
  String get darkMode;

  /// No description provided for @switchAppTheme.
  ///
  /// In en, this message translates to:
  /// **'Switch app theme'**
  String get switchAppTheme;

  /// No description provided for @followSystem.
  ///
  /// In en, this message translates to:
  /// **'Follow system'**
  String get followSystem;

  /// No description provided for @lightTheme.
  ///
  /// In en, this message translates to:
  /// **'Light theme'**
  String get lightTheme;

  /// No description provided for @darkTheme.
  ///
  /// In en, this message translates to:
  /// **'Dark theme'**
  String get darkTheme;

  /// No description provided for @glassStrength.
  ///
  /// In en, this message translates to:
  /// **'Glass strength'**
  String get glassStrength;

  /// No description provided for @glassStrengthDescription.
  ///
  /// In en, this message translates to:
  /// **'Adjust transparency and blur for dark theme panels/cards to avoid solid black blocks.'**
  String get glassStrengthDescription;

  /// No description provided for @lowPerformanceMode.
  ///
  /// In en, this message translates to:
  /// **'Low performance mode'**
  String get lowPerformanceMode;

  /// No description provided for @lowPerformanceModeDescription.
  ///
  /// In en, this message translates to:
  /// **'Lower GPU and memory use: solid panels (no blur), smaller map tile cache, no Tianditu labels, simplified trail and mission overlays.'**
  String get lowPerformanceModeDescription;

  /// No description provided for @restoreDefault.
  ///
  /// In en, this message translates to:
  /// **'Restore default'**
  String get restoreDefault;

  /// No description provided for @generalSettings.
  ///
  /// In en, this message translates to:
  /// **'General Settings'**
  String get generalSettings;

  /// No description provided for @storageSettings.
  ///
  /// In en, this message translates to:
  /// **'Storage Settings'**
  String get storageSettings;

  /// No description provided for @about.
  ///
  /// In en, this message translates to:
  /// **'About'**
  String get about;

  /// No description provided for @versionInfo.
  ///
  /// In en, this message translates to:
  /// **'Version Information'**
  String get versionInfo;

  /// No description provided for @userAgreement.
  ///
  /// In en, this message translates to:
  /// **'User Agreement'**
  String get userAgreement;

  /// No description provided for @privacyPolicy.
  ///
  /// In en, this message translates to:
  /// **'Privacy Policy'**
  String get privacyPolicy;

  /// No description provided for @notificationSettings.
  ///
  /// In en, this message translates to:
  /// **'Notification Settings'**
  String get notificationSettings;

  /// No description provided for @manageNotificationPermissions.
  ///
  /// In en, this message translates to:
  /// **'Manage notification permissions'**
  String get manageNotificationPermissions;

  /// No description provided for @mapCacheManagement.
  ///
  /// In en, this message translates to:
  /// **'Map Cache Management'**
  String get mapCacheManagement;

  /// No description provided for @viewAndClearMapCache.
  ///
  /// In en, this message translates to:
  /// **'View and clear map cache'**
  String get viewAndClearMapCache;

  /// No description provided for @offlineMapDownload.
  ///
  /// In en, this message translates to:
  /// **'Offline Map Download'**
  String get offlineMapDownload;

  /// No description provided for @startOfflineMapDownload.
  ///
  /// In en, this message translates to:
  /// **'Start offline map download'**
  String get startOfflineMapDownload;

  /// No description provided for @zoomRange.
  ///
  /// In en, this message translates to:
  /// **'Zoom range'**
  String get zoomRange;

  /// No description provided for @pleaseSelectDownloadArea.
  ///
  /// In en, this message translates to:
  /// **'Please select an area to download first'**
  String get pleaseSelectDownloadArea;

  /// No description provided for @pleaseSelectDownloadAreaHint.
  ///
  /// In en, this message translates to:
  /// **'Click on the map to add vertices (at least 3 points) to form the blue area, then start downloading.'**
  String get pleaseSelectDownloadAreaHint;

  /// No description provided for @offlineMapCacheAutoEnabled.
  ///
  /// In en, this message translates to:
  /// **'Offline map cache has been enabled automatically (offline map requires cache).'**
  String get offlineMapCacheAutoEnabled;

  /// No description provided for @offlineMapDownloading.
  ///
  /// In en, this message translates to:
  /// **'Downloading offline map…'**
  String get offlineMapDownloading;

  /// No description provided for @offlineMapProgress.
  ///
  /// In en, this message translates to:
  /// **'Progress: {completed}/{total} (skipped {skipped}, failed {failed})'**
  String offlineMapProgress(
      Object completed, Object total, Object skipped, Object failed);

  /// No description provided for @offlineMapDownloadCompleted.
  ///
  /// In en, this message translates to:
  /// **'Offline map download completed'**
  String get offlineMapDownloadCompleted;

  /// No description provided for @offlineMapDownloadCancelled.
  ///
  /// In en, this message translates to:
  /// **'Offline map download cancelled'**
  String get offlineMapDownloadCancelled;

  /// No description provided for @offlineMapDownloadFailed.
  ///
  /// In en, this message translates to:
  /// **'Offline map download failed'**
  String get offlineMapDownloadFailed;

  /// No description provided for @offlineMapEstimateTitle.
  ///
  /// In en, this message translates to:
  /// **'Estimate'**
  String get offlineMapEstimateTitle;

  /// No description provided for @offlineMapEstimateTiles.
  ///
  /// In en, this message translates to:
  /// **'Tiles (per zoom, excluding layers): {tiles}'**
  String offlineMapEstimateTiles(Object tiles);

  /// No description provided for @offlineMapEstimateRequests.
  ///
  /// In en, this message translates to:
  /// **'Total requests: {requests} (layers: {layers})'**
  String offlineMapEstimateRequests(Object requests, Object layers);

  /// No description provided for @offlineMapEstimateSize.
  ///
  /// In en, this message translates to:
  /// **'Estimated size: {size}'**
  String offlineMapEstimateSize(Object size);

  /// No description provided for @offlineMapEstimateUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Estimate unavailable (select an area first)'**
  String get offlineMapEstimateUnavailable;

  /// No description provided for @offlineMapTooLarge.
  ///
  /// In en, this message translates to:
  /// **'Offline package is too large: {requests} requests, about {size}. Please reduce the area or zoom range.'**
  String offlineMapTooLarge(Object requests, Object size);

  /// No description provided for @offlineMapTooLargeHint.
  ///
  /// In en, this message translates to:
  /// **'The estimate is too large. Please reduce the area or zoom range.'**
  String get offlineMapTooLargeHint;

  /// No description provided for @offlineMapSelectArea.
  ///
  /// In en, this message translates to:
  /// **'Draw area'**
  String get offlineMapSelectArea;

  /// No description provided for @offlineMapBrowseMode.
  ///
  /// In en, this message translates to:
  /// **'Browse map'**
  String get offlineMapBrowseMode;

  /// No description provided for @offlineMapUndoLastPoint.
  ///
  /// In en, this message translates to:
  /// **'Undo last point'**
  String get offlineMapUndoLastPoint;

  /// No description provided for @offlineMapLocateCurrentPosition.
  ///
  /// In en, this message translates to:
  /// **'Locate current position'**
  String get offlineMapLocateCurrentPosition;

  /// No description provided for @offlineMapLocationServiceDisabled.
  ///
  /// In en, this message translates to:
  /// **'Location service is disabled'**
  String get offlineMapLocationServiceDisabled;

  /// No description provided for @offlineMapLocationPermissionDenied.
  ///
  /// In en, this message translates to:
  /// **'Location permission denied'**
  String get offlineMapLocationPermissionDenied;

  /// No description provided for @offlineMapLocationPermissionDeniedForever.
  ///
  /// In en, this message translates to:
  /// **'Location permission denied forever. Please enable it in system settings.'**
  String get offlineMapLocationPermissionDeniedForever;

  /// No description provided for @offlineMapLocationFailed.
  ///
  /// In en, this message translates to:
  /// **'Location failed'**
  String get offlineMapLocationFailed;

  /// No description provided for @offlineMapLocationFallbackToDefault.
  ///
  /// In en, this message translates to:
  /// **'Location unavailable. Moved to the default location (Yangcheng Lake).'**
  String get offlineMapLocationFallbackToDefault;

  /// No description provided for @offlineMapDownloadedRegions.
  ///
  /// In en, this message translates to:
  /// **'Downloaded regions'**
  String get offlineMapDownloadedRegions;

  /// No description provided for @offlineMapNoDownloadedRegions.
  ///
  /// In en, this message translates to:
  /// **'No downloaded regions yet (records will be saved after download completes).'**
  String get offlineMapNoDownloadedRegions;

  /// No description provided for @offlineMapRegionTime.
  ///
  /// In en, this message translates to:
  /// **'Time'**
  String get offlineMapRegionTime;

  /// No description provided for @offlineMapRegionRequests.
  ///
  /// In en, this message translates to:
  /// **'Requests'**
  String get offlineMapRegionRequests;

  /// No description provided for @offlineMapDeleteRegionRecordHint.
  ///
  /// In en, this message translates to:
  /// **'Delete this region record (tiles stay in cache)'**
  String get offlineMapDeleteRegionRecordHint;

  /// No description provided for @offlineMapDeleteRegionRecordNote.
  ///
  /// In en, this message translates to:
  /// **'Note: deleting only removes the record and will not delete tiles. To remove tiles, use Map Cache Management.'**
  String get offlineMapDeleteRegionRecordNote;

  /// No description provided for @offlineMapImportPackage.
  ///
  /// In en, this message translates to:
  /// **'Import offline map package'**
  String get offlineMapImportPackage;

  /// No description provided for @offlineMapExportPackage.
  ///
  /// In en, this message translates to:
  /// **'Export map package'**
  String get offlineMapExportPackage;

  /// No description provided for @offlineMapImportFromFile.
  ///
  /// In en, this message translates to:
  /// **'Import from file'**
  String get offlineMapImportFromFile;

  /// No description provided for @offlineMapPackageImporting.
  ///
  /// In en, this message translates to:
  /// **'Importing offline map package…'**
  String get offlineMapPackageImporting;

  /// No description provided for @offlineMapPackageExporting.
  ///
  /// In en, this message translates to:
  /// **'Exporting offline map package…'**
  String get offlineMapPackageExporting;

  /// No description provided for @offlineMapPackageImportCompleted.
  ///
  /// In en, this message translates to:
  /// **'Offline map package imported'**
  String get offlineMapPackageImportCompleted;

  /// No description provided for @offlineMapPackageExportCompleted.
  ///
  /// In en, this message translates to:
  /// **'Offline map package exported'**
  String get offlineMapPackageExportCompleted;

  /// No description provided for @offlineMapPackageImportFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to import offline map package'**
  String get offlineMapPackageImportFailed;

  /// No description provided for @offlineMapPackageExportFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to export offline map package'**
  String get offlineMapPackageExportFailed;

  /// No description provided for @offlineMapPackageInvalid.
  ///
  /// In en, this message translates to:
  /// **'Invalid offline map package (missing or corrupt manifest.json)'**
  String get offlineMapPackageInvalid;

  /// No description provided for @offlineMapPackageNoTiles.
  ///
  /// In en, this message translates to:
  /// **'No offline tiles to export for this region'**
  String get offlineMapPackageNoTiles;

  /// No description provided for @offlineMapPackageConfirmImport.
  ///
  /// In en, this message translates to:
  /// **'Confirm import'**
  String get offlineMapPackageConfirmImport;

  /// No description provided for @offlineMapPackageInfo.
  ///
  /// In en, this message translates to:
  /// **'Package info'**
  String get offlineMapPackageInfo;

  /// No description provided for @offlineMapPackageSource.
  ///
  /// In en, this message translates to:
  /// **'Source: {source}'**
  String offlineMapPackageSource(String source);

  /// No description provided for @offlineMapPackageZoom.
  ///
  /// In en, this message translates to:
  /// **'Zoom: z{min}-{max}'**
  String offlineMapPackageZoom(int min, int max);

  /// No description provided for @offlineMapPackageTiles.
  ///
  /// In en, this message translates to:
  /// **'Tiles: {count}'**
  String offlineMapPackageTiles(int count);

  /// No description provided for @offlineMapPackageSize.
  ///
  /// In en, this message translates to:
  /// **'Size: {size}'**
  String offlineMapPackageSize(String size);

  /// No description provided for @offlineMapPackageSkipExisting.
  ///
  /// In en, this message translates to:
  /// **'Skip existing tiles'**
  String get offlineMapPackageSkipExisting;

  /// No description provided for @offlineMapPackageOverwriteExisting.
  ///
  /// In en, this message translates to:
  /// **'Overwrite existing tiles'**
  String get offlineMapPackageOverwriteExisting;

  /// No description provided for @offlineMapPackageTileCountMismatch.
  ///
  /// In en, this message translates to:
  /// **'Import finished, but tile count differs from manifest'**
  String get offlineMapPackageTileCountMismatch;

  /// No description provided for @offlineMapPackageImportHint.
  ///
  /// In en, this message translates to:
  /// **'Supports .agcmap.zip or .zip. Imported tiles work in offline mode.'**
  String get offlineMapPackageImportHint;

  /// No description provided for @offlineMapPackageSelectFile.
  ///
  /// In en, this message translates to:
  /// **'Select map package file'**
  String get offlineMapPackageSelectFile;

  /// No description provided for @offlineMapPackageSaveFile.
  ///
  /// In en, this message translates to:
  /// **'Save map package'**
  String get offlineMapPackageSaveFile;

  /// No description provided for @offlineMapPackageExportContent.
  ///
  /// In en, this message translates to:
  /// **'Export content'**
  String get offlineMapPackageExportContent;

  /// No description provided for @offlineMapPackageExportCombined.
  ///
  /// In en, this message translates to:
  /// **'Prefetch + cache'**
  String get offlineMapPackageExportCombined;

  /// No description provided for @offlineMapPackageExportCombinedHint.
  ///
  /// In en, this message translates to:
  /// **'Merge downloaded tiles with valid browsing cache. Prefetched tiles take priority.'**
  String get offlineMapPackageExportCombinedHint;

  /// No description provided for @offlineMapPackageExportPrefetch.
  ///
  /// In en, this message translates to:
  /// **'Prefetched tiles only'**
  String get offlineMapPackageExportPrefetch;

  /// No description provided for @offlineMapPackageExportPrefetchHint.
  ///
  /// In en, this message translates to:
  /// **'Only export tiles downloaded from Offline Map Download.'**
  String get offlineMapPackageExportPrefetchHint;

  /// No description provided for @offlineMapPackageExportCache.
  ///
  /// In en, this message translates to:
  /// **'Browsing cache only'**
  String get offlineMapPackageExportCache;

  /// No description provided for @offlineMapPackageExportCacheHint.
  ///
  /// In en, this message translates to:
  /// **'Only export valid tiles cached while browsing the map.'**
  String get offlineMapPackageExportCacheHint;

  /// No description provided for @redownload.
  ///
  /// In en, this message translates to:
  /// **'Redownload'**
  String get redownload;

  /// No description provided for @downloadSettings.
  ///
  /// In en, this message translates to:
  /// **'Download Settings'**
  String get downloadSettings;

  /// No description provided for @manageDownloadOptions.
  ///
  /// In en, this message translates to:
  /// **'Manage download options'**
  String get manageDownloadOptions;

  /// No description provided for @connection.
  ///
  /// In en, this message translates to:
  /// **'Connection'**
  String get connection;

  /// No description provided for @notConnected.
  ///
  /// In en, this message translates to:
  /// **'Not Connected'**
  String get notConnected;

  /// No description provided for @connected.
  ///
  /// In en, this message translates to:
  /// **'Connected'**
  String get connected;

  /// No description provided for @connectedDevices.
  ///
  /// In en, this message translates to:
  /// **'Connected devices'**
  String get connectedDevices;

  /// No description provided for @noConnectedDevices.
  ///
  /// In en, this message translates to:
  /// **'No connected devices yet'**
  String get noConnectedDevices;

  /// No description provided for @personalization.
  ///
  /// In en, this message translates to:
  /// **'Personalization'**
  String get personalization;

  /// No description provided for @mapSettings.
  ///
  /// In en, this message translates to:
  /// **'Map Settings'**
  String get mapSettings;

  /// No description provided for @vectorMap.
  ///
  /// In en, this message translates to:
  /// **'Vector Map'**
  String get vectorMap;

  /// No description provided for @telemetrySettings.
  ///
  /// In en, this message translates to:
  /// **'Telemetry Settings'**
  String get telemetrySettings;

  /// No description provided for @loadTelemetrySettingsFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to load telemetry settings'**
  String get loadTelemetrySettingsFailed;

  /// No description provided for @relativeToAir.
  ///
  /// In en, this message translates to:
  /// **'Speed relative to air'**
  String get relativeToAir;

  /// No description provided for @interfaceSettings.
  ///
  /// In en, this message translates to:
  /// **'Interface Settings'**
  String get interfaceSettings;

  /// No description provided for @interfaceMainPanelLayout.
  ///
  /// In en, this message translates to:
  /// **'Main panel layout'**
  String get interfaceMainPanelLayout;

  /// No description provided for @interfaceMainPanelLayoutHint.
  ///
  /// In en, this message translates to:
  /// **'Attitude indicator and bottom status bar are bound as one unit. Position can be adjusted by dragging on the main panel.'**
  String get interfaceMainPanelLayoutHint;

  /// No description provided for @interfaceBottomAreaSize.
  ///
  /// In en, this message translates to:
  /// **'Bottom area size'**
  String get interfaceBottomAreaSize;

  /// No description provided for @interfaceAttitudeIndicatorStyle.
  ///
  /// In en, this message translates to:
  /// **'Attitude indicator style'**
  String get interfaceAttitudeIndicatorStyle;

  /// No description provided for @interfaceAttitudeStyleDefault.
  ///
  /// In en, this message translates to:
  /// **'Default style'**
  String get interfaceAttitudeStyleDefault;

  /// No description provided for @interfaceAttitudeStyleMp.
  ///
  /// In en, this message translates to:
  /// **'MP style'**
  String get interfaceAttitudeStyleMp;

  /// No description provided for @interfaceAttitudeStyleHud.
  ///
  /// In en, this message translates to:
  /// **'HUD style'**
  String get interfaceAttitudeStyleHud;

  /// No description provided for @interfaceScreenOrientation.
  ///
  /// In en, this message translates to:
  /// **'Screen orientation'**
  String get interfaceScreenOrientation;

  /// No description provided for @interfaceScreenOrientationHint.
  ///
  /// In en, this message translates to:
  /// **'Set global orientation mode: Auto rotate / Portrait only / Landscape only'**
  String get interfaceScreenOrientationHint;

  /// No description provided for @orientationAutoRotate.
  ///
  /// In en, this message translates to:
  /// **'Auto rotate'**
  String get orientationAutoRotate;

  /// No description provided for @orientationPortraitOnly.
  ///
  /// In en, this message translates to:
  /// **'Portrait only'**
  String get orientationPortraitOnly;

  /// No description provided for @orientationLandscapeOnly.
  ///
  /// In en, this message translates to:
  /// **'Landscape only'**
  String get orientationLandscapeOnly;

  /// No description provided for @orientationSwitchedToAutoRotate.
  ///
  /// In en, this message translates to:
  /// **'Switched to auto rotate'**
  String get orientationSwitchedToAutoRotate;

  /// No description provided for @orientationSwitchedToPortraitOnly.
  ///
  /// In en, this message translates to:
  /// **'Switched to portrait only'**
  String get orientationSwitchedToPortraitOnly;

  /// No description provided for @orientationSwitchedToLandscapeOnly.
  ///
  /// In en, this message translates to:
  /// **'Switched to landscape only'**
  String get orientationSwitchedToLandscapeOnly;

  /// No description provided for @voiceSettings.
  ///
  /// In en, this message translates to:
  /// **'Voice Broadcast Settings'**
  String get voiceSettings;

  /// No description provided for @voiceControl.
  ///
  /// In en, this message translates to:
  /// **'Voice control'**
  String get voiceControl;

  /// No description provided for @voiceControlShortSubtitle.
  ///
  /// In en, this message translates to:
  /// **'On-device speech for commands and telemetry Q&A. Connect the vehicle before sending flight commands. Enabling this does not require a link.'**
  String get voiceControlShortSubtitle;

  /// No description provided for @voiceWakePrefixLabel.
  ///
  /// In en, this message translates to:
  /// **'Wake phrase (optional)'**
  String get voiceWakePrefixLabel;

  /// No description provided for @voiceWakePrefixHint.
  ///
  /// In en, this message translates to:
  /// **'e.g. wake words'**
  String get voiceWakePrefixHint;

  /// No description provided for @voiceAllowModeSwitch.
  ///
  /// In en, this message translates to:
  /// **'Allow voice flight mode changes'**
  String get voiceAllowModeSwitch;

  /// No description provided for @voiceGuidedRequiresArmed.
  ///
  /// In en, this message translates to:
  /// **'Guided moves require armed'**
  String get voiceGuidedRequiresArmed;

  /// No description provided for @voiceAllowArmTakeoffLand.
  ///
  /// In en, this message translates to:
  /// **'Allow voice arm / disarm / takeoff / land'**
  String get voiceAllowArmTakeoffLand;

  /// No description provided for @voiceAllowArmTakeoffLandHint.
  ///
  /// In en, this message translates to:
  /// **'Off by default. Requires phrases like \"confirm arm\", \"confirm takeoff\"; high risk of misuse—use only in safe conditions.'**
  String get voiceAllowArmTakeoffLandHint;

  /// No description provided for @voiceMaxGuidedDistance.
  ///
  /// In en, this message translates to:
  /// **'Max guided distance (meters)'**
  String get voiceMaxGuidedDistance;

  /// No description provided for @voiceControlEnabled.
  ///
  /// In en, this message translates to:
  /// **'Enable voice control'**
  String get voiceControlEnabled;

  /// No description provided for @voiceMicPermissionRequired.
  ///
  /// In en, this message translates to:
  /// **'Voice control needs microphone permission. Please allow it in system settings.'**
  String get voiceMicPermissionRequired;

  /// No description provided for @voiceOpenPermissionSettings.
  ///
  /// In en, this message translates to:
  /// **'App settings'**
  String get voiceOpenPermissionSettings;

  /// No description provided for @voiceSpeechRecognitionPermissionRequired.
  ///
  /// In en, this message translates to:
  /// **'Speech recognition permission is required (separate from the microphone on iOS). Allow it for AGC in Settings.'**
  String get voiceSpeechRecognitionPermissionRequired;

  /// No description provided for @voiceSpeechUnavailableShort.
  ///
  /// In en, this message translates to:
  /// **'Speech recognition is not available on this device. Check the system speech service.'**
  String get voiceSpeechUnavailableShort;

  /// No description provided for @voiceRecognizerUnavailableAutoDisabled.
  ///
  /// In en, this message translates to:
  /// **'This device does not support speech recognition. Voice control has been turned off automatically.'**
  String get voiceRecognizerUnavailableAutoDisabled;

  /// No description provided for @voiceAutoListeningStatus.
  ///
  /// In en, this message translates to:
  /// **'Auto-listening — speak anytime'**
  String get voiceAutoListeningStatus;

  /// No description provided for @voiceControlPhraseHints.
  ///
  /// In en, this message translates to:
  /// **'Examples: RTL / go home / RTH, pause or stop mission, resume route, orbit / circle; modes: drift, brake, autotune, guided no GPS, plane training / thermal / Q modes; relative altitude, \"fly at / hold at … m\" (relative to home), cardinal + distance (e.g. east 50 m, forward 100 m), heading (e.g. nose north, heading 90°). Ask heading, distance to home, battery, mode, altitude, speed, GPS, armed, link, summary. \"Confirm arm / disarm / takeoff / land\" only if the arm/takeoff/land switch is enabled. Wake phrase: say it first (listening animation), then the command—or both in one utterance.'**
  String get voiceControlPhraseHints;

  /// No description provided for @voiceVoiceControlDisabledHint.
  ///
  /// In en, this message translates to:
  /// **'Turn on \"Enable voice control\" to start listening.'**
  String get voiceVoiceControlDisabledHint;

  /// No description provided for @voiceVoiceControlRecognitionStillBackground.
  ///
  /// In en, this message translates to:
  /// **'Voice actions are off; recognition may still run in the background.'**
  String get voiceVoiceControlRecognitionStillBackground;

  /// No description provided for @voiceSettingsMenuSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Spoken alerts and flight status (TTS). Not microphone flight commands.'**
  String get voiceSettingsMenuSubtitle;

  /// No description provided for @voiceControlMenuSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Microphone speech for flight commands and Q&A. Different from Voice Broadcast Settings above.'**
  String get voiceControlMenuSubtitle;

  /// No description provided for @voiceWakePrefixMismatch.
  ///
  /// In en, this message translates to:
  /// **'Say your wake phrase first: \"{prefix}\" (edit in Voice control).'**
  String voiceWakePrefixMismatch(String prefix);

  /// No description provided for @voiceWakeListeningHint.
  ///
  /// In en, this message translates to:
  /// **'Awake — say your command'**
  String get voiceWakeListeningHint;

  /// No description provided for @voiceSttPreferOnDevice.
  ///
  /// In en, this message translates to:
  /// **'Prefer on-device speech recognition'**
  String get voiceSttPreferOnDevice;

  /// No description provided for @voiceSttPreferOnDeviceHint.
  ///
  /// In en, this message translates to:
  /// **'Try on poor networks; falls back if unavailable.'**
  String get voiceSttPreferOnDeviceHint;

  /// No description provided for @voiceSttDictationMode.
  ///
  /// In en, this message translates to:
  /// **'Dictation listen mode'**
  String get voiceSttDictationMode;

  /// No description provided for @voiceSttDictationModeHint.
  ///
  /// In en, this message translates to:
  /// **'May work better for long phrases; switch off if recognition gets worse.'**
  String get voiceSttDictationModeHint;

  /// No description provided for @voiceUnknownCommandSnack.
  ///
  /// In en, this message translates to:
  /// **'Unrecognized voice command'**
  String get voiceUnknownCommandSnack;

  /// No description provided for @voiceQueryBatteryLabel.
  ///
  /// In en, this message translates to:
  /// **'Battery'**
  String get voiceQueryBatteryLabel;

  /// No description provided for @voiceQueryFlightModeLabel.
  ///
  /// In en, this message translates to:
  /// **'Flight mode'**
  String get voiceQueryFlightModeLabel;

  /// No description provided for @voiceQueryAltitudeLabel.
  ///
  /// In en, this message translates to:
  /// **'Altitude'**
  String get voiceQueryAltitudeLabel;

  /// No description provided for @voiceQuerySpeedLabel.
  ///
  /// In en, this message translates to:
  /// **'Speed'**
  String get voiceQuerySpeedLabel;

  /// No description provided for @voiceQueryGpsLabel.
  ///
  /// In en, this message translates to:
  /// **'GPS'**
  String get voiceQueryGpsLabel;

  /// No description provided for @voiceQueryArmedLabel.
  ///
  /// In en, this message translates to:
  /// **'Armed state'**
  String get voiceQueryArmedLabel;

  /// No description provided for @voiceQueryLinkLabel.
  ///
  /// In en, this message translates to:
  /// **'Link'**
  String get voiceQueryLinkLabel;

  /// No description provided for @voiceQuerySummaryLabel.
  ///
  /// In en, this message translates to:
  /// **'Status summary'**
  String get voiceQuerySummaryLabel;

  /// No description provided for @voiceQueryOrbitLabel.
  ///
  /// In en, this message translates to:
  /// **'Orbit'**
  String get voiceQueryOrbitLabel;

  /// No description provided for @voiceQueryPauseMissionLabel.
  ///
  /// In en, this message translates to:
  /// **'Pause mission'**
  String get voiceQueryPauseMissionLabel;

  /// No description provided for @voiceQueryResumeMissionLabel.
  ///
  /// In en, this message translates to:
  /// **'Resume mission'**
  String get voiceQueryResumeMissionLabel;

  /// No description provided for @voiceQueryHomeRefreshLabel.
  ///
  /// In en, this message translates to:
  /// **'Refresh home'**
  String get voiceQueryHomeRefreshLabel;

  /// No description provided for @voiceQueryHeadingLabel.
  ///
  /// In en, this message translates to:
  /// **'Heading'**
  String get voiceQueryHeadingLabel;

  /// No description provided for @voiceQueryDistanceHomeLabel.
  ///
  /// In en, this message translates to:
  /// **'Distance to home'**
  String get voiceQueryDistanceHomeLabel;

  /// No description provided for @voiceParsedAbsoluteAlt.
  ///
  /// In en, this message translates to:
  /// **'Altitude rel. home'**
  String get voiceParsedAbsoluteAlt;

  /// No description provided for @voiceParsedYawHeading.
  ///
  /// In en, this message translates to:
  /// **'Heading'**
  String get voiceParsedYawHeading;

  /// No description provided for @voiceParsedArm.
  ///
  /// In en, this message translates to:
  /// **'Confirm arm'**
  String get voiceParsedArm;

  /// No description provided for @voiceParsedDisarm.
  ///
  /// In en, this message translates to:
  /// **'Confirm disarm'**
  String get voiceParsedDisarm;

  /// No description provided for @voiceParsedTakeoff.
  ///
  /// In en, this message translates to:
  /// **'Confirm takeoff'**
  String get voiceParsedTakeoff;

  /// No description provided for @voiceParsedLand.
  ///
  /// In en, this message translates to:
  /// **'Confirm land'**
  String get voiceParsedLand;

  /// No description provided for @voiceDirNorthShort.
  ///
  /// In en, this message translates to:
  /// **'N'**
  String get voiceDirNorthShort;

  /// No description provided for @voiceDirEastShort.
  ///
  /// In en, this message translates to:
  /// **'E'**
  String get voiceDirEastShort;

  /// No description provided for @voiceDirSouthShort.
  ///
  /// In en, this message translates to:
  /// **'S'**
  String get voiceDirSouthShort;

  /// No description provided for @voiceDirWestShort.
  ///
  /// In en, this message translates to:
  /// **'W'**
  String get voiceDirWestShort;

  /// No description provided for @logFile.
  ///
  /// In en, this message translates to:
  /// **'Log File'**
  String get logFile;

  /// No description provided for @notCreated.
  ///
  /// In en, this message translates to:
  /// **'Not Created'**
  String get notCreated;

  /// No description provided for @mainMenu.
  ///
  /// In en, this message translates to:
  /// **'Main Menu'**
  String get mainMenu;

  /// No description provided for @missionPlanning.
  ///
  /// In en, this message translates to:
  /// **'Mission Planning'**
  String get missionPlanning;

  /// No description provided for @flightData.
  ///
  /// In en, this message translates to:
  /// **'Flight Data'**
  String get flightData;

  /// No description provided for @moreData.
  ///
  /// In en, this message translates to:
  /// **'More Data'**
  String get moreData;

  /// No description provided for @moreDataSpeedMotion.
  ///
  /// In en, this message translates to:
  /// **'Speed & Motion'**
  String get moreDataSpeedMotion;

  /// No description provided for @moreDataAttitude.
  ///
  /// In en, this message translates to:
  /// **'Attitude'**
  String get moreDataAttitude;

  /// No description provided for @moreDataBatteryPower.
  ///
  /// In en, this message translates to:
  /// **'Battery & Power'**
  String get moreDataBatteryPower;

  /// No description provided for @moreDataLinkRc.
  ///
  /// In en, this message translates to:
  /// **'Link / RC'**
  String get moreDataLinkRc;

  /// No description provided for @moreDataSystemInfo.
  ///
  /// In en, this message translates to:
  /// **'System Info'**
  String get moreDataSystemInfo;

  /// No description provided for @moreDataMissionNav.
  ///
  /// In en, this message translates to:
  /// **'Mission / Nav'**
  String get moreDataMissionNav;

  /// No description provided for @moreDataSensors.
  ///
  /// In en, this message translates to:
  /// **'Sensors'**
  String get moreDataSensors;

  /// No description provided for @moreDataCourseOverGround.
  ///
  /// In en, this message translates to:
  /// **'Course (COG)'**
  String get moreDataCourseOverGround;

  /// No description provided for @moreDataLocalX.
  ///
  /// In en, this message translates to:
  /// **'Local X (NED)'**
  String get moreDataLocalX;

  /// No description provided for @moreDataLocalY.
  ///
  /// In en, this message translates to:
  /// **'Local Y (NED)'**
  String get moreDataLocalY;

  /// No description provided for @moreDataLocalZ.
  ///
  /// In en, this message translates to:
  /// **'Local Z (NED)'**
  String get moreDataLocalZ;

  /// No description provided for @moreDataVerticalAccuracy.
  ///
  /// In en, this message translates to:
  /// **'Vertical Accuracy'**
  String get moreDataVerticalAccuracy;

  /// No description provided for @moreDataGps2Fix.
  ///
  /// In en, this message translates to:
  /// **'GPS2 Fix'**
  String get moreDataGps2Fix;

  /// No description provided for @moreDataGps2Satellites.
  ///
  /// In en, this message translates to:
  /// **'GPS2 Satellites'**
  String get moreDataGps2Satellites;

  /// No description provided for @moreDataRtkGps1.
  ///
  /// In en, this message translates to:
  /// **'RTK GPS1'**
  String get moreDataRtkGps1;

  /// No description provided for @moreDataRtkGps2.
  ///
  /// In en, this message translates to:
  /// **'RTK GPS2'**
  String get moreDataRtkGps2;

  /// No description provided for @moreDataRtkSatellites.
  ///
  /// In en, this message translates to:
  /// **'RTK Satellites'**
  String get moreDataRtkSatellites;

  /// No description provided for @moreDataRtkHealth.
  ///
  /// In en, this message translates to:
  /// **'RTK Health'**
  String get moreDataRtkHealth;

  /// No description provided for @moreDataRtkAccuracy.
  ///
  /// In en, this message translates to:
  /// **'RTK Accuracy'**
  String get moreDataRtkAccuracy;

  /// No description provided for @moreDataAirSpeed.
  ///
  /// In en, this message translates to:
  /// **'Airspeed'**
  String get moreDataAirSpeed;

  /// No description provided for @moreDataVx.
  ///
  /// In en, this message translates to:
  /// **'Vx'**
  String get moreDataVx;

  /// No description provided for @moreDataVy.
  ///
  /// In en, this message translates to:
  /// **'Vy'**
  String get moreDataVy;

  /// No description provided for @moreDataVz.
  ///
  /// In en, this message translates to:
  /// **'Vz'**
  String get moreDataVz;

  /// No description provided for @moreDataLocalVx.
  ///
  /// In en, this message translates to:
  /// **'Local Vx'**
  String get moreDataLocalVx;

  /// No description provided for @moreDataLocalVy.
  ///
  /// In en, this message translates to:
  /// **'Local Vy'**
  String get moreDataLocalVy;

  /// No description provided for @moreDataLocalVz.
  ///
  /// In en, this message translates to:
  /// **'Local Vz'**
  String get moreDataLocalVz;

  /// No description provided for @moreDataRollSpeed.
  ///
  /// In en, this message translates to:
  /// **'Roll Rate'**
  String get moreDataRollSpeed;

  /// No description provided for @moreDataPitchSpeed.
  ///
  /// In en, this message translates to:
  /// **'Pitch Rate'**
  String get moreDataPitchSpeed;

  /// No description provided for @moreDataYawSpeed.
  ///
  /// In en, this message translates to:
  /// **'Yaw Rate'**
  String get moreDataYawSpeed;

  /// No description provided for @moreDataCurrent.
  ///
  /// In en, this message translates to:
  /// **'Current'**
  String get moreDataCurrent;

  /// No description provided for @moreDataBatteryRemaining.
  ///
  /// In en, this message translates to:
  /// **'Battery Remaining'**
  String get moreDataBatteryRemaining;

  /// No description provided for @moreDataCpuLoad.
  ///
  /// In en, this message translates to:
  /// **'CPU Load'**
  String get moreDataCpuLoad;

  /// No description provided for @moreDataVcc.
  ///
  /// In en, this message translates to:
  /// **'Vcc'**
  String get moreDataVcc;

  /// No description provided for @moreDataServoVoltage.
  ///
  /// In en, this message translates to:
  /// **'Servo Voltage'**
  String get moreDataServoVoltage;

  /// No description provided for @moreDataLinkQualityGcs.
  ///
  /// In en, this message translates to:
  /// **'GCS Link Quality'**
  String get moreDataLinkQualityGcs;

  /// No description provided for @moreDataRcChannels.
  ///
  /// In en, this message translates to:
  /// **'RC Channels'**
  String get moreDataRcChannels;

  /// No description provided for @moreDataCrsfUplinkRssi.
  ///
  /// In en, this message translates to:
  /// **'Uplink RSSI'**
  String get moreDataCrsfUplinkRssi;

  /// No description provided for @moreDataCrsfDownlinkRssi.
  ///
  /// In en, this message translates to:
  /// **'Downlink RSSI'**
  String get moreDataCrsfDownlinkRssi;

  /// No description provided for @moreDataCrsfUplinkSnr.
  ///
  /// In en, this message translates to:
  /// **'Uplink SNR'**
  String get moreDataCrsfUplinkSnr;

  /// No description provided for @moreDataCrsfDownlinkSnr.
  ///
  /// In en, this message translates to:
  /// **'Downlink SNR'**
  String get moreDataCrsfDownlinkSnr;

  /// No description provided for @moreDataCrsfRfMode.
  ///
  /// In en, this message translates to:
  /// **'RF Mode'**
  String get moreDataCrsfRfMode;

  /// No description provided for @moreDataCrsfTxPower.
  ///
  /// In en, this message translates to:
  /// **'TX Power'**
  String get moreDataCrsfTxPower;

  /// No description provided for @moreDataPrearm.
  ///
  /// In en, this message translates to:
  /// **'Pre-arm'**
  String get moreDataPrearm;

  /// No description provided for @moreDataPrearmOk.
  ///
  /// In en, this message translates to:
  /// **'OK'**
  String get moreDataPrearmOk;

  /// No description provided for @moreDataPrearmFail.
  ///
  /// In en, this message translates to:
  /// **'Failed'**
  String get moreDataPrearmFail;

  /// No description provided for @moreDataCustomMode.
  ///
  /// In en, this message translates to:
  /// **'Custom Mode'**
  String get moreDataCustomMode;

  /// No description provided for @moreDataSystemId.
  ///
  /// In en, this message translates to:
  /// **'System ID'**
  String get moreDataSystemId;

  /// No description provided for @moreDataComponentId.
  ///
  /// In en, this message translates to:
  /// **'Component ID'**
  String get moreDataComponentId;

  /// No description provided for @moreDataMavType.
  ///
  /// In en, this message translates to:
  /// **'MAV Type'**
  String get moreDataMavType;

  /// No description provided for @moreDataAutopilot.
  ///
  /// In en, this message translates to:
  /// **'Autopilot'**
  String get moreDataAutopilot;

  /// No description provided for @moreDataFcModel.
  ///
  /// In en, this message translates to:
  /// **'FC Model'**
  String get moreDataFcModel;

  /// No description provided for @moreDataBootTime.
  ///
  /// In en, this message translates to:
  /// **'Boot Time'**
  String get moreDataBootTime;

  /// No description provided for @moreDataLastUpdate.
  ///
  /// In en, this message translates to:
  /// **'Last Update'**
  String get moreDataLastUpdate;

  /// No description provided for @moreDataMissionCount.
  ///
  /// In en, this message translates to:
  /// **'Mission Count'**
  String get moreDataMissionCount;

  /// No description provided for @moreDataMissionCurrent.
  ///
  /// In en, this message translates to:
  /// **'Current Seq'**
  String get moreDataMissionCurrent;

  /// No description provided for @moreDataNavWpDist.
  ///
  /// In en, this message translates to:
  /// **'WP Distance'**
  String get moreDataNavWpDist;

  /// No description provided for @moreDataNavAltError.
  ///
  /// In en, this message translates to:
  /// **'Alt Error'**
  String get moreDataNavAltError;

  /// No description provided for @moreDataNavAspdError.
  ///
  /// In en, this message translates to:
  /// **'Airspeed Error'**
  String get moreDataNavAspdError;

  /// No description provided for @moreDataNavXtrackError.
  ///
  /// In en, this message translates to:
  /// **'X-track Error'**
  String get moreDataNavXtrackError;

  /// No description provided for @moreDataNavBearing.
  ///
  /// In en, this message translates to:
  /// **'Nav Bearing'**
  String get moreDataNavBearing;

  /// No description provided for @moreDataImuAccel.
  ///
  /// In en, this message translates to:
  /// **'Acceleration'**
  String get moreDataImuAccel;

  /// No description provided for @moreDataImuGyro.
  ///
  /// In en, this message translates to:
  /// **'Gyroscope'**
  String get moreDataImuGyro;

  /// No description provided for @moreDataImuMag.
  ///
  /// In en, this message translates to:
  /// **'Magnetometer'**
  String get moreDataImuMag;

  /// No description provided for @moreDataDistanceSensor.
  ///
  /// In en, this message translates to:
  /// **'Range'**
  String get moreDataDistanceSensor;

  /// No description provided for @moreDataDistanceSensorType.
  ///
  /// In en, this message translates to:
  /// **'Range Type'**
  String get moreDataDistanceSensorType;

  /// No description provided for @moreDataNotAvailable.
  ///
  /// In en, this message translates to:
  /// **'--'**
  String get moreDataNotAvailable;

  /// No description provided for @moreDataSecondsAgo.
  ///
  /// In en, this message translates to:
  /// **'{seconds}s ago'**
  String moreDataSecondsAgo(int seconds);

  /// No description provided for @moreDataMinutesAgo.
  ///
  /// In en, this message translates to:
  /// **'{minutes}m ago'**
  String moreDataMinutesAgo(int minutes);

  /// No description provided for @moreDataBootDuration.
  ///
  /// In en, this message translates to:
  /// **'{hours}h {minutes}m {seconds}s'**
  String moreDataBootDuration(int hours, int minutes, int seconds);

  /// No description provided for @locate.
  ///
  /// In en, this message translates to:
  /// **'Locate'**
  String get locate;

  /// No description provided for @useManualCoordinates.
  ///
  /// In en, this message translates to:
  /// **'Use manual coordinates'**
  String get useManualCoordinates;

  /// No description provided for @noValidCoordinates.
  ///
  /// In en, this message translates to:
  /// **'No valid coordinates yet'**
  String get noValidCoordinates;

  /// No description provided for @invalidCoordinates.
  ///
  /// In en, this message translates to:
  /// **'Invalid coordinates'**
  String get invalidCoordinates;

  /// No description provided for @openMapFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to open map'**
  String get openMapFailed;

  /// No description provided for @waypointList.
  ///
  /// In en, this message translates to:
  /// **'Waypoint List'**
  String get waypointList;

  /// No description provided for @flightControllerManual.
  ///
  /// In en, this message translates to:
  /// **'Flight Controller Manual'**
  String get flightControllerManual;

  /// No description provided for @viewDetailedDocumentation.
  ///
  /// In en, this message translates to:
  /// **'View Detailed Documentation'**
  String get viewDetailedDocumentation;

  /// No description provided for @videoSettings.
  ///
  /// In en, this message translates to:
  /// **'Video Settings'**
  String get videoSettings;

  /// No description provided for @simplifiedChinese.
  ///
  /// In en, this message translates to:
  /// **'Simplified Chinese'**
  String get simplifiedChinese;

  /// No description provided for @english.
  ///
  /// In en, this message translates to:
  /// **'English'**
  String get english;

  /// No description provided for @traditionalChinese.
  ///
  /// In en, this message translates to:
  /// **'Traditional Chinese'**
  String get traditionalChinese;

  /// No description provided for @selectLanguage.
  ///
  /// In en, this message translates to:
  /// **'Select Language'**
  String get selectLanguage;

  /// No description provided for @currentLanguage.
  ///
  /// In en, this message translates to:
  /// **'Current Language'**
  String get currentLanguage;

  /// No description provided for @cancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get cancel;

  /// No description provided for @confirm.
  ///
  /// In en, this message translates to:
  /// **'Confirm'**
  String get confirm;

  /// Flight legal compliance dialog title
  ///
  /// In en, this message translates to:
  /// **'Friendly reminder'**
  String get friendlyReminderTitle;

  /// Legal compliance notice after update check on launch
  ///
  /// In en, this message translates to:
  /// **'Please comply with all applicable aviation regulations and fly legally and responsibly. Before flight, complete registration with UOM and relevant authorities as required. Do not exceed authorized altitude limits. Protect the safety of yourself and others.\n\nSafety notice:\n1. This app is a flight assistance tool. It does not replace the pilot\'s judgement and control. The pilot bears full responsibility for flight safety.\n2. Before take-off, verify aircraft status, battery, propellers, GPS and home-point settings, and confirm that flight is permitted in the current airspace.\n3. Parameter writing, firmware updates, payload release carry risk and may cause loss of control or a crash. Operate cautiously in an open, safe area.\n4. Do not fly over people, in airport protection zones, in no-fly zones, or beyond visual line of sight.\n\nTapping \"Acknowledge\" confirms that you understand and accept these risks.'**
  String get flightComplianceReminderMessage;

  /// Button to dismiss compliance dialog and continue
  ///
  /// In en, this message translates to:
  /// **'Acknowledge'**
  String get flightComplianceConfirm;

  /// No description provided for @ok.
  ///
  /// In en, this message translates to:
  /// **'OK'**
  String get ok;

  /// No description provided for @save.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get save;

  /// No description provided for @load.
  ///
  /// In en, this message translates to:
  /// **'Load'**
  String get load;

  /// No description provided for @reset.
  ///
  /// In en, this message translates to:
  /// **'Reset'**
  String get reset;

  /// No description provided for @enable.
  ///
  /// In en, this message translates to:
  /// **'Enable'**
  String get enable;

  /// No description provided for @enabled.
  ///
  /// In en, this message translates to:
  /// **'Enabled'**
  String get enabled;

  /// No description provided for @disable.
  ///
  /// In en, this message translates to:
  /// **'Disable'**
  String get disable;

  /// No description provided for @disabled.
  ///
  /// In en, this message translates to:
  /// **'Disabled'**
  String get disabled;

  /// No description provided for @aiLocked.
  ///
  /// In en, this message translates to:
  /// **'Locked'**
  String get aiLocked;

  /// No description provided for @normal.
  ///
  /// In en, this message translates to:
  /// **'Normal'**
  String get normal;

  /// No description provided for @reversed.
  ///
  /// In en, this message translates to:
  /// **'Reversed'**
  String get reversed;

  /// No description provided for @connect.
  ///
  /// In en, this message translates to:
  /// **'Connect'**
  String get connect;

  /// No description provided for @disconnect.
  ///
  /// In en, this message translates to:
  /// **'Disconnect'**
  String get disconnect;

  /// No description provided for @add.
  ///
  /// In en, this message translates to:
  /// **'Add'**
  String get add;

  /// No description provided for @edit.
  ///
  /// In en, this message translates to:
  /// **'Edit'**
  String get edit;

  /// No description provided for @delete.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get delete;

  /// No description provided for @clear.
  ///
  /// In en, this message translates to:
  /// **'Clear'**
  String get clear;

  /// No description provided for @upload.
  ///
  /// In en, this message translates to:
  /// **'Upload'**
  String get upload;

  /// No description provided for @download.
  ///
  /// In en, this message translates to:
  /// **'Download'**
  String get download;

  /// No description provided for @calibration.
  ///
  /// In en, this message translates to:
  /// **'Calibration'**
  String get calibration;

  /// No description provided for @parameters.
  ///
  /// In en, this message translates to:
  /// **'Parameters'**
  String get parameters;

  /// No description provided for @mode.
  ///
  /// In en, this message translates to:
  /// **'Mode'**
  String get mode;

  /// No description provided for @firmware.
  ///
  /// In en, this message translates to:
  /// **'Firmware'**
  String get firmware;

  /// No description provided for @update.
  ///
  /// In en, this message translates to:
  /// **'Update'**
  String get update;

  /// No description provided for @firmwareUpdate.
  ///
  /// In en, this message translates to:
  /// **'Firmware Update'**
  String get firmwareUpdate;

  /// No description provided for @flightMode.
  ///
  /// In en, this message translates to:
  /// **'Flight Mode'**
  String get flightMode;

  /// No description provided for @flightStatus.
  ///
  /// In en, this message translates to:
  /// **'Flight Status'**
  String get flightStatus;

  /// No description provided for @armedStatus.
  ///
  /// In en, this message translates to:
  /// **'Armed Status'**
  String get armedStatus;

  /// No description provided for @flightModeSettings.
  ///
  /// In en, this message translates to:
  /// **'Flight Mode Settings'**
  String get flightModeSettings;

  /// No description provided for @waypoint.
  ///
  /// In en, this message translates to:
  /// **'Waypoint'**
  String get waypoint;

  /// No description provided for @takeoff.
  ///
  /// In en, this message translates to:
  /// **'Takeoff'**
  String get takeoff;

  /// No description provided for @land.
  ///
  /// In en, this message translates to:
  /// **'Land'**
  String get land;

  /// No description provided for @returnToLaunch.
  ///
  /// In en, this message translates to:
  /// **'Return to Launch'**
  String get returnToLaunch;

  /// No description provided for @loiter.
  ///
  /// In en, this message translates to:
  /// **'Loiter'**
  String get loiter;

  /// No description provided for @infiniteLoiter.
  ///
  /// In en, this message translates to:
  /// **'Infinite Loiter'**
  String get infiniteLoiter;

  /// No description provided for @unknown.
  ///
  /// In en, this message translates to:
  /// **'Unknown'**
  String get unknown;

  /// No description provided for @complete.
  ///
  /// In en, this message translates to:
  /// **'Complete'**
  String get complete;

  /// No description provided for @draw.
  ///
  /// In en, this message translates to:
  /// **'Draw'**
  String get draw;

  /// No description provided for @area.
  ///
  /// In en, this message translates to:
  /// **'Area'**
  String get area;

  /// No description provided for @uploading.
  ///
  /// In en, this message translates to:
  /// **'Uploading...'**
  String get uploading;

  /// No description provided for @downloading.
  ///
  /// In en, this message translates to:
  /// **'Download'**
  String get downloading;

  /// No description provided for @home.
  ///
  /// In en, this message translates to:
  /// **'Home'**
  String get home;

  /// No description provided for @altitude.
  ///
  /// In en, this message translates to:
  /// **'Altitude'**
  String get altitude;

  /// No description provided for @coordinates.
  ///
  /// In en, this message translates to:
  /// **'Coordinates'**
  String get coordinates;

  /// No description provided for @finish.
  ///
  /// In en, this message translates to:
  /// **'Finish'**
  String get finish;

  /// No description provided for @setAndReboot.
  ///
  /// In en, this message translates to:
  /// **'Set and Reboot'**
  String get setAndReboot;

  /// No description provided for @confirmSetting.
  ///
  /// In en, this message translates to:
  /// **'Confirm Setting'**
  String get confirmSetting;

  /// No description provided for @retry.
  ///
  /// In en, this message translates to:
  /// **'Retry'**
  String get retry;

  /// No description provided for @appInitializationFailed.
  ///
  /// In en, this message translates to:
  /// **'App initialization failed'**
  String get appInitializationFailed;

  /// No description provided for @errorMessage.
  ///
  /// In en, this message translates to:
  /// **'Error message'**
  String get errorMessage;

  /// No description provided for @enableVoiceBroadcast.
  ///
  /// In en, this message translates to:
  /// **'Enable Voice Broadcast'**
  String get enableVoiceBroadcast;

  /// No description provided for @alarmSettings.
  ///
  /// In en, this message translates to:
  /// **'Alarm Settings'**
  String get alarmSettings;

  /// No description provided for @broadcastSettings.
  ///
  /// In en, this message translates to:
  /// **'Broadcast Settings'**
  String get broadcastSettings;

  /// No description provided for @speedAlarm.
  ///
  /// In en, this message translates to:
  /// **'Speed Alarm'**
  String get speedAlarm;

  /// No description provided for @voltageAlarm.
  ///
  /// In en, this message translates to:
  /// **'Voltage Alarm'**
  String get voltageAlarm;

  /// No description provided for @altitudeAlarm.
  ///
  /// In en, this message translates to:
  /// **'Altitude Alarm'**
  String get altitudeAlarm;

  /// No description provided for @flightModeBroadcast.
  ///
  /// In en, this message translates to:
  /// **'Flight Mode Broadcast'**
  String get flightModeBroadcast;

  /// No description provided for @unlockStatusBroadcast.
  ///
  /// In en, this message translates to:
  /// **'Unlock Status Broadcast'**
  String get unlockStatusBroadcast;

  /// No description provided for @testVoiceBroadcast.
  ///
  /// In en, this message translates to:
  /// **'Test Voice Broadcast'**
  String get testVoiceBroadcast;

  /// No description provided for @telemetryBroadcastInterval.
  ///
  /// In en, this message translates to:
  /// **'Telemetry Broadcast Interval'**
  String get telemetryBroadcastInterval;

  /// No description provided for @telemetryBroadcastIntervalDescription.
  ///
  /// In en, this message translates to:
  /// **'Set the time interval for telemetry status broadcast (seconds)'**
  String get telemetryBroadcastIntervalDescription;

  /// No description provided for @kmh.
  ///
  /// In en, this message translates to:
  /// **'km/h'**
  String get kmh;

  /// No description provided for @voltage.
  ///
  /// In en, this message translates to:
  /// **'Voltage'**
  String get voltage;

  /// No description provided for @selectFlightMode.
  ///
  /// In en, this message translates to:
  /// **'Select Flight Mode'**
  String get selectFlightMode;

  /// No description provided for @refreshParameters.
  ///
  /// In en, this message translates to:
  /// **'Refresh Parameters'**
  String get refreshParameters;

  /// No description provided for @dtuFcAllParamsHint.
  ///
  /// In en, this message translates to:
  /// **'On 4G DTU: use each settings sub-page to view or edit parameters. Use \"Refresh Parameters\" below only when you need a full download.'**
  String get dtuFcAllParamsHint;

  /// No description provided for @noParametersAvailableClickRefresh.
  ///
  /// In en, this message translates to:
  /// **'No parameters available\nPlease click \"Refresh Parameters\" to load'**
  String get noParametersAvailableClickRefresh;

  /// No description provided for @importParameters.
  ///
  /// In en, this message translates to:
  /// **'Import Parameters'**
  String get importParameters;

  /// No description provided for @exportParameters.
  ///
  /// In en, this message translates to:
  /// **'Export Parameters'**
  String get exportParameters;

  /// No description provided for @uploadParamConfig.
  ///
  /// In en, this message translates to:
  /// **'Share Config'**
  String get uploadParamConfig;

  /// No description provided for @downloadParamConfig.
  ///
  /// In en, this message translates to:
  /// **'Download Network Config'**
  String get downloadParamConfig;

  /// No description provided for @paramConfigUploader.
  ///
  /// In en, this message translates to:
  /// **'Uploader'**
  String get paramConfigUploader;

  /// No description provided for @paramConfigAircraftModel.
  ///
  /// In en, this message translates to:
  /// **'Aircraft/Frame'**
  String get paramConfigAircraftModel;

  /// No description provided for @paramConfigCategory.
  ///
  /// In en, this message translates to:
  /// **'Category'**
  String get paramConfigCategory;

  /// No description provided for @paramConfigWingspan.
  ///
  /// In en, this message translates to:
  /// **'Wingspan'**
  String get paramConfigWingspan;

  /// No description provided for @paramConfigSize.
  ///
  /// In en, this message translates to:
  /// **'Size'**
  String get paramConfigSize;

  /// No description provided for @paramConfigDescription.
  ///
  /// In en, this message translates to:
  /// **'Description'**
  String get paramConfigDescription;

  /// No description provided for @paramConfigSelectImage.
  ///
  /// In en, this message translates to:
  /// **'Select Preview Image'**
  String get paramConfigSelectImage;

  /// No description provided for @paramConfigFromGallery.
  ///
  /// In en, this message translates to:
  /// **'From Gallery'**
  String get paramConfigFromGallery;

  /// No description provided for @paramConfigTakePhoto.
  ///
  /// In en, this message translates to:
  /// **'Take Photo'**
  String get paramConfigTakePhoto;

  /// No description provided for @paramConfigUploadSuccess.
  ///
  /// In en, this message translates to:
  /// **'Config uploaded successfully'**
  String get paramConfigUploadSuccess;

  /// No description provided for @paramConfigUploadFailed.
  ///
  /// In en, this message translates to:
  /// **'Config upload failed'**
  String get paramConfigUploadFailed;

  /// No description provided for @paramConfigUploadRateLimited.
  ///
  /// In en, this message translates to:
  /// **'Upload too frequent, please try again later (max 3 per 60 seconds)'**
  String get paramConfigUploadRateLimited;

  /// No description provided for @paramConfigDownloadSuccess.
  ///
  /// In en, this message translates to:
  /// **'Config downloaded and parameters imported'**
  String get paramConfigDownloadSuccess;

  /// No description provided for @paramConfigDownloadFailed.
  ///
  /// In en, this message translates to:
  /// **'Config download failed'**
  String get paramConfigDownloadFailed;

  /// No description provided for @paramConfigLoginFailed.
  ///
  /// In en, this message translates to:
  /// **'Login failed, check network'**
  String get paramConfigLoginFailed;

  /// No description provided for @paramConfigNoParams.
  ///
  /// In en, this message translates to:
  /// **'Connect and load parameters first'**
  String get paramConfigNoParams;

  /// No description provided for @paramConfigUnknownVehicle.
  ///
  /// In en, this message translates to:
  /// **'Unknown vehicle type, upload not supported'**
  String get paramConfigUnknownVehicle;

  /// No description provided for @paramConfigNoConfigs.
  ///
  /// In en, this message translates to:
  /// **'No configs in this category'**
  String get paramConfigNoConfigs;

  /// No description provided for @paramConfigDetail.
  ///
  /// In en, this message translates to:
  /// **'Config Details'**
  String get paramConfigDetail;

  /// No description provided for @paramConfigLoadingParams.
  ///
  /// In en, this message translates to:
  /// **'Loading parameters…'**
  String get paramConfigLoadingParams;

  /// No description provided for @paramConfigConfirmImport.
  ///
  /// In en, this message translates to:
  /// **'Confirm Import'**
  String get paramConfigConfirmImport;

  /// No description provided for @paramConfigFrameSubtype.
  ///
  /// In en, this message translates to:
  /// **'Frame Subtype'**
  String get paramConfigFrameSubtype;

  /// No description provided for @paramConfigUploadTime.
  ///
  /// In en, this message translates to:
  /// **'Upload Time'**
  String get paramConfigUploadTime;

  /// No description provided for @paramConfigFlightControllerModel.
  ///
  /// In en, this message translates to:
  /// **'Flight Controller Model'**
  String get paramConfigFlightControllerModel;

  /// No description provided for @paramConfigUnknownFcModel.
  ///
  /// In en, this message translates to:
  /// **'Unknown flight controller model'**
  String get paramConfigUnknownFcModel;

  /// No description provided for @paramConfigParamCount.
  ///
  /// In en, this message translates to:
  /// **'Parameters'**
  String get paramConfigParamCount;

  /// No description provided for @paramConfigParamCategory.
  ///
  /// In en, this message translates to:
  /// **'Parameter categories'**
  String get paramConfigParamCategory;

  /// No description provided for @paramConfigAllParams.
  ///
  /// In en, this message translates to:
  /// **'All parameters'**
  String get paramConfigAllParams;

  /// No description provided for @paramConfigViewAllParams.
  ///
  /// In en, this message translates to:
  /// **'≡ View all parameters →'**
  String get paramConfigViewAllParams;

  /// No description provided for @paramConfigVersion.
  ///
  /// In en, this message translates to:
  /// **'Version'**
  String get paramConfigVersion;

  /// No description provided for @paramConfigValidationFillAll.
  ///
  /// In en, this message translates to:
  /// **'Please fill in uploader, wingspan and description'**
  String get paramConfigValidationFillAll;

  /// No description provided for @paramConfigValidationFillAllRover.
  ///
  /// In en, this message translates to:
  /// **'Please fill in uploader, size and description'**
  String get paramConfigValidationFillAllRover;

  /// No description provided for @paramConfigValidationDescMin.
  ///
  /// In en, this message translates to:
  /// **'Description must be at least 20 characters'**
  String get paramConfigValidationDescMin;

  /// No description provided for @paramConfigValidationImageRequired.
  ///
  /// In en, this message translates to:
  /// **'Please select a preview image to upload config'**
  String get paramConfigValidationImageRequired;

  /// No description provided for @paramConfigRequireConnection.
  ///
  /// In en, this message translates to:
  /// **'Please establish connection first'**
  String get paramConfigRequireConnection;

  /// No description provided for @paramConfigRequireMavlink.
  ///
  /// In en, this message translates to:
  /// **'Share config requires MAVLink firmware'**
  String get paramConfigRequireMavlink;

  /// No description provided for @paramConfigImportingProgress.
  ///
  /// In en, this message translates to:
  /// **'Importing parameters…'**
  String get paramConfigImportingProgress;

  /// No description provided for @paramConfigImportDoneRestart.
  ///
  /// In en, this message translates to:
  /// **'Import complete. Please restart the flight controller for parameters to take effect'**
  String get paramConfigImportDoneRestart;

  /// No description provided for @paramConfigVtolMismatchMessage.
  ///
  /// In en, this message translates to:
  /// **'Current frame type does not match the selected config (VTOL vs non-VTOL). Parameters may be incompatible. Import anyway?'**
  String get paramConfigVtolMismatchMessage;

  /// No description provided for @paramApplyHardwareWiringHint.
  ///
  /// In en, this message translates to:
  /// **'Please confirm that your actual hardware wiring (ESC protocol, motor/servo channels, etc.) matches the parameters about to be written before continuing.'**
  String get paramApplyHardwareWiringHint;

  /// No description provided for @paramConfigImportAnyway.
  ///
  /// In en, this message translates to:
  /// **'Import Anyway'**
  String get paramConfigImportAnyway;

  /// No description provided for @paramConfigDownloadsSuffix.
  ///
  /// In en, this message translates to:
  /// **' downloads'**
  String get paramConfigDownloadsSuffix;

  /// No description provided for @qEnableSwitchLabel.
  ///
  /// In en, this message translates to:
  /// **'QuadPlane (Q_ENABLE)'**
  String get qEnableSwitchLabel;

  /// No description provided for @qEnableRestartPrompt.
  ///
  /// In en, this message translates to:
  /// **'QuadPlane switch has been set. Reboot is required for it to take effect. Reboot now?'**
  String get qEnableRestartPrompt;

  /// No description provided for @rebootFlightController.
  ///
  /// In en, this message translates to:
  /// **'Reboot Flight Controller'**
  String get rebootFlightController;

  /// No description provided for @startCalibration.
  ///
  /// In en, this message translates to:
  /// **'Start Calibration'**
  String get startCalibration;

  /// No description provided for @continueCalibration.
  ///
  /// In en, this message translates to:
  /// **'Continue Calibration'**
  String get continueCalibration;

  /// No description provided for @saveCalibration.
  ///
  /// In en, this message translates to:
  /// **'Save Calibration'**
  String get saveCalibration;

  /// No description provided for @cancelCalibration.
  ///
  /// In en, this message translates to:
  /// **'Cancel Calibration'**
  String get cancelCalibration;

  /// No description provided for @startTest.
  ///
  /// In en, this message translates to:
  /// **'Start Test'**
  String get startTest;

  /// No description provided for @continueUpload.
  ///
  /// In en, this message translates to:
  /// **'Continue Upload'**
  String get continueUpload;

  /// No description provided for @startFirmwareFlash.
  ///
  /// In en, this message translates to:
  /// **'Start Firmware Flash'**
  String get startFirmwareFlash;

  /// No description provided for @calculateAndSet.
  ///
  /// In en, this message translates to:
  /// **'Calculate and Set'**
  String get calculateAndSet;

  /// No description provided for @applyParameters.
  ///
  /// In en, this message translates to:
  /// **'Apply Parameters'**
  String get applyParameters;

  /// No description provided for @confirmAndSetRootParameter.
  ///
  /// In en, this message translates to:
  /// **'Confirm and Set Root Parameter'**
  String get confirmAndSetRootParameter;

  /// No description provided for @rebootLater.
  ///
  /// In en, this message translates to:
  /// **'Reboot Later'**
  String get rebootLater;

  /// No description provided for @rebootNow.
  ///
  /// In en, this message translates to:
  /// **'Reboot Now'**
  String get rebootNow;

  /// No description provided for @stillSave.
  ///
  /// In en, this message translates to:
  /// **'Still Save'**
  String get stillSave;

  /// No description provided for @confirmCancel.
  ///
  /// In en, this message translates to:
  /// **'Confirm Cancel'**
  String get confirmCancel;

  /// No description provided for @close.
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get close;

  /// No description provided for @preset.
  ///
  /// In en, this message translates to:
  /// **'Preset'**
  String get preset;

  /// No description provided for @clearAll.
  ///
  /// In en, this message translates to:
  /// **'Clear All'**
  String get clearAll;

  /// No description provided for @write.
  ///
  /// In en, this message translates to:
  /// **'Write'**
  String get write;

  /// No description provided for @local.
  ///
  /// In en, this message translates to:
  /// **'Local'**
  String get local;

  /// No description provided for @network.
  ///
  /// In en, this message translates to:
  /// **'Network'**
  String get network;

  /// No description provided for @reinitializeUsbNetworkCard.
  ///
  /// In en, this message translates to:
  /// **'Reinitialize USB Network Card'**
  String get reinitializeUsbNetworkCard;

  /// No description provided for @trackLineColor.
  ///
  /// In en, this message translates to:
  /// **'Track Line Color'**
  String get trackLineColor;

  /// No description provided for @trackLineWidth.
  ///
  /// In en, this message translates to:
  /// **'Track Line Width'**
  String get trackLineWidth;

  /// No description provided for @thick.
  ///
  /// In en, this message translates to:
  /// **'Thick'**
  String get thick;

  /// No description provided for @medium.
  ///
  /// In en, this message translates to:
  /// **'Medium'**
  String get medium;

  /// No description provided for @thin.
  ///
  /// In en, this message translates to:
  /// **'Thin'**
  String get thin;

  /// No description provided for @aircraftIcon.
  ///
  /// In en, this message translates to:
  /// **'Aircraft Icon'**
  String get aircraftIcon;

  /// No description provided for @virtualJoystick.
  ///
  /// In en, this message translates to:
  /// **'Virtual Joystick'**
  String get virtualJoystick;

  /// No description provided for @elrsTransmitterSettings.
  ///
  /// In en, this message translates to:
  /// **'ELRS transmitter (USB)'**
  String get elrsTransmitterSettings;

  /// No description provided for @elrsAndroidOnlyMessage.
  ///
  /// In en, this message translates to:
  /// **'ELRS USB transmitter is only supported on Android in this version.'**
  String get elrsAndroidOnlyMessage;

  /// No description provided for @elrsTransmitterSettingsSubtitle.
  ///
  /// In en, this message translates to:
  /// **'USB link, CRSF params and telemetry'**
  String get elrsTransmitterSettingsSubtitle;

  /// No description provided for @elrsUsbDevices.
  ///
  /// In en, this message translates to:
  /// **'USB devices'**
  String get elrsUsbDevices;

  /// No description provided for @elrsRefreshDeviceList.
  ///
  /// In en, this message translates to:
  /// **'Refresh list'**
  String get elrsRefreshDeviceList;

  /// No description provided for @elrsConnect.
  ///
  /// In en, this message translates to:
  /// **'Connect'**
  String get elrsConnect;

  /// No description provided for @elrsDisconnect.
  ///
  /// In en, this message translates to:
  /// **'Disconnect'**
  String get elrsDisconnect;

  /// No description provided for @elrsNoUsbDevices.
  ///
  /// In en, this message translates to:
  /// **'No USB devices'**
  String get elrsNoUsbDevices;

  /// No description provided for @elrsFieldDeviceName.
  ///
  /// In en, this message translates to:
  /// **'Device name'**
  String get elrsFieldDeviceName;

  /// No description provided for @elrsFieldSerial.
  ///
  /// In en, this message translates to:
  /// **'Serial'**
  String get elrsFieldSerial;

  /// No description provided for @elrsFieldHwVer.
  ///
  /// In en, this message translates to:
  /// **'Hardware'**
  String get elrsFieldHwVer;

  /// No description provided for @elrsFieldFwVer.
  ///
  /// In en, this message translates to:
  /// **'Firmware'**
  String get elrsFieldFwVer;

  /// No description provided for @elrsFieldFieldCount.
  ///
  /// In en, this message translates to:
  /// **'Field count'**
  String get elrsFieldFieldCount;

  /// No description provided for @elrsFieldParamVer.
  ///
  /// In en, this message translates to:
  /// **'Param version'**
  String get elrsFieldParamVer;

  /// No description provided for @elrsLinkPower.
  ///
  /// In en, this message translates to:
  /// **'Power↑'**
  String get elrsLinkPower;

  /// No description provided for @elrsLinkRate.
  ///
  /// In en, this message translates to:
  /// **'Rate'**
  String get elrsLinkRate;

  /// No description provided for @elrsLinkLqUp.
  ///
  /// In en, this message translates to:
  /// **'LQ↑'**
  String get elrsLinkLqUp;

  /// No description provided for @elrsLinkLqDown.
  ///
  /// In en, this message translates to:
  /// **'LQ↓'**
  String get elrsLinkLqDown;

  /// No description provided for @elrsAuthorized.
  ///
  /// In en, this message translates to:
  /// **'Hardware authorized'**
  String get elrsAuthorized;

  /// No description provided for @rcInputMode.
  ///
  /// In en, this message translates to:
  /// **'RC output'**
  String get rcInputMode;

  /// No description provided for @rcInputModeMavlink.
  ///
  /// In en, this message translates to:
  /// **'Autopilot (MAVLink)'**
  String get rcInputModeMavlink;

  /// No description provided for @rcInputModeElrs.
  ///
  /// In en, this message translates to:
  /// **'Transmitter (CRSF USB)'**
  String get rcInputModeElrs;

  /// No description provided for @rcInputModeHint.
  ///
  /// In en, this message translates to:
  /// **'Only one on-screen control layer at a time. ELRS mode requires Android USB to the module.'**
  String get rcInputModeHint;

  /// No description provided for @elrsTransmitterControl.
  ///
  /// In en, this message translates to:
  /// **'ELRS on-screen control'**
  String get elrsTransmitterControl;

  /// No description provided for @elrsTransmitterControlEnable.
  ///
  /// In en, this message translates to:
  /// **'Show ELRS control layer'**
  String get elrsTransmitterControlEnable;

  /// No description provided for @elrsNavConnect.
  ///
  /// In en, this message translates to:
  /// **'USB'**
  String get elrsNavConnect;

  /// No description provided for @elrsNavMainOutput.
  ///
  /// In en, this message translates to:
  /// **'Main / RC'**
  String get elrsNavMainOutput;

  /// No description provided for @elrsNavModel.
  ///
  /// In en, this message translates to:
  /// **'Model & CH'**
  String get elrsNavModel;

  /// No description provided for @elrsNavModule.
  ///
  /// In en, this message translates to:
  /// **'Module'**
  String get elrsNavModule;

  /// No description provided for @elrsModelSettingsTitle.
  ///
  /// In en, this message translates to:
  /// **'Model settings'**
  String get elrsModelSettingsTitle;

  /// No description provided for @elrsChannelInputTitle.
  ///
  /// In en, this message translates to:
  /// **'Channel input'**
  String get elrsChannelInputTitle;

  /// No description provided for @elrsChannelMixTitle.
  ///
  /// In en, this message translates to:
  /// **'Channel mix'**
  String get elrsChannelMixTitle;

  /// No description provided for @elrsChannelOutputTitle.
  ///
  /// In en, this message translates to:
  /// **'Channel output'**
  String get elrsChannelOutputTitle;

  /// No description provided for @elrsStickTrimTitle.
  ///
  /// In en, this message translates to:
  /// **'Stick trim'**
  String get elrsStickTrimTitle;

  /// No description provided for @elrsOverlayAuxChannelsTitle.
  ///
  /// In en, this message translates to:
  /// **'AUX channels CH5–9'**
  String get elrsOverlayAuxChannelsTitle;

  /// No description provided for @elrsJoystickType.
  ///
  /// In en, this message translates to:
  /// **'Virtual stick type'**
  String get elrsJoystickType;

  /// No description provided for @elrsJoystickPro.
  ///
  /// In en, this message translates to:
  /// **'Pro'**
  String get elrsJoystickPro;

  /// No description provided for @elrsJoystickSimple.
  ///
  /// In en, this message translates to:
  /// **'Simple'**
  String get elrsJoystickSimple;

  /// No description provided for @elrsVoltageTelemetry.
  ///
  /// In en, this message translates to:
  /// **'Voltage telemetry'**
  String get elrsVoltageTelemetry;

  /// No description provided for @elrsCellCount.
  ///
  /// In en, this message translates to:
  /// **'Cells (S)'**
  String get elrsCellCount;

  /// No description provided for @elrsVoltCalibration.
  ///
  /// In en, this message translates to:
  /// **'Calibration (V)'**
  String get elrsVoltCalibration;

  /// No description provided for @elrsChannel.
  ///
  /// In en, this message translates to:
  /// **'Channel'**
  String get elrsChannel;

  /// No description provided for @elrsMinMax.
  ///
  /// In en, this message translates to:
  /// **'Limits (µs)'**
  String get elrsMinMax;

  /// No description provided for @elrsDirection.
  ///
  /// In en, this message translates to:
  /// **'Direction'**
  String get elrsDirection;

  /// No description provided for @elrsForward.
  ///
  /// In en, this message translates to:
  /// **'Normal'**
  String get elrsForward;

  /// No description provided for @elrsReverse.
  ///
  /// In en, this message translates to:
  /// **'Reverse'**
  String get elrsReverse;

  /// No description provided for @elrsInputSource.
  ///
  /// In en, this message translates to:
  /// **'Source'**
  String get elrsInputSource;

  /// No description provided for @elrsRatio.
  ///
  /// In en, this message translates to:
  /// **'Ratio'**
  String get elrsRatio;

  /// No description provided for @elrsExpo.
  ///
  /// In en, this message translates to:
  /// **'Expo'**
  String get elrsExpo;

  /// No description provided for @elrsDeadzone.
  ///
  /// In en, this message translates to:
  /// **'Deadzone'**
  String get elrsDeadzone;

  /// No description provided for @elrsAddMix.
  ///
  /// In en, this message translates to:
  /// **'+ Add mix'**
  String get elrsAddMix;

  /// No description provided for @elrsReset.
  ///
  /// In en, this message translates to:
  /// **'Reset'**
  String get elrsReset;

  /// No description provided for @elrsTrimThrottle.
  ///
  /// In en, this message translates to:
  /// **'Throttle trim'**
  String get elrsTrimThrottle;

  /// No description provided for @elrsTrimYaw.
  ///
  /// In en, this message translates to:
  /// **'Yaw trim'**
  String get elrsTrimYaw;

  /// No description provided for @elrsTrimPitch.
  ///
  /// In en, this message translates to:
  /// **'Pitch trim'**
  String get elrsTrimPitch;

  /// No description provided for @elrsTrimRoll.
  ///
  /// In en, this message translates to:
  /// **'Roll trim'**
  String get elrsTrimRoll;

  /// No description provided for @elrsModuleReadField.
  ///
  /// In en, this message translates to:
  /// **'Read field'**
  String get elrsModuleReadField;

  /// No description provided for @elrsModuleFieldIndex.
  ///
  /// In en, this message translates to:
  /// **'Field index'**
  String get elrsModuleFieldIndex;

  /// No description provided for @elrsModuleRead.
  ///
  /// In en, this message translates to:
  /// **'Read'**
  String get elrsModuleRead;

  /// No description provided for @elrsModuleRawJson.
  ///
  /// In en, this message translates to:
  /// **'Raw response'**
  String get elrsModuleRawJson;

  /// No description provided for @elrsModuleAutoScan.
  ///
  /// In en, this message translates to:
  /// **'Reading module parameters from transmitter…'**
  String get elrsModuleAutoScan;

  /// No description provided for @elrsModuleRescan.
  ///
  /// In en, this message translates to:
  /// **'Rescan'**
  String get elrsModuleRescan;

  /// No description provided for @elrsModuleNeedUsb.
  ///
  /// In en, this message translates to:
  /// **'Connect the ELRS USB transmitter first'**
  String get elrsModuleNeedUsb;

  /// No description provided for @elrsModuleNoFieldCount.
  ///
  /// In en, this message translates to:
  /// **'Field count not received yet (device info frame). Tap Rescan or reconnect USB; the app also probes the parameter list after connect.'**
  String get elrsModuleNoFieldCount;

  /// No description provided for @elrsModuleNoRows.
  ///
  /// In en, this message translates to:
  /// **'No parameter rows to display'**
  String get elrsModuleNoRows;

  /// No description provided for @elrsModuleFolder.
  ///
  /// In en, this message translates to:
  /// **'Folder'**
  String get elrsModuleFolder;

  /// No description provided for @elrsModuleChunksIncomplete.
  ///
  /// In en, this message translates to:
  /// **'Incomplete chunks; summary only'**
  String get elrsModuleChunksIncomplete;

  /// No description provided for @elrsModuleShownOfTotal.
  ///
  /// In en, this message translates to:
  /// **'Showing {shown} / {total} fields (others are often hidden or timed out)'**
  String elrsModuleShownOfTotal(int shown, int total);

  /// No description provided for @virtualJoystickDescription.
  ///
  /// In en, this message translates to:
  /// **'Show on-screen joysticks to control the aircraft via MAVLink when no physical RC is connected.'**
  String get virtualJoystickDescription;

  /// No description provided for @virtualJoystickHandMode.
  ///
  /// In en, this message translates to:
  /// **'Stick layout'**
  String get virtualJoystickHandMode;

  /// No description provided for @americanHand.
  ///
  /// In en, this message translates to:
  /// **'American (Mode 2)'**
  String get americanHand;

  /// No description provided for @japaneseHand.
  ///
  /// In en, this message translates to:
  /// **'Japanese (Mode 1)'**
  String get japaneseHand;

  /// No description provided for @virtualJoystickThrottleCenter.
  ///
  /// In en, this message translates to:
  /// **'Throttle stick auto-center'**
  String get virtualJoystickThrottleCenter;

  /// No description provided for @virtualJoystickRequiresMavlink.
  ///
  /// In en, this message translates to:
  /// **'Virtual joystick is only available when connected via MAVLink.'**
  String get virtualJoystickRequiresMavlink;

  /// No description provided for @virtualJoystickSettings.
  ///
  /// In en, this message translates to:
  /// **'Configure virtual joystick hand mode and throttle behavior'**
  String get virtualJoystickSettings;

  /// No description provided for @virtualJoystickThrottleCenterHint.
  ///
  /// In en, this message translates to:
  /// **'When enabled, the throttle stick returns to center automatically; when disabled, the throttle stays at current position'**
  String get virtualJoystickThrottleCenterHint;

  /// No description provided for @virtualJoystickDirectControl.
  ///
  /// In en, this message translates to:
  /// **'Direct control without receiver'**
  String get virtualJoystickDirectControl;

  /// No description provided for @virtualJoystickDirectControlHint.
  ///
  /// In en, this message translates to:
  /// **'Continuously sends RC_CHANNELS_OVERRIDE for all vehicle types (multicopter, fixed-wing, rover, boat, etc.) without a physical receiver, same as Mission Planner joystick. Check RC_OPTIONS on the FC if it still fails. Overrides physical RC when both are connected.'**
  String get virtualJoystickDirectControlHint;

  /// No description provided for @currentColor.
  ///
  /// In en, this message translates to:
  /// **'Current Color'**
  String get currentColor;

  /// No description provided for @clickToChange.
  ///
  /// In en, this message translates to:
  /// **'Click to Change'**
  String get clickToChange;

  /// No description provided for @selectColor.
  ///
  /// In en, this message translates to:
  /// **'Select Color'**
  String get selectColor;

  /// No description provided for @positionInformation.
  ///
  /// In en, this message translates to:
  /// **'Position Information'**
  String get positionInformation;

  /// No description provided for @longitude.
  ///
  /// In en, this message translates to:
  /// **'Longitude'**
  String get longitude;

  /// No description provided for @latitude.
  ///
  /// In en, this message translates to:
  /// **'Latitude'**
  String get latitude;

  /// No description provided for @longitudeCopiedToClipboard.
  ///
  /// In en, this message translates to:
  /// **'Longitude copied to clipboard'**
  String get longitudeCopiedToClipboard;

  /// No description provided for @latitudeCopiedToClipboard.
  ///
  /// In en, this message translates to:
  /// **'Latitude copied to clipboard'**
  String get latitudeCopiedToClipboard;

  /// No description provided for @relativeAltitude.
  ///
  /// In en, this message translates to:
  /// **'Relative Altitude'**
  String get relativeAltitude;

  /// No description provided for @fixType.
  ///
  /// In en, this message translates to:
  /// **'Fix Type'**
  String get fixType;

  /// No description provided for @satelliteCount.
  ///
  /// In en, this message translates to:
  /// **'Satellite Count'**
  String get satelliteCount;

  /// No description provided for @horizontalAccuracy.
  ///
  /// In en, this message translates to:
  /// **'Horizontal Accuracy'**
  String get horizontalAccuracy;

  /// No description provided for @altitudeSettings.
  ///
  /// In en, this message translates to:
  /// **'Altitude Settings'**
  String get altitudeSettings;

  /// No description provided for @relativeAltitudeDescription.
  ///
  /// In en, this message translates to:
  /// **'Altitude relative to takeoff point'**
  String get relativeAltitudeDescription;

  /// No description provided for @absoluteAltitude.
  ///
  /// In en, this message translates to:
  /// **'Absolute Altitude'**
  String get absoluteAltitude;

  /// No description provided for @absoluteAltitudeDescription.
  ///
  /// In en, this message translates to:
  /// **'Altitude relative to sea level'**
  String get absoluteAltitudeDescription;

  /// No description provided for @relativeAltitudeM.
  ///
  /// In en, this message translates to:
  /// **'Relative Alt. (m)'**
  String get relativeAltitudeM;

  /// No description provided for @absoluteAltitudeM.
  ///
  /// In en, this message translates to:
  /// **'Altitude MSL (m)'**
  String get absoluteAltitudeM;

  /// No description provided for @missionAltitudeConfirmHint.
  ///
  /// In en, this message translates to:
  /// **'Altitudes are relative to HOME, not sea level (MSL).'**
  String get missionAltitudeConfirmHint;

  /// No description provided for @terrainAltitudeM.
  ///
  /// In en, this message translates to:
  /// **'Terrain Alt. (m)'**
  String get terrainAltitudeM;

  /// No description provided for @missionAltModeTitle.
  ///
  /// In en, this message translates to:
  /// **'Alt Mode'**
  String get missionAltModeTitle;

  /// No description provided for @missionAltModeRelative.
  ///
  /// In en, this message translates to:
  /// **'Relative'**
  String get missionAltModeRelative;

  /// No description provided for @missionAltModeAbsolute.
  ///
  /// In en, this message translates to:
  /// **'Absolute'**
  String get missionAltModeAbsolute;

  /// No description provided for @missionAltModeTerrain.
  ///
  /// In en, this message translates to:
  /// **'Terrain'**
  String get missionAltModeTerrain;

  /// No description provided for @missionDefaultAltTitle.
  ///
  /// In en, this message translates to:
  /// **'Default Alt (m)'**
  String get missionDefaultAltTitle;

  /// No description provided for @missionVerifyHeight.
  ///
  /// In en, this message translates to:
  /// **'Verify Height'**
  String get missionVerifyHeight;

  /// No description provided for @guidedAltRelativeHomeM.
  ///
  /// In en, this message translates to:
  /// **'Relative to HOME (m)'**
  String get guidedAltRelativeHomeM;

  /// No description provided for @guidedAltFrameTitle.
  ///
  /// In en, this message translates to:
  /// **'Altitude Frame'**
  String get guidedAltFrameTitle;

  /// No description provided for @guidedAltFrameAbsolute.
  ///
  /// In en, this message translates to:
  /// **'Absolute'**
  String get guidedAltFrameAbsolute;

  /// No description provided for @guidedAltFrameRelative.
  ///
  /// In en, this message translates to:
  /// **'Relative'**
  String get guidedAltFrameRelative;

  /// No description provided for @guidedAltFrameTerrain.
  ///
  /// In en, this message translates to:
  /// **'Terrain'**
  String get guidedAltFrameTerrain;

  /// No description provided for @guidedCopterRelativeOnlyHint.
  ///
  /// In en, this message translates to:
  /// **'Multicopter always flies at relative-to-HOME altitude.'**
  String get guidedCopterRelativeOnlyHint;

  /// No description provided for @missionHomePlanningHint.
  ///
  /// In en, this message translates to:
  /// **'Planned HOME (MSL) differs from onboard RTL HOME; upload can sync via DO_SET_HOME.'**
  String get missionHomePlanningHint;

  /// No description provided for @speedSettings.
  ///
  /// In en, this message translates to:
  /// **'Speed Settings'**
  String get speedSettings;

  /// No description provided for @groundSpeed.
  ///
  /// In en, this message translates to:
  /// **'Ground Speed'**
  String get groundSpeed;

  /// No description provided for @groundSpeedDescription.
  ///
  /// In en, this message translates to:
  /// **'Speed relative to ground'**
  String get groundSpeedDescription;

  /// No description provided for @airspeed.
  ///
  /// In en, this message translates to:
  /// **'Airspeed'**
  String get airspeed;

  /// No description provided for @welcomeToApp.
  ///
  /// In en, this message translates to:
  /// **'Welcome to AGC GCS. This privacy policy aims to help you understand how we collect, use, and protect your personal information. Please read the following carefully:'**
  String get welcomeToApp;

  /// No description provided for @weCollectInformation.
  ///
  /// In en, this message translates to:
  /// **'We collect the following necessary information to provide drone control and monitoring services:'**
  String get weCollectInformation;

  /// No description provided for @locationInformation.
  ///
  /// In en, this message translates to:
  /// **'Location Information'**
  String get locationInformation;

  /// No description provided for @weUseInformation.
  ///
  /// In en, this message translates to:
  /// **'We use the collected information for:'**
  String get weUseInformation;

  /// No description provided for @weProtectInformation.
  ///
  /// In en, this message translates to:
  /// **'We take strict security measures to protect your personal information and will not disclose your data to third parties.'**
  String get weProtectInformation;

  /// No description provided for @yourRights.
  ///
  /// In en, this message translates to:
  /// **'You have the right to access, modify, or delete your personal information. For assistance, please contact us.'**
  String get yourRights;

  /// No description provided for @policyUpdates.
  ///
  /// In en, this message translates to:
  /// **'We may update this privacy policy from time to time. Updated policies will be announced within the app.'**
  String get policyUpdates;

  /// No description provided for @disagree.
  ///
  /// In en, this message translates to:
  /// **'Disagree'**
  String get disagree;

  /// No description provided for @agreeAndContinue.
  ///
  /// In en, this message translates to:
  /// **'Agree and Continue'**
  String get agreeAndContinue;

  /// No description provided for @userCenter.
  ///
  /// In en, this message translates to:
  /// **'User Center'**
  String get userCenter;

  /// No description provided for @username.
  ///
  /// In en, this message translates to:
  /// **'Username'**
  String get username;

  /// No description provided for @editProfile.
  ///
  /// In en, this message translates to:
  /// **'Edit Profile'**
  String get editProfile;

  /// No description provided for @history.
  ///
  /// In en, this message translates to:
  /// **'History'**
  String get history;

  /// No description provided for @myFavorites.
  ///
  /// In en, this message translates to:
  /// **'My Favorites'**
  String get myFavorites;

  /// No description provided for @downloadManagement.
  ///
  /// In en, this message translates to:
  /// **'Download Management'**
  String get downloadManagement;

  /// No description provided for @helpCenter.
  ///
  /// In en, this message translates to:
  /// **'Help Center'**
  String get helpCenter;

  /// No description provided for @aboutUs.
  ///
  /// In en, this message translates to:
  /// **'About Us'**
  String get aboutUs;

  /// No description provided for @logout.
  ///
  /// In en, this message translates to:
  /// **'Logout'**
  String get logout;

  /// No description provided for @parameterValidation.
  ///
  /// In en, this message translates to:
  /// **'Parameter Validation'**
  String get parameterValidation;

  /// No description provided for @error.
  ///
  /// In en, this message translates to:
  /// **'Error'**
  String get error;

  /// No description provided for @warning.
  ///
  /// In en, this message translates to:
  /// **'Warning'**
  String get warning;

  /// No description provided for @information.
  ///
  /// In en, this message translates to:
  /// **'Information'**
  String get information;

  /// No description provided for @info.
  ///
  /// In en, this message translates to:
  /// **'Info'**
  String get info;

  /// No description provided for @allParametersValidated.
  ///
  /// In en, this message translates to:
  /// **'All parameters validated successfully!'**
  String get allParametersValidated;

  /// No description provided for @optimizationSuggestions.
  ///
  /// In en, this message translates to:
  /// **'Optimization Suggestions'**
  String get optimizationSuggestions;

  /// No description provided for @downloadDemData.
  ///
  /// In en, this message translates to:
  /// **'Download DEM Data'**
  String get downloadDemData;

  /// No description provided for @region.
  ///
  /// In en, this message translates to:
  /// **'Region'**
  String get region;

  /// No description provided for @estimatedSize.
  ///
  /// In en, this message translates to:
  /// **'Estimated Size'**
  String get estimatedSize;

  /// No description provided for @confirmDownloadDemData.
  ///
  /// In en, this message translates to:
  /// **'Are you sure you want to download DEM data for this region?'**
  String get confirmDownloadDemData;

  /// No description provided for @requestingServer.
  ///
  /// In en, this message translates to:
  /// **'Requesting server...'**
  String get requestingServer;

  /// No description provided for @downloadingProgress.
  ///
  /// In en, this message translates to:
  /// **'Downloading: {progress}%'**
  String downloadingProgress(String progress);

  /// No description provided for @downloadFailed.
  ///
  /// In en, this message translates to:
  /// **'Download failed'**
  String get downloadFailed;

  /// No description provided for @logTimeUnknown.
  ///
  /// In en, this message translates to:
  /// **'Time unknown'**
  String get logTimeUnknown;

  /// No description provided for @areaAlreadyDownloaded.
  ///
  /// In en, this message translates to:
  /// **'This area has already been downloaded'**
  String get areaAlreadyDownloaded;

  /// No description provided for @loadKnowledgeBaseFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to load knowledge base'**
  String get loadKnowledgeBaseFailed;

  /// No description provided for @pleaseEnterUrl.
  ///
  /// In en, this message translates to:
  /// **'Please enter URL'**
  String get pleaseEnterUrl;

  /// No description provided for @loadingContentFromUrl.
  ///
  /// In en, this message translates to:
  /// **'Loading content from URL...'**
  String get loadingContentFromUrl;

  /// No description provided for @successfullyAddedFromUrl.
  ///
  /// In en, this message translates to:
  /// **'Successfully added knowledge base entry from URL'**
  String get successfullyAddedFromUrl;

  /// No description provided for @loadFromUrlFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to load from URL'**
  String get loadFromUrlFailed;

  /// No description provided for @pleaseEnterWebsiteUrl.
  ///
  /// In en, this message translates to:
  /// **'Please enter website URL'**
  String get pleaseEnterWebsiteUrl;

  /// No description provided for @confirmBatchImport.
  ///
  /// In en, this message translates to:
  /// **'Confirm Batch Import'**
  String get confirmBatchImport;

  /// No description provided for @batchImportDescription.
  ///
  /// In en, this message translates to:
  /// **'Batch importing website content may take a long time (several minutes to tens of minutes) and will consume network traffic.'**
  String get batchImportDescription;

  /// No description provided for @suggestions.
  ///
  /// In en, this message translates to:
  /// **'Suggestions:'**
  String get suggestions;

  /// No description provided for @continueText.
  ///
  /// In en, this message translates to:
  /// **'Continue?'**
  String get continueText;

  /// No description provided for @clearExpiredCache.
  ///
  /// In en, this message translates to:
  /// **'Expired cache cleared'**
  String get clearExpiredCache;

  /// No description provided for @clearExpiredCacheFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to clear expired cache'**
  String get clearExpiredCacheFailed;

  /// No description provided for @clearFailed.
  ///
  /// In en, this message translates to:
  /// **'Clear failed'**
  String get clearFailed;

  /// No description provided for @clearAllCache.
  ///
  /// In en, this message translates to:
  /// **'Clear All Cache'**
  String get clearAllCache;

  /// No description provided for @confirmClearAllCache.
  ///
  /// In en, this message translates to:
  /// **'Are you sure you want to clear all map cache? This operation cannot be undone.'**
  String get confirmClearAllCache;

  /// No description provided for @allCacheCleared.
  ///
  /// In en, this message translates to:
  /// **'All cache cleared'**
  String get allCacheCleared;

  /// No description provided for @clearAllCacheFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to clear all cache'**
  String get clearAllCacheFailed;

  /// No description provided for @sequenceNumber.
  ///
  /// In en, this message translates to:
  /// **'Sequence Number'**
  String get sequenceNumber;

  /// No description provided for @altitudeM.
  ///
  /// In en, this message translates to:
  /// **'Altitude (m)'**
  String get altitudeM;

  /// No description provided for @command.
  ///
  /// In en, this message translates to:
  /// **'Command'**
  String get command;

  /// No description provided for @noWaypointData.
  ///
  /// In en, this message translates to:
  /// **'No waypoint data available'**
  String get noWaypointData;

  /// No description provided for @openFolder.
  ///
  /// In en, this message translates to:
  /// **'Open Folder'**
  String get openFolder;

  /// No description provided for @confirmClear.
  ///
  /// In en, this message translates to:
  /// **'Confirm Clear'**
  String get confirmClear;

  /// No description provided for @confirmClearAllWaypoints.
  ///
  /// In en, this message translates to:
  /// **'Are you sure you want to clear all waypoints?'**
  String get confirmClearAllWaypoints;

  /// No description provided for @confirmImport.
  ///
  /// In en, this message translates to:
  /// **'Confirm Import'**
  String get confirmImport;

  /// No description provided for @confirmReboot.
  ///
  /// In en, this message translates to:
  /// **'Confirm Reboot'**
  String get confirmReboot;

  /// No description provided for @calibrationIncomplete.
  ///
  /// In en, this message translates to:
  /// **'Calibration Incomplete'**
  String get calibrationIncomplete;

  /// No description provided for @confirmSave.
  ///
  /// In en, this message translates to:
  /// **'Confirm Save'**
  String get confirmSave;

  /// No description provided for @confirmCancelCalibration.
  ///
  /// In en, this message translates to:
  /// **'Are you sure you want to cancel RC calibration? All unsaved calibration data will be lost.'**
  String get confirmCancelCalibration;

  /// No description provided for @startRcCalibration.
  ///
  /// In en, this message translates to:
  /// **'Start RC Calibration'**
  String get startRcCalibration;

  /// No description provided for @cannotCalibrate.
  ///
  /// In en, this message translates to:
  /// **'Cannot Calibrate'**
  String get cannotCalibrate;

  /// No description provided for @fcUnlockedCalibrateWarning.
  ///
  /// In en, this message translates to:
  /// **'Flight controller is unlocked. Please lock it before calibration.\nCalibration must be performed in locked state.'**
  String get fcUnlockedCalibrateWarning;

  /// No description provided for @fcNotConnectedCalibrateWarning.
  ///
  /// In en, this message translates to:
  /// **'Not connected to flight controller. Please connect first before calibration.'**
  String get fcNotConnectedCalibrateWarning;

  /// No description provided for @importComplete.
  ///
  /// In en, this message translates to:
  /// **'Import complete: {count} items'**
  String importComplete(int count);

  /// No description provided for @cannotGetParameterConfig.
  ///
  /// In en, this message translates to:
  /// **'Cannot Get Parameter Config'**
  String get cannotGetParameterConfig;

  /// No description provided for @detectedQuadplaneMode.
  ///
  /// In en, this message translates to:
  /// **'Detected Quadplane Mode'**
  String get detectedQuadplaneMode;

  /// No description provided for @confirmSetSingleEngineTailParameters.
  ///
  /// In en, this message translates to:
  /// **'Confirm Set Single Engine Tail Parameters'**
  String get confirmSetSingleEngineTailParameters;

  /// No description provided for @confirmSetSingleEngineVTailParameters.
  ///
  /// In en, this message translates to:
  /// **'Confirm Set Single Engine V-Tail Parameters'**
  String get confirmSetSingleEngineVTailParameters;

  /// No description provided for @confirmSetSingleEngineFlyingWingParameters.
  ///
  /// In en, this message translates to:
  /// **'Confirm Set Single Engine Flying Wing Parameters'**
  String get confirmSetSingleEngineFlyingWingParameters;

  /// No description provided for @confirmSetDualEngineTailParameters.
  ///
  /// In en, this message translates to:
  /// **'Confirm Set Dual Engine Tail Parameters'**
  String get confirmSetDualEngineTailParameters;

  /// No description provided for @confirmSetDualEngineVTailParameters.
  ///
  /// In en, this message translates to:
  /// **'Confirm Set Dual Engine V-Tail Parameters'**
  String get confirmSetDualEngineVTailParameters;

  /// No description provided for @confirmSetY3QuadplaneTailParameters.
  ///
  /// In en, this message translates to:
  /// **'Confirm Set Y3 Quadplane (Tail) Parameters'**
  String get confirmSetY3QuadplaneTailParameters;

  /// No description provided for @confirmSetY3QuadplaneVTailParameters.
  ///
  /// In en, this message translates to:
  /// **'Confirm Set Y3 Quadplane (V-Tail) Parameters'**
  String get confirmSetY3QuadplaneVTailParameters;

  /// No description provided for @confirmSet4Plus1QuadplaneParameters.
  ///
  /// In en, this message translates to:
  /// **'Confirm Set 4+1 Quadplane (Tail) Parameters'**
  String get confirmSet4Plus1QuadplaneParameters;

  /// No description provided for @confirmSet4Plus2TiltParameters.
  ///
  /// In en, this message translates to:
  /// **'Confirm Set 4+2 Tilt Parameters'**
  String get confirmSet4Plus2TiltParameters;

  /// No description provided for @confirmSetTwoAxisTiltParameters.
  ///
  /// In en, this message translates to:
  /// **'Confirm Set Two-Axis Tilt Parameters'**
  String get confirmSetTwoAxisTiltParameters;

  /// No description provided for @newVersionFound.
  ///
  /// In en, this message translates to:
  /// **'New Version Found'**
  String get newVersionFound;

  /// No description provided for @updateContent.
  ///
  /// In en, this message translates to:
  /// **'Update Content'**
  String get updateContent;

  /// No description provided for @updateLater.
  ///
  /// In en, this message translates to:
  /// **'Update Later'**
  String get updateLater;

  /// No description provided for @updateNow.
  ///
  /// In en, this message translates to:
  /// **'Update Now'**
  String get updateNow;

  /// No description provided for @noUpdateNotes.
  ///
  /// In en, this message translates to:
  /// **'No Update Notes'**
  String get noUpdateNotes;

  /// No description provided for @searchParameterName.
  ///
  /// In en, this message translates to:
  /// **'Search parameter name...'**
  String get searchParameterName;

  /// No description provided for @requestingParameterList.
  ///
  /// In en, this message translates to:
  /// **'Requesting parameter list...'**
  String get requestingParameterList;

  /// No description provided for @refreshingParameters.
  ///
  /// In en, this message translates to:
  /// **'Refreshing parameters...'**
  String get refreshingParameters;

  /// No description provided for @pidNamedRefreshSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Requesting parameters from the flight controller by name. With many entries this can take tens of seconds.'**
  String get pidNamedRefreshSubtitle;

  /// No description provided for @pidNamedRefreshProgress.
  ///
  /// In en, this message translates to:
  /// **'Received {received} / {total}'**
  String pidNamedRefreshProgress(int received, int total);

  /// No description provided for @parameterName.
  ///
  /// In en, this message translates to:
  /// **'Parameter Name'**
  String get parameterName;

  /// No description provided for @parameterValue.
  ///
  /// In en, this message translates to:
  /// **'Parameter Value'**
  String get parameterValue;

  /// No description provided for @parameterDescription.
  ///
  /// In en, this message translates to:
  /// **'Parameter Description'**
  String get parameterDescription;

  /// No description provided for @parameterNoLocalDocumentation.
  ///
  /// In en, this message translates to:
  /// **'No description in the bundled parameter metadata (often for newly added firmware parameters). Check the ArduPilot documentation or parameter list for your vehicle type.'**
  String get parameterNoLocalDocumentation;

  /// No description provided for @fixedWingPidSettings.
  ///
  /// In en, this message translates to:
  /// **'Fixed Wing PID Settings'**
  String get fixedWingPidSettings;

  /// No description provided for @basicTuning.
  ///
  /// In en, this message translates to:
  /// **'Basic Tuning'**
  String get basicTuning;

  /// No description provided for @debugSettingsDescription.
  ///
  /// In en, this message translates to:
  /// **'Debug settings for adjusting aircraft flight characteristics.'**
  String get debugSettingsDescription;

  /// No description provided for @frameSettings.
  ///
  /// In en, this message translates to:
  /// **'Frame Settings'**
  String get frameSettings;

  /// No description provided for @videoTransmissionSettings.
  ///
  /// In en, this message translates to:
  /// **'Video Transmission Settings'**
  String get videoTransmissionSettings;

  /// No description provided for @receiverSettings.
  ///
  /// In en, this message translates to:
  /// **'Receiver Settings'**
  String get receiverSettings;

  /// No description provided for @gpsSettings.
  ///
  /// In en, this message translates to:
  /// **'GPS Settings'**
  String get gpsSettings;

  /// No description provided for @gpsModeLabel.
  ///
  /// In en, this message translates to:
  /// **'GPS Mode'**
  String get gpsModeLabel;

  /// No description provided for @gpsModeSerial.
  ///
  /// In en, this message translates to:
  /// **'Serial GPS'**
  String get gpsModeSerial;

  /// No description provided for @gpsModeCan.
  ///
  /// In en, this message translates to:
  /// **'CAN GPS'**
  String get gpsModeCan;

  /// No description provided for @gpsSerialPort.
  ///
  /// In en, this message translates to:
  /// **'GPS Port'**
  String get gpsSerialPort;

  /// No description provided for @gpsCanBus.
  ///
  /// In en, this message translates to:
  /// **'CAN Bus'**
  String get gpsCanBus;

  /// No description provided for @gpsCanBus1.
  ///
  /// In en, this message translates to:
  /// **'CAN1'**
  String get gpsCanBus1;

  /// No description provided for @gpsCanBus2.
  ///
  /// In en, this message translates to:
  /// **'CAN2'**
  String get gpsCanBus2;

  /// No description provided for @confirmSetGpsParameters.
  ///
  /// In en, this message translates to:
  /// **'Confirm GPS Parameter Settings'**
  String get confirmSetGpsParameters;

  /// No description provided for @gpsConfirmSerial.
  ///
  /// In en, this message translates to:
  /// **'Mode: Serial GPS, Port {port}'**
  String gpsConfirmSerial(int port);

  /// No description provided for @gpsConfirmCan.
  ///
  /// In en, this message translates to:
  /// **'Mode: CAN GPS, {canBus}'**
  String gpsConfirmCan(String canBus);

  /// No description provided for @gpsParametersSetSerial.
  ///
  /// In en, this message translates to:
  /// **'GPS parameters set: Serial GPS, Port {port}\n{rebootHint}'**
  String gpsParametersSetSerial(int port, String rebootHint);

  /// No description provided for @gpsParametersSetCan.
  ///
  /// In en, this message translates to:
  /// **'GPS parameters set: CAN GPS, {canBus}\n{rebootHint}'**
  String gpsParametersSetCan(String canBus, String rebootHint);

  /// No description provided for @gpsRebootHint.
  ///
  /// In en, this message translates to:
  /// **'Please power cycle the flight controller for GPS/CAN settings to take effect'**
  String get gpsRebootHint;

  /// No description provided for @notConnectedCannotSetGpsParameters.
  ///
  /// In en, this message translates to:
  /// **'Not connected to flight controller, cannot set GPS parameters'**
  String get notConnectedCannotSetGpsParameters;

  /// No description provided for @gpsPortConflictWarning.
  ///
  /// In en, this message translates to:
  /// **'Warning: Port {port} is currently protocol {protocol}; applying will overwrite existing configuration'**
  String gpsPortConflictWarning(int port, int protocol);

  /// No description provided for @gpsClearSerialGpsPortsHint.
  ///
  /// In en, this message translates to:
  /// **'Serial GPS ports will be cleared: {ports}'**
  String gpsClearSerialGpsPortsHint(String ports);

  /// No description provided for @gpsRevertCanGpsModeHint.
  ///
  /// In en, this message translates to:
  /// **'Will exit CAN GPS mode (GPS back to serial AUTO); CAN bus settings are kept for ESCs and other devices'**
  String get gpsRevertCanGpsModeHint;

  /// No description provided for @launchSettings.
  ///
  /// In en, this message translates to:
  /// **'Fixed Wing Settings'**
  String get launchSettings;

  /// No description provided for @quadplaneSettings.
  ///
  /// In en, this message translates to:
  /// **'Quadplane Settings'**
  String get quadplaneSettings;

  /// No description provided for @copterSettings.
  ///
  /// In en, this message translates to:
  /// **'Copter Settings'**
  String get copterSettings;

  /// No description provided for @port.
  ///
  /// In en, this message translates to:
  /// **'Port'**
  String port(int port);

  /// No description provided for @none.
  ///
  /// In en, this message translates to:
  /// **'None'**
  String get none;

  /// No description provided for @channel.
  ///
  /// In en, this message translates to:
  /// **'Channel'**
  String get channel;

  /// No description provided for @navigationControl.
  ///
  /// In en, this message translates to:
  /// **'Navigation Control'**
  String get navigationControl;

  /// No description provided for @angleLimits.
  ///
  /// In en, this message translates to:
  /// **'Angle Limits'**
  String get angleLimits;

  /// No description provided for @servoControl.
  ///
  /// In en, this message translates to:
  /// **'Servo Control (Servo to Control Surface Mapping)'**
  String get servoControl;

  /// No description provided for @needEnableQuadplaneMode.
  ///
  /// In en, this message translates to:
  /// **'Need to Enable Quadplane Mode'**
  String get needEnableQuadplaneMode;

  /// No description provided for @needDisableQuadplaneMode.
  ///
  /// In en, this message translates to:
  /// **'Need to Disable Quadplane Mode'**
  String get needDisableQuadplaneMode;

  /// No description provided for @launchAndRtlParameters.
  ///
  /// In en, this message translates to:
  /// **'Launch and RTL Parameters'**
  String get launchAndRtlParameters;

  /// No description provided for @wingspanSelection.
  ///
  /// In en, this message translates to:
  /// **'Wingspan Selection'**
  String get wingspanSelection;

  /// No description provided for @servoChannelConfiguration.
  ///
  /// In en, this message translates to:
  /// **'Servo Channel Configuration'**
  String get servoChannelConfiguration;

  /// No description provided for @parameterSetSuccessfully.
  ///
  /// In en, this message translates to:
  /// **'Parameter {paramName} set successfully: {paramValue}'**
  String parameterSetSuccessfully(String paramName, String paramValue);

  /// No description provided for @parameterSetCommandSent.
  ///
  /// In en, this message translates to:
  /// **'Parameter {paramName} set command sent\nExpected: {paramValue}, Current: {currentValue}\nPlease check if flight controller supports this parameter'**
  String parameterSetCommandSent(
      String paramName, String paramValue, String currentValue);

  /// No description provided for @parameterSetFailed.
  ///
  /// In en, this message translates to:
  /// **'Parameter {paramName} set failed\nPlease check connection status'**
  String parameterSetFailed(String paramName);

  /// No description provided for @batchParametersSaveSuccess.
  ///
  /// In en, this message translates to:
  /// **'Saved {count} parameter(s)'**
  String batchParametersSaveSuccess(int count);

  /// No description provided for @parameterSetException.
  ///
  /// In en, this message translates to:
  /// **'Parameter set exception: {error}'**
  String parameterSetException(String error);

  /// No description provided for @parameterExportedTo.
  ///
  /// In en, this message translates to:
  /// **'Parameters exported to: {filename}'**
  String parameterExportedTo(String filename);

  /// No description provided for @confirmRebootFc.
  ///
  /// In en, this message translates to:
  /// **'Are you sure you want to reboot the flight controller?\n'**
  String get confirmRebootFc;

  /// No description provided for @parameterImportComplete.
  ///
  /// In en, this message translates to:
  /// **'Parameter import complete: {successCount} succeeded, {errorCount} failed\n\n'**
  String parameterImportComplete(int successCount, int errorCount);

  /// No description provided for @saveParameterFile.
  ///
  /// In en, this message translates to:
  /// **'Save Parameter File'**
  String get saveParameterFile;

  /// No description provided for @parameterCategoryCanSettings.
  ///
  /// In en, this message translates to:
  /// **'CAN Settings'**
  String get parameterCategoryCanSettings;

  /// No description provided for @parameterCategoryGpsSettings.
  ///
  /// In en, this message translates to:
  /// **'GPS Settings'**
  String get parameterCategoryGpsSettings;

  /// No description provided for @parameterCategoryImuSettings.
  ///
  /// In en, this message translates to:
  /// **'IMU Settings'**
  String get parameterCategoryImuSettings;

  /// No description provided for @parameterCategorySerialSettings.
  ///
  /// In en, this message translates to:
  /// **'Serial Settings'**
  String get parameterCategorySerialSettings;

  /// No description provided for @parameterCategoryRcSettings.
  ///
  /// In en, this message translates to:
  /// **'RC Settings'**
  String get parameterCategoryRcSettings;

  /// No description provided for @parameterCategoryBatterySettings.
  ///
  /// In en, this message translates to:
  /// **'Battery Settings'**
  String get parameterCategoryBatterySettings;

  /// No description provided for @parameterCategoryFlightModes.
  ///
  /// In en, this message translates to:
  /// **'Flight Modes'**
  String get parameterCategoryFlightModes;

  /// No description provided for @parameterCategoryWaypointNavigation.
  ///
  /// In en, this message translates to:
  /// **'Waypoint Navigation'**
  String get parameterCategoryWaypointNavigation;

  /// No description provided for @parameterCategoryArmingSettings.
  ///
  /// In en, this message translates to:
  /// **'Arming Settings'**
  String get parameterCategoryArmingSettings;

  /// No description provided for @parameterCategoryMagnetometer.
  ///
  /// In en, this message translates to:
  /// **'Magnetometer'**
  String get parameterCategoryMagnetometer;

  /// No description provided for @parameterCategoryAttitude.
  ///
  /// In en, this message translates to:
  /// **'Attitude'**
  String get parameterCategoryAttitude;

  /// No description provided for @parameterCategoryServo.
  ///
  /// In en, this message translates to:
  /// **'Servo'**
  String get parameterCategoryServo;

  /// No description provided for @parameterCategoryMotor.
  ///
  /// In en, this message translates to:
  /// **'Motor'**
  String get parameterCategoryMotor;

  /// No description provided for @parameterCategoryCompass.
  ///
  /// In en, this message translates to:
  /// **'Compass'**
  String get parameterCategoryCompass;

  /// No description provided for @parameterCategoryEsc.
  ///
  /// In en, this message translates to:
  /// **'ESC'**
  String get parameterCategoryEsc;

  /// No description provided for @parameterCategoryFailsafe.
  ///
  /// In en, this message translates to:
  /// **'Failsafe'**
  String get parameterCategoryFailsafe;

  /// No description provided for @parameterCategorySafetySettings.
  ///
  /// In en, this message translates to:
  /// **'Safety Settings'**
  String get parameterCategorySafetySettings;

  /// No description provided for @parameterCategoryBoardSettings.
  ///
  /// In en, this message translates to:
  /// **'Board Settings'**
  String get parameterCategoryBoardSettings;

  /// No description provided for @parameterCategoryObstacleAvoidance.
  ///
  /// In en, this message translates to:
  /// **'Obstacle Avoidance'**
  String get parameterCategoryObstacleAvoidance;

  /// No description provided for @parameterCategoryNavigation.
  ///
  /// In en, this message translates to:
  /// **'Navigation'**
  String get parameterCategoryNavigation;

  /// No description provided for @parameterCategoryEkfFilter.
  ///
  /// In en, this message translates to:
  /// **'EKF Filter'**
  String get parameterCategoryEkfFilter;

  /// No description provided for @parameterCategoryEkf2Filter.
  ///
  /// In en, this message translates to:
  /// **'EKF2 Filter'**
  String get parameterCategoryEkf2Filter;

  /// No description provided for @parameterCategoryEkf3Filter.
  ///
  /// In en, this message translates to:
  /// **'EKF3 Filter'**
  String get parameterCategoryEkf3Filter;

  /// No description provided for @parameterLoadingProgress.
  ///
  /// In en, this message translates to:
  /// **'Loading parameters... {percent}%'**
  String parameterLoadingProgress(String percent);

  /// No description provided for @parameterReceivedCount.
  ///
  /// In en, this message translates to:
  /// **'Received: {count}'**
  String parameterReceivedCount(int count);

  /// No description provided for @noMatchingParametersFound.
  ///
  /// In en, this message translates to:
  /// **'No matching parameters found'**
  String get noMatchingParametersFound;

  /// No description provided for @noParametersInCategory.
  ///
  /// In en, this message translates to:
  /// **'No parameters in this category'**
  String get noParametersInCategory;

  /// No description provided for @parameterSettingNotSupportedInCrsf.
  ///
  /// In en, this message translates to:
  /// **'CRSF protocol does not support parameter setting'**
  String get parameterSettingNotSupportedInCrsf;

  /// No description provided for @parameterCannotSetNotConnected.
  ///
  /// In en, this message translates to:
  /// **'Not connected, unable to set parameter'**
  String get parameterCannotSetNotConnected;

  /// No description provided for @parameterSelectFileTitle.
  ///
  /// In en, this message translates to:
  /// **'Select parameter file'**
  String get parameterSelectFileTitle;

  /// No description provided for @parameterFileSelectionTimedOut.
  ///
  /// In en, this message translates to:
  /// **'File selection timed out, please retry'**
  String get parameterFileSelectionTimedOut;

  /// No description provided for @parameterSelectParamFileTitle.
  ///
  /// In en, this message translates to:
  /// **'Select parameter file (.param)'**
  String get parameterSelectParamFileTitle;

  /// No description provided for @parameterNoValidParamsInFile.
  ///
  /// In en, this message translates to:
  /// **'No valid parameters found in file'**
  String get parameterNoValidParamsInFile;

  /// No description provided for @parameterCannotImportNotConnected.
  ///
  /// In en, this message translates to:
  /// **'Not connected, unable to import parameters'**
  String get parameterCannotImportNotConnected;

  /// No description provided for @parameterImportCompletedNoReboot.
  ///
  /// In en, this message translates to:
  /// **'Import completed: succeeded {successCount}, failed {errorCount}\nNo parameter was written successfully, reboot was not executed'**
  String parameterImportCompletedNoReboot(int successCount, int errorCount);

  /// No description provided for @parameterImportFailed.
  ///
  /// In en, this message translates to:
  /// **'Parameter import failed: {error}'**
  String parameterImportFailed(String error);

  /// No description provided for @parameterNoParamsToExport.
  ///
  /// In en, this message translates to:
  /// **'No parameters available for export'**
  String get parameterNoParamsToExport;

  /// No description provided for @parameterExportFailed.
  ///
  /// In en, this message translates to:
  /// **'Parameter export failed: {error}'**
  String parameterExportFailed(String error);

  /// No description provided for @parameterCannotResetNotConnected.
  ///
  /// In en, this message translates to:
  /// **'Not connected, unable to reset parameters'**
  String get parameterCannotResetNotConnected;

  /// No description provided for @parameterConfirmResetAllTitle.
  ///
  /// In en, this message translates to:
  /// **'Confirm resetting all parameters'**
  String get parameterConfirmResetAllTitle;

  /// No description provided for @parameterConfirmResetAllContent.
  ///
  /// In en, this message translates to:
  /// **'This operation will reset all parameters to default values.\n\nWarning:\n1. All custom parameters will be cleared\n2. The flight controller will reboot automatically\n3. Connection will be temporarily disconnected after reboot\n\nAre you sure you want to continue?'**
  String get parameterConfirmResetAllContent;

  /// No description provided for @parameterResetCompletedAllRestored.
  ///
  /// In en, this message translates to:
  /// **'Parameter reset complete\nAll parameters have been restored to defaults'**
  String get parameterResetCompletedAllRestored;

  /// No description provided for @parameterResetCompletedPartialStillLoading.
  ///
  /// In en, this message translates to:
  /// **'Parameters have been reset\nSome parameters may still be loading. Please click \"Refresh Parameters\" later to verify.'**
  String get parameterResetCompletedPartialStillLoading;

  /// No description provided for @parameterResetFailedCannotSendReboot.
  ///
  /// In en, this message translates to:
  /// **'Parameter reset failed: unable to send reboot command, please check connection status'**
  String get parameterResetFailedCannotSendReboot;

  /// No description provided for @parameterResetFailed.
  ///
  /// In en, this message translates to:
  /// **'Parameter reset failed: {error}'**
  String parameterResetFailed(String error);

  /// No description provided for @parameterCannotRebootNotConnected.
  ///
  /// In en, this message translates to:
  /// **'Not connected, unable to reboot flight controller'**
  String get parameterCannotRebootNotConnected;

  /// No description provided for @parameterRebootConfirmDisconnectHint.
  ///
  /// In en, this message translates to:
  /// **'{confirmText} Connection will disconnect after reboot, and reconnection is required.'**
  String parameterRebootConfirmDisconnectHint(String confirmText);

  /// No description provided for @parameterFcRebootingPleaseWait.
  ///
  /// In en, this message translates to:
  /// **'Flight controller rebooting, please wait...'**
  String get parameterFcRebootingPleaseWait;

  /// No description provided for @parameterRebootCommandSentAutoLoad.
  ///
  /// In en, this message translates to:
  /// **'Reboot command sent. Parameters will auto-load after reconnect...'**
  String get parameterRebootCommandSentAutoLoad;

  /// No description provided for @parameterAutoReconnectFailedManualReconnect.
  ///
  /// In en, this message translates to:
  /// **'Auto reconnect failed. Please reconnect manually in connection settings and refresh after connection succeeds.'**
  String get parameterAutoReconnectFailedManualReconnect;

  /// No description provided for @parameterReconnectedAutoLoading.
  ///
  /// In en, this message translates to:
  /// **'Reconnected, auto-loading parameters...'**
  String get parameterReconnectedAutoLoading;

  /// No description provided for @parameterFailedToSendReboot.
  ///
  /// In en, this message translates to:
  /// **'Failed to send reboot command'**
  String get parameterFailedToSendReboot;

  /// No description provided for @quickSettingsOpenIpcVideoTransmitter.
  ///
  /// In en, this message translates to:
  /// **'OpenIPC Video Transmitter'**
  String get quickSettingsOpenIpcVideoTransmitter;

  /// No description provided for @quickSettingsSbusReceiver.
  ///
  /// In en, this message translates to:
  /// **'SBUS (Receiver)'**
  String get quickSettingsSbusReceiver;

  /// No description provided for @quickSettingsElrsReceiver.
  ///
  /// In en, this message translates to:
  /// **'ELRS (Receiver)'**
  String get quickSettingsElrsReceiver;

  /// No description provided for @quickSettingsMlrsReceiver.
  ///
  /// In en, this message translates to:
  /// **'MLRS (Receiver)'**
  String get quickSettingsMlrsReceiver;

  /// No description provided for @quickSettingsVideoTransmissionParamsSet.
  ///
  /// In en, this message translates to:
  /// **'Video transmission parameters set: {type}'**
  String quickSettingsVideoTransmissionParamsSet(String type);

  /// No description provided for @quickSettingsSignInRequiredNetworkConfig.
  ///
  /// In en, this message translates to:
  /// **'Please sign in before using upload/download network configuration'**
  String get quickSettingsSignInRequiredNetworkConfig;

  /// No description provided for @quickSettingsLoadingCategories.
  ///
  /// In en, this message translates to:
  /// **'Loading categories...'**
  String get quickSettingsLoadingCategories;

  /// No description provided for @quickSettingsNoSubcategoriesInCategory.
  ///
  /// In en, this message translates to:
  /// **'No subcategories under this category'**
  String get quickSettingsNoSubcategoriesInCategory;

  /// No description provided for @quickSettingsLoadingConfigurations.
  ///
  /// In en, this message translates to:
  /// **'Loading configurations...'**
  String get quickSettingsLoadingConfigurations;

  /// No description provided for @quickSettingsDailyDownloadLimitReached.
  ///
  /// In en, this message translates to:
  /// **'This configuration has been downloaded 3 times today and reached the daily limit. Please try again tomorrow.'**
  String get quickSettingsDailyDownloadLimitReached;

  /// No description provided for @quickSettingsDownloadPermissionCheckFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to check download permissions'**
  String get quickSettingsDownloadPermissionCheckFailed;

  /// No description provided for @quickSettingsNameRefreshUnsupportedInProtocol.
  ///
  /// In en, this message translates to:
  /// **'Current protocol does not support name-based parameter refresh'**
  String get quickSettingsNameRefreshUnsupportedInProtocol;

  /// No description provided for @quickSettingsCurrentFrameConfiguration.
  ///
  /// In en, this message translates to:
  /// **'Current frame configuration'**
  String get quickSettingsCurrentFrameConfiguration;

  /// No description provided for @quickSettingsFrameParamsApplied.
  ///
  /// In en, this message translates to:
  /// **'Frame parameters applied'**
  String get quickSettingsFrameParamsApplied;

  /// No description provided for @quickSettingsConfigureVehicleParams.
  ///
  /// In en, this message translates to:
  /// **'Configure vehicle parameters'**
  String get quickSettingsConfigureVehicleParams;

  /// No description provided for @quickSettingsVehicleConfigHint.
  ///
  /// In en, this message translates to:
  /// **'Tap the button above to open the vehicle configuration page, select vehicle/boat type and size, then apply optimized parameters with one click.'**
  String get quickSettingsVehicleConfigHint;

  /// No description provided for @quickSettingsDownloadCountRecordFailed.
  ///
  /// In en, this message translates to:
  /// **'Download completed, but failed to record download count'**
  String get quickSettingsDownloadCountRecordFailed;

  /// No description provided for @quickSettingsMultirotorPresetHint.
  ///
  /// In en, this message translates to:
  /// **'Multirotor frame preset. Applying it will reboot the flight controller and write remaining parameters.'**
  String get quickSettingsMultirotorPresetHint;

  /// No description provided for @quickSettingsFcModelNotSupportFrameProfile.
  ///
  /// In en, this message translates to:
  /// **'{modelName} does not support this frame parameter profile yet'**
  String quickSettingsFcModelNotSupportFrameProfile(String modelName);

  /// No description provided for @quickSettingsFrameQuadPlus.
  ///
  /// In en, this message translates to:
  /// **'Quad +'**
  String get quickSettingsFrameQuadPlus;

  /// No description provided for @quickSettingsFrameQuadX.
  ///
  /// In en, this message translates to:
  /// **'Quad X'**
  String get quickSettingsFrameQuadX;

  /// No description provided for @quickSettingsFrameQuadWide.
  ///
  /// In en, this message translates to:
  /// **'Quad Wide'**
  String get quickSettingsFrameQuadWide;

  /// No description provided for @quickSettingsFrameQuadHTail.
  ///
  /// In en, this message translates to:
  /// **'Quad H Tail'**
  String get quickSettingsFrameQuadHTail;

  /// No description provided for @quickSettingsFrameQuadVTail.
  ///
  /// In en, this message translates to:
  /// **'Quad V Tail'**
  String get quickSettingsFrameQuadVTail;

  /// No description provided for @quickSettingsFrameQuadATail.
  ///
  /// In en, this message translates to:
  /// **'Quad A Tail'**
  String get quickSettingsFrameQuadATail;

  /// No description provided for @quickSettingsFrameHexPlus.
  ///
  /// In en, this message translates to:
  /// **'Hexa +'**
  String get quickSettingsFrameHexPlus;

  /// No description provided for @quickSettingsFrameHexX.
  ///
  /// In en, this message translates to:
  /// **'Hexa X'**
  String get quickSettingsFrameHexX;

  /// No description provided for @quickSettingsFrameY6.
  ///
  /// In en, this message translates to:
  /// **'Y6'**
  String get quickSettingsFrameY6;

  /// No description provided for @quickSettingsFrameY6B.
  ///
  /// In en, this message translates to:
  /// **'Y6B'**
  String get quickSettingsFrameY6B;

  /// No description provided for @quickSettingsFrameY6F.
  ///
  /// In en, this message translates to:
  /// **'Y6F'**
  String get quickSettingsFrameY6F;

  /// No description provided for @quickSettingsFrameOcta.
  ///
  /// In en, this message translates to:
  /// **'Octa'**
  String get quickSettingsFrameOcta;

  /// No description provided for @quickSettingsFrameOctaX.
  ///
  /// In en, this message translates to:
  /// **'Octa X'**
  String get quickSettingsFrameOctaX;

  /// No description provided for @quickSettingsFrameOctaQuad.
  ///
  /// In en, this message translates to:
  /// **'Octa Quad'**
  String get quickSettingsFrameOctaQuad;

  /// No description provided for @quickSettingsFrameOctaQuadX.
  ///
  /// In en, this message translates to:
  /// **'Octa Quad X'**
  String get quickSettingsFrameOctaQuadX;

  /// No description provided for @quickSettingsFrameTri.
  ///
  /// In en, this message translates to:
  /// **'Tri'**
  String get quickSettingsFrameTri;

  /// No description provided for @quickSettingsServoMapSingleEngineTail.
  ///
  /// In en, this message translates to:
  /// **'S1: Throttle\nS2: None\nS3: Aileron\nS4: Aileron\nS5: Elevator\nS6: Rudder\nS7-S12: None'**
  String get quickSettingsServoMapSingleEngineTail;

  /// No description provided for @quickSettingsServoMapSingleEngineVTail.
  ///
  /// In en, this message translates to:
  /// **'S1: Throttle\nS2: None\nS3: Aileron\nS4: Aileron\nS5: VTailLeft\nS6: VTailRight'**
  String get quickSettingsServoMapSingleEngineVTail;

  /// No description provided for @quickSettingsServoMapSingleEngineFlyingWing.
  ///
  /// In en, this message translates to:
  /// **'S1: Throttle\nS2: None\nS3: ElevonLeft\nS4: ElevonRight'**
  String get quickSettingsServoMapSingleEngineFlyingWing;

  /// No description provided for @quickSettingsServoMapTwinEngineTail.
  ///
  /// In en, this message translates to:
  /// **'S1: Throttle 1\nS2: Throttle 2\nS3: Aileron\nS4: Aileron\nS5: Elevator\nS6: Rudder'**
  String get quickSettingsServoMapTwinEngineTail;

  /// No description provided for @quickSettingsServoMapTwinEngineVTail.
  ///
  /// In en, this message translates to:
  /// **'S1: Throttle 1\nS2: Throttle 2\nS3: Aileron\nS4: Aileron\nS5: VTailLeft\nS6: VTailRight'**
  String get quickSettingsServoMapTwinEngineVTail;

  /// No description provided for @quickSettingsServoMapY3VtolTail.
  ///
  /// In en, this message translates to:
  /// **'S1: Motor2 (Y3 front-right)\nS2: Motor1 (Y3 front-left)\nS3: TiltMotorLeft\nS4: TiltMotorRight\nS5: Left Aileron\nS6: Right Aileron\nS7: Elevator\nS8: Rudder\nS11: Motor4 (Y3 rear thrust)'**
  String get quickSettingsServoMapY3VtolTail;

  /// No description provided for @quickSettingsServoMapY3VtolVTail.
  ///
  /// In en, this message translates to:
  /// **'S1: Motor2 (Y3 front-right)\nS2: Motor1 (Y3 front-left)\nS3: TiltMotorLeft\nS4: TiltMotorRight\nS5: Left Aileron\nS6: Right Aileron\nS7: VTailLeft\nS8: VTailRight\nS11: Motor4 (Y3 rear thrust)'**
  String get quickSettingsServoMapY3VtolVTail;

  /// No description provided for @quickSettingsServoMap4Plus1Vtol.
  ///
  /// In en, this message translates to:
  /// **'S1: Motor1 (VTOL front-left)\nS2: Motor2 (VTOL front-right)\nS3: Elevator\nS4: Rudder\nS5: Left Aileron\nS6: Right Aileron\nS7: Motor3 (VTOL rear-left)\nS8: Motor4 (VTOL rear-right)\nS11: Throttle (forward motor)'**
  String get quickSettingsServoMap4Plus1Vtol;

  /// No description provided for @quickSettingsServoMap4Plus2Tilt.
  ///
  /// In en, this message translates to:
  /// **'S1: Motor1 (front-right, tilt)\nS2: Motor2 (rear-left, fixed)\nS3: Tilt servo left\nS4: Tilt servo right\nS5: Left aileron\nS6: Right aileron\nS7: Motor3 (front-left, tilt)\nS8: Motor4 (rear-right, fixed)\nS9: Elevator\nS10: Rudder'**
  String get quickSettingsServoMap4Plus2Tilt;

  /// No description provided for @quickSettingsServoMapTwoAxisTilt.
  ///
  /// In en, this message translates to:
  /// **'S1: Motor1 (front-left VTOL)\nS2: Motor2 (front-right VTOL)\nS3: Left Aileron\nS4: Right Aileron\nS5: TiltMotorLeft\nS6: TiltMotorRight\nS7-S12: Keep default\n\nFor dual tilt-motor layouts (e.g. V-22)'**
  String get quickSettingsServoMapTwoAxisTilt;

  /// No description provided for @quickSettingsServoFunctionNone.
  ///
  /// In en, this message translates to:
  /// **'None'**
  String get quickSettingsServoFunctionNone;

  /// No description provided for @quickSettingsServoFunctionThrottle.
  ///
  /// In en, this message translates to:
  /// **'Throttle'**
  String get quickSettingsServoFunctionThrottle;

  /// No description provided for @quickSettingsServoFunctionMotor1.
  ///
  /// In en, this message translates to:
  /// **'Motor1'**
  String get quickSettingsServoFunctionMotor1;

  /// No description provided for @quickSettingsServoFunctionMotor2.
  ///
  /// In en, this message translates to:
  /// **'Motor2'**
  String get quickSettingsServoFunctionMotor2;

  /// No description provided for @quickSettingsServoFunctionMotor3.
  ///
  /// In en, this message translates to:
  /// **'Motor3'**
  String get quickSettingsServoFunctionMotor3;

  /// No description provided for @quickSettingsServoFunctionMotor4.
  ///
  /// In en, this message translates to:
  /// **'Motor4'**
  String get quickSettingsServoFunctionMotor4;

  /// No description provided for @quickSettingsServoFunctionTiltMotorLeft.
  ///
  /// In en, this message translates to:
  /// **'TiltMotorLeft'**
  String get quickSettingsServoFunctionTiltMotorLeft;

  /// No description provided for @quickSettingsServoFunctionTiltMotorRight.
  ///
  /// In en, this message translates to:
  /// **'TiltMotorRight'**
  String get quickSettingsServoFunctionTiltMotorRight;

  /// No description provided for @quickSettingsServoFunctionAileron.
  ///
  /// In en, this message translates to:
  /// **'Aileron'**
  String get quickSettingsServoFunctionAileron;

  /// No description provided for @quickSettingsServoFunctionElevator.
  ///
  /// In en, this message translates to:
  /// **'Elevator'**
  String get quickSettingsServoFunctionElevator;

  /// No description provided for @quickSettingsServoFunctionRudder.
  ///
  /// In en, this message translates to:
  /// **'Rudder'**
  String get quickSettingsServoFunctionRudder;

  /// No description provided for @quickSettingsServoFunctionVTailLeft.
  ///
  /// In en, this message translates to:
  /// **'VTailLeft'**
  String get quickSettingsServoFunctionVTailLeft;

  /// No description provided for @quickSettingsServoFunctionVTailRight.
  ///
  /// In en, this message translates to:
  /// **'VTailRight'**
  String get quickSettingsServoFunctionVTailRight;

  /// No description provided for @quickSettingsServoFunctionElevonLeft.
  ///
  /// In en, this message translates to:
  /// **'ElevonLeft'**
  String get quickSettingsServoFunctionElevonLeft;

  /// No description provided for @quickSettingsServoFunctionElevonRight.
  ///
  /// In en, this message translates to:
  /// **'ElevonRight'**
  String get quickSettingsServoFunctionElevonRight;

  /// No description provided for @quickSettingsServoFunctionGeneric.
  ///
  /// In en, this message translates to:
  /// **'Function {function}'**
  String quickSettingsServoFunctionGeneric(int function);

  /// No description provided for @videoRecording.
  ///
  /// In en, this message translates to:
  /// **'Video Recording'**
  String get videoRecording;

  /// No description provided for @startRecording.
  ///
  /// In en, this message translates to:
  /// **'Start Recording'**
  String get startRecording;

  /// No description provided for @recordingInProgress.
  ///
  /// In en, this message translates to:
  /// **'Recording in Progress'**
  String get recordingInProgress;

  /// No description provided for @recordingStartFailed.
  ///
  /// In en, this message translates to:
  /// **'Recording start failed: {error}'**
  String recordingStartFailed(String error);

  /// No description provided for @recordingStartFailedGeneral.
  ///
  /// In en, this message translates to:
  /// **'Recording start failed'**
  String get recordingStartFailedGeneral;

  /// No description provided for @recordingStartFailedVideoNotEnabled.
  ///
  /// In en, this message translates to:
  /// **'Recording start failed, please ensure video is enabled'**
  String get recordingStartFailedVideoNotEnabled;

  /// No description provided for @recordingStartFailedVideoSourceNotSupported.
  ///
  /// In en, this message translates to:
  /// **'Recording start failed, current video source does not support recording'**
  String get recordingStartFailedVideoSourceNotSupported;

  /// No description provided for @recordingStartFailedVideoNotConnected.
  ///
  /// In en, this message translates to:
  /// **'Recording start failed, please ensure video is connected'**
  String get recordingStartFailedVideoNotConnected;

  /// No description provided for @savePath.
  ///
  /// In en, this message translates to:
  /// **'Save Path'**
  String get savePath;

  /// No description provided for @cannotOpenFileManager.
  ///
  /// In en, this message translates to:
  /// **'Cannot open file manager'**
  String get cannotOpenFileManager;

  /// No description provided for @reinitializeException.
  ///
  /// In en, this message translates to:
  /// **'Reinitialize exception'**
  String get reinitializeException;

  /// No description provided for @recordingStoppedFileSaved.
  ///
  /// In en, this message translates to:
  /// **'Recording stopped\nFile saved: {filename}'**
  String recordingStoppedFileSaved(String filename);

  /// No description provided for @basicPid.
  ///
  /// In en, this message translates to:
  /// **'Basic PID'**
  String get basicPid;

  /// No description provided for @quadplanePid.
  ///
  /// In en, this message translates to:
  /// **'Quadplane PID'**
  String get quadplanePid;

  /// No description provided for @extendedTuning.
  ///
  /// In en, this message translates to:
  /// **'Extended Tuning'**
  String get extendedTuning;

  /// No description provided for @hoverRate.
  ///
  /// In en, this message translates to:
  /// **'Hover Rate'**
  String get hoverRate;

  /// No description provided for @period.
  ///
  /// In en, this message translates to:
  /// **'Period'**
  String get period;

  /// No description provided for @damping.
  ///
  /// In en, this message translates to:
  /// **'Damping'**
  String get damping;

  /// No description provided for @timeConstant.
  ///
  /// In en, this message translates to:
  /// **'Time Constant'**
  String get timeConstant;

  /// No description provided for @otherMix.
  ///
  /// In en, this message translates to:
  /// **'Other Mix'**
  String get otherMix;

  /// No description provided for @rudderMix.
  ///
  /// In en, this message translates to:
  /// **'Rudder Mix'**
  String get rudderMix;

  /// No description provided for @cruise.
  ///
  /// In en, this message translates to:
  /// **'Cruise'**
  String get cruise;

  /// No description provided for @min.
  ///
  /// In en, this message translates to:
  /// **'Min:'**
  String get min;

  /// No description provided for @max.
  ///
  /// In en, this message translates to:
  /// **'Max:'**
  String get max;

  /// No description provided for @rotationRate.
  ///
  /// In en, this message translates to:
  /// **'Rotation Rate'**
  String get rotationRate;

  /// No description provided for @navigationAngle.
  ///
  /// In en, this message translates to:
  /// **'Navigation Angle'**
  String get navigationAngle;

  /// No description provided for @turnMax.
  ///
  /// In en, this message translates to:
  /// **'Turn Max'**
  String get turnMax;

  /// No description provided for @basicAdjustment.
  ///
  /// In en, this message translates to:
  /// **'Basic Adjustment'**
  String get basicAdjustment;

  /// No description provided for @climbSensitivity.
  ///
  /// In en, this message translates to:
  /// **'Climb Sensitivity'**
  String get climbSensitivity;

  /// No description provided for @spinWhenArmed.
  ///
  /// In en, this message translates to:
  /// **'Spin When Armed'**
  String get spinWhenArmed;

  /// No description provided for @spinWhenArmedDescription.
  ///
  /// In en, this message translates to:
  /// **'Adjust the amount of motor spin to identify when armed. Should be less than \"Min Thrust\".'**
  String get spinWhenArmedDescription;

  /// No description provided for @minThrust.
  ///
  /// In en, this message translates to:
  /// **'Min Thrust'**
  String get minThrust;

  /// No description provided for @minThrustDescription.
  ///
  /// In en, this message translates to:
  /// **'Adjust the minimum thrust value required for vehicle movement. Should be greater than \"Spin When Armed\".'**
  String get minThrustDescription;

  /// No description provided for @autoTuning.
  ///
  /// In en, this message translates to:
  /// **'Auto Tuning'**
  String get autoTuning;

  /// No description provided for @inFlightTuning.
  ///
  /// In en, this message translates to:
  /// **'In-Flight Tuning'**
  String get inFlightTuning;

  /// No description provided for @throttleAcceleration.
  ///
  /// In en, this message translates to:
  /// **'Throttle Acceleration'**
  String get throttleAcceleration;

  /// No description provided for @throttleRate.
  ///
  /// In en, this message translates to:
  /// **'Throttle Rate'**
  String get throttleRate;

  /// No description provided for @altitudeHold.
  ///
  /// In en, this message translates to:
  /// **'Altitude Hold'**
  String get altitudeHold;

  /// No description provided for @speed.
  ///
  /// In en, this message translates to:
  /// **'Speed'**
  String get speed;

  /// No description provided for @radius.
  ///
  /// In en, this message translates to:
  /// **'Radius (m)'**
  String get radius;

  /// No description provided for @climbSpeed.
  ///
  /// In en, this message translates to:
  /// **'Climb Speed'**
  String get climbSpeed;

  /// No description provided for @descentSpeed.
  ///
  /// In en, this message translates to:
  /// **'Descent Speed'**
  String get descentSpeed;

  /// No description provided for @loiterSpeed.
  ///
  /// In en, this message translates to:
  /// **'Loiter Speed'**
  String get loiterSpeed;

  /// No description provided for @noConnectionCannotLoadParameters.
  ///
  /// In en, this message translates to:
  /// **'Not connected to flight controller, cannot load parameters'**
  String get noConnectionCannotLoadParameters;

  /// No description provided for @selectFirmwareFile.
  ///
  /// In en, this message translates to:
  /// **'Select Firmware File'**
  String get selectFirmwareFile;

  /// No description provided for @firmwareDirectoryNotFound.
  ///
  /// In en, this message translates to:
  /// **'Firmware directory not found'**
  String get firmwareDirectoryNotFound;

  /// No description provided for @firmwareDownloadComplete.
  ///
  /// In en, this message translates to:
  /// **'Firmware download complete'**
  String get firmwareDownloadComplete;

  /// No description provided for @operationFailed.
  ///
  /// In en, this message translates to:
  /// **'Operation failed'**
  String get operationFailed;

  /// No description provided for @networkError.
  ///
  /// In en, this message translates to:
  /// **'Network error'**
  String get networkError;

  /// No description provided for @parseError.
  ///
  /// In en, this message translates to:
  /// **'Parse error'**
  String get parseError;

  /// No description provided for @noFirmwareFilesInDirectory.
  ///
  /// In en, this message translates to:
  /// **'No available firmware files or subdirectories in this directory'**
  String get noFirmwareFilesInDirectory;

  /// No description provided for @downloadCenter.
  ///
  /// In en, this message translates to:
  /// **'Download Center'**
  String get downloadCenter;

  /// No description provided for @feidanTechnology.
  ///
  /// In en, this message translates to:
  /// **'Feidan Technology'**
  String get feidanTechnology;

  /// No description provided for @fileName.
  ///
  /// In en, this message translates to:
  /// **'File Name'**
  String get fileName;

  /// No description provided for @fileSize.
  ///
  /// In en, this message translates to:
  /// **'Size'**
  String get fileSize;

  /// No description provided for @fileDate.
  ///
  /// In en, this message translates to:
  /// **'Date'**
  String get fileDate;

  /// No description provided for @selectFlightControllerModel.
  ///
  /// In en, this message translates to:
  /// **'Select Flight Controller Model'**
  String get selectFlightControllerModel;

  /// No description provided for @editorOptions.
  ///
  /// In en, this message translates to:
  /// **'Editor Options'**
  String get editorOptions;

  /// No description provided for @displayName.
  ///
  /// In en, this message translates to:
  /// **'Display Name'**
  String get displayName;

  /// No description provided for @hdLayout.
  ///
  /// In en, this message translates to:
  /// **'HD Layout'**
  String get hdLayout;

  /// No description provided for @showGrid.
  ///
  /// In en, this message translates to:
  /// **'Show Grid'**
  String get showGrid;

  /// No description provided for @unsavedChanges.
  ///
  /// In en, this message translates to:
  /// **'Unsaved changes'**
  String get unsavedChanges;

  /// No description provided for @confirmWrite.
  ///
  /// In en, this message translates to:
  /// **'Confirm Write'**
  String get confirmWrite;

  /// No description provided for @saveCurrentLayout.
  ///
  /// In en, this message translates to:
  /// **'Save Current Layout'**
  String get saveCurrentLayout;

  /// No description provided for @systemPreset.
  ///
  /// In en, this message translates to:
  /// **'System Preset'**
  String get systemPreset;

  /// No description provided for @notStarted.
  ///
  /// In en, this message translates to:
  /// **'Not Started'**
  String get notStarted;

  /// No description provided for @sixPointCalibration.
  ///
  /// In en, this message translates to:
  /// **'6-Point Calibration'**
  String get sixPointCalibration;

  /// No description provided for @levelCalibration.
  ///
  /// In en, this message translates to:
  /// **'Level Calibration'**
  String get levelCalibration;

  /// No description provided for @calibrationSuccess.
  ///
  /// In en, this message translates to:
  /// **'Calibration Success'**
  String get calibrationSuccess;

  /// No description provided for @accelerometerCalibration.
  ///
  /// In en, this message translates to:
  /// **'Accelerometer Calibration'**
  String get accelerometerCalibration;

  /// No description provided for @compassCalibration.
  ///
  /// In en, this message translates to:
  /// **'Compass Calibration'**
  String get compassCalibration;

  /// No description provided for @airspeedCalibration.
  ///
  /// In en, this message translates to:
  /// **'Airspeed Calibration'**
  String get airspeedCalibration;

  /// No description provided for @rcSettings.
  ///
  /// In en, this message translates to:
  /// **'RC Settings'**
  String get rcSettings;

  /// No description provided for @other.
  ///
  /// In en, this message translates to:
  /// **'Other'**
  String get other;

  /// No description provided for @batteryMonitoring.
  ///
  /// In en, this message translates to:
  /// **'Battery Monitoring'**
  String get batteryMonitoring;

  /// No description provided for @batteryCapacity.
  ///
  /// In en, this message translates to:
  /// **'Battery Capacity'**
  String get batteryCapacity;

  /// No description provided for @minArmVoltage.
  ///
  /// In en, this message translates to:
  /// **'Min Arm Voltage'**
  String get minArmVoltage;

  /// No description provided for @basicSettings.
  ///
  /// In en, this message translates to:
  /// **'Basic Settings'**
  String get basicSettings;

  /// No description provided for @sensorSettings.
  ///
  /// In en, this message translates to:
  /// **'Sensor Settings'**
  String get sensorSettings;

  /// No description provided for @hideAdvanced.
  ///
  /// In en, this message translates to:
  /// **'Hide Advanced'**
  String get hideAdvanced;

  /// No description provided for @showAdvanced.
  ///
  /// In en, this message translates to:
  /// **'Show Advanced'**
  String get showAdvanced;

  /// No description provided for @voltageMeasurementPort.
  ///
  /// In en, this message translates to:
  /// **'Voltage Measurement Port'**
  String get voltageMeasurementPort;

  /// No description provided for @currentMeasurementPort.
  ///
  /// In en, this message translates to:
  /// **'Current Measurement Port'**
  String get currentMeasurementPort;

  /// No description provided for @voltageMultiplier.
  ///
  /// In en, this message translates to:
  /// **'Voltage Multiplier'**
  String get voltageMultiplier;

  /// No description provided for @ampPerVolt.
  ///
  /// In en, this message translates to:
  /// **'Amps/Volt'**
  String get ampPerVolt;

  /// No description provided for @currentCompensation.
  ///
  /// In en, this message translates to:
  /// **'Current Compensation'**
  String get currentCompensation;

  /// No description provided for @currentOffset.
  ///
  /// In en, this message translates to:
  /// **'Current Offset'**
  String get currentOffset;

  /// No description provided for @battery2.
  ///
  /// In en, this message translates to:
  /// **'Battery 2'**
  String get battery2;

  /// No description provided for @testDuration.
  ///
  /// In en, this message translates to:
  /// **'Test Duration'**
  String get testDuration;

  /// No description provided for @test.
  ///
  /// In en, this message translates to:
  /// **'Test'**
  String get test;

  /// No description provided for @testInSequence.
  ///
  /// In en, this message translates to:
  /// **'Test in Sequence'**
  String get testInSequence;

  /// No description provided for @motorTestEnabled.
  ///
  /// In en, this message translates to:
  /// **'Motor Test Enabled'**
  String get motorTestEnabled;

  /// No description provided for @enableMotorTest.
  ///
  /// In en, this message translates to:
  /// **'Enable Motor Test'**
  String get enableMotorTest;

  /// No description provided for @currentCompensationDescription.
  ///
  /// In en, this message translates to:
  /// **'Zero offset for calibrating current detection'**
  String get currentCompensationDescription;

  /// No description provided for @sensorPreset.
  ///
  /// In en, this message translates to:
  /// **'Sensor Preset'**
  String get sensorPreset;

  /// No description provided for @selectSensorPresetDescription.
  ///
  /// In en, this message translates to:
  /// **'Select common battery sensor presets to automatically configure voltage multiplier, amps/volt, etc. Select \"Other\" to configure manually.'**
  String get selectSensorPresetDescription;

  /// No description provided for @calculate.
  ///
  /// In en, this message translates to:
  /// **'Calculate'**
  String get calculate;

  /// No description provided for @enterValue.
  ///
  /// In en, this message translates to:
  /// **'Enter Value'**
  String get enterValue;

  /// No description provided for @selectedMonitorSum.
  ///
  /// In en, this message translates to:
  /// **'Selected Monitor Sum'**
  String get selectedMonitorSum;

  /// No description provided for @noAction.
  ///
  /// In en, this message translates to:
  /// **'No Action'**
  String get noAction;

  /// No description provided for @returnToHome.
  ///
  /// In en, this message translates to:
  /// **'Return to Home'**
  String get returnToHome;

  /// No description provided for @terminate.
  ///
  /// In en, this message translates to:
  /// **'Terminate'**
  String get terminate;

  /// No description provided for @generalFailsafeTrigger.
  ///
  /// In en, this message translates to:
  /// **'General Failsafe Trigger'**
  String get generalFailsafeTrigger;

  /// No description provided for @groundStationFailsafe.
  ///
  /// In en, this message translates to:
  /// **'Ground Station Failsafe'**
  String get groundStationFailsafe;

  /// No description provided for @shortLossOfControlSettings.
  ///
  /// In en, this message translates to:
  /// **'Short Loss of Control Settings'**
  String get shortLossOfControlSettings;

  /// No description provided for @shortLossOfControlAction.
  ///
  /// In en, this message translates to:
  /// **'Short Loss of Control Action'**
  String get shortLossOfControlAction;

  /// No description provided for @shortLossOfControlTimeout.
  ///
  /// In en, this message translates to:
  /// **'Short Loss of Control Timeout'**
  String get shortLossOfControlTimeout;

  /// No description provided for @seconds.
  ///
  /// In en, this message translates to:
  /// **'Seconds'**
  String get seconds;

  /// No description provided for @longLossOfControlSettings.
  ///
  /// In en, this message translates to:
  /// **'Long Loss of Control Settings'**
  String get longLossOfControlSettings;

  /// No description provided for @longLossOfControlAction.
  ///
  /// In en, this message translates to:
  /// **'Long Loss of Control Action'**
  String get longLossOfControlAction;

  /// No description provided for @longLossOfControlTimeout.
  ///
  /// In en, this message translates to:
  /// **'Long Loss of Control Timeout'**
  String get longLossOfControlTimeout;

  /// No description provided for @rcFailsafe.
  ///
  /// In en, this message translates to:
  /// **'RC Failsafe'**
  String get rcFailsafe;

  /// No description provided for @groundStationTimeout.
  ///
  /// In en, this message translates to:
  /// **'Ground Station Timeout'**
  String get groundStationTimeout;

  /// No description provided for @lowVoltageAction.
  ///
  /// In en, this message translates to:
  /// **'Low Voltage Action:'**
  String get lowVoltageAction;

  /// No description provided for @cannotIdentifyFirmwareType.
  ///
  /// In en, this message translates to:
  /// **'Cannot identify firmware type'**
  String get cannotIdentifyFirmwareType;

  /// No description provided for @channelOutputSettings.
  ///
  /// In en, this message translates to:
  /// **'Channel Output Settings'**
  String get channelOutputSettings;

  /// No description provided for @motorTest.
  ///
  /// In en, this message translates to:
  /// **'Motor Test'**
  String get motorTest;

  /// No description provided for @escCalibration.
  ///
  /// In en, this message translates to:
  /// **'ESC Calibration'**
  String get escCalibration;

  /// No description provided for @escCalRemovePropsWarning.
  ///
  /// In en, this message translates to:
  /// **'Remove all propellers before ESC calibration!'**
  String get escCalRemovePropsWarning;

  /// No description provided for @escCalAllMotorsNote.
  ///
  /// In en, this message translates to:
  /// **'Calibrates all motor ESCs at once (not one-by-one). Complete RC calibration first if required.'**
  String get escCalAllMotorsNote;

  /// No description provided for @escCalNotConnected.
  ///
  /// In en, this message translates to:
  /// **'Connect to the flight controller first.'**
  String get escCalNotConnected;

  /// No description provided for @escCalStartAll.
  ///
  /// In en, this message translates to:
  /// **'Start ESC Calibration (All Motors)'**
  String get escCalStartAll;

  /// No description provided for @escCalStartVtolAll.
  ///
  /// In en, this message translates to:
  /// **'Start VTOL ESC Calibration (All Motors)'**
  String get escCalStartVtolAll;

  /// No description provided for @escCalSetParamFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to set parameter. Ensure firmware is ArduPilot Copter 3.3+ or compatible.'**
  String get escCalSetParamFailed;

  /// No description provided for @escCalCommandFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to send calibration command.'**
  String get escCalCommandFailed;

  /// No description provided for @escCalCopterStarted.
  ///
  /// In en, this message translates to:
  /// **'ESC_CALIBRATION=3 set. Follow the steps below, then power cycle.'**
  String get escCalCopterStarted;

  /// No description provided for @escCalQuadPlaneStarted.
  ///
  /// In en, this message translates to:
  /// **'Q_ESC_CAL=1 set automatically — no need to change it in the parameter list. Switch to QSTABILIZE and follow the steps below.'**
  String get escCalQuadPlaneStarted;

  /// No description provided for @escCalCopterTitle.
  ///
  /// In en, this message translates to:
  /// **'ArduCopter — All ESCs (MOT_PWM)'**
  String get escCalCopterTitle;

  /// No description provided for @escCalCopterStepsTitle.
  ///
  /// In en, this message translates to:
  /// **'Next steps (manual power cycle):'**
  String get escCalCopterStepsTitle;

  /// No description provided for @escCalCopterSteps.
  ///
  /// In en, this message translates to:
  /// **'Disconnect USB and battery so the FC powers off\nConnect battery only\nPress the safety switch if equipped\nWait for ESC beeps indicating calibration complete\nPower cycle normally\nUse Motor Test tab to verify each motor'**
  String get escCalCopterSteps;

  /// No description provided for @escCalQuadPlaneTitle.
  ///
  /// In en, this message translates to:
  /// **'QuadPlane VTOL — All VTOL Motor ESCs (Q_M_PWM)'**
  String get escCalQuadPlaneTitle;

  /// No description provided for @escCalQuadPlaneModeLabel.
  ///
  /// In en, this message translates to:
  /// **'Calibration mode:'**
  String get escCalQuadPlaneModeLabel;

  /// No description provided for @escCalQuadPlaneMode1.
  ///
  /// In en, this message translates to:
  /// **'Mode 1 — Throttle stick controls all VTOL motors when armed'**
  String get escCalQuadPlaneMode1;

  /// No description provided for @escCalQuadPlaneMode1Hint.
  ///
  /// In en, this message translates to:
  /// **'Recommended; throttle stick sets max then min'**
  String get escCalQuadPlaneMode1Hint;

  /// No description provided for @escCalQuadPlaneMode2.
  ///
  /// In en, this message translates to:
  /// **'Mode 2 — Full throttle on all VTOL motors when armed'**
  String get escCalQuadPlaneMode2;

  /// No description provided for @escCalQuadPlaneMode2Hint.
  ///
  /// In en, this message translates to:
  /// **'Armed outputs maximum PWM to all VTOL motors'**
  String get escCalQuadPlaneMode2Hint;

  /// No description provided for @escCalQuadPlaneActiveHint.
  ///
  /// In en, this message translates to:
  /// **'Calibration in progress — Q_ESC_CAL resets automatically when done; tap Cancel ESC calibration to exit early, or reboot the FC.'**
  String get escCalQuadPlaneActiveHint;

  /// No description provided for @escCalQuadPlaneStepsMode1Title.
  ///
  /// In en, this message translates to:
  /// **'VTOL ESC calibration steps:'**
  String get escCalQuadPlaneStepsMode1Title;

  /// No description provided for @escCalQuadPlaneStepsMode1.
  ///
  /// In en, this message translates to:
  /// **'Remove props; power FC only (USB), ESCs unpowered\nSwitch to QSTABILIZE; disable safety switch if equipped (Q_ESC_CAL=1 was set by Start — do not change it manually)\nArm; move throttle stick to maximum (disarmed output is 0 with Q_ESC_CAL=1 — arming is required)\nConnect battery to ESCs; wait for beeps\nLower throttle to minimum and disarm\nConfirm the UI shows Q_ESC_CAL=0 (FC resets automatically); if still 1, reboot the FC or tap Cancel ESC calibration'**
  String get escCalQuadPlaneStepsMode1;

  /// No description provided for @escCalQuadPlaneStepsMode2Title.
  ///
  /// In en, this message translates to:
  /// **'VTOL ESC calibration steps (mode 2):'**
  String get escCalQuadPlaneStepsMode2Title;

  /// No description provided for @escCalQuadPlaneStepsMode2.
  ///
  /// In en, this message translates to:
  /// **'Remove props; power FC only (USB), ESCs unpowered\nSwitch to QSTABILIZE; disable safety switch if equipped (set Q_ESC_CAL=2 manually or use mode 2 start)\nArm (all VTOL motors at full throttle; disarmed output is 0 — arming is required)\nConnect battery to ESCs; wait for beeps\nDisarm\nConfirm the UI shows Q_ESC_CAL=0 (FC resets automatically); if still 1, reboot the FC or tap Cancel ESC calibration'**
  String get escCalQuadPlaneStepsMode2;

  /// No description provided for @escCalPx4Title.
  ///
  /// In en, this message translates to:
  /// **'PX4 — All ESC PWM Min/Max'**
  String get escCalPx4Title;

  /// No description provided for @escCalPx4UsbNote.
  ///
  /// In en, this message translates to:
  /// **'USB connection required; radio link alone may not work.'**
  String get escCalPx4UsbNote;

  /// No description provided for @escCalPx4Started.
  ///
  /// In en, this message translates to:
  /// **'ESC calibration command sent.'**
  String get escCalPx4Started;

  /// No description provided for @escCalPx4Idle.
  ///
  /// In en, this message translates to:
  /// **'Press Start, then follow on-screen prompts.'**
  String get escCalPx4Idle;

  /// No description provided for @escCalPx4ConnectBattery.
  ///
  /// In en, this message translates to:
  /// **'Connect battery now (when safe).'**
  String get escCalPx4ConnectBattery;

  /// No description provided for @escCalPx4Calibrating.
  ///
  /// In en, this message translates to:
  /// **'Calibrating ESCs…'**
  String get escCalPx4Calibrating;

  /// No description provided for @escCalPx4Success.
  ///
  /// In en, this message translates to:
  /// **'ESC calibration complete. You may disconnect the battery.'**
  String get escCalPx4Success;

  /// No description provided for @escCalPx4Failed.
  ///
  /// In en, this message translates to:
  /// **'ESC calibration failed'**
  String get escCalPx4Failed;

  /// No description provided for @escCalPx4Steps.
  ///
  /// In en, this message translates to:
  /// **'Remove all propellers\nUse USB connection\nPress Start ESC Calibration\nConnect battery when prompted\nWait for completion message\nUse Motor Test tab to verify'**
  String get escCalPx4Steps;

  /// No description provided for @escCalDshotSkipMessage.
  ///
  /// In en, this message translates to:
  /// **'DShot/digital ESC protocol detected — PWM endpoint calibration is usually not required.'**
  String get escCalDshotSkipMessage;

  /// No description provided for @escCalUnsupported.
  ///
  /// In en, this message translates to:
  /// **'Automatic ESC calibration is not available for this vehicle type.'**
  String get escCalUnsupported;

  /// No description provided for @escCalCruiseOnlyIntro.
  ///
  /// In en, this message translates to:
  /// **'This aircraft uses throttle-channel ESCs. Use the cruise/throttle guide below (no one-click MAVLink command).'**
  String get escCalCruiseOnlyIntro;

  /// No description provided for @escCalCruiseThrottleTitle.
  ///
  /// In en, this message translates to:
  /// **'Cruise / forward throttle ESC'**
  String get escCalCruiseThrottleTitle;

  /// No description provided for @escCalCruiseThrottleSubtitle.
  ///
  /// In en, this message translates to:
  /// **'For Throttle (function 70) channels — e.g. pusher on 4+1. ESC self-learn; not Q_ESC_CAL. If wired to the FC throttle output, a disarmed FC usually holds throttle at minimum — remove props and arm (or use MANUAL with safety off) so the stick moves the output; direct RC-to-ESC wiring needs no arming.'**
  String get escCalCruiseThrottleSubtitle;

  /// No description provided for @escCalCruiseMethod1Title.
  ///
  /// In en, this message translates to:
  /// **'Method A — RC + ESC learn mode'**
  String get escCalCruiseMethod1Title;

  /// No description provided for @escCalCruiseMethod1Steps.
  ///
  /// In en, this message translates to:
  /// **'Remove propeller\nIf ESC is on FC throttle output: arm FC after props removed (safety switch off); skip if wired direct to receiver\nSet RC throttle to maximum\nPower the ESC\nWait for ESC beep (max registered)\nSet RC throttle to minimum\nWait for confirmation beep\nDisarm when finished'**
  String get escCalCruiseMethod1Steps;

  /// No description provided for @escCalGoToMotorTest.
  ///
  /// In en, this message translates to:
  /// **'Go to Motor Test to verify'**
  String get escCalGoToMotorTest;

  /// No description provided for @escCalCancel.
  ///
  /// In en, this message translates to:
  /// **'Stop ESC Calibration'**
  String get escCalCancel;

  /// No description provided for @escCalCancelHint.
  ///
  /// In en, this message translates to:
  /// **'Exit calibration early if not finished (sets Q_ESC_CAL / ESC_CALIBRATION to 0).'**
  String get escCalCancelHint;

  /// No description provided for @escCalQEscCalStillActive.
  ///
  /// In en, this message translates to:
  /// **'Q_ESC_CAL is still {value}. It resets automatically when calibration finishes; if not, reboot the FC or tap Cancel ESC calibration.'**
  String escCalQEscCalStillActive(int value);

  /// No description provided for @escCalCancelDone.
  ///
  /// In en, this message translates to:
  /// **'ESC calibration stopped.'**
  String get escCalCancelDone;

  /// No description provided for @escCalCancelFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to stop ESC calibration.'**
  String get escCalCancelFailed;

  /// No description provided for @escProtocolTitle.
  ///
  /// In en, this message translates to:
  /// **'ESC output protocol'**
  String get escProtocolTitle;

  /// No description provided for @escProtocolRebootHint.
  ///
  /// In en, this message translates to:
  /// **'Parameter saved. Reboot the flight controller for changes to take effect.'**
  String get escProtocolRebootHint;

  /// No description provided for @escProtocolDshotNoCalHint.
  ///
  /// In en, this message translates to:
  /// **'No PWM endpoint calibration needed'**
  String get escProtocolDshotNoCalHint;

  /// No description provided for @escProtocolGroupTitle.
  ///
  /// In en, this message translates to:
  /// **'Timer groups'**
  String get escProtocolGroupTitle;

  /// No description provided for @escProtocolGroupHwdef.
  ///
  /// In en, this message translates to:
  /// **'Hardware groups (board library)'**
  String get escProtocolGroupHwdef;

  /// No description provided for @escProtocolGroupRcOut.
  ///
  /// In en, this message translates to:
  /// **'Active output (RCOut banner)'**
  String get escProtocolGroupRcOut;

  /// No description provided for @escProtocolGroupRcOutPrimaryHint.
  ///
  /// In en, this message translates to:
  /// **'Runtime groups reported by the flight controller — authoritative.'**
  String get escProtocolGroupRcOutPrimaryHint;

  /// No description provided for @escProtocolGroupHwdefFallbackHint.
  ///
  /// In en, this message translates to:
  /// **'RCOut not received yet; board library reference below (may be inaccurate).'**
  String get escProtocolGroupHwdefFallbackHint;

  /// No description provided for @escProtocolServoOverrideTitle.
  ///
  /// In en, this message translates to:
  /// **'Cruise/pusher channel override'**
  String get escProtocolServoOverrideTitle;

  /// No description provided for @escProtocolGlobalHint.
  ///
  /// In en, this message translates to:
  /// **'Only one protocol per timer group; configure global type or per-channel override here.'**
  String get escProtocolGlobalHint;

  /// No description provided for @escProtocolPwmMin.
  ///
  /// In en, this message translates to:
  /// **'PWM minimum'**
  String get escProtocolPwmMin;

  /// No description provided for @escProtocolPwmMax.
  ///
  /// In en, this message translates to:
  /// **'PWM maximum'**
  String get escProtocolPwmMax;

  /// No description provided for @escProtocolPwmUnit.
  ///
  /// In en, this message translates to:
  /// **'μs'**
  String get escProtocolPwmUnit;

  /// No description provided for @escProtocolPx4NoEditable.
  ///
  /// In en, this message translates to:
  /// **'Read-only display; edit in the parameter list.'**
  String get escProtocolPx4NoEditable;

  /// No description provided for @escProtocolPx4Fallback.
  ///
  /// In en, this message translates to:
  /// **'No editable PX4 protocol parameters found. Search PWM, DSHOT, or UAVCAN in parameters.'**
  String get escProtocolPx4Fallback;

  /// No description provided for @escProtocolBoardLabel.
  ///
  /// In en, this message translates to:
  /// **'Detected board'**
  String get escProtocolBoardLabel;

  /// No description provided for @escProtocolGroupUnknownBoard.
  ///
  /// In en, this message translates to:
  /// **'Unknown board; showing RCOut active protocol only.'**
  String get escProtocolGroupUnknownBoard;

  /// No description provided for @escProtocolGroupId.
  ///
  /// In en, this message translates to:
  /// **'Group {id}'**
  String escProtocolGroupId(int id);

  /// No description provided for @escProtocolRcOutInit.
  ///
  /// In en, this message translates to:
  /// **'RCOut initializing…'**
  String get escProtocolRcOutInit;

  /// No description provided for @escProtocolRcOutPending.
  ///
  /// In en, this message translates to:
  /// **'Waiting for RCOut STATUSTEXT (usually within seconds after connect).'**
  String get escProtocolRcOutPending;

  /// No description provided for @escProtocolChannelMapping.
  ///
  /// In en, this message translates to:
  /// **'Channel function mapping'**
  String get escProtocolChannelMapping;

  /// No description provided for @all.
  ///
  /// In en, this message translates to:
  /// **'All'**
  String get all;

  /// No description provided for @powerSettingsDescription.
  ///
  /// In en, this message translates to:
  /// **'Power settings, used to configure battery monitoring and power management parameters.'**
  String get powerSettingsDescription;

  /// No description provided for @battery1.
  ///
  /// In en, this message translates to:
  /// **'Battery 1'**
  String get battery1;

  /// No description provided for @minArmingVoltage.
  ///
  /// In en, this message translates to:
  /// **'Min Arming Voltage'**
  String get minArmingVoltage;

  /// No description provided for @parametersSavedRestartRequired.
  ///
  /// In en, this message translates to:
  /// **'Parameters saved. Please manually restart the flight controller for changes to take effect.'**
  String get parametersSavedRestartRequired;

  /// No description provided for @portName.
  ///
  /// In en, this message translates to:
  /// **'Port Name'**
  String get portName;

  /// No description provided for @baudRate.
  ///
  /// In en, this message translates to:
  /// **'Baud Rate'**
  String get baudRate;

  /// No description provided for @protocol.
  ///
  /// In en, this message translates to:
  /// **'Protocol'**
  String get protocol;

  /// No description provided for @options.
  ///
  /// In en, this message translates to:
  /// **'Options'**
  String get options;

  /// No description provided for @selectSerialPortBaudRate.
  ///
  /// In en, this message translates to:
  /// **'Select Serial Port {portNum} Baud Rate'**
  String selectSerialPortBaudRate(int portNum);

  /// No description provided for @serialPortBaudRateSet.
  ///
  /// In en, this message translates to:
  /// **'Serial Port {portNum} baud rate set to {baudRate}'**
  String serialPortBaudRateSet(int portNum, int baudRate);

  /// No description provided for @selectSerialPortProtocol.
  ///
  /// In en, this message translates to:
  /// **'Select Serial Port {portNum} Protocol'**
  String selectSerialPortProtocol(int portNum);

  /// No description provided for @pleaseConnectFlightController.
  ///
  /// In en, this message translates to:
  /// **'Please connect flight controller first'**
  String get pleaseConnectFlightController;

  /// No description provided for @rotorSpeedControl.
  ///
  /// In en, this message translates to:
  /// **'Rotor Speed Control'**
  String get rotorSpeedControl;

  /// No description provided for @rotorStartTime.
  ///
  /// In en, this message translates to:
  /// **'Rotor Start Time'**
  String get rotorStartTime;

  /// No description provided for @rotorStartTimeDescription.
  ///
  /// In en, this message translates to:
  /// **'Time for rotor to start from idle to set speed'**
  String get rotorStartTimeDescription;

  /// No description provided for @idleCollective.
  ///
  /// In en, this message translates to:
  /// **'Idle Collective'**
  String get idleCollective;

  /// No description provided for @idleCollectiveDescription.
  ///
  /// In en, this message translates to:
  /// **'Collective percentage when rotor is idle'**
  String get idleCollectiveDescription;

  /// No description provided for @rotorSpeedSetpoint.
  ///
  /// In en, this message translates to:
  /// **'Rotor Speed Setpoint'**
  String get rotorSpeedSetpoint;

  /// No description provided for @rotorSpeedSetpointDescription.
  ///
  /// In en, this message translates to:
  /// **'Target rotor speed'**
  String get rotorSpeedSetpointDescription;

  /// No description provided for @minCollective.
  ///
  /// In en, this message translates to:
  /// **'Min Collective'**
  String get minCollective;

  /// No description provided for @minCollectiveDescription.
  ///
  /// In en, this message translates to:
  /// **'PWM pulse width (µs) at minimum collective blade pitch (H_COL_MIN)'**
  String get minCollectiveDescription;

  /// No description provided for @maxCollective.
  ///
  /// In en, this message translates to:
  /// **'Max Collective'**
  String get maxCollective;

  /// No description provided for @maxCollectiveDescription.
  ///
  /// In en, this message translates to:
  /// **'PWM pulse width (µs) at maximum collective blade pitch (H_COL_MAX)'**
  String get maxCollectiveDescription;

  /// No description provided for @helicopterType.
  ///
  /// In en, this message translates to:
  /// **'Rotor Head Type'**
  String get helicopterType;

  /// No description provided for @heliFrameType.
  ///
  /// In en, this message translates to:
  /// **'Frame Type'**
  String get heliFrameType;

  /// No description provided for @heliFrameTypeDescription.
  ///
  /// In en, this message translates to:
  /// **'Select helicopter frame type'**
  String get heliFrameTypeDescription;

  /// No description provided for @helicopterTypeTraditional.
  ///
  /// In en, this message translates to:
  /// **'Traditional Helicopter'**
  String get helicopterTypeTraditional;

  /// No description provided for @helicopterTypeCoaxial.
  ///
  /// In en, this message translates to:
  /// **'Coaxial (Twin Rotor)'**
  String get helicopterTypeCoaxial;

  /// No description provided for @rscMode.
  ///
  /// In en, this message translates to:
  /// **'RSC Mode'**
  String get rscMode;

  /// No description provided for @rscModeNone.
  ///
  /// In en, this message translates to:
  /// **'None (Fixed Throttle)'**
  String get rscModeNone;

  /// No description provided for @rscModeThrottleCurve.
  ///
  /// In en, this message translates to:
  /// **'Throttle Curve'**
  String get rscModeThrottleCurve;

  /// No description provided for @rscModeExternalGov.
  ///
  /// In en, this message translates to:
  /// **'External Governor'**
  String get rscModeExternalGov;

  /// No description provided for @rscModeEscGov.
  ///
  /// In en, this message translates to:
  /// **'ESC Governor'**
  String get rscModeEscGov;

  /// No description provided for @rscModeArotor.
  ///
  /// In en, this message translates to:
  /// **'A Rotor'**
  String get rscModeArotor;

  /// No description provided for @rscModeARotorBailout.
  ///
  /// In en, this message translates to:
  /// **'A Rotor Bailout'**
  String get rscModeARotorBailout;

  /// No description provided for @rscModeDescription.
  ///
  /// In en, this message translates to:
  /// **'Rotor speed control mode'**
  String get rscModeDescription;

  /// No description provided for @midCollective.
  ///
  /// In en, this message translates to:
  /// **'Mid Collective'**
  String get midCollective;

  /// No description provided for @midCollectiveDescription.
  ///
  /// In en, this message translates to:
  /// **'PWM (µs) at zero collective pitch / zero lift (H_COL_MID)'**
  String get midCollectiveDescription;

  /// No description provided for @colAngMin.
  ///
  /// In en, this message translates to:
  /// **'Min Pitch Angle'**
  String get colAngMin;

  /// No description provided for @colAngMinDescription.
  ///
  /// In en, this message translates to:
  /// **'Pitch angle at minimum collective'**
  String get colAngMinDescription;

  /// No description provided for @colAngMax.
  ///
  /// In en, this message translates to:
  /// **'Max Pitch Angle'**
  String get colAngMax;

  /// No description provided for @colAngMaxDescription.
  ///
  /// In en, this message translates to:
  /// **'Pitch angle at maximum collective'**
  String get colAngMaxDescription;

  /// No description provided for @helicopterSwashplateSettings.
  ///
  /// In en, this message translates to:
  /// **'Swashplate Servos'**
  String get helicopterSwashplateSettings;

  /// No description provided for @svManual.
  ///
  /// In en, this message translates to:
  /// **'Servo Manual Test'**
  String get svManual;

  /// No description provided for @svManualDescription.
  ///
  /// In en, this message translates to:
  /// **'Enable to test servos on ground'**
  String get svManualDescription;

  /// No description provided for @cycMax.
  ///
  /// In en, this message translates to:
  /// **'Max Cyclic'**
  String get cycMax;

  /// No description provided for @cycMaxDescription.
  ///
  /// In en, this message translates to:
  /// **'Max pitch/roll cyclic angle'**
  String get cycMaxDescription;

  /// No description provided for @swLin.
  ///
  /// In en, this message translates to:
  /// **'Linear Mix'**
  String get swLin;

  /// No description provided for @swLinDescription.
  ///
  /// In en, this message translates to:
  /// **'CCPM linear mixing compensation'**
  String get swLinDescription;

  /// No description provided for @swRot.
  ///
  /// In en, this message translates to:
  /// **'Rotational Mix'**
  String get swRot;

  /// No description provided for @swRotDescription.
  ///
  /// In en, this message translates to:
  /// **'CCPM rotational mixing compensation'**
  String get swRotDescription;

  /// No description provided for @helicopterTailSettings.
  ///
  /// In en, this message translates to:
  /// **'Tail Rotor'**
  String get helicopterTailSettings;

  /// No description provided for @tailType.
  ///
  /// In en, this message translates to:
  /// **'Tail Type'**
  String get tailType;

  /// No description provided for @tailTypeDescription.
  ///
  /// In en, this message translates to:
  /// **'Tail rotor control method'**
  String get tailTypeDescription;

  /// No description provided for @tailTypeNone.
  ///
  /// In en, this message translates to:
  /// **'No Tail'**
  String get tailTypeNone;

  /// No description provided for @tailTypeServo.
  ///
  /// In en, this message translates to:
  /// **'Servo Tail'**
  String get tailTypeServo;

  /// No description provided for @tailTypeExternalGyro.
  ///
  /// In en, this message translates to:
  /// **'External Gyro'**
  String get tailTypeExternalGyro;

  /// No description provided for @tailTypeDDVP.
  ///
  /// In en, this message translates to:
  /// **'DD Variable Pitch'**
  String get tailTypeDDVP;

  /// No description provided for @tailTypeDDFP.
  ///
  /// In en, this message translates to:
  /// **'DD Fixed Pitch'**
  String get tailTypeDDFP;

  /// No description provided for @tailSpeed.
  ///
  /// In en, this message translates to:
  /// **'Tail Speed'**
  String get tailSpeed;

  /// No description provided for @tailSpeedDescription.
  ///
  /// In en, this message translates to:
  /// **'Tail rotor target RPM'**
  String get tailSpeedDescription;

  /// No description provided for @gyroGain.
  ///
  /// In en, this message translates to:
  /// **'Gyro Gain'**
  String get gyroGain;

  /// No description provided for @gyroGainDescription.
  ///
  /// In en, this message translates to:
  /// **'Tail gyro gain'**
  String get gyroGainDescription;

  /// No description provided for @tailDeadzone.
  ///
  /// In en, this message translates to:
  /// **'Tail Deadzone'**
  String get tailDeadzone;

  /// No description provided for @tailDeadzoneDescription.
  ///
  /// In en, this message translates to:
  /// **'Tail output deadzone'**
  String get tailDeadzoneDescription;

  /// No description provided for @helicopterVibrationSettings.
  ///
  /// In en, this message translates to:
  /// **'Vibration Suppression'**
  String get helicopterVibrationSettings;

  /// No description provided for @vibeFreq.
  ///
  /// In en, this message translates to:
  /// **'Rotor Frequency'**
  String get vibeFreq;

  /// No description provided for @vibeFreqDescription.
  ///
  /// In en, this message translates to:
  /// **'Main rotor vibration frequency'**
  String get vibeFreqDescription;

  /// No description provided for @notchEnable.
  ///
  /// In en, this message translates to:
  /// **'Notch Filter'**
  String get notchEnable;

  /// No description provided for @notchEnableDescription.
  ///
  /// In en, this message translates to:
  /// **'Rotor frequency notch filter'**
  String get notchEnableDescription;

  /// No description provided for @notchFreq.
  ///
  /// In en, this message translates to:
  /// **'Notch Frequency'**
  String get notchFreq;

  /// No description provided for @notchFreqDescription.
  ///
  /// In en, this message translates to:
  /// **'Notch filter center frequency'**
  String get notchFreqDescription;

  /// No description provided for @notchBandwidth.
  ///
  /// In en, this message translates to:
  /// **'Notch Bandwidth'**
  String get notchBandwidth;

  /// No description provided for @notchBandwidthDescription.
  ///
  /// In en, this message translates to:
  /// **'Notch filter bandwidth'**
  String get notchBandwidthDescription;

  /// No description provided for @pitchIGain.
  ///
  /// In en, this message translates to:
  /// **'Pitch I Gain'**
  String get pitchIGain;

  /// No description provided for @pitchIGainDescription.
  ///
  /// In en, this message translates to:
  /// **'Pitch axis integral gain'**
  String get pitchIGainDescription;

  /// No description provided for @pitchDGain.
  ///
  /// In en, this message translates to:
  /// **'Pitch D Gain'**
  String get pitchDGain;

  /// No description provided for @pitchDGainDescription.
  ///
  /// In en, this message translates to:
  /// **'Pitch axis derivative gain'**
  String get pitchDGainDescription;

  /// No description provided for @rollIGain.
  ///
  /// In en, this message translates to:
  /// **'Roll I Gain'**
  String get rollIGain;

  /// No description provided for @rollIGainDescription.
  ///
  /// In en, this message translates to:
  /// **'Roll axis integral gain'**
  String get rollIGainDescription;

  /// No description provided for @rollDGain.
  ///
  /// In en, this message translates to:
  /// **'Roll D Gain'**
  String get rollDGain;

  /// No description provided for @rollDGainDescription.
  ///
  /// In en, this message translates to:
  /// **'Roll axis derivative gain'**
  String get rollDGainDescription;

  /// No description provided for @yawIGain.
  ///
  /// In en, this message translates to:
  /// **'Yaw I Gain'**
  String get yawIGain;

  /// No description provided for @yawIGainDescription.
  ///
  /// In en, this message translates to:
  /// **'Yaw axis integral gain'**
  String get yawIGainDescription;

  /// No description provided for @yawDGain.
  ///
  /// In en, this message translates to:
  /// **'Yaw D Gain'**
  String get yawDGain;

  /// No description provided for @yawDGainDescription.
  ///
  /// In en, this message translates to:
  /// **'Yaw axis derivative gain'**
  String get yawDGainDescription;

  /// No description provided for @pidGain.
  ///
  /// In en, this message translates to:
  /// **'PID Gain'**
  String get pidGain;

  /// No description provided for @pitchPGain.
  ///
  /// In en, this message translates to:
  /// **'Pitch P Gain'**
  String get pitchPGain;

  /// No description provided for @pitchPGainDescription.
  ///
  /// In en, this message translates to:
  /// **'Proportional gain for pitch attitude control'**
  String get pitchPGainDescription;

  /// No description provided for @rollPGain.
  ///
  /// In en, this message translates to:
  /// **'Roll P Gain'**
  String get rollPGain;

  /// No description provided for @rollPGainDescription.
  ///
  /// In en, this message translates to:
  /// **'Proportional gain for roll attitude control'**
  String get rollPGainDescription;

  /// No description provided for @yawPGain.
  ///
  /// In en, this message translates to:
  /// **'Yaw P Gain'**
  String get yawPGain;

  /// No description provided for @yawPGainDescription.
  ///
  /// In en, this message translates to:
  /// **'Proportional gain for yaw attitude control'**
  String get yawPGainDescription;

  /// No description provided for @collectiveSettings.
  ///
  /// In en, this message translates to:
  /// **'Collective Settings'**
  String get collectiveSettings;

  /// No description provided for @throttleRampTime.
  ///
  /// In en, this message translates to:
  /// **'Throttle Ramp Time'**
  String get throttleRampTime;

  /// No description provided for @throttleRampTimeDescription.
  ///
  /// In en, this message translates to:
  /// **'Time for throttle to ramp from idle to flight idle'**
  String get throttleRampTimeDescription;

  /// No description provided for @governorSettings.
  ///
  /// In en, this message translates to:
  /// **'Governor Settings'**
  String get governorSettings;

  /// No description provided for @governorRpmSetting.
  ///
  /// In en, this message translates to:
  /// **'Rotor RPM Setting'**
  String get governorRpmSetting;

  /// No description provided for @governorRpmSettingDescription.
  ///
  /// In en, this message translates to:
  /// **'Main rotor RPM maintained by governor'**
  String get governorRpmSettingDescription;

  /// No description provided for @governorRange.
  ///
  /// In en, this message translates to:
  /// **'Governor Range'**
  String get governorRange;

  /// No description provided for @governorRangeDescription.
  ///
  /// In en, this message translates to:
  /// **'RPM range within which governor operates'**
  String get governorRangeDescription;

  /// No description provided for @governorTorqueLimiter.
  ///
  /// In en, this message translates to:
  /// **'Torque Limiter'**
  String get governorTorqueLimiter;

  /// No description provided for @governorTorqueLimiterDescription.
  ///
  /// In en, this message translates to:
  /// **'Auto throttle torque rise percentage'**
  String get governorTorqueLimiterDescription;

  /// No description provided for @governorCompensation.
  ///
  /// In en, this message translates to:
  /// **'Torque Compensation'**
  String get governorCompensation;

  /// No description provided for @governorCompensationDescription.
  ///
  /// In en, this message translates to:
  /// **'Compensates for density altitude changes'**
  String get governorCompensationDescription;

  /// No description provided for @governorDroop.
  ///
  /// In en, this message translates to:
  /// **'Droop Compensation'**
  String get governorDroop;

  /// No description provided for @governorDroopDescription.
  ///
  /// In en, this message translates to:
  /// **'Speed droop response under load'**
  String get governorDroopDescription;

  /// No description provided for @governorFeedForward.
  ///
  /// In en, this message translates to:
  /// **'Feed Forward'**
  String get governorFeedForward;

  /// No description provided for @governorFeedForwardDescription.
  ///
  /// In en, this message translates to:
  /// **'Throttle response to sudden loading'**
  String get governorFeedForwardDescription;

  /// No description provided for @swashplateSettings.
  ///
  /// In en, this message translates to:
  /// **'Swashplate Settings'**
  String get swashplateSettings;

  /// No description provided for @swashplateType.
  ///
  /// In en, this message translates to:
  /// **'Swashplate Type'**
  String get swashplateType;

  /// No description provided for @swashplateTypeDescription.
  ///
  /// In en, this message translates to:
  /// **'Swashplate mechanical structure type'**
  String get swashplateTypeDescription;

  /// No description provided for @swashplateColDir.
  ///
  /// In en, this message translates to:
  /// **'Collective Direction'**
  String get swashplateColDir;

  /// No description provided for @swashplateColDirDescription.
  ///
  /// In en, this message translates to:
  /// **'Direction of collective pitch vs pitch'**
  String get swashplateColDirDescription;

  /// No description provided for @swashplateLinServo.
  ///
  /// In en, this message translates to:
  /// **'Linearize Swash Servos'**
  String get swashplateLinServo;

  /// No description provided for @swashplateLinServoDescription.
  ///
  /// In en, this message translates to:
  /// **'Compensates for non-linear output due to servo arm rotation'**
  String get swashplateLinServoDescription;

  /// No description provided for @swashplateCycMax.
  ///
  /// In en, this message translates to:
  /// **'Max Cyclic Pitch'**
  String get swashplateCycMax;

  /// No description provided for @swashplateCycMaxDescription.
  ///
  /// In en, this message translates to:
  /// **'PWM value for maximum swashplate tilt angle'**
  String get swashplateCycMaxDescription;

  /// No description provided for @vibrationSettings.
  ///
  /// In en, this message translates to:
  /// **'Vibration Settings'**
  String get vibrationSettings;

  /// No description provided for @harmonicNotchEnable.
  ///
  /// In en, this message translates to:
  /// **'Harmonic Notch Filter'**
  String get harmonicNotchEnable;

  /// No description provided for @harmonicNotchEnableDescription.
  ///
  /// In en, this message translates to:
  /// **'Enable harmonic notch filter'**
  String get harmonicNotchEnableDescription;

  /// No description provided for @harmonicNotchFreq.
  ///
  /// In en, this message translates to:
  /// **'Center Frequency'**
  String get harmonicNotchFreq;

  /// No description provided for @harmonicNotchFreqDescription.
  ///
  /// In en, this message translates to:
  /// **'Notch filter center frequency'**
  String get harmonicNotchFreqDescription;

  /// No description provided for @harmonicNotchBw.
  ///
  /// In en, this message translates to:
  /// **'Bandwidth'**
  String get harmonicNotchBw;

  /// No description provided for @harmonicNotchBwDescription.
  ///
  /// In en, this message translates to:
  /// **'Notch filter bandwidth'**
  String get harmonicNotchBwDescription;

  /// No description provided for @harmonicNotchAtt.
  ///
  /// In en, this message translates to:
  /// **'Attenuation'**
  String get harmonicNotchAtt;

  /// No description provided for @harmonicNotchAttDescription.
  ///
  /// In en, this message translates to:
  /// **'Notch filter attenuation'**
  String get harmonicNotchAttDescription;

  /// No description provided for @steeringSettings.
  ///
  /// In en, this message translates to:
  /// **'Steering Settings'**
  String get steeringSettings;

  /// No description provided for @steeringPGain.
  ///
  /// In en, this message translates to:
  /// **'Steering P Gain'**
  String get steeringPGain;

  /// No description provided for @steeringPGainDescription.
  ///
  /// In en, this message translates to:
  /// **'Proportional gain for steering servo, controls steering response speed'**
  String get steeringPGainDescription;

  /// No description provided for @steeringIGain.
  ///
  /// In en, this message translates to:
  /// **'Steering I Gain'**
  String get steeringIGain;

  /// No description provided for @steeringIGainDescription.
  ///
  /// In en, this message translates to:
  /// **'Integral gain for steering servo, used to eliminate steady-state error'**
  String get steeringIGainDescription;

  /// No description provided for @steeringDGain.
  ///
  /// In en, this message translates to:
  /// **'Steering D Gain'**
  String get steeringDGain;

  /// No description provided for @steeringDGainDescription.
  ///
  /// In en, this message translates to:
  /// **'Differential gain for steering servo, used to reduce overshoot'**
  String get steeringDGainDescription;

  /// No description provided for @throttleTrim.
  ///
  /// In en, this message translates to:
  /// **'Throttle Trim'**
  String get throttleTrim;

  /// No description provided for @throttleTrimDescription.
  ///
  /// In en, this message translates to:
  /// **'Throttle center trim value, used to compensate for vehicle straight-line travel'**
  String get throttleTrimDescription;

  /// No description provided for @brakeSettings.
  ///
  /// In en, this message translates to:
  /// **'Brake Settings'**
  String get brakeSettings;

  /// No description provided for @brakeRate.
  ///
  /// In en, this message translates to:
  /// **'Brake Rate'**
  String get brakeRate;

  /// No description provided for @brakeRateDescription.
  ///
  /// In en, this message translates to:
  /// **'Deceleration rate for braking'**
  String get brakeRateDescription;

  /// No description provided for @waypointSpeed.
  ///
  /// In en, this message translates to:
  /// **'Waypoint Speed'**
  String get waypointSpeed;

  /// No description provided for @turnOff.
  ///
  /// In en, this message translates to:
  /// **'Turn Off'**
  String get turnOff;

  /// No description provided for @turnOn.
  ///
  /// In en, this message translates to:
  /// **'Enable'**
  String get turnOn;

  /// No description provided for @motorTestDisabled.
  ///
  /// In en, this message translates to:
  /// **'Motor test disabled'**
  String get motorTestDisabled;

  /// No description provided for @position.
  ///
  /// In en, this message translates to:
  /// **'Position'**
  String position(String lat, String lon);

  /// No description provided for @reverse.
  ///
  /// In en, this message translates to:
  /// **'Reverse'**
  String get reverse;

  /// No description provided for @function.
  ///
  /// In en, this message translates to:
  /// **'Function'**
  String get function;

  /// No description provided for @center.
  ///
  /// In en, this message translates to:
  /// **'Center'**
  String get center;

  /// No description provided for @option.
  ///
  /// In en, this message translates to:
  /// **'Option'**
  String get option;

  /// No description provided for @frame.
  ///
  /// In en, this message translates to:
  /// **'Frame'**
  String get frame;

  /// No description provided for @rc.
  ///
  /// In en, this message translates to:
  /// **'RC'**
  String get rc;

  /// No description provided for @sensor.
  ///
  /// In en, this message translates to:
  /// **'Sensor'**
  String get sensor;

  /// No description provided for @power.
  ///
  /// In en, this message translates to:
  /// **'Power'**
  String get power;

  /// No description provided for @safety.
  ///
  /// In en, this message translates to:
  /// **'Safety'**
  String get safety;

  /// No description provided for @notSet.
  ///
  /// In en, this message translates to:
  /// **'Not Set'**
  String get notSet;

  /// No description provided for @frameType.
  ///
  /// In en, this message translates to:
  /// **'Frame Type'**
  String get frameType;

  /// No description provided for @frameTypeSelection.
  ///
  /// In en, this message translates to:
  /// **'Frame Type Selection'**
  String get frameTypeSelection;

  /// No description provided for @frameModel.
  ///
  /// In en, this message translates to:
  /// **'Frame Model'**
  String get frameModel;

  /// No description provided for @firmwareType.
  ///
  /// In en, this message translates to:
  /// **'Firmware Type'**
  String get firmwareType;

  /// No description provided for @roll.
  ///
  /// In en, this message translates to:
  /// **'Roll'**
  String get roll;

  /// No description provided for @pitch.
  ///
  /// In en, this message translates to:
  /// **'Pitch'**
  String get pitch;

  /// No description provided for @yaw.
  ///
  /// In en, this message translates to:
  /// **'Yaw'**
  String get yaw;

  /// No description provided for @throttle.
  ///
  /// In en, this message translates to:
  /// **'Throttle'**
  String get throttle;

  /// No description provided for @aileron.
  ///
  /// In en, this message translates to:
  /// **'Aileron'**
  String get aileron;

  /// No description provided for @elevator.
  ///
  /// In en, this message translates to:
  /// **'Elevator'**
  String get elevator;

  /// No description provided for @rudder.
  ///
  /// In en, this message translates to:
  /// **'Rudder'**
  String get rudder;

  /// No description provided for @notDetected.
  ///
  /// In en, this message translates to:
  /// **'Not Detected'**
  String get notDetected;

  /// No description provided for @notEnabled.
  ///
  /// In en, this message translates to:
  /// **'Not Enabled'**
  String get notEnabled;

  /// No description provided for @unhealthy.
  ///
  /// In en, this message translates to:
  /// **'Unhealthy'**
  String get unhealthy;

  /// No description provided for @notReady.
  ///
  /// In en, this message translates to:
  /// **'Not Ready'**
  String get notReady;

  /// No description provided for @ready.
  ///
  /// In en, this message translates to:
  /// **'Ready'**
  String get ready;

  /// No description provided for @flightModeChannel.
  ///
  /// In en, this message translates to:
  /// **'Flight Mode Channel'**
  String get flightModeChannel;

  /// No description provided for @otherChannelSwitchOptions.
  ///
  /// In en, this message translates to:
  /// **'Other Channel Switch Options'**
  String get otherChannelSwitchOptions;

  /// No description provided for @trajectoryLineColor.
  ///
  /// In en, this message translates to:
  /// **'Trajectory Line Color'**
  String get trajectoryLineColor;

  /// No description provided for @trajectoryLineWidth.
  ///
  /// In en, this message translates to:
  /// **'Trajectory Line Width'**
  String get trajectoryLineWidth;

  /// No description provided for @l1ControlTurnControl.
  ///
  /// In en, this message translates to:
  /// **'L1 Control - Turn Control'**
  String get l1ControlTurnControl;

  /// No description provided for @maxClimb.
  ///
  /// In en, this message translates to:
  /// **'Max Climb (m/s)'**
  String get maxClimb;

  /// No description provided for @minDescent.
  ///
  /// In en, this message translates to:
  /// **'Min Descent (m/s)'**
  String get minDescent;

  /// No description provided for @maxDescent.
  ///
  /// In en, this message translates to:
  /// **'Max Descent (m/s)'**
  String get maxDescent;

  /// No description provided for @pitchSuppression.
  ///
  /// In en, this message translates to:
  /// **'Pitch Suppression'**
  String get pitchSuppression;

  /// No description provided for @pTo.
  ///
  /// In en, this message translates to:
  /// **'P To'**
  String get pTo;

  /// No description provided for @rollPitchSensitivity.
  ///
  /// In en, this message translates to:
  /// **'Roll/Pitch Sensitivity'**
  String get rollPitchSensitivity;

  /// No description provided for @rollPitchSensitivityDescription.
  ///
  /// In en, this message translates to:
  /// **'Slide right if vehicle responds slowly, slide left if too responsive.'**
  String get rollPitchSensitivityDescription;

  /// No description provided for @climbSensitivityDescription.
  ///
  /// In en, this message translates to:
  /// **'Slide right for more aggressive climb, slide left for gentler climb.'**
  String get climbSensitivityDescription;

  /// No description provided for @throttle0To100.
  ///
  /// In en, this message translates to:
  /// **'Throttle 0-100%'**
  String get throttle0To100;

  /// No description provided for @unknownDevice.
  ///
  /// In en, this message translates to:
  /// **'Unknown Device'**
  String get unknownDevice;

  /// No description provided for @standardSerial.
  ///
  /// In en, this message translates to:
  /// **'Standard Serial'**
  String get standardSerial;

  /// No description provided for @standardSerialPort.
  ///
  /// In en, this message translates to:
  /// **'Communication Port'**
  String get standardSerialPort;

  /// No description provided for @mayBeOccupied.
  ///
  /// In en, this message translates to:
  /// **'May be occupied'**
  String get mayBeOccupied;

  /// No description provided for @noUsbDevicesFound.
  ///
  /// In en, this message translates to:
  /// **'No USB devices found'**
  String get noUsbDevicesFound;

  /// No description provided for @cannotAccessPort.
  ///
  /// In en, this message translates to:
  /// **'Cannot access serial port'**
  String get cannotAccessPort;

  /// No description provided for @refreshDeviceListFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to refresh serial port device list'**
  String get refreshDeviceListFailed;

  /// No description provided for @pleaseSelectUsbDevice.
  ///
  /// In en, this message translates to:
  /// **'Please select a USB device first'**
  String get pleaseSelectUsbDevice;

  /// No description provided for @usbSerialConnectionSuccess.
  ///
  /// In en, this message translates to:
  /// **'USB serial connection successful'**
  String get usbSerialConnectionSuccess;

  /// No description provided for @usbSerialConnectionFailed.
  ///
  /// In en, this message translates to:
  /// **'USB serial connection failed'**
  String get usbSerialConnectionFailed;

  /// No description provided for @selectFirmwareDirectory.
  ///
  /// In en, this message translates to:
  /// **'Select Firmware Directory'**
  String get selectFirmwareDirectory;

  /// No description provided for @firmwareFileNotFound.
  ///
  /// In en, this message translates to:
  /// **'Firmware file not found'**
  String get firmwareFileNotFound;

  /// No description provided for @firmwareFileOrSubdirectoryNotFound.
  ///
  /// In en, this message translates to:
  /// **'No firmware files or subdirectories available in this directory'**
  String get firmwareFileOrSubdirectoryNotFound;

  /// No description provided for @fileNameColumn.
  ///
  /// In en, this message translates to:
  /// **'File Name'**
  String get fileNameColumn;

  /// No description provided for @sizeColumn.
  ///
  /// In en, this message translates to:
  /// **'Size'**
  String get sizeColumn;

  /// No description provided for @dateColumn.
  ///
  /// In en, this message translates to:
  /// **'Date'**
  String get dateColumn;

  /// No description provided for @missionUploadSuccess.
  ///
  /// In en, this message translates to:
  /// **'Mission upload successful'**
  String get missionUploadSuccess;

  /// No description provided for @missionDownloadComplete.
  ///
  /// In en, this message translates to:
  /// **'Loaded {count} waypoints'**
  String missionDownloadComplete(int count);

  /// No description provided for @syncHomeToFcAfterUpload.
  ///
  /// In en, this message translates to:
  /// **'Sync HOME'**
  String get syncHomeToFcAfterUpload;

  /// No description provided for @syncHomeToFcAfterUploadTooltip.
  ///
  /// In en, this message translates to:
  /// **'After a successful upload, send MAV_CMD_DO_SET_HOME so the vehicle HOME/RTL reference matches mission item 0. Some firmware may reject this without GPS lock.'**
  String get syncHomeToFcAfterUploadTooltip;

  /// No description provided for @getLocationTimeout.
  ///
  /// In en, this message translates to:
  /// **'Get Location Timeout'**
  String get getLocationTimeout;

  /// No description provided for @editHomePoint.
  ///
  /// In en, this message translates to:
  /// **'Edit HOME Point'**
  String get editHomePoint;

  /// No description provided for @centerDisplay.
  ///
  /// In en, this message translates to:
  /// **'Center Display'**
  String get centerDisplay;

  /// No description provided for @setHomeToMyLocation.
  ///
  /// In en, this message translates to:
  /// **'Set to my location'**
  String get setHomeToMyLocation;

  /// No description provided for @relativeWaypointTitle.
  ///
  /// In en, this message translates to:
  /// **'Relative waypoint'**
  String get relativeWaypointTitle;

  /// No description provided for @relativeWaypointReferenceLabel.
  ///
  /// In en, this message translates to:
  /// **'Reference point'**
  String get relativeWaypointReferenceLabel;

  /// No description provided for @relativeWaypointRefHome.
  ///
  /// In en, this message translates to:
  /// **'HOME'**
  String get relativeWaypointRefHome;

  /// No description provided for @relativeWaypointRefSelected.
  ///
  /// In en, this message translates to:
  /// **'Selected waypoint'**
  String get relativeWaypointRefSelected;

  /// No description provided for @relativeWaypointRefLast.
  ///
  /// In en, this message translates to:
  /// **'Last waypoint'**
  String get relativeWaypointRefLast;

  /// No description provided for @relativeWaypointBearingLabel.
  ///
  /// In en, this message translates to:
  /// **'Bearing (true north, °)'**
  String get relativeWaypointBearingLabel;

  /// No description provided for @relativeWaypointDistanceLabel.
  ///
  /// In en, this message translates to:
  /// **'Distance (m)'**
  String get relativeWaypointDistanceLabel;

  /// No description provided for @relativeWaypointTrueNorthHint.
  ///
  /// In en, this message translates to:
  /// **'0° = north, 90° = east. Uses true north, not magnetic declination.'**
  String get relativeWaypointTrueNorthHint;

  /// No description provided for @relativeWaypointInvalidDistance.
  ///
  /// In en, this message translates to:
  /// **'Enter a distance greater than 0'**
  String get relativeWaypointInvalidDistance;

  /// No description provided for @relativeWaypointInvalidBearing.
  ///
  /// In en, this message translates to:
  /// **'Enter a valid bearing (degrees)'**
  String get relativeWaypointInvalidBearing;

  /// No description provided for @relativeWaypointAddTooltip.
  ///
  /// In en, this message translates to:
  /// **'Add waypoint by bearing and distance'**
  String get relativeWaypointAddTooltip;

  /// No description provided for @waypointInsertAbove.
  ///
  /// In en, this message translates to:
  /// **'Insert waypoint above'**
  String get waypointInsertAbove;

  /// No description provided for @waypointInsertBelow.
  ///
  /// In en, this message translates to:
  /// **'Insert waypoint below'**
  String get waypointInsertBelow;

  /// No description provided for @missionSelectAll.
  ///
  /// In en, this message translates to:
  /// **'Select all'**
  String get missionSelectAll;

  /// No description provided for @missionClearSelection.
  ///
  /// In en, this message translates to:
  /// **'Clear selection'**
  String get missionClearSelection;

  /// No description provided for @missionRotateAroundWaypoint.
  ///
  /// In en, this message translates to:
  /// **'Rotate around waypoint'**
  String get missionRotateAroundWaypoint;

  /// No description provided for @missionPivotWaypoint.
  ///
  /// In en, this message translates to:
  /// **'Pivot (rotation center)'**
  String get missionPivotWaypoint;

  /// No description provided for @missionRotationAngle.
  ///
  /// In en, this message translates to:
  /// **'Angle (°, clockwise)'**
  String get missionRotationAngle;

  /// No description provided for @missionRotationTrueNorthHint.
  ///
  /// In en, this message translates to:
  /// **'Rotation is in the map plane; clockwise from above.'**
  String get missionRotationTrueNorthHint;

  /// No description provided for @missionNoWaypointsSelected.
  ///
  /// In en, this message translates to:
  /// **'No waypoints selected'**
  String get missionNoWaypointsSelected;

  /// No description provided for @missionInvalidRotationAngle.
  ///
  /// In en, this message translates to:
  /// **'Enter a valid angle (degrees)'**
  String get missionInvalidRotationAngle;

  /// No description provided for @missionRotateBaselineTitle.
  ///
  /// In en, this message translates to:
  /// **'Route rotation'**
  String get missionRotateBaselineTitle;

  /// No description provided for @missionRotatePoint1Label.
  ///
  /// In en, this message translates to:
  /// **'Point 1'**
  String get missionRotatePoint1Label;

  /// No description provided for @missionRotatePoint2Label.
  ///
  /// In en, this message translates to:
  /// **'Point 2'**
  String get missionRotatePoint2Label;

  /// No description provided for @missionRotateNorthAngleLabel.
  ///
  /// In en, this message translates to:
  /// **'Angle from north (°, clockwise)'**
  String get missionRotateNorthAngleLabel;

  /// No description provided for @missionRotateNorthAngleHint.
  ///
  /// In en, this message translates to:
  /// **'0° = north, 90° = east. True north, clockwise.'**
  String get missionRotateNorthAngleHint;

  /// No description provided for @missionRotateAction.
  ///
  /// In en, this message translates to:
  /// **'Rotate'**
  String get missionRotateAction;

  /// No description provided for @missionRotateBaselineTooFewPoints.
  ///
  /// In en, this message translates to:
  /// **'At least two baseline points (HOME or mission items) are required.'**
  String get missionRotateBaselineTooFewPoints;

  /// No description provided for @missionRotateSamePoints.
  ///
  /// In en, this message translates to:
  /// **'Point 1 and point 2 cannot be the same location.'**
  String get missionRotateSamePoints;

  /// No description provided for @missionRotatePivotNotSelected.
  ///
  /// In en, this message translates to:
  /// **'Select waypoints that include point 1 (or use HOME as point 1).'**
  String get missionRotatePivotNotSelected;

  /// No description provided for @missionTranslateTitle.
  ///
  /// In en, this message translates to:
  /// **'Route translation'**
  String get missionTranslateTitle;

  /// No description provided for @missionTranslateReferenceLabel.
  ///
  /// In en, this message translates to:
  /// **'Reference point'**
  String get missionTranslateReferenceLabel;

  /// No description provided for @missionTranslateModeLabel.
  ///
  /// In en, this message translates to:
  /// **'Translation mode'**
  String get missionTranslateModeLabel;

  /// No description provided for @missionTranslateModePrecise.
  ///
  /// In en, this message translates to:
  /// **'Precise move'**
  String get missionTranslateModePrecise;

  /// No description provided for @missionTranslateAngleLabel.
  ///
  /// In en, this message translates to:
  /// **'Angle (°, clockwise from north)'**
  String get missionTranslateAngleLabel;

  /// No description provided for @missionTranslateDistanceLabel.
  ///
  /// In en, this message translates to:
  /// **'Relative distance (m)'**
  String get missionTranslateDistanceLabel;

  /// No description provided for @missionTranslateHint.
  ///
  /// In en, this message translates to:
  /// **'Displacement is defined from the reference point: same bearing and distance applied as a uniform shift to selected waypoints.'**
  String get missionTranslateHint;

  /// No description provided for @missionTranslateAction.
  ///
  /// In en, this message translates to:
  /// **'Translate'**
  String get missionTranslateAction;

  /// No description provided for @missionTranslateInvalidAngle.
  ///
  /// In en, this message translates to:
  /// **'Enter a valid angle (degrees)'**
  String get missionTranslateInvalidAngle;

  /// No description provided for @missionTranslateInvalidDistance.
  ///
  /// In en, this message translates to:
  /// **'Enter a distance greater than 0 (meters)'**
  String get missionTranslateInvalidDistance;

  /// No description provided for @missionTranslateModeCoordinate.
  ///
  /// In en, this message translates to:
  /// **'Specify latitude & longitude'**
  String get missionTranslateModeCoordinate;

  /// No description provided for @missionTranslateCoordFormatToggleTooltip.
  ///
  /// In en, this message translates to:
  /// **'Switch between decimal degrees and DMS'**
  String get missionTranslateCoordFormatToggleTooltip;

  /// No description provided for @missionTranslateInvalidLon.
  ///
  /// In en, this message translates to:
  /// **'Enter a valid longitude (-180 to 180)'**
  String get missionTranslateInvalidLon;

  /// No description provided for @missionTranslateInvalidLat.
  ///
  /// In en, this message translates to:
  /// **'Enter a valid latitude (-90 to 90)'**
  String get missionTranslateInvalidLat;

  /// No description provided for @missionTranslateInvalidDms.
  ///
  /// In en, this message translates to:
  /// **'Enter valid degrees, minutes, and seconds'**
  String get missionTranslateInvalidDms;

  /// No description provided for @missionAdvancedSettings.
  ///
  /// In en, this message translates to:
  /// **'Advanced'**
  String get missionAdvancedSettings;

  /// No description provided for @missionAdvancedSettingsTitle.
  ///
  /// In en, this message translates to:
  /// **'Advanced settings'**
  String get missionAdvancedSettingsTitle;

  /// No description provided for @missionAdvancedTurnMode.
  ///
  /// In en, this message translates to:
  /// **'Turn mode'**
  String get missionAdvancedTurnMode;

  /// No description provided for @missionAdvancedClimbMode.
  ///
  /// In en, this message translates to:
  /// **'Climb mode'**
  String get missionAdvancedClimbMode;

  /// No description provided for @missionAdvancedClosedRoute.
  ///
  /// In en, this message translates to:
  /// **'Closed route'**
  String get missionAdvancedClosedRoute;

  /// No description provided for @missionAdvancedLoopBehavior.
  ///
  /// In en, this message translates to:
  /// **'Loop'**
  String get missionAdvancedLoopBehavior;

  /// No description provided for @missionAdvancedLoopRepeatCount.
  ///
  /// In en, this message translates to:
  /// **'Loop count'**
  String get missionAdvancedLoopRepeatCount;

  /// No description provided for @missionAdvancedFinishAction.
  ///
  /// In en, this message translates to:
  /// **'After mission'**
  String get missionAdvancedFinishAction;

  /// No description provided for @missionAdvancedReturnPoint.
  ///
  /// In en, this message translates to:
  /// **'Return point'**
  String get missionAdvancedReturnPoint;

  /// No description provided for @missionAdvancedStartPoint.
  ///
  /// In en, this message translates to:
  /// **'Start point'**
  String get missionAdvancedStartPoint;

  /// No description provided for @missionAdvancedUploadNotAppliedHint.
  ///
  /// In en, this message translates to:
  /// **'Settings are saved with the mission. Closed route, loops, and finish actions are written into the uploaded mission; turn/climb behavior may still depend on firmware.'**
  String get missionAdvancedUploadNotAppliedHint;

  /// No description provided for @missionAdvancedInfiniteLoopRtlWarning.
  ///
  /// In en, this message translates to:
  /// **'Infinite repeat with \"Return to home\" as the end action may be unexpected. Continue?'**
  String get missionAdvancedInfiniteLoopRtlWarning;

  /// No description provided for @missionAdvancedClosedRouteFewPointsHint.
  ///
  /// In en, this message translates to:
  /// **'Few waypoints: a closed route may have limited effect.'**
  String get missionAdvancedClosedRouteFewPointsHint;

  /// No description provided for @missionTurnModeStopTurning.
  ///
  /// In en, this message translates to:
  /// **'Stop turning'**
  String get missionTurnModeStopTurning;

  /// No description provided for @missionTurnModeFixedPointTurn.
  ///
  /// In en, this message translates to:
  /// **'Fixed-point turn'**
  String get missionTurnModeFixedPointTurn;

  /// No description provided for @missionTurnModeCoordinated.
  ///
  /// In en, this message translates to:
  /// **'Coordinated turn'**
  String get missionTurnModeCoordinated;

  /// No description provided for @missionTurnModeAdaptiveCoordinated.
  ///
  /// In en, this message translates to:
  /// **'Adaptive coordinated turn'**
  String get missionTurnModeAdaptiveCoordinated;

  /// No description provided for @missionTurnModeNoTurn.
  ///
  /// In en, this message translates to:
  /// **'No turn'**
  String get missionTurnModeNoTurn;

  /// No description provided for @missionClimbModeCoordinated.
  ///
  /// In en, this message translates to:
  /// **'Coordinated climb'**
  String get missionClimbModeCoordinated;

  /// No description provided for @missionClimbModeSegmented.
  ///
  /// In en, this message translates to:
  /// **'Fixed-point climb'**
  String get missionClimbModeSegmented;

  /// No description provided for @missionLoopNone.
  ///
  /// In en, this message translates to:
  /// **'No loop'**
  String get missionLoopNone;

  /// No description provided for @missionLoopFinite.
  ///
  /// In en, this message translates to:
  /// **'Repeat N times'**
  String get missionLoopFinite;

  /// No description provided for @missionLoopInfinite.
  ///
  /// In en, this message translates to:
  /// **'Repeat until stopped'**
  String get missionLoopInfinite;

  /// No description provided for @missionFinishNone.
  ///
  /// In en, this message translates to:
  /// **'None'**
  String get missionFinishNone;

  /// No description provided for @missionFinishRtl.
  ///
  /// In en, this message translates to:
  /// **'Return to home'**
  String get missionFinishRtl;

  /// No description provided for @missionFinishLoiter.
  ///
  /// In en, this message translates to:
  /// **'Loiter'**
  String get missionFinishLoiter;

  /// No description provided for @missionFinishLand.
  ///
  /// In en, this message translates to:
  /// **'Land'**
  String get missionFinishLand;

  /// No description provided for @missionRefTakeoff.
  ///
  /// In en, this message translates to:
  /// **'Takeoff point'**
  String get missionRefTakeoff;

  /// No description provided for @missionRefHome.
  ///
  /// In en, this message translates to:
  /// **'HOME'**
  String get missionRefHome;

  /// No description provided for @missionRefCustom.
  ///
  /// In en, this message translates to:
  /// **'Custom'**
  String get missionRefCustom;

  /// No description provided for @missionStartTakeoff.
  ///
  /// In en, this message translates to:
  /// **'Takeoff point'**
  String get missionStartTakeoff;

  /// No description provided for @missionStartNearest.
  ///
  /// In en, this message translates to:
  /// **'Nearest to first waypoint'**
  String get missionStartNearest;

  /// No description provided for @missionStartCustom.
  ///
  /// In en, this message translates to:
  /// **'Custom'**
  String get missionStartCustom;

  /// No description provided for @missionClosedYes.
  ///
  /// In en, this message translates to:
  /// **'Yes'**
  String get missionClosedYes;

  /// No description provided for @missionClosedNo.
  ///
  /// In en, this message translates to:
  /// **'No'**
  String get missionClosedNo;

  /// No description provided for @altitudeMeters.
  ///
  /// In en, this message translates to:
  /// **'Altitude (m)'**
  String get altitudeMeters;

  /// No description provided for @noWaypoints.
  ///
  /// In en, this message translates to:
  /// **'No waypoints\nClick on the map or the \"Add Waypoint\" button to add'**
  String get noWaypoints;

  /// No description provided for @loiterTurns.
  ///
  /// In en, this message translates to:
  /// **'Loiter Turns'**
  String get loiterTurns;

  /// No description provided for @loiterTime.
  ///
  /// In en, this message translates to:
  /// **'Loiter Time'**
  String get loiterTime;

  /// No description provided for @loiterToAlt.
  ///
  /// In en, this message translates to:
  /// **'Loiter to Alt'**
  String get loiterToAlt;

  /// No description provided for @splineWaypoint.
  ///
  /// In en, this message translates to:
  /// **'Spline Waypoint'**
  String get splineWaypoint;

  /// No description provided for @vtolTakeoff.
  ///
  /// In en, this message translates to:
  /// **'VTOL Takeoff'**
  String get vtolTakeoff;

  /// No description provided for @vtolLand.
  ///
  /// In en, this message translates to:
  /// **'VTOL Land'**
  String get vtolLand;

  /// No description provided for @jump.
  ///
  /// In en, this message translates to:
  /// **'Jump'**
  String get jump;

  /// No description provided for @changeSpeed.
  ///
  /// In en, this message translates to:
  /// **'Change Speed'**
  String get changeSpeed;

  /// No description provided for @missionDoChangeSpeedNoGeoSubtitle.
  ///
  /// In en, this message translates to:
  /// **'No lat/lon — speed command only (not a waypoint)'**
  String get missionDoChangeSpeedNoGeoSubtitle;

  /// No description provided for @setServo.
  ///
  /// In en, this message translates to:
  /// **'Set Servo'**
  String get setServo;

  /// No description provided for @digicamControl.
  ///
  /// In en, this message translates to:
  /// **'Camera Control'**
  String get digicamControl;

  /// No description provided for @imageStartCapture.
  ///
  /// In en, this message translates to:
  /// **'Start Capture'**
  String get imageStartCapture;

  /// No description provided for @imageStopCapture.
  ///
  /// In en, this message translates to:
  /// **'Stop Capture'**
  String get imageStopCapture;

  /// No description provided for @videoStartCapture.
  ///
  /// In en, this message translates to:
  /// **'Start Recording'**
  String get videoStartCapture;

  /// No description provided for @videoStopCapture.
  ///
  /// In en, this message translates to:
  /// **'Stop Recording'**
  String get videoStopCapture;

  /// No description provided for @testUpload.
  ///
  /// In en, this message translates to:
  /// **'Test Upload'**
  String get testUpload;

  /// No description provided for @testUploadDescription.
  ///
  /// In en, this message translates to:
  /// **'This will test upload 1 waypoint (including HOME point, 2 mission items total).\n\nTest location: Yangcheng Lake (31.4°N, 120.7°E)\nTest mode features:\n• No timeout limit, will wait for flight controller response indefinitely\n• Used for debugging MISSION_COUNT response issues\n\nContinue?'**
  String get testUploadDescription;

  /// No description provided for @missionEmptyCannotUpload.
  ///
  /// In en, this message translates to:
  /// **'Mission is empty, cannot upload'**
  String get missionEmptyCannotUpload;

  /// No description provided for @missionValidationFailed.
  ///
  /// In en, this message translates to:
  /// **'Mission validation failed'**
  String get missionValidationFailed;

  /// No description provided for @showDialogError.
  ///
  /// In en, this message translates to:
  /// **'Error occurred while showing confirmation dialog, please retry'**
  String get showDialogError;

  /// No description provided for @fcUninitialized.
  ///
  /// In en, this message translates to:
  /// **'Flight Controller Uninitialized'**
  String get fcUninitialized;

  /// No description provided for @fcUninitializedDescription.
  ///
  /// In en, this message translates to:
  /// **'The flight controller is currently in an uninitialized state (MAV_STATE_UNINIT), usually caused by PreArm check failures.\n\nThe flight controller may reject mission upload (return MISSION_ACK type=15).\n\nRecommendations:\n• Check and complete accelerometer calibration\n• Check and complete compass calibration (ensure compass is healthy)\n• Wait for GPS fix\n• Check other PreArm check items\n\nStill attempt to upload?'**
  String get fcUninitializedDescription;

  /// No description provided for @uploadMissionError.
  ///
  /// In en, this message translates to:
  /// **'Error occurred while uploading mission: {error}'**
  String uploadMissionError(String error);

  /// No description provided for @needAtLeast3Points.
  ///
  /// In en, this message translates to:
  /// **'At least 3 points are required to form an area'**
  String get needAtLeast3Points;

  /// No description provided for @areaDrawingComplete.
  ///
  /// In en, this message translates to:
  /// **'Area drawing complete, {count} points total'**
  String areaDrawingComplete(int count);

  /// No description provided for @clickMapToDrawArea.
  ///
  /// In en, this message translates to:
  /// **'Tap the map to add corners (at least 3), then tap the Area button in the bottom bar to generate waypoints'**
  String get clickMapToDrawArea;

  /// No description provided for @pleaseDrawAreaFirst.
  ///
  /// In en, this message translates to:
  /// **'Please draw an area first'**
  String get pleaseDrawAreaFirst;

  /// No description provided for @generatedWaypoints.
  ///
  /// In en, this message translates to:
  /// **'Generated {count} waypoints'**
  String generatedWaypoints(int count);

  /// No description provided for @missionEmptyCannotSave.
  ///
  /// In en, this message translates to:
  /// **'Mission is empty, cannot save'**
  String get missionEmptyCannotSave;

  /// No description provided for @missionSaveSuccess.
  ///
  /// In en, this message translates to:
  /// **'Mission saved successfully'**
  String get missionSaveSuccess;

  /// No description provided for @missionSaveFailed.
  ///
  /// In en, this message translates to:
  /// **'Mission save failed'**
  String get missionSaveFailed;

  /// No description provided for @missionLoadSuccess.
  ///
  /// In en, this message translates to:
  /// **'Mission loaded successfully'**
  String get missionLoadSuccess;

  /// No description provided for @missionLoadFailed.
  ///
  /// In en, this message translates to:
  /// **'Mission load failed or cancelled'**
  String get missionLoadFailed;

  /// No description provided for @enterValidLatLon.
  ///
  /// In en, this message translates to:
  /// **'Please enter valid latitude and longitude'**
  String get enterValidLatLon;

  /// No description provided for @latitudeRangeError.
  ///
  /// In en, this message translates to:
  /// **'Latitude must be between -90 and 90'**
  String get latitudeRangeError;

  /// No description provided for @longitudeRangeError.
  ///
  /// In en, this message translates to:
  /// **'Longitude must be between -180 and 180'**
  String get longitudeRangeError;

  /// No description provided for @parametersLoaded.
  ///
  /// In en, this message translates to:
  /// **'Loaded {count} parameters'**
  String parametersLoaded(int count);

  /// No description provided for @notConnectedCannotRefresh.
  ///
  /// In en, this message translates to:
  /// **'Not connected to flight controller, cannot refresh parameters'**
  String get notConnectedCannotRefresh;

  /// No description provided for @exitApp.
  ///
  /// In en, this message translates to:
  /// **'Exit App'**
  String get exitApp;

  /// No description provided for @exitConfirmDialogTitle.
  ///
  /// In en, this message translates to:
  /// **'Exit Confirmation'**
  String get exitConfirmDialogTitle;

  /// No description provided for @confirmExitApp.
  ///
  /// In en, this message translates to:
  /// **'Are you sure you want to exit the app?'**
  String get confirmExitApp;

  /// No description provided for @exit.
  ///
  /// In en, this message translates to:
  /// **'Exit'**
  String get exit;

  /// No description provided for @armed.
  ///
  /// In en, this message translates to:
  /// **'Armed'**
  String get armed;

  /// No description provided for @disarmed.
  ///
  /// In en, this message translates to:
  /// **'Disarmed'**
  String get disarmed;

  /// No description provided for @readyToArm.
  ///
  /// In en, this message translates to:
  /// **'Ready to arm'**
  String get readyToArm;

  /// No description provided for @notReadyToArm.
  ///
  /// In en, this message translates to:
  /// **'Not Ready to Arm'**
  String get notReadyToArm;

  /// No description provided for @mapFollowModeEnabled.
  ///
  /// In en, this message translates to:
  /// **'Map follow mode enabled'**
  String get mapFollowModeEnabled;

  /// No description provided for @mapFollowModeDisabled.
  ///
  /// In en, this message translates to:
  /// **'Map follow mode disabled'**
  String get mapFollowModeDisabled;

  /// No description provided for @locatedToAircraft.
  ///
  /// In en, this message translates to:
  /// **'Located to aircraft position'**
  String get locatedToAircraft;

  /// No description provided for @locatedToPhone.
  ///
  /// In en, this message translates to:
  /// **'Located to phone position'**
  String get locatedToPhone;

  /// No description provided for @locatedToDefault.
  ///
  /// In en, this message translates to:
  /// **'Located to default position (Yangcheng Lake)'**
  String get locatedToDefault;

  /// No description provided for @locationPermissionDenied.
  ///
  /// In en, this message translates to:
  /// **'Location Permission Denied'**
  String get locationPermissionDenied;

  /// No description provided for @satelliteMap.
  ///
  /// In en, this message translates to:
  /// **'Satellite Map'**
  String get satelliteMap;

  /// No description provided for @tianditu.
  ///
  /// In en, this message translates to:
  /// **'Tianditu'**
  String get tianditu;

  /// No description provided for @googleMap.
  ///
  /// In en, this message translates to:
  /// **'Google Map'**
  String get googleMap;

  /// No description provided for @gaodeMap.
  ///
  /// In en, this message translates to:
  /// **'Gaode Map'**
  String get gaodeMap;

  /// No description provided for @switchedTo.
  ///
  /// In en, this message translates to:
  /// **'Switched to: {layerName}'**
  String switchedTo(String layerName);

  /// No description provided for @communicationNotConnected.
  ///
  /// In en, this message translates to:
  /// **'Communication Not Connected'**
  String get communicationNotConnected;

  /// No description provided for @lockCommandSent.
  ///
  /// In en, this message translates to:
  /// **'Lock command sent\nWaiting for flight controller confirmation...'**
  String get lockCommandSent;

  /// No description provided for @lockCommandFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to send lock command: connection not established or send error'**
  String get lockCommandFailed;

  /// No description provided for @forceLockCommandSent.
  ///
  /// In en, this message translates to:
  /// **'Force disarm command sent\nWaiting for flight controller confirmation...'**
  String get forceLockCommandSent;

  /// No description provided for @unlockCommandSent.
  ///
  /// In en, this message translates to:
  /// **'Unlock command sent\nWaiting for flight controller confirmation...'**
  String get unlockCommandSent;

  /// No description provided for @unlockCommandFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to send unlock command: connection not established or send error'**
  String get unlockCommandFailed;

  /// No description provided for @forceUnlockCommandSent.
  ///
  /// In en, this message translates to:
  /// **'Force arm command sent\nWaiting for flight controller confirmation...'**
  String get forceUnlockCommandSent;

  /// No description provided for @notConnectedCannotMove.
  ///
  /// In en, this message translates to:
  /// **'Not connected to flight controller, cannot move'**
  String get notConnectedCannotMove;

  /// No description provided for @protocolNotSupportedMove.
  ///
  /// In en, this message translates to:
  /// **'Current protocol does not support move function (MAVLink only)'**
  String get protocolNotSupportedMove;

  /// No description provided for @guidedModeOptions.
  ///
  /// In en, this message translates to:
  /// **'Guided Mode Options'**
  String get guidedModeOptions;

  /// No description provided for @selectAction.
  ///
  /// In en, this message translates to:
  /// **'Select Action:'**
  String get selectAction;

  /// No description provided for @moveToHere.
  ///
  /// In en, this message translates to:
  /// **'Move to Here'**
  String get moveToHere;

  /// No description provided for @pauseResume.
  ///
  /// In en, this message translates to:
  /// **'Pause/Resume'**
  String get pauseResume;

  /// No description provided for @orbitFlight.
  ///
  /// In en, this message translates to:
  /// **'Orbit Flight'**
  String get orbitFlight;

  /// No description provided for @aircraftNotArmed.
  ///
  /// In en, this message translates to:
  /// **'Aircraft not armed, please arm first'**
  String get aircraftNotArmed;

  /// No description provided for @cannotGetAircraftPosition.
  ///
  /// In en, this message translates to:
  /// **'Cannot get aircraft current position'**
  String get cannotGetAircraftPosition;

  /// No description provided for @targetTooFar.
  ///
  /// In en, this message translates to:
  /// **'Target position is {distance}km away from aircraft, exceeds 5km limit\nPlease select a position within 5km of the aircraft'**
  String targetTooFar(String distance);

  /// No description provided for @targetPosition.
  ///
  /// In en, this message translates to:
  /// **'Target Position: {lat}, {lon}'**
  String targetPosition(String lat, String lon);

  /// No description provided for @distance.
  ///
  /// In en, this message translates to:
  /// **'Distance: {distanceM}m ({distanceKm}km)'**
  String distance(String distanceM, String distanceKm);

  /// No description provided for @enterTargetAltitude.
  ///
  /// In en, this message translates to:
  /// **'Please enter target altitude (meters, relative to takeoff point):'**
  String get enterTargetAltitude;

  /// No description provided for @altitudeExample.
  ///
  /// In en, this message translates to:
  /// **'e.g.: 50'**
  String get altitudeExample;

  /// No description provided for @altitudeMustBePositive.
  ///
  /// In en, this message translates to:
  /// **'Altitude must be greater than 0'**
  String get altitudeMustBePositive;

  /// No description provided for @setGuidedModeFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to set GUIDED mode'**
  String get setGuidedModeFailed;

  /// No description provided for @moveCommandSent.
  ///
  /// In en, this message translates to:
  /// **'Move command sent\nPosition: {lat}, {lon}\nAltitude: {alt}m\nDistance: {dist}m'**
  String moveCommandSent(String lat, String lon, String alt, String dist);

  /// No description provided for @moveCommandFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to send move command'**
  String get moveCommandFailed;

  /// No description provided for @moveFailed.
  ///
  /// In en, this message translates to:
  /// **'Move failed: {error}'**
  String moveFailed(String error);

  /// No description provided for @rtlCommandSent.
  ///
  /// In en, this message translates to:
  /// **'RTL command sent'**
  String get rtlCommandSent;

  /// No description provided for @rtlCommandFailed.
  ///
  /// In en, this message translates to:
  /// **'RTL command send failed'**
  String get rtlCommandFailed;

  /// No description provided for @rtlFailed.
  ///
  /// In en, this message translates to:
  /// **'RTL failed: {error}'**
  String rtlFailed(String error);

  /// No description provided for @landCommandSent.
  ///
  /// In en, this message translates to:
  /// **'Land command sent'**
  String get landCommandSent;

  /// No description provided for @landCommandFailed.
  ///
  /// In en, this message translates to:
  /// **'Land command send failed'**
  String get landCommandFailed;

  /// No description provided for @landFailed.
  ///
  /// In en, this message translates to:
  /// **'Land failed: {error}'**
  String landFailed(String error);

  /// No description provided for @enterTakeoffAltitude.
  ///
  /// In en, this message translates to:
  /// **'Please enter target altitude (meters, relative to takeoff point):'**
  String get enterTakeoffAltitude;

  /// No description provided for @takeoffCommandSent.
  ///
  /// In en, this message translates to:
  /// **'Takeoff command sent\nTarget altitude: {alt}m'**
  String takeoffCommandSent(String alt);

  /// No description provided for @takeoffCommandFailed.
  ///
  /// In en, this message translates to:
  /// **'Takeoff command send failed'**
  String get takeoffCommandFailed;

  /// No description provided for @takeoffFailed.
  ///
  /// In en, this message translates to:
  /// **'Takeoff failed: {error}'**
  String takeoffFailed(String error);

  /// No description provided for @pause.
  ///
  /// In en, this message translates to:
  /// **'Pause'**
  String get pause;

  /// No description provided for @resume.
  ///
  /// In en, this message translates to:
  /// **'Resume'**
  String get resume;

  /// No description provided for @pauseCommandSent.
  ///
  /// In en, this message translates to:
  /// **'{action} command sent'**
  String pauseCommandSent(String action);

  /// No description provided for @pauseCommandFailed.
  ///
  /// In en, this message translates to:
  /// **'{action} command send failed'**
  String pauseCommandFailed(String action);

  /// No description provided for @pauseFailed.
  ///
  /// In en, this message translates to:
  /// **'{action} failed: {error}'**
  String pauseFailed(String action, String error);

  /// No description provided for @centerPosition.
  ///
  /// In en, this message translates to:
  /// **'Center Position: {lat}, {lon}'**
  String centerPosition(String lat, String lon);

  /// No description provided for @enterOrbitRadius.
  ///
  /// In en, this message translates to:
  /// **'Please enter orbit radius (meters):'**
  String get enterOrbitRadius;

  /// No description provided for @radiusExample.
  ///
  /// In en, this message translates to:
  /// **'e.g.: 50'**
  String get radiusExample;

  /// No description provided for @radiusMustBePositive.
  ///
  /// In en, this message translates to:
  /// **'Radius must be greater than 0'**
  String get radiusMustBePositive;

  /// No description provided for @orbitCommandSent.
  ///
  /// In en, this message translates to:
  /// **'Orbit command sent\nCenter: {lat}, {lon}\nRadius: {radius}m'**
  String orbitCommandSent(String lat, String lon, String radius);

  /// No description provided for @orbitCommandFailed.
  ///
  /// In en, this message translates to:
  /// **'Orbit command send failed'**
  String get orbitCommandFailed;

  /// No description provided for @orbitFailed.
  ///
  /// In en, this message translates to:
  /// **'Orbit failed: {error}'**
  String orbitFailed(String error);

  /// No description provided for @flightModeSwitchCommandSent.
  ///
  /// In en, this message translates to:
  /// **'Flight mode switch command sent: {mode}\nWaiting for flight controller confirmation...'**
  String flightModeSwitchCommandSent(String mode);

  /// No description provided for @flightModeSwitchCommandFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to send flight mode switch command: connection not established or send error'**
  String get flightModeSwitchCommandFailed;

  /// No description provided for @djiO3O4.
  ///
  /// In en, this message translates to:
  /// **'DJI O3\\O4'**
  String get djiO3O4;

  /// No description provided for @snailVideoTransmitter.
  ///
  /// In en, this message translates to:
  /// **'Snail Video Transmitter'**
  String get snailVideoTransmitter;

  /// No description provided for @analogVideoTransmitter.
  ///
  /// In en, this message translates to:
  /// **'Analog Video'**
  String get analogVideoTransmitter;

  /// No description provided for @analogVtxControlTitle.
  ///
  /// In en, this message translates to:
  /// **'Analog VTX Control'**
  String get analogVtxControlTitle;

  /// No description provided for @analogVtxControlPort.
  ///
  /// In en, this message translates to:
  /// **'VTX Control Serial Port'**
  String get analogVtxControlPort;

  /// No description provided for @analogVtxNotSupported.
  ///
  /// In en, this message translates to:
  /// **'VTX parameters are not supported on this firmware'**
  String get analogVtxNotSupported;

  /// No description provided for @analogVtxFrequency.
  ///
  /// In en, this message translates to:
  /// **'Frequency (MHz)'**
  String get analogVtxFrequency;

  /// No description provided for @analogVtxSerialConflict.
  ///
  /// In en, this message translates to:
  /// **'Serial port {port} is in use ({protocol}). Choose another VTX port.'**
  String analogVtxSerialConflict(int port, String protocol);

  /// No description provided for @siyiReceiver.
  ///
  /// In en, this message translates to:
  /// **'SIYI'**
  String get siyiReceiver;

  /// No description provided for @confirmSetVideoTransmissionParameters.
  ///
  /// In en, this message translates to:
  /// **'Confirm Set Video Transmission Parameters'**
  String get confirmSetVideoTransmissionParameters;

  /// No description provided for @videoTransmissionType.
  ///
  /// In en, this message translates to:
  /// **'Video Transmission Type: {type}'**
  String videoTransmissionType(String type);

  /// No description provided for @confirmApplySettings.
  ///
  /// In en, this message translates to:
  /// **'Are you sure you want to apply these settings?'**
  String get confirmApplySettings;

  /// No description provided for @notConnectedCannotSetVideoTransmission.
  ///
  /// In en, this message translates to:
  /// **'Not connected to flight controller, cannot set video transmission parameters'**
  String get notConnectedCannotSetVideoTransmission;

  /// No description provided for @videoTransmissionParametersSet.
  ///
  /// In en, this message translates to:
  /// **'Video transmission parameters set: {type}, Port {port}'**
  String videoTransmissionParametersSet(String type, int port);

  /// No description provided for @notConnectedCannotSetTelemetryPort.
  ///
  /// In en, this message translates to:
  /// **'Not connected to flight controller, cannot set telemetry port parameters'**
  String get notConnectedCannotSetTelemetryPort;

  /// No description provided for @telemetryPortParametersSet.
  ///
  /// In en, this message translates to:
  /// **'Telemetry port parameters set: Port {port}'**
  String telemetryPortParametersSet(int port);

  /// No description provided for @setRssiParametersFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to set RSSI parameters: {error}'**
  String setRssiParametersFailed(String error);

  /// No description provided for @notConnectedCannotSetReceiverParameters.
  ///
  /// In en, this message translates to:
  /// **'Not connected to flight controller, cannot set receiver parameters'**
  String get notConnectedCannotSetReceiverParameters;

  /// No description provided for @receiverParametersSet.
  ///
  /// In en, this message translates to:
  /// **'Receiver parameters set: {type}, Port {port}{telemetryPort}\nPlease disconnect USB, power cycle the flight controller for RSSI configuration to take effect'**
  String receiverParametersSet(String type, int port, String telemetryPort);

  /// No description provided for @loadingParameters.
  ///
  /// In en, this message translates to:
  /// **'Loading parameters...'**
  String get loadingParameters;

  /// No description provided for @noParameterData.
  ///
  /// In en, this message translates to:
  /// **'No parameter data\nPlease load parameters first'**
  String get noParameterData;

  /// No description provided for @serialPortProtocolSet.
  ///
  /// In en, this message translates to:
  /// **'Serial port {portNum} protocol set to {protocol}'**
  String serialPortProtocolSet(int portNum, String protocol);

  /// No description provided for @serialPortOptions.
  ///
  /// In en, this message translates to:
  /// **'Serial port {portNum} options'**
  String serialPortOptions(int portNum);

  /// No description provided for @serialPortOptionsUpdated.
  ///
  /// In en, this message translates to:
  /// **'Serial port {portNum} options updated'**
  String serialPortOptionsUpdated(int portNum);

  /// No description provided for @helicopterSettings.
  ///
  /// In en, this message translates to:
  /// **'Helicopter Settings'**
  String get helicopterSettings;

  /// No description provided for @roverSettings.
  ///
  /// In en, this message translates to:
  /// **'Rover Settings'**
  String get roverSettings;

  /// No description provided for @roverSettingsInMainMenu.
  ///
  /// In en, this message translates to:
  /// **'Rover/boat tuning is under Flight Control Settings → Quick Settings → Rover/Boat tab.'**
  String get roverSettingsInMainMenu;

  /// No description provided for @roverSteeringGuideFooter.
  ///
  /// In en, this message translates to:
  /// **'Matches ArduPilot `AP_MotorsUGV::frame_type`: `FRAME_TYPE` is only 0=default/undefined, 1=Omni3, 2=OmniX, 3=OmniPlus, 4=Omni3Mecanum. Ackermann / skid steer are not types 4 or 5 — keep 0 and set `SERVOn_FUNCTION` (e.g. GroundSteering, Throttle) under Outputs.'**
  String get roverSteeringGuideFooter;

  /// No description provided for @roverSteeringHint0.
  ///
  /// In en, this message translates to:
  /// **'Default / undefined (0): non-omni layouts (Ackermann, skid steering, etc.). Configure servo/motor functions on Outputs.'**
  String get roverSteeringHint0;

  /// No description provided for @roverSteeringHint1.
  ///
  /// In en, this message translates to:
  /// **'Omni3 (1): three-wheel omnidirectional layout; tight turns, spin in place.'**
  String get roverSteeringHint1;

  /// No description provided for @roverSteeringHint2.
  ///
  /// In en, this message translates to:
  /// **'OmniX (2): four mecanum wheels in X-style roller orientation; strafe and rotate.'**
  String get roverSteeringHint2;

  /// No description provided for @roverSteeringHint3.
  ///
  /// In en, this message translates to:
  /// **'OmniPlus (3): four mecanum wheels in Plus-style roller orientation vs OmniX.'**
  String get roverSteeringHint3;

  /// No description provided for @roverSteeringHint4.
  ///
  /// In en, this message translates to:
  /// **'Omni3Mecanum (4): three-wheel mecanum-style omni; wire motors per ArduPilot Rover docs.'**
  String get roverSteeringHint4;

  /// No description provided for @roverFrameTypeList0.
  ///
  /// In en, this message translates to:
  /// **'Default / undefined (0)'**
  String get roverFrameTypeList0;

  /// No description provided for @roverFrameTypeList1.
  ///
  /// In en, this message translates to:
  /// **'Omni3 (1)'**
  String get roverFrameTypeList1;

  /// No description provided for @roverFrameTypeList2.
  ///
  /// In en, this message translates to:
  /// **'OmniX (2)'**
  String get roverFrameTypeList2;

  /// No description provided for @roverFrameTypeList3.
  ///
  /// In en, this message translates to:
  /// **'OmniPlus (3)'**
  String get roverFrameTypeList3;

  /// No description provided for @roverFrameTypeList4.
  ///
  /// In en, this message translates to:
  /// **'Omni3Mecanum (4)'**
  String get roverFrameTypeList4;

  /// No description provided for @osdNoteRoverFirmware.
  ///
  /// In en, this message translates to:
  /// **'Rover/Boat (ArduRover) uses the same ArduPilot OSD parameter namespace as other AP vehicles. Mission Planner does not ship a separate Rover-only OSD resource pack — which items appear depends on your OSD hardware and firmware build.'**
  String get osdNoteRoverFirmware;

  /// No description provided for @helicopterSettingsInMainMenu.
  ///
  /// In en, this message translates to:
  /// **'Helicopter-specific settings can be found in the \"Helicopter Settings\" menu in the main settings interface'**
  String get helicopterSettingsInMainMenu;

  /// No description provided for @hdVideoTransmissionType.
  ///
  /// In en, this message translates to:
  /// **'HD Video Transmission Type'**
  String get hdVideoTransmissionType;

  /// No description provided for @videoTransmissionPortSettings.
  ///
  /// In en, this message translates to:
  /// **'Video Transmission Port Settings'**
  String get videoTransmissionPortSettings;

  /// No description provided for @portNumber.
  ///
  /// In en, this message translates to:
  /// **'Port {port}'**
  String portNumber(int port);

  /// No description provided for @receiverType.
  ///
  /// In en, this message translates to:
  /// **'Receiver Type'**
  String get receiverType;

  /// No description provided for @receiverPort.
  ///
  /// In en, this message translates to:
  /// **'Receiver Port'**
  String get receiverPort;

  /// No description provided for @telemetryPort.
  ///
  /// In en, this message translates to:
  /// **'Telemetry Port'**
  String get telemetryPort;

  /// No description provided for @noneOption.
  ///
  /// In en, this message translates to:
  /// **'None'**
  String get noneOption;

  /// No description provided for @takeoffAltitude.
  ///
  /// In en, this message translates to:
  /// **'Takeoff Altitude'**
  String get takeoffAltitude;

  /// No description provided for @takeoffDistance.
  ///
  /// In en, this message translates to:
  /// **'Takeoff Distance'**
  String get takeoffDistance;

  /// No description provided for @takeoffLevelAltitude.
  ///
  /// In en, this message translates to:
  /// **'Takeoff Level Altitude'**
  String get takeoffLevelAltitude;

  /// No description provided for @takeoffLevelPitch.
  ///
  /// In en, this message translates to:
  /// **'Takeoff Level Pitch'**
  String get takeoffLevelPitch;

  /// No description provided for @meters.
  ///
  /// In en, this message translates to:
  /// **'m'**
  String get meters;

  /// No description provided for @degrees.
  ///
  /// In en, this message translates to:
  /// **'°'**
  String get degrees;

  /// No description provided for @takeoffAltitudeDescription.
  ///
  /// In en, this message translates to:
  /// **'Target altitude when auto takeoff'**
  String get takeoffAltitudeDescription;

  /// No description provided for @takeoffDistanceDescription.
  ///
  /// In en, this message translates to:
  /// **'Target distance for takeoff roll in fixed-wing mode'**
  String get takeoffDistanceDescription;

  /// No description provided for @takeoffLevelAltitudeDescription.
  ///
  /// In en, this message translates to:
  /// **'Target altitude for level flight after takeoff in fixed-wing mode'**
  String get takeoffLevelAltitudeDescription;

  /// No description provided for @takeoffLevelPitchDescription.
  ///
  /// In en, this message translates to:
  /// **'Pitch angle for level flight after takeoff in fixed-wing mode'**
  String get takeoffLevelPitchDescription;

  /// No description provided for @confirmSetReceiverParameters.
  ///
  /// In en, this message translates to:
  /// **'Confirm Set Receiver Parameters'**
  String get confirmSetReceiverParameters;

  /// No description provided for @receiverClearOtherRcinPortsHint.
  ///
  /// In en, this message translates to:
  /// **'Serial RCIN ports will be cleared: {ports}'**
  String receiverClearOtherRcinPortsHint(String ports);

  /// No description provided for @receiverTypeLabel.
  ///
  /// In en, this message translates to:
  /// **'Receiver Type: {type}'**
  String receiverTypeLabel(String type);

  /// No description provided for @receiverPortLabel.
  ///
  /// In en, this message translates to:
  /// **'Receiver Port: {port}'**
  String receiverPortLabel(int port);

  /// No description provided for @telemetryPortLabel.
  ///
  /// In en, this message translates to:
  /// **'Telemetry Port: {port}'**
  String telemetryPortLabel(int port);

  /// No description provided for @vistaSkyEnd.
  ///
  /// In en, this message translates to:
  /// **'DJI Vista Sky End'**
  String get vistaSkyEnd;

  /// No description provided for @takeoffMinAcceleration.
  ///
  /// In en, this message translates to:
  /// **'Takeoff Min Acceleration'**
  String get takeoffMinAcceleration;

  /// No description provided for @rtlAltitude.
  ///
  /// In en, this message translates to:
  /// **'RTL Altitude'**
  String get rtlAltitude;

  /// No description provided for @rtlAltitudeReference.
  ///
  /// In en, this message translates to:
  /// **'RTL Altitude Reference'**
  String get rtlAltitudeReference;

  /// No description provided for @finalLoiterAltitude.
  ///
  /// In en, this message translates to:
  /// **'Final loiter altitude:'**
  String get finalLoiterAltitude;

  /// No description provided for @takeoffMinAccelerationDescription.
  ///
  /// In en, this message translates to:
  /// **'Minimum acceleration required for takeoff in fixed-wing mode'**
  String get takeoffMinAccelerationDescription;

  /// No description provided for @rtlAltitudeDescription.
  ///
  /// In en, this message translates to:
  /// **'Target altitude in RTL mode (Fixed-wing: 0-1000m, default 100m)'**
  String get rtlAltitudeDescription;

  /// No description provided for @rtlAltitudeReferenceDescription.
  ///
  /// In en, this message translates to:
  /// **'RTL altitude reference: 0=Relative to HOME, 1=Relative to terrain (Fixed-wing only)'**
  String get rtlAltitudeReferenceDescription;

  /// No description provided for @finalLoiterAltitudeDescription.
  ///
  /// In en, this message translates to:
  /// **'Final loiter altitude (Fixed-wing: 0-1000m, 0 means direct landing, default 0)'**
  String get finalLoiterAltitudeDescription;

  /// No description provided for @cmPerS2.
  ///
  /// In en, this message translates to:
  /// **'cm/s²'**
  String get cmPerS2;

  /// No description provided for @takeoffMaxThrottle.
  ///
  /// In en, this message translates to:
  /// **'Takeoff Max Throttle'**
  String get takeoffMaxThrottle;

  /// No description provided for @takeoffMaxThrottleDescription.
  ///
  /// In en, this message translates to:
  /// **'Maximum throttle percentage allowed during auto takeoff'**
  String get takeoffMaxThrottleDescription;

  /// No description provided for @rtlLoiterTime.
  ///
  /// In en, this message translates to:
  /// **'RTL Loiter Time'**
  String get rtlLoiterTime;

  /// No description provided for @rtlLoiterTimeDescription.
  ///
  /// In en, this message translates to:
  /// **'Loiter time above HOME after RTL (Fixed-wing: 0-3600s, default 0)'**
  String get rtlLoiterTimeDescription;

  /// No description provided for @autoLand.
  ///
  /// In en, this message translates to:
  /// **'Auto Land'**
  String get autoLand;

  /// No description provided for @autoLandDescription.
  ///
  /// In en, this message translates to:
  /// **'Automatically start landing sequence (Fixed-wing: 0=Disabled, 1=Enabled, 2=Enabled only when DO_LAND_START mission item exists)'**
  String get autoLandDescription;

  /// No description provided for @descentSpeedDescription.
  ///
  /// In en, this message translates to:
  /// **'Final descent speed (Fixed-wing: 0.5-5 m/s, default 2 m/s)'**
  String get descentSpeedDescription;

  /// No description provided for @rtlLoiterRadius.
  ///
  /// In en, this message translates to:
  /// **'RTL Loiter Radius'**
  String get rtlLoiterRadius;

  /// No description provided for @rtlLoiterRadiusDescription.
  ///
  /// In en, this message translates to:
  /// **'Loiter radius after reaching RTL point (Multirotor)'**
  String get rtlLoiterRadiusDescription;

  /// No description provided for @loiterRadius.
  ///
  /// In en, this message translates to:
  /// **'Loiter Radius'**
  String get loiterRadius;

  /// No description provided for @loiterRadiusDescription.
  ///
  /// In en, this message translates to:
  /// **'Loiter radius (Fixed-wing unit: meters, Multirotor unit: centimeters)'**
  String get loiterRadiusDescription;

  /// No description provided for @navL1Period.
  ///
  /// In en, this message translates to:
  /// **'Navigation L1 Period'**
  String get navL1Period;

  /// No description provided for @navL1PeriodDescription.
  ///
  /// In en, this message translates to:
  /// **'Period of L1 navigation controller in fixed-wing mode'**
  String get navL1PeriodDescription;

  /// No description provided for @centimeters.
  ///
  /// In en, this message translates to:
  /// **'cm'**
  String get centimeters;

  /// No description provided for @metersPerSecond.
  ///
  /// In en, this message translates to:
  /// **'m/s'**
  String get metersPerSecond;

  /// No description provided for @metersOrCentimeters.
  ///
  /// In en, this message translates to:
  /// **'m/cm'**
  String get metersOrCentimeters;

  /// No description provided for @degreesPerSecond.
  ///
  /// In en, this message translates to:
  /// **'°/s'**
  String get degreesPerSecond;

  /// No description provided for @percent.
  ///
  /// In en, this message translates to:
  /// **'%'**
  String get percent;

  /// No description provided for @secondsUnit.
  ///
  /// In en, this message translates to:
  /// **'s'**
  String get secondsUnit;

  /// No description provided for @milliseconds.
  ///
  /// In en, this message translates to:
  /// **'ms'**
  String get milliseconds;

  /// No description provided for @inputValue.
  ///
  /// In en, this message translates to:
  /// **'Input Value'**
  String get inputValue;

  /// No description provided for @maxTiltAngle.
  ///
  /// In en, this message translates to:
  /// **'Max Tilt Angle'**
  String get maxTiltAngle;

  /// No description provided for @maxTiltAngleDescription.
  ///
  /// In en, this message translates to:
  /// **'Maximum tilt angle of tiltrotor motors, ensuring it does not exceed safe angle during transition'**
  String get maxTiltAngleDescription;

  /// No description provided for @tiltRateUp.
  ///
  /// In en, this message translates to:
  /// **'Tilt Rate Up'**
  String get tiltRateUp;

  /// No description provided for @tiltRateUpDescription.
  ///
  /// In en, this message translates to:
  /// **'Upward tilt rate of tiltrotor motors'**
  String get tiltRateUpDescription;

  /// No description provided for @tiltRateDown.
  ///
  /// In en, this message translates to:
  /// **'Tilt Rate Down'**
  String get tiltRateDown;

  /// No description provided for @tiltRateDownDescription.
  ///
  /// In en, this message translates to:
  /// **'Downward tilt rate of tiltrotor motors'**
  String get tiltRateDownDescription;

  /// No description provided for @tiltMask.
  ///
  /// In en, this message translates to:
  /// **'Tilt Motor Mask'**
  String get tiltMask;

  /// No description provided for @tiltMaskDescription.
  ///
  /// In en, this message translates to:
  /// **'For tiltrotor aircraft, specifies which motors have tilt capability. Bit mask: 1=motor1, 2=motor2, 4=motor3, 8=motor4, etc.'**
  String get tiltMaskDescription;

  /// No description provided for @tiltType.
  ///
  /// In en, this message translates to:
  /// **'Tiltrotor Type'**
  String get tiltType;

  /// No description provided for @tiltTypeDescription.
  ///
  /// In en, this message translates to:
  /// **'Tiltrotor type (effective when Q_TILT_MASK is non-zero): 0=Continuous, 1=Binary, 2=Vectored yaw, 3=Bicopter'**
  String get tiltTypeDescription;

  /// No description provided for @tiltYawAngle.
  ///
  /// In en, this message translates to:
  /// **'Tilt Yaw Angle'**
  String get tiltYawAngle;

  /// No description provided for @tiltYawAngleDescription.
  ///
  /// In en, this message translates to:
  /// **'Tilt angle at minimum tilt servo output in VTOL mode. Use with Q_TILT_TYPE=2 for vectored yaw; also limits bicopter tilt (Q_TILT_TYPE=3) forward range in VTOL.'**
  String get tiltYawAngleDescription;

  /// No description provided for @transitionTime.
  ///
  /// In en, this message translates to:
  /// **'Transition Time'**
  String get transitionTime;

  /// No description provided for @transitionTimeDescription.
  ///
  /// In en, this message translates to:
  /// **'Time required to transition from fixed-wing mode to rotor mode (or vice versa)'**
  String get transitionTimeDescription;

  /// No description provided for @backTransitionTime.
  ///
  /// In en, this message translates to:
  /// **'Back Transition Time'**
  String get backTransitionTime;

  /// No description provided for @backTransitionTimeDescription.
  ///
  /// In en, this message translates to:
  /// **'Time required to transition back from rotor mode to fixed-wing mode'**
  String get backTransitionTimeDescription;

  /// No description provided for @transitionMaxPitch.
  ///
  /// In en, this message translates to:
  /// **'Transition Max Pitch'**
  String get transitionMaxPitch;

  /// No description provided for @transitionMaxPitchDescription.
  ///
  /// In en, this message translates to:
  /// **'Maximum pitch angle limit during transition'**
  String get transitionMaxPitchDescription;

  /// No description provided for @transitionDeceleration.
  ///
  /// In en, this message translates to:
  /// **'Transition Deceleration'**
  String get transitionDeceleration;

  /// No description provided for @transitionDecelerationDescription.
  ///
  /// In en, this message translates to:
  /// **'Deceleration during transition'**
  String get transitionDecelerationDescription;

  /// No description provided for @multirotorModeSpeed.
  ///
  /// In en, this message translates to:
  /// **'Multirotor Mode Speed'**
  String get multirotorModeSpeed;

  /// No description provided for @multirotorModeSpeedDescription.
  ///
  /// In en, this message translates to:
  /// **'Maximum airspeed when transitioning from fixed-wing mode to multirotor mode'**
  String get multirotorModeSpeedDescription;

  /// No description provided for @fixedWingModeSpeed.
  ///
  /// In en, this message translates to:
  /// **'Fixed Wing Mode Speed'**
  String get fixedWingModeSpeed;

  /// No description provided for @fixedWingModeSpeedDescription.
  ///
  /// In en, this message translates to:
  /// **'Minimum airspeed when transitioning from multirotor mode to fixed-wing mode'**
  String get fixedWingModeSpeedDescription;

  /// No description provided for @fixedWingModeMinAltitude.
  ///
  /// In en, this message translates to:
  /// **'Fixed Wing Mode Min Altitude'**
  String get fixedWingModeMinAltitude;

  /// No description provided for @fixedWingModeMinAltitudeDescription.
  ///
  /// In en, this message translates to:
  /// **'Minimum altitude when transitioning from multirotor mode to fixed-wing mode'**
  String get fixedWingModeMinAltitudeDescription;

  /// No description provided for @verticalForwardAltitude.
  ///
  /// In en, this message translates to:
  /// **'Vertical Forward Altitude'**
  String get verticalForwardAltitude;

  /// No description provided for @verticalForwardAltitudeDescription.
  ///
  /// In en, this message translates to:
  /// **'Altitude in vertical forward flight mode'**
  String get verticalForwardAltitudeDescription;

  /// No description provided for @verticalForwardGain.
  ///
  /// In en, this message translates to:
  /// **'Vertical Forward Gain'**
  String get verticalForwardGain;

  /// No description provided for @verticalForwardGainDescription.
  ///
  /// In en, this message translates to:
  /// **'Gain coefficient for vertical forward flight mode'**
  String get verticalForwardGainDescription;

  /// No description provided for @assistAngle.
  ///
  /// In en, this message translates to:
  /// **'Assist Angle'**
  String get assistAngle;

  /// No description provided for @assistAngleDescription.
  ///
  /// In en, this message translates to:
  /// **'Maximum pitch angle to enable multirotor assist in fixed-wing mode, assist is enabled when exceeding this angle'**
  String get assistAngleDescription;

  /// No description provided for @assistSpeed.
  ///
  /// In en, this message translates to:
  /// **'Assist Speed'**
  String get assistSpeed;

  /// No description provided for @assistSpeedDescription.
  ///
  /// In en, this message translates to:
  /// **'Minimum airspeed threshold to enable VTOL motor assist in fixed-wing mode'**
  String get assistSpeedDescription;

  /// No description provided for @assistAltitude.
  ///
  /// In en, this message translates to:
  /// **'Assist Altitude'**
  String get assistAltitude;

  /// No description provided for @assistAltitudeDescription.
  ///
  /// In en, this message translates to:
  /// **'Altitude threshold to enable multirotor assist'**
  String get assistAltitudeDescription;

  /// No description provided for @assistDelay.
  ///
  /// In en, this message translates to:
  /// **'Assist Delay'**
  String get assistDelay;

  /// No description provided for @assistDelayDescription.
  ///
  /// In en, this message translates to:
  /// **'Delay time before enabling multirotor assist'**
  String get assistDelayDescription;

  /// No description provided for @landSpeed.
  ///
  /// In en, this message translates to:
  /// **'Land Speed'**
  String get landSpeed;

  /// No description provided for @landSpeedDescription.
  ///
  /// In en, this message translates to:
  /// **'Descent speed during vertical landing in VTOL mode'**
  String get landSpeedDescription;

  /// No description provided for @finalLandSpeed.
  ///
  /// In en, this message translates to:
  /// **'Final Land Speed'**
  String get finalLandSpeed;

  /// No description provided for @finalLandSpeedDescription.
  ///
  /// In en, this message translates to:
  /// **'Final descent speed when approaching ground in VTOL mode'**
  String get finalLandSpeedDescription;

  /// No description provided for @finalLandAltitude.
  ///
  /// In en, this message translates to:
  /// **'Final Land Altitude'**
  String get finalLandAltitude;

  /// No description provided for @finalLandAltitudeDescription.
  ///
  /// In en, this message translates to:
  /// **'Altitude at which final landing phase begins'**
  String get finalLandAltitudeDescription;

  /// No description provided for @landAngle.
  ///
  /// In en, this message translates to:
  /// **'Land Angle'**
  String get landAngle;

  /// No description provided for @landAngleDescription.
  ///
  /// In en, this message translates to:
  /// **'Maximum pitch angle during landing in VTOL mode'**
  String get landAngleDescription;

  /// No description provided for @landAltitudeChangeRate.
  ///
  /// In en, this message translates to:
  /// **'Land Altitude Change Rate'**
  String get landAltitudeChangeRate;

  /// No description provided for @landAltitudeChangeRateDescription.
  ///
  /// In en, this message translates to:
  /// **'Altitude change rate during landing'**
  String get landAltitudeChangeRateDescription;

  /// No description provided for @landIceCut.
  ///
  /// In en, this message translates to:
  /// **'Land ICE Cut'**
  String get landIceCut;

  /// No description provided for @landIceCutDescription.
  ///
  /// In en, this message translates to:
  /// **'Whether to cut ICE (internal combustion engine) during landing'**
  String get landIceCutDescription;

  /// No description provided for @idleAfterArm.
  ///
  /// In en, this message translates to:
  /// **'Idle After Arm'**
  String get idleAfterArm;

  /// No description provided for @idleAfterArmDescription.
  ///
  /// In en, this message translates to:
  /// **'MOT_SPIN_ARM / Q_M_SPIN_ARM matches Mission Planner: normalized 0–1 on full throttle span (10% → 0.1, never 10). If the FC shows ~10/15 scale, divide by 100 elsewhere or fix here before save.'**
  String get idleAfterArmDescription;

  /// No description provided for @motorMinSpeed.
  ///
  /// In en, this message translates to:
  /// **'Motor Min Speed'**
  String get motorMinSpeed;

  /// No description provided for @motorMinSpeedDescription.
  ///
  /// In en, this message translates to:
  /// **'MOT_SPIN_MIN / Q_M_SPIN_MIN: 0–1 scale (15% → 0.15). Avoid whole-number percent mistakes.'**
  String get motorMinSpeedDescription;

  /// No description provided for @motorMaxSpeed.
  ///
  /// In en, this message translates to:
  /// **'Motor Max Speed'**
  String get motorMaxSpeed;

  /// No description provided for @motorMaxSpeedDescription.
  ///
  /// In en, this message translates to:
  /// **'MOT_SPIN_MAX / Q_M_SPIN_MAX: 0–1 scale (95% → 0.95). Avoid whole-number entries.'**
  String get motorMaxSpeedDescription;

  /// No description provided for @hoverThrottle.
  ///
  /// In en, this message translates to:
  /// **'Hover Throttle'**
  String get hoverThrottle;

  /// No description provided for @hoverThrottleDescription.
  ///
  /// In en, this message translates to:
  /// **'MOT_THST_HOVER / Q_M_THST_HOVER (0-1).'**
  String get hoverThrottleDescription;

  /// No description provided for @hoverLearnTime.
  ///
  /// In en, this message translates to:
  /// **'Hover throttle learning'**
  String get hoverLearnTime;

  /// No description provided for @hoverLearnTimeDescription.
  ///
  /// In en, this message translates to:
  /// **'0=Disabled, 1=Learn in flight (not saved), 2=Learn and save to Q_M_THST_HOVER'**
  String get hoverLearnTimeDescription;

  /// No description provided for @motorMinPwm.
  ///
  /// In en, this message translates to:
  /// **'Motor Min PWM'**
  String get motorMinPwm;

  /// No description provided for @motorMinPwmDescription.
  ///
  /// In en, this message translates to:
  /// **'Minimum PWM value for motor (typically 1000)'**
  String get motorMinPwmDescription;

  /// No description provided for @motorMaxPwm.
  ///
  /// In en, this message translates to:
  /// **'Motor Max PWM'**
  String get motorMaxPwm;

  /// No description provided for @motorMaxPwmDescription.
  ///
  /// In en, this message translates to:
  /// **'Maximum PWM value for motor (typically 2000)'**
  String get motorMaxPwmDescription;

  /// No description provided for @throttleCurveExpo.
  ///
  /// In en, this message translates to:
  /// **'Throttle Curve'**
  String get throttleCurveExpo;

  /// No description provided for @throttleCurveExpoDescription.
  ///
  /// In en, this message translates to:
  /// **'Throttle curve exponent (0-1), affects mid-range throttle sensitivity'**
  String get throttleCurveExpoDescription;

  /// No description provided for @yawHeadroom.
  ///
  /// In en, this message translates to:
  /// **'Yaw Headroom'**
  String get yawHeadroom;

  /// No description provided for @yawHeadroomDescription.
  ///
  /// In en, this message translates to:
  /// **'Yaw control headroom (deg/s) for sufficient yaw authority'**
  String get yawHeadroomDescription;

  /// No description provided for @rollRateMax.
  ///
  /// In en, this message translates to:
  /// **'Roll Rate Max'**
  String get rollRateMax;

  /// No description provided for @rollRateMaxDescription.
  ///
  /// In en, this message translates to:
  /// **'Maximum roll rate (deg/s)'**
  String get rollRateMaxDescription;

  /// No description provided for @pitchRateMax.
  ///
  /// In en, this message translates to:
  /// **'Pitch Rate Max'**
  String get pitchRateMax;

  /// No description provided for @pitchRateMaxDescription.
  ///
  /// In en, this message translates to:
  /// **'Maximum pitch rate (deg/s)'**
  String get pitchRateMaxDescription;

  /// No description provided for @yawRateMax.
  ///
  /// In en, this message translates to:
  /// **'Yaw Rate Max'**
  String get yawRateMax;

  /// No description provided for @yawRateMaxDescription.
  ///
  /// In en, this message translates to:
  /// **'Maximum yaw rate (deg/s)'**
  String get yawRateMaxDescription;

  /// No description provided for @motorPwmType.
  ///
  /// In en, this message translates to:
  /// **'Motor PWM Type'**
  String get motorPwmType;

  /// No description provided for @motorPwmTypeDescription.
  ///
  /// In en, this message translates to:
  /// **'Motor PWM signal type (e.g., DSHOT, PWM, etc.)'**
  String get motorPwmTypeDescription;

  /// No description provided for @multirotorModeMaxAngle.
  ///
  /// In en, this message translates to:
  /// **'Multirotor Mode Max Angle'**
  String get multirotorModeMaxAngle;

  /// No description provided for @multirotorModeMaxAngleDescription.
  ///
  /// In en, this message translates to:
  /// **'Maximum tilt angle in multirotor mode (value×100=actual angle)'**
  String get multirotorModeMaxAngleDescription;

  /// No description provided for @multirotorModeMaxPitch.
  ///
  /// In en, this message translates to:
  /// **'Multirotor Mode Max Pitch'**
  String get multirotorModeMaxPitch;

  /// No description provided for @multirotorModeMaxPitchDescription.
  ///
  /// In en, this message translates to:
  /// **'Maximum pitch angle in multirotor mode'**
  String get multirotorModeMaxPitchDescription;

  /// No description provided for @multirotorModeAngle.
  ///
  /// In en, this message translates to:
  /// **'Multirotor Mode Angle'**
  String get multirotorModeAngle;

  /// No description provided for @multirotorModeAngleDescription.
  ///
  /// In en, this message translates to:
  /// **'Maximum pitch angle when transitioning from fixed-wing mode to multirotor mode'**
  String get multirotorModeAngleDescription;

  /// No description provided for @loiterSpeedDescription.
  ///
  /// In en, this message translates to:
  /// **'Horizontal movement speed during hover in VTOL mode'**
  String get loiterSpeedDescription;

  /// No description provided for @loiterRadiusVtol.
  ///
  /// In en, this message translates to:
  /// **'Loiter Radius'**
  String get loiterRadiusVtol;

  /// No description provided for @loiterRadiusVtolDescription.
  ///
  /// In en, this message translates to:
  /// **'Loiter radius during hover in VTOL mode'**
  String get loiterRadiusVtolDescription;

  /// No description provided for @loiterMaxAcceleration.
  ///
  /// In en, this message translates to:
  /// **'Loiter Max Acceleration'**
  String get loiterMaxAcceleration;

  /// No description provided for @loiterMaxAccelerationDescription.
  ///
  /// In en, this message translates to:
  /// **'Maximum acceleration in loiter mode'**
  String get loiterMaxAccelerationDescription;

  /// No description provided for @loiterMaxAngle.
  ///
  /// In en, this message translates to:
  /// **'Loiter Max Angle'**
  String get loiterMaxAngle;

  /// No description provided for @loiterMaxAngleDescription.
  ///
  /// In en, this message translates to:
  /// **'Maximum tilt angle in loiter mode'**
  String get loiterMaxAngleDescription;

  /// No description provided for @loiterBrakeAcceleration.
  ///
  /// In en, this message translates to:
  /// **'Loiter Brake Acceleration'**
  String get loiterBrakeAcceleration;

  /// No description provided for @loiterBrakeAccelerationDescription.
  ///
  /// In en, this message translates to:
  /// **'Acceleration during loiter braking'**
  String get loiterBrakeAccelerationDescription;

  /// No description provided for @loiterBrakeDelay.
  ///
  /// In en, this message translates to:
  /// **'Loiter Brake Delay'**
  String get loiterBrakeDelay;

  /// No description provided for @loiterBrakeDelayDescription.
  ///
  /// In en, this message translates to:
  /// **'Delay time before loiter braking'**
  String get loiterBrakeDelayDescription;

  /// No description provided for @loiterBrakeJerk.
  ///
  /// In en, this message translates to:
  /// **'Loiter Brake Jerk'**
  String get loiterBrakeJerk;

  /// No description provided for @loiterBrakeJerkDescription.
  ///
  /// In en, this message translates to:
  /// **'Jerk during loiter braking'**
  String get loiterBrakeJerkDescription;

  /// No description provided for @loiterMinAltitude.
  ///
  /// In en, this message translates to:
  /// **'Loiter Min Altitude'**
  String get loiterMinAltitude;

  /// No description provided for @loiterMinAltitudeDescription.
  ///
  /// In en, this message translates to:
  /// **'Minimum altitude in loiter mode'**
  String get loiterMinAltitudeDescription;

  /// No description provided for @loiterMaxAltitude.
  ///
  /// In en, this message translates to:
  /// **'Loiter Max Altitude'**
  String get loiterMaxAltitude;

  /// No description provided for @loiterMaxAltitudeDescription.
  ///
  /// In en, this message translates to:
  /// **'Maximum allowed hover altitude in VTOL mode'**
  String get loiterMaxAltitudeDescription;

  /// No description provided for @rtlAltitudeVtol.
  ///
  /// In en, this message translates to:
  /// **'RTL Altitude'**
  String get rtlAltitudeVtol;

  /// No description provided for @rtlAltitudeVtolDescription.
  ///
  /// In en, this message translates to:
  /// **'Safe altitude to climb to during RTL in VTOL mode'**
  String get rtlAltitudeVtolDescription;

  /// No description provided for @rtlMinAltitude.
  ///
  /// In en, this message translates to:
  /// **'RTL Min Altitude'**
  String get rtlMinAltitude;

  /// No description provided for @rtlMinAltitudeDescription.
  ///
  /// In en, this message translates to:
  /// **'Minimum altitude limit in RTL mode'**
  String get rtlMinAltitudeDescription;

  /// No description provided for @rtlSpeed.
  ///
  /// In en, this message translates to:
  /// **'RTL Speed'**
  String get rtlSpeed;

  /// No description provided for @rtlSpeedDescription.
  ///
  /// In en, this message translates to:
  /// **'Target airspeed in RTL mode'**
  String get rtlSpeedDescription;

  /// No description provided for @rtlMode.
  ///
  /// In en, this message translates to:
  /// **'RTL Mode'**
  String get rtlMode;

  /// No description provided for @rtlModeDescription.
  ///
  /// In en, this message translates to:
  /// **'Q_RTL_MODE (ArduPilot): 0=Disabled, 1=Enabled (switch to QRTL within RTL_RADIUS), 2=VTOL approach, 3=QRTL Always'**
  String get rtlModeDescription;

  /// No description provided for @maxVerticalVelocity.
  ///
  /// In en, this message translates to:
  /// **'Max Vertical Velocity'**
  String get maxVerticalVelocity;

  /// No description provided for @maxVerticalVelocityDescription.
  ///
  /// In en, this message translates to:
  /// **'Maximum allowed climb/descent speed in VTOL mode'**
  String get maxVerticalVelocityDescription;

  /// No description provided for @maxZAxisAcceleration.
  ///
  /// In en, this message translates to:
  /// **'Max Z-Axis Acceleration'**
  String get maxZAxisAcceleration;

  /// No description provided for @maxZAxisAccelerationDescription.
  ///
  /// In en, this message translates to:
  /// **'Maximum allowed vertical acceleration in VTOL mode'**
  String get maxZAxisAccelerationDescription;

  /// No description provided for @waypointSpeedDescription.
  ///
  /// In en, this message translates to:
  /// **'Horizontal movement speed in waypoint navigation mode'**
  String get waypointSpeedDescription;

  /// No description provided for @waypointSpeedUp.
  ///
  /// In en, this message translates to:
  /// **'Waypoint Speed Up'**
  String get waypointSpeedUp;

  /// No description provided for @waypointSpeedUpDescription.
  ///
  /// In en, this message translates to:
  /// **'Climb speed in waypoint navigation mode'**
  String get waypointSpeedUpDescription;

  /// No description provided for @waypointSpeedDown.
  ///
  /// In en, this message translates to:
  /// **'Waypoint Speed Down'**
  String get waypointSpeedDown;

  /// No description provided for @waypointSpeedDownDescription.
  ///
  /// In en, this message translates to:
  /// **'Descent speed in waypoint navigation mode'**
  String get waypointSpeedDownDescription;

  /// No description provided for @waypointRadius.
  ///
  /// In en, this message translates to:
  /// **'Waypoint Radius'**
  String get waypointRadius;

  /// No description provided for @waypointRadiusDescription.
  ///
  /// In en, this message translates to:
  /// **'Radius to reach waypoint in waypoint navigation (different from loiter radius)'**
  String get waypointRadiusDescription;

  /// No description provided for @waypointAcceleration.
  ///
  /// In en, this message translates to:
  /// **'Waypoint Acceleration'**
  String get waypointAcceleration;

  /// No description provided for @waypointAccelerationDescription.
  ///
  /// In en, this message translates to:
  /// **'Horizontal acceleration in waypoint navigation'**
  String get waypointAccelerationDescription;

  /// No description provided for @waypointZAxisAcceleration.
  ///
  /// In en, this message translates to:
  /// **'Waypoint Z-Axis Acceleration'**
  String get waypointZAxisAcceleration;

  /// No description provided for @waypointZAxisAccelerationDescription.
  ///
  /// In en, this message translates to:
  /// **'Vertical acceleration in waypoint navigation'**
  String get waypointZAxisAccelerationDescription;

  /// No description provided for @waypointJerk.
  ///
  /// In en, this message translates to:
  /// **'Waypoint Jerk'**
  String get waypointJerk;

  /// No description provided for @waypointJerkDescription.
  ///
  /// In en, this message translates to:
  /// **'Jerk in waypoint navigation'**
  String get waypointJerkDescription;

  /// No description provided for @waypointTerrainMargin.
  ///
  /// In en, this message translates to:
  /// **'Waypoint Terrain Margin'**
  String get waypointTerrainMargin;

  /// No description provided for @waypointTerrainMarginDescription.
  ///
  /// In en, this message translates to:
  /// **'Safety margin from terrain in waypoint navigation'**
  String get waypointTerrainMarginDescription;

  /// No description provided for @degreesTimes100.
  ///
  /// In en, this message translates to:
  /// **'deg×100'**
  String get degreesTimes100;

  /// No description provided for @cmPerS.
  ///
  /// In en, this message translates to:
  /// **'cm/s'**
  String get cmPerS;

  /// No description provided for @currentWingspan.
  ///
  /// In en, this message translates to:
  /// **'Current Wingspan: {wingspan}'**
  String currentWingspan(String wingspan);

  /// No description provided for @tecsControl.
  ///
  /// In en, this message translates to:
  /// **'TECS Control (Energy Management System)'**
  String get tecsControl;

  /// No description provided for @tecsTimeConstant.
  ///
  /// In en, this message translates to:
  /// **'TECS Time Constant'**
  String get tecsTimeConstant;

  /// No description provided for @tecsTimeConstantDescription.
  ///
  /// In en, this message translates to:
  /// **'Time constant of the total energy control system'**
  String get tecsTimeConstantDescription;

  /// No description provided for @speedWeight.
  ///
  /// In en, this message translates to:
  /// **'Speed Weight'**
  String get speedWeight;

  /// No description provided for @speedWeightDescription.
  ///
  /// In en, this message translates to:
  /// **'Weight ratio between speed and altitude in TECS controller'**
  String get speedWeightDescription;

  /// No description provided for @maxPitchAngle.
  ///
  /// In en, this message translates to:
  /// **'Max Pitch Angle'**
  String get maxPitchAngle;

  /// No description provided for @maxPitchAngleDescription.
  ///
  /// In en, this message translates to:
  /// **'Maximum pitch angle allowed for the aircraft'**
  String get maxPitchAngleDescription;

  /// No description provided for @minPitchAngle.
  ///
  /// In en, this message translates to:
  /// **'Min Pitch Angle'**
  String get minPitchAngle;

  /// No description provided for @minPitchAngleDescription.
  ///
  /// In en, this message translates to:
  /// **'Minimum pitch angle allowed for the aircraft'**
  String get minPitchAngleDescription;

  /// No description provided for @maxClimbRate.
  ///
  /// In en, this message translates to:
  /// **'Max Climb Rate'**
  String get maxClimbRate;

  /// No description provided for @maxClimbRateDescription.
  ///
  /// In en, this message translates to:
  /// **'Maximum climb speed allowed by TECS'**
  String get maxClimbRateDescription;

  /// No description provided for @maxDescentRate.
  ///
  /// In en, this message translates to:
  /// **'Max Descent Rate'**
  String get maxDescentRate;

  /// No description provided for @maxDescentRateDescription.
  ///
  /// In en, this message translates to:
  /// **'Maximum descent speed allowed by TECS'**
  String get maxDescentRateDescription;

  /// No description provided for @altitudeControlFrequency.
  ///
  /// In en, this message translates to:
  /// **'Altitude Control Frequency'**
  String get altitudeControlFrequency;

  /// No description provided for @altitudeControlFrequencyDescription.
  ///
  /// In en, this message translates to:
  /// **'Frequency of TECS altitude controller'**
  String get altitudeControlFrequencyDescription;

  /// No description provided for @navL1Damping.
  ///
  /// In en, this message translates to:
  /// **'L1 Damping Coefficient'**
  String get navL1Damping;

  /// No description provided for @navL1DampingDescription.
  ///
  /// In en, this message translates to:
  /// **'Damping coefficient of L1 navigation controller'**
  String get navL1DampingDescription;

  /// No description provided for @crossTrackIntegral.
  ///
  /// In en, this message translates to:
  /// **'Cross Track Integral'**
  String get crossTrackIntegral;

  /// No description provided for @crossTrackIntegralDescription.
  ///
  /// In en, this message translates to:
  /// **'Integral gain for L1 navigation cross track'**
  String get crossTrackIntegralDescription;

  /// No description provided for @maxRollAngle.
  ///
  /// In en, this message translates to:
  /// **'Max Roll Angle'**
  String get maxRollAngle;

  /// No description provided for @maxRollAngleDescription.
  ///
  /// In en, this message translates to:
  /// **'Maximum roll angle allowed for the aircraft'**
  String get maxRollAngleDescription;

  /// No description provided for @angleMax.
  ///
  /// In en, this message translates to:
  /// **'Stabilize Mode Max Angle'**
  String get angleMax;

  /// No description provided for @angleMaxDescription.
  ///
  /// In en, this message translates to:
  /// **'Maximum tilt angle allowed in stabilize mode'**
  String get angleMaxDescription;

  /// No description provided for @pitchRateP.
  ///
  /// In en, this message translates to:
  /// **'Pitch Rate P'**
  String get pitchRateP;

  /// No description provided for @pitchRatePDescription.
  ///
  /// In en, this message translates to:
  /// **'P gain for pitch angle rate control'**
  String get pitchRatePDescription;

  /// No description provided for @pitchRateI.
  ///
  /// In en, this message translates to:
  /// **'Pitch Rate I'**
  String get pitchRateI;

  /// No description provided for @pitchRateIDescription.
  ///
  /// In en, this message translates to:
  /// **'I gain for pitch angle rate control'**
  String get pitchRateIDescription;

  /// No description provided for @pitchRateD.
  ///
  /// In en, this message translates to:
  /// **'Pitch Rate D'**
  String get pitchRateD;

  /// No description provided for @pitchRateDDescription.
  ///
  /// In en, this message translates to:
  /// **'D gain for pitch angle rate control'**
  String get pitchRateDDescription;

  /// No description provided for @pitchRateFF.
  ///
  /// In en, this message translates to:
  /// **'Pitch Rate FF'**
  String get pitchRateFF;

  /// No description provided for @pitchRateFFDescription.
  ///
  /// In en, this message translates to:
  /// **'Feedforward gain for pitch angle rate control'**
  String get pitchRateFFDescription;

  /// No description provided for @pitchRateIMax.
  ///
  /// In en, this message translates to:
  /// **'Pitch Rate I Max'**
  String get pitchRateIMax;

  /// No description provided for @pitchRateIMaxDescription.
  ///
  /// In en, this message translates to:
  /// **'Integral limit for pitch angle rate control'**
  String get pitchRateIMaxDescription;

  /// No description provided for @rollRateP.
  ///
  /// In en, this message translates to:
  /// **'Roll Rate P'**
  String get rollRateP;

  /// No description provided for @rollRatePDescription.
  ///
  /// In en, this message translates to:
  /// **'P gain for roll angle rate control'**
  String get rollRatePDescription;

  /// No description provided for @rollRateI.
  ///
  /// In en, this message translates to:
  /// **'Roll Rate I'**
  String get rollRateI;

  /// No description provided for @rollRateIDescription.
  ///
  /// In en, this message translates to:
  /// **'I gain for roll angle rate control'**
  String get rollRateIDescription;

  /// No description provided for @rollRateD.
  ///
  /// In en, this message translates to:
  /// **'Roll Rate D'**
  String get rollRateD;

  /// No description provided for @rollRateDDescription.
  ///
  /// In en, this message translates to:
  /// **'D gain for roll angle rate control'**
  String get rollRateDDescription;

  /// No description provided for @rollRateFF.
  ///
  /// In en, this message translates to:
  /// **'Roll Rate FF'**
  String get rollRateFF;

  /// No description provided for @rollRateFFDescription.
  ///
  /// In en, this message translates to:
  /// **'Feedforward gain for roll angle rate control'**
  String get rollRateFFDescription;

  /// No description provided for @rollRateIMax.
  ///
  /// In en, this message translates to:
  /// **'Roll Rate I Max'**
  String get rollRateIMax;

  /// No description provided for @rollRateIMaxDescription.
  ///
  /// In en, this message translates to:
  /// **'Integral limit for roll angle rate control'**
  String get rollRateIMaxDescription;

  /// No description provided for @pitchToServoP.
  ///
  /// In en, this message translates to:
  /// **'Pitch to Servo P'**
  String get pitchToServoP;

  /// No description provided for @pitchToServoPDescription.
  ///
  /// In en, this message translates to:
  /// **'P gain from pitch angle to servo output'**
  String get pitchToServoPDescription;

  /// No description provided for @pitchTimeConstant.
  ///
  /// In en, this message translates to:
  /// **'Pitch Time Constant'**
  String get pitchTimeConstant;

  /// No description provided for @pitchTimeConstantDescription.
  ///
  /// In en, this message translates to:
  /// **'Time constant from pitch angle to servo output'**
  String get pitchTimeConstantDescription;

  /// No description provided for @pitchMaxRiseRate.
  ///
  /// In en, this message translates to:
  /// **'Pitch Max Rise Rate'**
  String get pitchMaxRiseRate;

  /// No description provided for @pitchMaxRiseRateDescription.
  ///
  /// In en, this message translates to:
  /// **'Maximum rise rate of pitch servo'**
  String get pitchMaxRiseRateDescription;

  /// No description provided for @pitchMaxDescentRate.
  ///
  /// In en, this message translates to:
  /// **'Pitch Max Descent Rate'**
  String get pitchMaxDescentRate;

  /// No description provided for @pitchMaxDescentRateDescription.
  ///
  /// In en, this message translates to:
  /// **'Maximum descent rate of pitch servo'**
  String get pitchMaxDescentRateDescription;

  /// No description provided for @rollToServoP.
  ///
  /// In en, this message translates to:
  /// **'Roll to Servo P'**
  String get rollToServoP;

  /// No description provided for @rollToServoPDescription.
  ///
  /// In en, this message translates to:
  /// **'P gain from roll angle to servo output'**
  String get rollToServoPDescription;

  /// No description provided for @rollTimeConstant.
  ///
  /// In en, this message translates to:
  /// **'Roll Time Constant'**
  String get rollTimeConstant;

  /// No description provided for @rollTimeConstantDescription.
  ///
  /// In en, this message translates to:
  /// **'Time constant from roll angle to servo output'**
  String get rollTimeConstantDescription;

  /// No description provided for @rollMaxRate.
  ///
  /// In en, this message translates to:
  /// **'Roll Max Rate'**
  String get rollMaxRate;

  /// No description provided for @rollMaxRateDescription.
  ///
  /// In en, this message translates to:
  /// **'Maximum rate of roll servo'**
  String get rollMaxRateDescription;

  /// No description provided for @yawRollCoordination.
  ///
  /// In en, this message translates to:
  /// **'Yaw Roll Coordination'**
  String get yawRollCoordination;

  /// No description provided for @yawRollCoordinationDescription.
  ///
  /// In en, this message translates to:
  /// **'Roll coordination ratio in yaw control'**
  String get yawRollCoordinationDescription;

  /// No description provided for @yawIntegral.
  ///
  /// In en, this message translates to:
  /// **'Yaw Integral'**
  String get yawIntegral;

  /// No description provided for @yawIntegralDescription.
  ///
  /// In en, this message translates to:
  /// **'Integral gain for yaw control'**
  String get yawIntegralDescription;

  /// No description provided for @yawDamping.
  ///
  /// In en, this message translates to:
  /// **'Yaw Damping'**
  String get yawDamping;

  /// No description provided for @yawDampingDescription.
  ///
  /// In en, this message translates to:
  /// **'Damping coefficient for yaw control'**
  String get yawDampingDescription;

  /// No description provided for @yawIMax.
  ///
  /// In en, this message translates to:
  /// **'Yaw I Max'**
  String get yawIMax;

  /// No description provided for @yawIMaxDescription.
  ///
  /// In en, this message translates to:
  /// **'Integral limit for yaw control'**
  String get yawIMaxDescription;

  /// No description provided for @pidRateControl.
  ///
  /// In en, this message translates to:
  /// **'PID Rate Control (Pitch and Roll Rate PID)'**
  String get pidRateControl;

  /// No description provided for @currentFrameType.
  ///
  /// In en, this message translates to:
  /// **'Current Frame Type: {type}'**
  String currentFrameType(String type);

  /// No description provided for @frameTypeNotSet.
  ///
  /// In en, this message translates to:
  /// **'Frame Type Not Set'**
  String get frameTypeNotSet;

  /// No description provided for @unknownFrameType.
  ///
  /// In en, this message translates to:
  /// **'Unknown ({value})'**
  String unknownFrameType(int value);

  /// No description provided for @inferredSize.
  ///
  /// In en, this message translates to:
  /// **'Inferred Size: {label} ({range})'**
  String inferredSize(String label, String range);

  /// No description provided for @sizeCategory.
  ///
  /// In en, this message translates to:
  /// **'Size Category'**
  String get sizeCategory;

  /// No description provided for @configurePresetParameters.
  ///
  /// In en, this message translates to:
  /// **'Configure Preset Parameters'**
  String get configurePresetParameters;

  /// No description provided for @recommended.
  ///
  /// In en, this message translates to:
  /// **'Recommended: {value}'**
  String recommended(String value);

  /// No description provided for @autoDetecting.
  ///
  /// In en, this message translates to:
  /// **'Auto Detecting...'**
  String get autoDetecting;

  /// No description provided for @pleaseSelectFlightControllerModel.
  ///
  /// In en, this message translates to:
  /// **'Please select flight controller model first'**
  String get pleaseSelectFlightControllerModel;

  /// No description provided for @flightControllerManualNotAvailable.
  ///
  /// In en, this message translates to:
  /// **'Flight controller manual not available for this model'**
  String get flightControllerManualNotAvailable;

  /// No description provided for @redetect.
  ///
  /// In en, this message translates to:
  /// **'Redetect'**
  String get redetect;

  /// No description provided for @missionSimHudTitle.
  ///
  /// In en, this message translates to:
  /// **'Mission Sim'**
  String get missionSimHudTitle;

  /// No description provided for @missionSimStatePaused.
  ///
  /// In en, this message translates to:
  /// **'Paused'**
  String get missionSimStatePaused;

  /// No description provided for @missionSimStateRunning.
  ///
  /// In en, this message translates to:
  /// **'Running'**
  String get missionSimStateRunning;

  /// No description provided for @missionSimHudWp.
  ///
  /// In en, this message translates to:
  /// **'WP'**
  String get missionSimHudWp;

  /// No description provided for @missionSimHudGs.
  ///
  /// In en, this message translates to:
  /// **'GS'**
  String get missionSimHudGs;

  /// No description provided for @missionSimHudAlt.
  ///
  /// In en, this message translates to:
  /// **'Alt'**
  String get missionSimHudAlt;

  /// No description provided for @missionSimHudTime.
  ///
  /// In en, this message translates to:
  /// **'Time'**
  String get missionSimHudTime;

  /// No description provided for @missionSimHudProgress.
  ///
  /// In en, this message translates to:
  /// **'Progress'**
  String get missionSimHudProgress;

  /// No description provided for @missionSimPreviewNote.
  ///
  /// In en, this message translates to:
  /// **'Preview'**
  String get missionSimPreviewNote;

  /// No description provided for @missionSimCompletedHint.
  ///
  /// In en, this message translates to:
  /// **'Simulation completed'**
  String get missionSimCompletedHint;

  /// No description provided for @missionSimNoPath.
  ///
  /// In en, this message translates to:
  /// **'No path'**
  String get missionSimNoPath;

  /// No description provided for @missionSimFlightTitle.
  ///
  /// In en, this message translates to:
  /// **'Flight Sim'**
  String get missionSimFlightTitle;

  /// No description provided for @missionSimVehicle.
  ///
  /// In en, this message translates to:
  /// **'Vehicle'**
  String get missionSimVehicle;

  /// No description provided for @missionSimVehicleMultirotor.
  ///
  /// In en, this message translates to:
  /// **'Multirotor'**
  String get missionSimVehicleMultirotor;

  /// No description provided for @missionSimVehicleFixedWing.
  ///
  /// In en, this message translates to:
  /// **'Fixed-wing'**
  String get missionSimVehicleFixedWing;

  /// No description provided for @missionSimVehicleVtol.
  ///
  /// In en, this message translates to:
  /// **'VTOL'**
  String get missionSimVehicleVtol;

  /// No description provided for @missionSimSpeedMultiplier.
  ///
  /// In en, this message translates to:
  /// **'{multiplier}x speed'**
  String missionSimSpeedMultiplier(Object multiplier);

  /// No description provided for @missionSimResume.
  ///
  /// In en, this message translates to:
  /// **'Resume'**
  String get missionSimResume;

  /// No description provided for @missionSimPause.
  ///
  /// In en, this message translates to:
  /// **'Pause'**
  String get missionSimPause;

  /// No description provided for @missionSimFollowMap.
  ///
  /// In en, this message translates to:
  /// **'Follow map'**
  String get missionSimFollowMap;

  /// No description provided for @missionSimStart.
  ///
  /// In en, this message translates to:
  /// **'Start sim'**
  String get missionSimStart;

  /// No description provided for @missionSimStop.
  ///
  /// In en, this message translates to:
  /// **'Stop'**
  String get missionSimStop;

  /// No description provided for @missionSimReset.
  ///
  /// In en, this message translates to:
  /// **'Reset'**
  String get missionSimReset;

  /// No description provided for @missionInsertTakeoffLoiter.
  ///
  /// In en, this message translates to:
  /// **'Insert takeoff loiter'**
  String get missionInsertTakeoffLoiter;

  /// No description provided for @missionInsertLandingLoiter.
  ///
  /// In en, this message translates to:
  /// **'Insert landing loiter'**
  String get missionInsertLandingLoiter;

  /// No description provided for @missionInsertFixedWingLandingPattern.
  ///
  /// In en, this message translates to:
  /// **'Insert fixed-wing landing'**
  String get missionInsertFixedWingLandingPattern;

  /// No description provided for @missionSimToolbar.
  ///
  /// In en, this message translates to:
  /// **'Sim toolbar'**
  String get missionSimToolbar;

  /// No description provided for @missionLoiterTemplateInserted.
  ///
  /// In en, this message translates to:
  /// **'Inserted {template}'**
  String missionLoiterTemplateInserted(Object template);

  /// No description provided for @missionFixedWingLandingDistanceTooSmall.
  ///
  /// In en, this message translates to:
  /// **'Landing distance is too small'**
  String get missionFixedWingLandingDistanceTooSmall;

  /// No description provided for @missionFixedWingLandingInvalidOptionalAlt.
  ///
  /// In en, this message translates to:
  /// **'Invalid optional altitude value'**
  String get missionFixedWingLandingInvalidOptionalAlt;

  /// No description provided for @missionFixedWingLandingPatternSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Configure fixed-wing landing pattern'**
  String get missionFixedWingLandingPatternSubtitle;

  /// No description provided for @missionLatitudeShort.
  ///
  /// In en, this message translates to:
  /// **'Lat'**
  String get missionLatitudeShort;

  /// No description provided for @missionLongitudeShort.
  ///
  /// In en, this message translates to:
  /// **'Lon'**
  String get missionLongitudeShort;

  /// No description provided for @missionFixedWingLandingFinalApproachBearing.
  ///
  /// In en, this message translates to:
  /// **'Final approach bearing (deg)'**
  String get missionFixedWingLandingFinalApproachBearing;

  /// No description provided for @missionFixedWingLandingDistLandToApproach.
  ///
  /// In en, this message translates to:
  /// **'Land point to approach distance (m)'**
  String get missionFixedWingLandingDistLandToApproach;

  /// No description provided for @missionFixedWingLandingDistApproachToPreApproach.
  ///
  /// In en, this message translates to:
  /// **'Approach to pre-approach distance (m)'**
  String get missionFixedWingLandingDistApproachToPreApproach;

  /// No description provided for @missionFixedWingLandingCollinearHint.
  ///
  /// In en, this message translates to:
  /// **'Land point / approach / pre-approach should be approximately collinear'**
  String get missionFixedWingLandingCollinearHint;

  /// No description provided for @missionLandingLoiterAltLabel.
  ///
  /// In en, this message translates to:
  /// **'Landing loiter altitude (m)'**
  String get missionLandingLoiterAltLabel;

  /// No description provided for @missionLoiterRadiusLabel.
  ///
  /// In en, this message translates to:
  /// **'Loiter radius (m)'**
  String get missionLoiterRadiusLabel;

  /// No description provided for @missionLoiterClockwise.
  ///
  /// In en, this message translates to:
  /// **'Clockwise'**
  String get missionLoiterClockwise;

  /// No description provided for @missionFixedWingLandingHeadingToNext.
  ///
  /// In en, this message translates to:
  /// **'Heading to next waypoint (deg)'**
  String get missionFixedWingLandingHeadingToNext;

  /// No description provided for @missionFixedWingLandingXtrackLabel.
  ///
  /// In en, this message translates to:
  /// **'Cross-track limit (m)'**
  String get missionFixedWingLandingXtrackLabel;

  /// No description provided for @missionFixedWingLandingPreLoiterTitle.
  ///
  /// In en, this message translates to:
  /// **'Pre-landing loiter'**
  String get missionFixedWingLandingPreLoiterTitle;

  /// No description provided for @missionFixedWingLandingPreLoiterSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Optional loiter before final approach'**
  String get missionFixedWingLandingPreLoiterSubtitle;

  /// No description provided for @missionFixedWingLandingPreLoiterDistance.
  ///
  /// In en, this message translates to:
  /// **'Pre-loiter offset distance (m)'**
  String get missionFixedWingLandingPreLoiterDistance;

  /// No description provided for @missionFixedWingLandingPreLoiterTurns.
  ///
  /// In en, this message translates to:
  /// **'Pre-loiter turns'**
  String get missionFixedWingLandingPreLoiterTurns;

  /// No description provided for @missionFixedWingLandingPreLoiterAltOptional.
  ///
  /// In en, this message translates to:
  /// **'Pre-loiter altitude (optional, m)'**
  String get missionFixedWingLandingPreLoiterAltOptional;

  /// No description provided for @missionLandAbortAltLabel.
  ///
  /// In en, this message translates to:
  /// **'Abort altitude (m)'**
  String get missionLandAbortAltLabel;

  /// No description provided for @missionTakeoffLoiterSheetTitle.
  ///
  /// In en, this message translates to:
  /// **'Takeoff loiter settings'**
  String get missionTakeoffLoiterSheetTitle;

  /// No description provided for @missionLandingLoiterSheetTitle.
  ///
  /// In en, this message translates to:
  /// **'Landing loiter settings'**
  String get missionLandingLoiterSheetTitle;

  /// No description provided for @missionTakeoffLoiterSheetSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Configure optional loiter after takeoff'**
  String get missionTakeoffLoiterSheetSubtitle;

  /// No description provided for @missionLandingLoiterSheetSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Configure loiter and abort options before landing'**
  String get missionLandingLoiterSheetSubtitle;

  /// No description provided for @missionTakeoffClimbAltLabel.
  ///
  /// In en, this message translates to:
  /// **'Takeoff climb altitude (m)'**
  String get missionTakeoffClimbAltLabel;

  /// No description provided for @missionTakeoffLoiterAltLabel.
  ///
  /// In en, this message translates to:
  /// **'Takeoff loiter altitude (m)'**
  String get missionTakeoffLoiterAltLabel;

  /// No description provided for @missionTakeoffLoiterNorthOffsetLabel.
  ///
  /// In en, this message translates to:
  /// **'Takeoff loiter north offset (m)'**
  String get missionTakeoffLoiterNorthOffsetLabel;

  /// No description provided for @missionOptionalWgs84Title.
  ///
  /// In en, this message translates to:
  /// **'Optional WGS84 coordinates'**
  String get missionOptionalWgs84Title;

  /// No description provided for @missionLandingLoiterSouthOffsetLabel.
  ///
  /// In en, this message translates to:
  /// **'Landing loiter south offset (m)'**
  String get missionLandingLoiterSouthOffsetLabel;

  /// No description provided for @frameClass.
  ///
  /// In en, this message translates to:
  /// **'Frame Class'**
  String get frameClass;

  /// No description provided for @currentValueInvalid.
  ///
  /// In en, this message translates to:
  /// **'Current Value: {value} (Invalid)'**
  String currentValueInvalid(String value);

  /// No description provided for @pleaseSelect.
  ///
  /// In en, this message translates to:
  /// **'Please Select'**
  String get pleaseSelect;

  /// No description provided for @descriptionLabel.
  ///
  /// In en, this message translates to:
  /// **'Description'**
  String get descriptionLabel;

  /// No description provided for @pendingSupport.
  ///
  /// In en, this message translates to:
  /// **'Pending Support'**
  String get pendingSupport;

  /// No description provided for @frameTypeSettingDescription.
  ///
  /// In en, this message translates to:
  /// **'Frame type settings will affect flight controller control parameters and flight characteristics. Please select according to the actual frame type used.'**
  String get frameTypeSettingDescription;

  /// No description provided for @singleEngineTail.
  ///
  /// In en, this message translates to:
  /// **'Single Engine Tail'**
  String get singleEngineTail;

  /// No description provided for @singleEngineVTail.
  ///
  /// In en, this message translates to:
  /// **'Single Engine V-Tail'**
  String get singleEngineVTail;

  /// No description provided for @singleEngineFlyingWing.
  ///
  /// In en, this message translates to:
  /// **'Single Engine Flying Wing'**
  String get singleEngineFlyingWing;

  /// No description provided for @dualEngineTail.
  ///
  /// In en, this message translates to:
  /// **'Dual Engine Tail'**
  String get dualEngineTail;

  /// No description provided for @dualEngineVTail.
  ///
  /// In en, this message translates to:
  /// **'Dual Engine V-Tail'**
  String get dualEngineVTail;

  /// No description provided for @twoAxisTilt.
  ///
  /// In en, this message translates to:
  /// **'Two-Axis Tilt'**
  String get twoAxisTilt;

  /// No description provided for @singleEngineFixedWing.
  ///
  /// In en, this message translates to:
  /// **'Single Engine Fixed Wing'**
  String get singleEngineFixedWing;

  /// No description provided for @dualEngineFixedWing.
  ///
  /// In en, this message translates to:
  /// **'Dual Engine Fixed Wing'**
  String get dualEngineFixedWing;

  /// No description provided for @vtolFixedWing.
  ///
  /// In en, this message translates to:
  /// **'VTOL Fixed Wing'**
  String get vtolFixedWing;

  /// No description provided for @singleEngineTailDescription.
  ///
  /// In en, this message translates to:
  /// **'Single Engine Tail Fixed Wing:\n\nInterface Description:\n- Main Wing: 2 servos (aileron control)\n- Tail: 2 servos (elevator and rudder)\n- Engine: 1 motor/engine\n- Application: Standard fixed-wing aircraft, suitable for beginners'**
  String get singleEngineTailDescription;

  /// No description provided for @singleEngineVTailDescription.
  ///
  /// In en, this message translates to:
  /// **'Single Engine V-Tail Fixed Wing:\n\nInterface Description:\n- Main Wing: 2 servos (aileron control)\n- V-Tail: 2 servos (mixed elevator and rudder control)\n- Engine: 1 motor/engine\n- Application: V-tail design, simple structure'**
  String get singleEngineVTailDescription;

  /// No description provided for @singleEngineFlyingWingDescription.
  ///
  /// In en, this message translates to:
  /// **'Single Engine Flying Wing Fixed Wing:\n\nInterface Description:\n- Flying Wing: 2-4 servos (elevon mixed control)\n- Engine: 1 motor/engine\n- Application: Tailless design, low drag, suitable for high-speed flight'**
  String get singleEngineFlyingWingDescription;

  /// No description provided for @dualEngineTailDescription.
  ///
  /// In en, this message translates to:
  /// **'Dual Engine Tail Fixed Wing:\n\nInterface Description:\n- Main Wing: 2 servos (aileron control)\n- Tail: 2 servos (elevator and rudder)\n- Engines: 2 motors/engines (one on each side)\n- Application: Twin-engine design, more thrust, suitable for large fixed-wing'**
  String get dualEngineTailDescription;

  /// No description provided for @dualEngineVTailDescription.
  ///
  /// In en, this message translates to:
  /// **'Dual Engine V-Tail Fixed Wing:\n\nInterface Description:\n- Main Wing: 2 servos (aileron control)\n- V-Tail: 2 servos (mixed elevator and rudder control)\n- Engines: 2 motors/engines (one on each side)\n- Application: Twin-engine V-tail design, combining twin-engine thrust and V-tail advantages'**
  String get dualEngineVTailDescription;

  /// No description provided for @twoAxisTiltDescription.
  ///
  /// In en, this message translates to:
  /// **'Two-Axis Tilt Fixed Wing:\n\nInterface Description:\n- Tilt Rotors: 2 tiltable motors (on both sides of wing)\n- Main Wing: 2 servos (aileron control)\n- Application: Simplified tilt design, vertical takeoff and landing + fixed-wing flight'**
  String get twoAxisTiltDescription;

  /// No description provided for @detectedVtolMode.
  ///
  /// In en, this message translates to:
  /// **'VTOL Mode Detected'**
  String get detectedVtolMode;

  /// No description provided for @fcInVtolMode.
  ///
  /// In en, this message translates to:
  /// **'Flight controller is currently in VTOL mode (Q_ENABLE = 1).\n\nTo set {frameType} fixed-wing parameters, please follow these steps:\n'**
  String fcInVtolMode(String frameType);

  /// No description provided for @step1DisableQEnable.
  ///
  /// In en, this message translates to:
  /// **'1. Click the button below to set Q_ENABLE = 0'**
  String get step1DisableQEnable;

  /// No description provided for @step2WaitReboot.
  ///
  /// In en, this message translates to:
  /// **'2. Wait for flight controller reboot (about 10-30 seconds)'**
  String get step2WaitReboot;

  /// No description provided for @step3ClickAgain.
  ///
  /// In en, this message translates to:
  /// **'3. After reboot completes, click \"{frameType}\" again to write parameters\n\n'**
  String step3ClickAgain(String frameType);

  /// No description provided for @setQEnableToZero.
  ///
  /// In en, this message translates to:
  /// **'Set Q_ENABLE = 0 now?'**
  String get setQEnableToZero;

  /// No description provided for @settingQEnableFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to set Q_ENABLE: {error}'**
  String settingQEnableFailed(String error);

  /// No description provided for @willSetServoFunctions.
  ///
  /// In en, this message translates to:
  /// **'Will set the following servo functions:\n\n{functions}'**
  String willSetServoFunctions(String functions);

  /// No description provided for @cannotGetConfiguration.
  ///
  /// In en, this message translates to:
  /// **'Cannot get configuration'**
  String get cannotGetConfiguration;

  /// No description provided for @parametersSetSuccessfully.
  ///
  /// In en, this message translates to:
  /// **'{frameType} parameters set successfully!\n\n{summary}'**
  String parametersSetSuccessfully(String frameType, String summary);

  /// No description provided for @parameterSettingFailed.
  ///
  /// In en, this message translates to:
  /// **'Parameter setting failed: {error}'**
  String parameterSettingFailed(String error);

  /// No description provided for @notConnectedCannotSetParameters.
  ///
  /// In en, this message translates to:
  /// **'Not connected, cannot set parameters'**
  String get notConnectedCannotSetParameters;

  /// No description provided for @fcRebootComplete.
  ///
  /// In en, this message translates to:
  /// **'Flight controller reboot complete, automatically loading latest parameters...'**
  String get fcRebootComplete;

  /// No description provided for @rebootTimeout.
  ///
  /// In en, this message translates to:
  /// **'Reboot timeout, please manually check connection status and refresh parameters'**
  String get rebootTimeout;

  /// No description provided for @servoChannelsSet.
  ///
  /// In en, this message translates to:
  /// **'Servo channels set ({success}/{total})'**
  String servoChannelsSet(int success, int total);

  /// No description provided for @flightModePresetSet.
  ///
  /// In en, this message translates to:
  /// **'Flight mode presets set ({count})'**
  String flightModePresetSet(int count);

  /// No description provided for @powerPresetSet.
  ///
  /// In en, this message translates to:
  /// **'Power settings presets set ({count})'**
  String powerPresetSet(int count);

  /// No description provided for @failsafePresetSet.
  ///
  /// In en, this message translates to:
  /// **'Failsafe presets set ({count})'**
  String failsafePresetSet(int count);

  /// No description provided for @servoChannelsSetCount.
  ///
  /// In en, this message translates to:
  /// **'Servo channels set ({count})'**
  String servoChannelsSetCount(int count);

  /// No description provided for @preArmParametersSet.
  ///
  /// In en, this message translates to:
  /// **'PreArm required parameters set ({count}/3)'**
  String preArmParametersSet(int count);

  /// No description provided for @pidPresetSet.
  ///
  /// In en, this message translates to:
  /// **'PID parameter presets set ({count})'**
  String pidPresetSet(int count);

  /// No description provided for @armingPresetSet.
  ///
  /// In en, this message translates to:
  /// **'Arming safety presets set ({count})'**
  String armingPresetSet(int count);

  /// No description provided for @navigationPresetSet.
  ///
  /// In en, this message translates to:
  /// **'Navigation parameter presets set ({count})'**
  String navigationPresetSet(int count);

  /// No description provided for @needToEnableVtol.
  ///
  /// In en, this message translates to:
  /// **'Need to Enable VTOL Function First'**
  String get needToEnableVtol;

  /// No description provided for @qEnableNotSetToOne.
  ///
  /// In en, this message translates to:
  /// **'Detected that Q_ENABLE parameter is not set to 1.\n\n'**
  String get qEnableNotSetToOne;

  /// No description provided for @pleaseFollowSteps.
  ///
  /// In en, this message translates to:
  /// **'Please follow these steps:\n'**
  String get pleaseFollowSteps;

  /// No description provided for @step1SetQEnableToOne.
  ///
  /// In en, this message translates to:
  /// **'1. Set Q_ENABLE to 1'**
  String get step1SetQEnableToOne;

  /// No description provided for @step3ClickAgainVtol.
  ///
  /// In en, this message translates to:
  /// **'3. After reboot completes, click \"{frameType}\" again to write parameters\n\n'**
  String step3ClickAgainVtol(String frameType);

  /// No description provided for @setQEnableToOne.
  ///
  /// In en, this message translates to:
  /// **'Set Q_ENABLE = 1 now?'**
  String get setQEnableToOne;

  /// No description provided for @y3VtolTail.
  ///
  /// In en, this message translates to:
  /// **'Y3 VTOL (Tail)'**
  String get y3VtolTail;

  /// No description provided for @y3VtolVTail.
  ///
  /// In en, this message translates to:
  /// **'Y3 VTOL (V-Tail)'**
  String get y3VtolVTail;

  /// No description provided for @fourPlusOneVtol.
  ///
  /// In en, this message translates to:
  /// **'4+1 VTOL (Tail)'**
  String get fourPlusOneVtol;

  /// No description provided for @fourPlusTwoTilt.
  ///
  /// In en, this message translates to:
  /// **'4+2 Tilt'**
  String get fourPlusTwoTilt;

  /// No description provided for @y3VtolTailDescription.
  ///
  /// In en, this message translates to:
  /// **'Y3 VTOL (Tail) Fixed Wing:\n\nInterface Description:\n- Vertical Takeoff: 3 motors (Y-layout)\n- Main Wing: 2 servos (aileron control)\n- Tail: 2 servos (elevator and rudder)\n- Propulsion: 1 motor/engine (rear)\n- Tilt: 2 tilt servos\n- Application: Vertical takeoff and landing, no runway required, suitable for complex terrain'**
  String get y3VtolTailDescription;

  /// No description provided for @y3VtolVTailDescription.
  ///
  /// In en, this message translates to:
  /// **'Y3 VTOL (V-Tail) Fixed Wing:\n\nInterface Description:\n- Vertical Takeoff: 3 motors (Y-layout)\n- Main Wing: 2 servos (aileron control)\n- V-Tail: 2 servos (mixed elevator and rudder control)\n- Application: Y3 vertical takeoff and landing + V-tail fixed-wing cruise'**
  String get y3VtolVTailDescription;

  /// No description provided for @fourPlusOneVtolDescription.
  ///
  /// In en, this message translates to:
  /// **'4+1 VTOL (Tail) Fixed Wing:\n\nInterface Description:\n- Vertical Takeoff: 4 motors (quadrotor layout)\n- Main Wing: 2 servos (aileron control)\n- Tail: 2 servos (elevator + rudder)\n- Propulsion: 1 motor/engine (rear propulsion)\n- Application: Quadrotor vertical takeoff and landing + fixed-wing cruise, combining advantages of both modes'**
  String get fourPlusOneVtolDescription;

  /// No description provided for @fourPlusTwoTiltDescription.
  ///
  /// In en, this message translates to:
  /// **'4+2 Tilt (Tail) Fixed Wing:\n\nInterface Description:\n- Vertical Takeoff: 4 motors (first two tilt, last two fixed)\n- Main Wing: 2 servos (aileron control)\n- Tail: 2 servos (elevator and rudder)\n- Application: Tilt-rotor design, vertical takeoff and landing + fixed-wing cruise'**
  String get fourPlusTwoTiltDescription;

  /// No description provided for @cannotSendRebootCommand.
  ///
  /// In en, this message translates to:
  /// **'Cannot send reboot command, please check connection status'**
  String get cannotSendRebootCommand;

  /// No description provided for @frameParameterConfigNotImplemented.
  ///
  /// In en, this message translates to:
  /// **'{frameType} parameter configuration not implemented'**
  String frameParameterConfigNotImplemented(String frameType);

  /// No description provided for @notConnectedCannotReboot.
  ///
  /// In en, this message translates to:
  /// **'Not connected, cannot reboot flight controller'**
  String get notConnectedCannotReboot;

  /// No description provided for @cannotRebootDuringCalibration.
  ///
  /// In en, this message translates to:
  /// **'Calibration is in progress. Cancel or finish calibration before rebooting the flight controller.'**
  String get cannotRebootDuringCalibration;

  /// No description provided for @rebootCommandFailed.
  ///
  /// In en, this message translates to:
  /// **'Reboot command failed'**
  String get rebootCommandFailed;

  /// No description provided for @fcRebootCompleteReloadParams.
  ///
  /// In en, this message translates to:
  /// **'Flight controller reboot complete, automatically loading parameters...\n\nPlease click \"{frameType}\" again to write parameters'**
  String fcRebootCompleteReloadParams(String frameType);

  /// No description provided for @rebootTimeoutCheckConnection.
  ///
  /// In en, this message translates to:
  /// **'Reboot timeout, please manually check connection status'**
  String get rebootTimeoutCheckConnection;

  /// No description provided for @cannotGetPresetConfig.
  ///
  /// In en, this message translates to:
  /// **'Cannot get preset configuration for this frame type'**
  String get cannotGetPresetConfig;

  /// No description provided for @willApplyPresetParameters.
  ///
  /// In en, this message translates to:
  /// **'Will apply the following preset parameters:'**
  String get willApplyPresetParameters;

  /// No description provided for @apply.
  ///
  /// In en, this message translates to:
  /// **'Apply'**
  String get apply;

  /// No description provided for @baseParameters.
  ///
  /// In en, this message translates to:
  /// **'Base Parameters'**
  String get baseParameters;

  /// No description provided for @motorParameters.
  ///
  /// In en, this message translates to:
  /// **'Motor Parameters'**
  String get motorParameters;

  /// No description provided for @filterParameters.
  ///
  /// In en, this message translates to:
  /// **'Filter Parameters'**
  String get filterParameters;

  /// No description provided for @safetyParameters.
  ///
  /// In en, this message translates to:
  /// **'Safety Parameters'**
  String get safetyParameters;

  /// No description provided for @pidParameters.
  ///
  /// In en, this message translates to:
  /// **'PID Parameters'**
  String get pidParameters;

  /// No description provided for @pidNoSuggestedParametersForExport.
  ///
  /// In en, this message translates to:
  /// **'No suggested parameters available for export'**
  String get pidNoSuggestedParametersForExport;

  /// No description provided for @pidTemporaryFileCreatedAndOpenAttempted.
  ///
  /// In en, this message translates to:
  /// **'Temporary file created and open attempted'**
  String get pidTemporaryFileCreatedAndOpenAttempted;

  /// No description provided for @pidExportFailed.
  ///
  /// In en, this message translates to:
  /// **'Export failed: {error}'**
  String pidExportFailed(String error);

  /// No description provided for @pidNoWritableFinalSuggestions.
  ///
  /// In en, this message translates to:
  /// **'No final suggested parameters can be written, or writing is in progress'**
  String get pidNoWritableFinalSuggestions;

  /// No description provided for @pidCrsfNotSupportParameterWrite.
  ///
  /// In en, this message translates to:
  /// **'CRSF protocol does not support parameter write'**
  String get pidCrsfNotSupportParameterWrite;

  /// No description provided for @pidFcNotConnectedConnectMavlinkFirst.
  ///
  /// In en, this message translates to:
  /// **'Flight controller not connected. Please connect via MAVLink before writing'**
  String get pidFcNotConnectedConnectMavlinkFirst;

  /// No description provided for @pidTotalItems.
  ///
  /// In en, this message translates to:
  /// **'\n... Total {count} items'**
  String pidTotalItems(int count);

  /// No description provided for @pidConfirmWriteToFlightController.
  ///
  /// In en, this message translates to:
  /// **'Confirm write to flight controller'**
  String get pidConfirmWriteToFlightController;

  /// No description provided for @pidWriteToFcRiskPrompt.
  ///
  /// In en, this message translates to:
  /// **'Will write {count} final suggested parameters to the currently connected flight controller via MAVLink (RAM takes effect immediately).\n\nPlease re-check vehicle type, connection, and values; incorrect writes may cause flight risks.\n\nPreview:\n{preview}'**
  String pidWriteToFcRiskPrompt(int count, String preview);

  /// No description provided for @pidConfirmWrite.
  ///
  /// In en, this message translates to:
  /// **'Confirm Write'**
  String get pidConfirmWrite;

  /// No description provided for @pidFcNotConnectedCannotWrite.
  ///
  /// In en, this message translates to:
  /// **'Flight controller not connected, cannot write'**
  String get pidFcNotConnectedCannotWrite;

  /// No description provided for @navigationParameters.
  ///
  /// In en, this message translates to:
  /// **'Navigation Parameters'**
  String get navigationParameters;

  /// No description provided for @armingParameters.
  ///
  /// In en, this message translates to:
  /// **'Arming Parameters'**
  String get armingParameters;

  /// No description provided for @multirotorLabel.
  ///
  /// In en, this message translates to:
  /// **'Multirotor'**
  String get multirotorLabel;

  /// No description provided for @fixedWingLabel.
  ///
  /// In en, this message translates to:
  /// **'Fixed Wing'**
  String get fixedWingLabel;

  /// No description provided for @helicopterLabel.
  ///
  /// In en, this message translates to:
  /// **'Helicopter'**
  String get helicopterLabel;

  /// No description provided for @roverLabel.
  ///
  /// In en, this message translates to:
  /// **'Rover'**
  String get roverLabel;

  /// No description provided for @boatLabel.
  ///
  /// In en, this message translates to:
  /// **'Boat'**
  String get boatLabel;

  /// No description provided for @submarineLabel.
  ///
  /// In en, this message translates to:
  /// **'Submarine'**
  String get submarineLabel;

  /// No description provided for @presetParametersAppliedSuccessfully.
  ///
  /// In en, this message translates to:
  /// **'Preset parameters applied successfully ({count} parameters)'**
  String presetParametersAppliedSuccessfully(int count);

  /// No description provided for @presetParametersPartiallyApplied.
  ///
  /// In en, this message translates to:
  /// **'Preset parameters partially applied (Success: {success}, Failed: {fail})'**
  String presetParametersPartiallyApplied(int success, int fail);

  /// No description provided for @mapSource.
  ///
  /// In en, this message translates to:
  /// **'Map Source'**
  String get mapSource;

  /// No description provided for @tiandituMap.
  ///
  /// In en, this message translates to:
  /// **'Tianditu'**
  String get tiandituMap;

  /// No description provided for @tiandituMapDescription.
  ///
  /// In en, this message translates to:
  /// **'Use Tianditu as map source'**
  String get tiandituMapDescription;

  /// No description provided for @googleMapDescription.
  ///
  /// In en, this message translates to:
  /// **'Use Google Map as map source'**
  String get googleMapDescription;

  /// No description provided for @gaodeMapDescription.
  ///
  /// In en, this message translates to:
  /// **'Use Gaode Map as map source'**
  String get gaodeMapDescription;

  /// No description provided for @layerType.
  ///
  /// In en, this message translates to:
  /// **'Layer Type'**
  String get layerType;

  /// No description provided for @satelliteImage.
  ///
  /// In en, this message translates to:
  /// **'Satellite Image'**
  String get satelliteImage;

  /// No description provided for @satelliteImageDescription.
  ///
  /// In en, this message translates to:
  /// **'Display satellite imagery'**
  String get satelliteImageDescription;

  /// No description provided for @vectorMapDescription.
  ///
  /// In en, this message translates to:
  /// **'Display vector map'**
  String get vectorMapDescription;

  /// No description provided for @cacheSettings.
  ///
  /// In en, this message translates to:
  /// **'Cache Settings'**
  String get cacheSettings;

  /// No description provided for @enableOfflineMapCache.
  ///
  /// In en, this message translates to:
  /// **'Enable Offline Map Cache'**
  String get enableOfflineMapCache;

  /// No description provided for @offlineMapCacheEnabled.
  ///
  /// In en, this message translates to:
  /// **'Enabled: Map areas you browse will be cached automatically, available offline'**
  String get offlineMapCacheEnabled;

  /// No description provided for @offlineMapCacheDisabled.
  ///
  /// In en, this message translates to:
  /// **'Disabled: Maps will be loaded directly from network, no cache saved'**
  String get offlineMapCacheDisabled;

  /// No description provided for @offlineMapCacheEnabledMessage.
  ///
  /// In en, this message translates to:
  /// **'Offline map cache enabled'**
  String get offlineMapCacheEnabledMessage;

  /// No description provided for @offlineMapCacheDisabledMessage.
  ///
  /// In en, this message translates to:
  /// **'Offline map cache disabled'**
  String get offlineMapCacheDisabledMessage;

  /// No description provided for @feidanGroundStation.
  ///
  /// In en, this message translates to:
  /// **'AGC GCS'**
  String get feidanGroundStation;

  /// No description provided for @version.
  ///
  /// In en, this message translates to:
  /// **'Version'**
  String get version;

  /// No description provided for @buildNumber.
  ///
  /// In en, this message translates to:
  /// **'Build Number'**
  String get buildNumber;

  /// No description provided for @loading.
  ///
  /// In en, this message translates to:
  /// **'Loading…'**
  String get loading;

  /// No description provided for @copyright.
  ///
  /// In en, this message translates to:
  /// **'Copyright'**
  String get copyright;

  /// No description provided for @feidanTechnologyCompany.
  ///
  /// In en, this message translates to:
  /// **'Suzhou Feidan Technology Co., Ltd.'**
  String get feidanTechnologyCompany;

  /// No description provided for @contactUs.
  ///
  /// In en, this message translates to:
  /// **'Contact Us'**
  String get contactUs;

  /// No description provided for @officialWebsite.
  ///
  /// In en, this message translates to:
  /// **'Official Website'**
  String get officialWebsite;

  /// No description provided for @view.
  ///
  /// In en, this message translates to:
  /// **'View'**
  String get view;

  /// No description provided for @bluetoothConnection.
  ///
  /// In en, this message translates to:
  /// **'Bluetooth Connection'**
  String get bluetoothConnection;

  /// No description provided for @linkProtocol.
  ///
  /// In en, this message translates to:
  /// **'Link Protocol'**
  String get linkProtocol;

  /// No description provided for @autoDetect.
  ///
  /// In en, this message translates to:
  /// **'Auto detect'**
  String get autoDetect;

  /// No description provided for @forceCrsfElrs.
  ///
  /// In en, this message translates to:
  /// **'Force CRSF (ELRS)'**
  String get forceCrsfElrs;

  /// No description provided for @forceMavlink2.
  ///
  /// In en, this message translates to:
  /// **'Force MAVLink2'**
  String get forceMavlink2;

  /// No description provided for @searching.
  ///
  /// In en, this message translates to:
  /// **'Searching...'**
  String get searching;

  /// No description provided for @search.
  ///
  /// In en, this message translates to:
  /// **'Search'**
  String get search;

  /// No description provided for @rename.
  ///
  /// In en, this message translates to:
  /// **'Rename'**
  String get rename;

  /// No description provided for @noDevicesFound.
  ///
  /// In en, this message translates to:
  /// **'No devices found'**
  String get noDevicesFound;

  /// No description provided for @pleaseEnableBluetooth.
  ///
  /// In en, this message translates to:
  /// **'Please enable Bluetooth'**
  String get pleaseEnableBluetooth;

  /// No description provided for @selectConnectionMethod.
  ///
  /// In en, this message translates to:
  /// **'Select Connection Method'**
  String get selectConnectionMethod;

  /// No description provided for @connectionStatus.
  ///
  /// In en, this message translates to:
  /// **'Connection Status'**
  String get connectionStatus;

  /// No description provided for @disconnecting.
  ///
  /// In en, this message translates to:
  /// **'Disconnecting...'**
  String get disconnecting;

  /// No description provided for @connecting.
  ///
  /// In en, this message translates to:
  /// **'Connecting...'**
  String get connecting;

  /// No description provided for @deviceNotPaired.
  ///
  /// In en, this message translates to:
  /// **'Device not paired, auto-pairing...'**
  String get deviceNotPaired;

  /// No description provided for @classicBluetoothConnectionSuccess.
  ///
  /// In en, this message translates to:
  /// **'Classic Bluetooth connection successful'**
  String get classicBluetoothConnectionSuccess;

  /// No description provided for @classicBluetoothConnectionFailed.
  ///
  /// In en, this message translates to:
  /// **'Classic Bluetooth connection failed'**
  String get classicBluetoothConnectionFailed;

  /// No description provided for @bluetoothConnectionSuccess.
  ///
  /// In en, this message translates to:
  /// **'Bluetooth connection successful'**
  String get bluetoothConnectionSuccess;

  /// No description provided for @bluetoothConnectionFailed.
  ///
  /// In en, this message translates to:
  /// **'Bluetooth connection failed'**
  String get bluetoothConnectionFailed;

  /// No description provided for @classicBluetoothShort.
  ///
  /// In en, this message translates to:
  /// **'Classic'**
  String get classicBluetoothShort;

  /// No description provided for @bluetoothPermissionRequiredReadPaired.
  ///
  /// In en, this message translates to:
  /// **'Bluetooth permission is required to read paired devices.\n\nGrant Bluetooth permission in Settings and try again.'**
  String get bluetoothPermissionRequiredReadPaired;

  /// No description provided for @bluetoothPermissionRequiredScanDevices.
  ///
  /// In en, this message translates to:
  /// **'Bluetooth permission is required to scan devices (Android 12+ needs Bluetooth Scan/Connect).\n\nGrant Bluetooth permission in Settings and try again.'**
  String get bluetoothPermissionRequiredScanDevices;

  /// No description provided for @sppBluetoothConnectionFailedDetailed.
  ///
  /// In en, this message translates to:
  /// **'SPP Bluetooth connection failed.\n\nPossible reasons:\n1. Device does not support SPP service or port is incorrect\n   -> Solution: ensure the device supports SPP/serial protocol and check device documentation\n2. Device is too far away or there is signal interference\n   -> Solution: move closer to the device (recommended within 1 meter) and reduce interference\n3. Device requires a specific connection sequence or initialization\n   -> Solution: reboot the device and retry, or follow the device guide\n4. Windows Bluetooth driver issue\n   -> Solution: update the Bluetooth driver or restart Bluetooth service\n5. Device is occupied by another application\n   -> Solution: close other apps that may be using this device\n\nDebug tips:\n- Check detailed logs in Flutter console (including error codes)\n- In debug mode, C++ logs are printed to Visual Studio output window\n- Common error codes:\n  * 10061: connection refused (SPP unsupported or wrong port)\n  * 10060: connection timeout (device too far away)\n  * 10064: host unreachable (device is off)\n  * 10048: address already in use (port occupied)'**
  String get sppBluetoothConnectionFailedDetailed;

  /// No description provided for @sppBluetoothConnectionException.
  ///
  /// In en, this message translates to:
  /// **'SPP Bluetooth connection exception: {error}\n\nPossible reasons:\n1. Device is already connected by system\n2. Device does not support SPP service'**
  String sppBluetoothConnectionException(String error);

  /// No description provided for @devicePairingFailedRetry.
  ///
  /// In en, this message translates to:
  /// **'Device pairing failed. Check whether the device is pairable and try again.'**
  String get devicePairingFailedRetry;

  /// No description provided for @deviceLabel.
  ///
  /// In en, this message translates to:
  /// **'Device: {id}'**
  String deviceLabel(String id);

  /// No description provided for @deviceAliasHint.
  ///
  /// In en, this message translates to:
  /// **'Alias (leave blank to use device name)'**
  String get deviceAliasHint;

  /// No description provided for @devicePairingFailed.
  ///
  /// In en, this message translates to:
  /// **'Device pairing failed, please check if device is pairable or try again'**
  String get devicePairingFailed;

  /// No description provided for @currentFlightControllerSerialConfig.
  ///
  /// In en, this message translates to:
  /// **'Current Flight Controller Serial Config ({port})'**
  String currentFlightControllerSerialConfig(String port);

  /// No description provided for @mismatch.
  ///
  /// In en, this message translates to:
  /// **'Mismatch'**
  String get mismatch;

  /// No description provided for @shouldBeMavlink2.
  ///
  /// In en, this message translates to:
  /// **'Should be MAVLink2'**
  String get shouldBeMavlink2;

  /// No description provided for @refreshDevices.
  ///
  /// In en, this message translates to:
  /// **'Refresh Devices'**
  String get refreshDevices;

  /// No description provided for @bluetooth.
  ///
  /// In en, this message translates to:
  /// **'Bluetooth'**
  String get bluetooth;

  /// No description provided for @usbConnectionShort.
  ///
  /// In en, this message translates to:
  /// **'USB'**
  String get usbConnectionShort;

  /// No description provided for @usbSerialConnection.
  ///
  /// In en, this message translates to:
  /// **'USB Serial Connection'**
  String get usbSerialConnection;

  /// No description provided for @noSerialDevicesFound.
  ///
  /// In en, this message translates to:
  /// **'No serial devices found. Please ensure device is connected and correct drivers are installed.'**
  String get noSerialDevicesFound;

  /// No description provided for @refreshSerialDeviceListFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to refresh serial device list'**
  String get refreshSerialDeviceListFailed;

  /// No description provided for @hostAddress.
  ///
  /// In en, this message translates to:
  /// **'Host Address'**
  String get hostAddress;

  /// No description provided for @tcpConnectionTitle.
  ///
  /// In en, this message translates to:
  /// **'TCP Connection'**
  String get tcpConnectionTitle;

  /// No description provided for @udpConnectionTitle.
  ///
  /// In en, this message translates to:
  /// **'UDP Connection'**
  String get udpConnectionTitle;

  /// No description provided for @udpMode.
  ///
  /// In en, this message translates to:
  /// **'UDP Mode'**
  String get udpMode;

  /// No description provided for @multiDeviceAdditionalTcpConnection.
  ///
  /// In en, this message translates to:
  /// **'Multi-device: Additional TCP/UDP connection'**
  String get multiDeviceAdditionalTcpConnection;

  /// No description provided for @addAsMultiDeviceConnection.
  ///
  /// In en, this message translates to:
  /// **'Add as multi-device connection'**
  String get addAsMultiDeviceConnection;

  /// No description provided for @multiDeviceAdditionalSerialConnection.
  ///
  /// In en, this message translates to:
  /// **'Multi-device: Additional serial connection'**
  String get multiDeviceAdditionalSerialConnection;

  /// No description provided for @addAsMultiDeviceSerialConnection.
  ///
  /// In en, this message translates to:
  /// **'Add as multi-device serial'**
  String get addAsMultiDeviceSerialConnection;

  /// No description provided for @pleaseEnterValidHostAndPort.
  ///
  /// In en, this message translates to:
  /// **'Please enter a valid host address and port'**
  String get pleaseEnterValidHostAndPort;

  /// No description provided for @addedHostPort.
  ///
  /// In en, this message translates to:
  /// **'Added {hostPort}'**
  String addedHostPort(String hostPort);

  /// No description provided for @addFailed.
  ///
  /// In en, this message translates to:
  /// **'Add failed'**
  String get addFailed;

  /// No description provided for @tcpConnectionSuccess.
  ///
  /// In en, this message translates to:
  /// **'TCP connection successful'**
  String get tcpConnectionSuccess;

  /// No description provided for @tcpConnectionFailed.
  ///
  /// In en, this message translates to:
  /// **'TCP connection failed'**
  String get tcpConnectionFailed;

  /// No description provided for @dtuCloudConnectionTitle.
  ///
  /// In en, this message translates to:
  /// **'4G Data Link'**
  String get dtuCloudConnectionTitle;

  /// No description provided for @dtuCloudLoginRequired.
  ///
  /// In en, this message translates to:
  /// **'Please log in to use 4G data link'**
  String get dtuCloudLoginRequired;

  /// No description provided for @dtuCloudManageImei.
  ///
  /// In en, this message translates to:
  /// **'Manage IMEI bindings'**
  String get dtuCloudManageImei;

  /// No description provided for @dtuCloudSelectImei.
  ///
  /// In en, this message translates to:
  /// **'Select IMEI'**
  String get dtuCloudSelectImei;

  /// No description provided for @dtuCloudNoBinding.
  ///
  /// In en, this message translates to:
  /// **'No IMEI bound yet. Add one first.'**
  String get dtuCloudNoBinding;

  /// No description provided for @dtuCloudConnectionSuccess.
  ///
  /// In en, this message translates to:
  /// **'4G data link connected'**
  String get dtuCloudConnectionSuccess;

  /// No description provided for @dtuCloudConnectionFailed.
  ///
  /// In en, this message translates to:
  /// **'4G data link connection failed'**
  String get dtuCloudConnectionFailed;

  /// No description provided for @dtuCloudDtuOnline.
  ///
  /// In en, this message translates to:
  /// **'DTU online'**
  String get dtuCloudDtuOnline;

  /// No description provided for @dtuCloudDtuOffline.
  ///
  /// In en, this message translates to:
  /// **'DTU offline'**
  String get dtuCloudDtuOffline;

  /// No description provided for @dtu4gSettingsTitle.
  ///
  /// In en, this message translates to:
  /// **'4G Data Link / Locator'**
  String get dtu4gSettingsTitle;

  /// No description provided for @dtu4gSettingsSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Manage IMEI and 4G modules'**
  String get dtu4gSettingsSubtitle;

  /// No description provided for @dtu4gConnectionSection.
  ///
  /// In en, this message translates to:
  /// **'Connection'**
  String get dtu4gConnectionSection;

  /// No description provided for @dtu4gConnectMode.
  ///
  /// In en, this message translates to:
  /// **'Connection mode'**
  String get dtu4gConnectMode;

  /// No description provided for @dtu4gModeTelemetry.
  ///
  /// In en, this message translates to:
  /// **'Telemetry + GPS'**
  String get dtu4gModeTelemetry;

  /// No description provided for @dtu4gModeLocatorOnly.
  ///
  /// In en, this message translates to:
  /// **'Locator only'**
  String get dtu4gModeLocatorOnly;

  /// No description provided for @dtu4gSwitchConnectionTitle.
  ///
  /// In en, this message translates to:
  /// **'Switch to 4G connection?'**
  String get dtu4gSwitchConnectionTitle;

  /// No description provided for @dtu4gSwitchConnectionMessage.
  ///
  /// In en, this message translates to:
  /// **'Currently connected via {linkType}. Connecting 4G will disconnect the current link. Continue?'**
  String dtu4gSwitchConnectionMessage(String linkType);

  /// No description provided for @dtu4gAgcSessionInUse.
  ///
  /// In en, this message translates to:
  /// **'Another client is using the 4G data link. Disconnect it first or use Locator only.'**
  String get dtu4gAgcSessionInUse;

  /// No description provided for @dtu4gAgcSessionInUseTitle.
  ///
  /// In en, this message translates to:
  /// **'4G data link in use'**
  String get dtu4gAgcSessionInUseTitle;

  /// No description provided for @dtu4gAgcSessionInUseMessage.
  ///
  /// In en, this message translates to:
  /// **'Another client is using the 4G data link for this device. Disconnect it and connect on this device?'**
  String get dtu4gAgcSessionInUseMessage;

  /// No description provided for @dtu4gAgcSessionReplace.
  ///
  /// In en, this message translates to:
  /// **'Disconnect and connect'**
  String get dtu4gAgcSessionReplace;

  /// No description provided for @dtu4gSerialBridgeTitle.
  ///
  /// In en, this message translates to:
  /// **'Serial bridge (Windows)'**
  String get dtu4gSerialBridgeTitle;

  /// No description provided for @dtu4gSerialBridgeEnable.
  ///
  /// In en, this message translates to:
  /// **'Enable virtual COM passthrough'**
  String get dtu4gSerialBridgeEnable;

  /// No description provided for @dtu4gSerialBridgeInternalPort.
  ///
  /// In en, this message translates to:
  /// **'AGC port (one side of com0com pair)'**
  String get dtu4gSerialBridgeInternalPort;

  /// No description provided for @dtu4gSerialBridgeExternalPort.
  ///
  /// In en, this message translates to:
  /// **'Third-party app port (paired side)'**
  String get dtu4gSerialBridgeExternalPort;

  /// No description provided for @dtu4gSerialBridgePassthroughHint.
  ///
  /// In en, this message translates to:
  /// **'When enabled, AGC stops parsing telemetry. Connect Mission Planner / INAV Configurator to the third-party port above. 4G latency is higher than USB.'**
  String get dtu4gSerialBridgePassthroughHint;

  /// No description provided for @dtu4gSerialBridgeNeedTelemetry.
  ///
  /// In en, this message translates to:
  /// **'Connect 4G in Telemetry + GPS mode first'**
  String get dtu4gSerialBridgeNeedTelemetry;

  /// No description provided for @dtu4gSerialBridgeAssistConflict.
  ///
  /// In en, this message translates to:
  /// **'Remote assist is active; serial bridge unavailable'**
  String get dtu4gSerialBridgeAssistConflict;

  /// No description provided for @dtu4gSerialBridgeActive.
  ///
  /// In en, this message translates to:
  /// **'Serial bridge active'**
  String get dtu4gSerialBridgeActive;

  /// No description provided for @dtu4gSerialBridgeProbeOk.
  ///
  /// In en, this message translates to:
  /// **'Port available'**
  String get dtu4gSerialBridgeProbeOk;

  /// No description provided for @dtu4gSerialBridgeProbeFail.
  ///
  /// In en, this message translates to:
  /// **'Cannot open port. Install com0com and configure a COM pair.'**
  String get dtu4gSerialBridgeProbeFail;

  /// No description provided for @dtu4gSerialBridgeStartFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to start serial bridge'**
  String get dtu4gSerialBridgeStartFailed;

  /// No description provided for @dtu4gSerialBridgeTestPort.
  ///
  /// In en, this message translates to:
  /// **'Test port'**
  String get dtu4gSerialBridgeTestPort;

  /// No description provided for @dtu4gSerialBridgePortNotFound.
  ///
  /// In en, this message translates to:
  /// **'Cannot open {port}: COM port not found. Install com0com and configure a COM10/COM11 pair.'**
  String dtu4gSerialBridgePortNotFound(String port);

  /// No description provided for @dtu4gSerialBridgeCom0comMissing.
  ///
  /// In en, this message translates to:
  /// **'com0com driver not detected. Re-run the AGC installer with \"4G serial bridge\" checked, or install com0com manually.'**
  String get dtu4gSerialBridgeCom0comMissing;

  /// No description provided for @dtu4gSerialBridgePortBusy.
  ///
  /// In en, this message translates to:
  /// **'Cannot open {port}: port is in use by another program.'**
  String dtu4gSerialBridgePortBusy(String port);

  /// No description provided for @dtu4gSerialBridgeCom0comInstallHint.
  ///
  /// In en, this message translates to:
  /// **'Check \"4G serial bridge\" during setup, or run scripts\\install_com0com_pair.ps1 as administrator.'**
  String get dtu4gSerialBridgeCom0comInstallHint;

  /// No description provided for @dtuRemoteAssistTitle.
  ///
  /// In en, this message translates to:
  /// **'Remote assist'**
  String get dtuRemoteAssistTitle;

  /// No description provided for @dtuRemoteAssistHostTab.
  ///
  /// In en, this message translates to:
  /// **'Allow remote assist'**
  String get dtuRemoteAssistHostTab;

  /// No description provided for @dtuRemoteAssistRemoteTab.
  ///
  /// In en, this message translates to:
  /// **'Assist another device'**
  String get dtuRemoteAssistRemoteTab;

  /// No description provided for @dtuRemoteAssistVerifyCode.
  ///
  /// In en, this message translates to:
  /// **'Verification code'**
  String get dtuRemoteAssistVerifyCode;

  /// No description provided for @dtuRemoteAssistVerifyPolicy.
  ///
  /// In en, this message translates to:
  /// **'Code validity'**
  String get dtuRemoteAssistVerifyPolicy;

  /// No description provided for @dtuRemoteAssistPolicyOnce.
  ///
  /// In en, this message translates to:
  /// **'One-time'**
  String get dtuRemoteAssistPolicyOnce;

  /// No description provided for @dtuRemoteAssistPolicyToday.
  ///
  /// In en, this message translates to:
  /// **'Today'**
  String get dtuRemoteAssistPolicyToday;

  /// No description provided for @dtuRemoteAssistPolicyPermanent.
  ///
  /// In en, this message translates to:
  /// **'Permanent'**
  String get dtuRemoteAssistPolicyPermanent;

  /// No description provided for @dtuRemoteAssistPolicyPermanentWarning.
  ///
  /// In en, this message translates to:
  /// **'Permanent codes are risky if leaked. Prefer one-time.'**
  String get dtuRemoteAssistPolicyPermanentWarning;

  /// No description provided for @dtuRemoteAssistEnable.
  ///
  /// In en, this message translates to:
  /// **'Enable remote assist'**
  String get dtuRemoteAssistEnable;

  /// No description provided for @dtuRemoteAssistRevoke.
  ///
  /// In en, this message translates to:
  /// **'Revoke remote assist'**
  String get dtuRemoteAssistRevoke;

  /// No description provided for @dtuRemoteAssistShareHint.
  ///
  /// In en, this message translates to:
  /// **'Share IMEI and verification code with the other party'**
  String get dtuRemoteAssistShareHint;

  /// No description provided for @dtuRemoteAssistActive.
  ///
  /// In en, this message translates to:
  /// **'Remote assist enabled'**
  String get dtuRemoteAssistActive;

  /// No description provided for @dtuRemoteAssistInactive.
  ///
  /// In en, this message translates to:
  /// **'Remote assist not enabled'**
  String get dtuRemoteAssistInactive;

  /// No description provided for @dtuRemoteAssistRemoteConnected.
  ///
  /// In en, this message translates to:
  /// **'Remote party connected'**
  String get dtuRemoteAssistRemoteConnected;

  /// No description provided for @dtuRemoteAssistConnectRemote.
  ///
  /// In en, this message translates to:
  /// **'Connect to remote device'**
  String get dtuRemoteAssistConnectRemote;

  /// No description provided for @dtuRemoteAssistDisconnectAllTitle.
  ///
  /// In en, this message translates to:
  /// **'Disconnect current links?'**
  String get dtuRemoteAssistDisconnectAllTitle;

  /// No description provided for @dtuRemoteAssistDisconnectAllMessage.
  ///
  /// In en, this message translates to:
  /// **'Remote assist requires disconnecting all local links (Bluetooth, USB, TCP, UDP, 4G). Continue?'**
  String get dtuRemoteAssistDisconnectAllMessage;

  /// No description provided for @dtuRemoteAssistDisconnectAndConnect.
  ///
  /// In en, this message translates to:
  /// **'Disconnect all and connect'**
  String get dtuRemoteAssistDisconnectAndConnect;

  /// No description provided for @dtuRemoteAssistConnectionSuccess.
  ///
  /// In en, this message translates to:
  /// **'Remote assist connected'**
  String get dtuRemoteAssistConnectionSuccess;

  /// No description provided for @dtuRemoteAssistConnectionFailed.
  ///
  /// In en, this message translates to:
  /// **'Remote assist connection failed'**
  String get dtuRemoteAssistConnectionFailed;

  /// No description provided for @dtuRemoteAssistInvalidVerifyCode.
  ///
  /// In en, this message translates to:
  /// **'Invalid or expired verification code'**
  String get dtuRemoteAssistInvalidVerifyCode;

  /// No description provided for @dtuRemoteAssistNotEnabled.
  ///
  /// In en, this message translates to:
  /// **'Remote assist is not enabled on the target device'**
  String get dtuRemoteAssistNotEnabled;

  /// No description provided for @dtuRemoteAssistKickedLocal.
  ///
  /// In en, this message translates to:
  /// **'Remote party connected; local 4G link closed'**
  String get dtuRemoteAssistKickedLocal;

  /// No description provided for @dtuRemoteAssistInProgress.
  ///
  /// In en, this message translates to:
  /// **'Remote assist'**
  String get dtuRemoteAssistInProgress;

  /// No description provided for @remoteAssistGuestConnected.
  ///
  /// In en, this message translates to:
  /// **'Remote connected'**
  String get remoteAssistGuestConnected;

  /// No description provided for @remoteConnectionTitle.
  ///
  /// In en, this message translates to:
  /// **'Remote connection'**
  String get remoteConnectionTitle;

  /// No description provided for @dtuRemoteAssistDisconnectRemote.
  ///
  /// In en, this message translates to:
  /// **'Disconnect remote'**
  String get dtuRemoteAssistDisconnectRemote;

  /// No description provided for @dtuRemoteAssistDisconnected.
  ///
  /// In en, this message translates to:
  /// **'Remote assist disconnected'**
  String get dtuRemoteAssistDisconnected;

  /// No description provided for @dtuRemoteAssistOpenFrom4g.
  ///
  /// In en, this message translates to:
  /// **'Remote assist tuning'**
  String get dtuRemoteAssistOpenFrom4g;

  /// No description provided for @remoteAssistModeMavlink.
  ///
  /// In en, this message translates to:
  /// **'Generic MAVLink'**
  String get remoteAssistModeMavlink;

  /// No description provided for @remoteAssistModeDtu4g.
  ///
  /// In en, this message translates to:
  /// **'4G module'**
  String get remoteAssistModeDtu4g;

  /// No description provided for @remoteAssistConnectFcFirst.
  ///
  /// In en, this message translates to:
  /// **'Connect to the flight controller (USB/Bluetooth/TCP/UDP) before enabling remote assist'**
  String get remoteAssistConnectFcFirst;

  /// No description provided for @remoteAssistSessionIdLabel.
  ///
  /// In en, this message translates to:
  /// **'Session ID'**
  String get remoteAssistSessionIdLabel;

  /// No description provided for @remoteAssistSessionIdInvalid.
  ///
  /// In en, this message translates to:
  /// **'Invalid session ID'**
  String get remoteAssistSessionIdInvalid;

  /// No description provided for @remoteAssistSessionIdCopied.
  ///
  /// In en, this message translates to:
  /// **'Session ID copied'**
  String get remoteAssistSessionIdCopied;

  /// No description provided for @remoteAssistShareSessionHint.
  ///
  /// In en, this message translates to:
  /// **'Share the session ID and verification code with the other party'**
  String get remoteAssistShareSessionHint;

  /// No description provided for @remoteAssistWaitingGuest.
  ///
  /// In en, this message translates to:
  /// **'Remote assist enabled, waiting for guest to connect…'**
  String get remoteAssistWaitingGuest;

  /// No description provided for @remoteAssistStreaming.
  ///
  /// In en, this message translates to:
  /// **'Guest connected, streaming data'**
  String get remoteAssistStreaming;

  /// No description provided for @remoteAssistMenuSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Generic MAVLink / 4G module remote assist'**
  String get remoteAssistMenuSubtitle;

  /// No description provided for @remoteAssistSessionPrefix.
  ///
  /// In en, this message translates to:
  /// **'Session: {sessionId}'**
  String remoteAssistSessionPrefix(String sessionId);

  /// No description provided for @dtuRemoteOnline.
  ///
  /// In en, this message translates to:
  /// **'Remote online'**
  String get dtuRemoteOnline;

  /// No description provided for @dtuRemoteIdLabel.
  ///
  /// In en, this message translates to:
  /// **'Remote ID {id}'**
  String dtuRemoteIdLabel(String id);

  /// No description provided for @dtuRemoteAssistHostWarningTitle.
  ///
  /// In en, this message translates to:
  /// **'Remote assist active'**
  String get dtuRemoteAssistHostWarningTitle;

  /// No description provided for @dtuRemoteAssistHostWarningMessage.
  ///
  /// In en, this message translates to:
  /// **'Your flight controller is connected by remote user (ID: {guestId}). If this was not you, disconnect remote access or revoke the assist code now.'**
  String dtuRemoteAssistHostWarningMessage(String guestId);

  /// No description provided for @dtuRemoteAssistHostWarningBanner.
  ///
  /// In en, this message translates to:
  /// **'Remote assist · ID {guestId}. Disconnect now if this was not you.'**
  String dtuRemoteAssistHostWarningBanner(String guestId);

  /// No description provided for @dtuRemoteAssistRevokeRemoteSession.
  ///
  /// In en, this message translates to:
  /// **'Disconnect remote session'**
  String get dtuRemoteAssistRevokeRemoteSession;

  /// No description provided for @dtu4gConnectedSummary.
  ///
  /// In en, this message translates to:
  /// **'Connected · {mode}'**
  String dtu4gConnectedSummary(String mode);

  /// No description provided for @dtu4gGpsInterval.
  ///
  /// In en, this message translates to:
  /// **'GPS update interval'**
  String get dtu4gGpsInterval;

  /// No description provided for @dtu4gGpsIntervalCurrent.
  ///
  /// In en, this message translates to:
  /// **'Module setting: {seconds}s'**
  String dtu4gGpsIntervalCurrent(int seconds);

  /// No description provided for @dtu4gGpsIntervalApply.
  ///
  /// In en, this message translates to:
  /// **'Apply GPS interval'**
  String get dtu4gGpsIntervalApply;

  /// No description provided for @dtu4gGpsIntervalRangeError.
  ///
  /// In en, this message translates to:
  /// **'GPS interval must be 1–60 seconds'**
  String get dtu4gGpsIntervalRangeError;

  /// No description provided for @dtu4gLbsLocate.
  ///
  /// In en, this message translates to:
  /// **'Cell tower (LBS)'**
  String get dtu4gLbsLocate;

  /// No description provided for @dtu4gLastRefresh.
  ///
  /// In en, this message translates to:
  /// **'Last refresh: {time}'**
  String dtu4gLastRefresh(String time);

  /// No description provided for @dtu4gMgmtRequiredForWrite.
  ///
  /// In en, this message translates to:
  /// **'Management channel offline; writes disabled'**
  String get dtu4gMgmtRequiredForWrite;

  /// No description provided for @dtu4gRebootConfirm.
  ///
  /// In en, this message translates to:
  /// **'Reboot the 4G module? Connection will pause briefly.'**
  String get dtu4gRebootConfirm;

  /// No description provided for @dtu4gTrackHistory.
  ///
  /// In en, this message translates to:
  /// **'Track history'**
  String get dtu4gTrackHistory;

  /// No description provided for @dtu4gTrackFrom.
  ///
  /// In en, this message translates to:
  /// **'From'**
  String get dtu4gTrackFrom;

  /// No description provided for @dtu4gTrackTo.
  ///
  /// In en, this message translates to:
  /// **'To'**
  String get dtu4gTrackTo;

  /// No description provided for @dtu4gTrackQuery.
  ///
  /// In en, this message translates to:
  /// **'Query track'**
  String get dtu4gTrackQuery;

  /// No description provided for @dtu4gTrackPointCount.
  ///
  /// In en, this message translates to:
  /// **'{count} points'**
  String dtu4gTrackPointCount(int count);

  /// No description provided for @dtu4gTrackShowOnMap.
  ///
  /// In en, this message translates to:
  /// **'Show on main map'**
  String get dtu4gTrackShowOnMap;

  /// No description provided for @dtu4gTrackShownOnMap.
  ///
  /// In en, this message translates to:
  /// **'Track overlay enabled on main map'**
  String get dtu4gTrackShownOnMap;

  /// No description provided for @dtu4gTrackEmpty.
  ///
  /// In en, this message translates to:
  /// **'No track data'**
  String get dtu4gTrackEmpty;

  /// No description provided for @dtu4gTrackHideOnMap.
  ///
  /// In en, this message translates to:
  /// **'Clear map track'**
  String get dtu4gTrackHideOnMap;

  /// No description provided for @dtu4gNavigate.
  ///
  /// In en, this message translates to:
  /// **'Navigate'**
  String get dtu4gNavigate;

  /// No description provided for @dtu4gCopyCoordinates.
  ///
  /// In en, this message translates to:
  /// **'Copy coordinates'**
  String get dtu4gCopyCoordinates;

  /// No description provided for @dtu4gCoordinatesCopied.
  ///
  /// In en, this message translates to:
  /// **'Coordinates copied to clipboard'**
  String get dtu4gCoordinatesCopied;

  /// No description provided for @dtu4gNavigateTarget.
  ///
  /// In en, this message translates to:
  /// **'4G locator'**
  String get dtu4gNavigateTarget;

  /// No description provided for @dtu4gNavigateFallbackCopied.
  ///
  /// In en, this message translates to:
  /// **'No map app found; coordinates copied to clipboard'**
  String get dtu4gNavigateFallbackCopied;

  /// No description provided for @dtu4gStatusNoResponse.
  ///
  /// In en, this message translates to:
  /// **'Online·unresponsive'**
  String get dtu4gStatusNoResponse;

  /// No description provided for @dtu4gStatusGpsStale.
  ///
  /// In en, this message translates to:
  /// **'Online·GPS stale'**
  String get dtu4gStatusGpsStale;

  /// No description provided for @dtu4gStatusNoResponseHint.
  ///
  /// In en, this message translates to:
  /// **'TCP is up but no module data for 3+ minutes; module may be hung'**
  String get dtu4gStatusNoResponseHint;

  /// No description provided for @dtu4gLastSeen.
  ///
  /// In en, this message translates to:
  /// **'Last activity: {time}'**
  String dtu4gLastSeen(String time);

  /// No description provided for @dtuModuleStatusTitle.
  ///
  /// In en, this message translates to:
  /// **'Module status'**
  String get dtuModuleStatusTitle;

  /// No description provided for @dtuModuleRefresh.
  ///
  /// In en, this message translates to:
  /// **'Refresh'**
  String get dtuModuleRefresh;

  /// No description provided for @dtuModuleMgmtOnline.
  ///
  /// In en, this message translates to:
  /// **'Mgmt channel online'**
  String get dtuModuleMgmtOnline;

  /// No description provided for @dtuModuleMgmtOffline.
  ///
  /// In en, this message translates to:
  /// **'Mgmt channel offline'**
  String get dtuModuleMgmtOffline;

  /// No description provided for @dtuModuleCsq.
  ///
  /// In en, this message translates to:
  /// **'Signal CSQ'**
  String get dtuModuleCsq;

  /// No description provided for @dtuModuleVbat.
  ///
  /// In en, this message translates to:
  /// **'Battery level'**
  String get dtuModuleVbat;

  /// No description provided for @dtuModuleIccid.
  ///
  /// In en, this message translates to:
  /// **'ICCID'**
  String get dtuModuleIccid;

  /// No description provided for @dtuModuleFirmware.
  ///
  /// In en, this message translates to:
  /// **'Firmware'**
  String get dtuModuleFirmware;

  /// No description provided for @dtuModuleRefreshFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to refresh module status'**
  String get dtuModuleRefreshFailed;

  /// No description provided for @dtuModuleSelectImeiFirst.
  ///
  /// In en, this message translates to:
  /// **'Select an IMEI first'**
  String get dtuModuleSelectImeiFirst;

  /// No description provided for @dtuModuleAdvancedTitle.
  ///
  /// In en, this message translates to:
  /// **'Advanced parameters'**
  String get dtuModuleAdvancedTitle;

  /// No description provided for @dtuModuleGetCmd.
  ///
  /// In en, this message translates to:
  /// **'Query command (config,get,...)'**
  String get dtuModuleGetCmd;

  /// No description provided for @dtuModuleSetCmd.
  ///
  /// In en, this message translates to:
  /// **'Set command (config,set,...)'**
  String get dtuModuleSetCmd;

  /// No description provided for @dtuModuleSendQuery.
  ///
  /// In en, this message translates to:
  /// **'Query'**
  String get dtuModuleSendQuery;

  /// No description provided for @dtuModuleSendSet.
  ///
  /// In en, this message translates to:
  /// **'Set'**
  String get dtuModuleSendSet;

  /// No description provided for @dtuModuleSetConfirm.
  ///
  /// In en, this message translates to:
  /// **'Send this set command to the module? Network may drop briefly; MAVLink may take 10–30 s to recover.'**
  String get dtuModuleSetConfirm;

  /// No description provided for @dtuModuleSetSuccess.
  ///
  /// In en, this message translates to:
  /// **'Set command sent'**
  String get dtuModuleSetSuccess;

  /// No description provided for @dtuModuleSetFailed.
  ///
  /// In en, this message translates to:
  /// **'Set failed'**
  String get dtuModuleSetFailed;

  /// No description provided for @dtuModuleCmdResult.
  ///
  /// In en, this message translates to:
  /// **'Response'**
  String get dtuModuleCmdResult;

  /// No description provided for @dtuModuleNoData.
  ///
  /// In en, this message translates to:
  /// **'No data'**
  String get dtuModuleNoData;

  /// No description provided for @dtuModuleVbatValue.
  ///
  /// In en, this message translates to:
  /// **'{value}%'**
  String dtuModuleVbatValue(String value);

  /// No description provided for @dtuModuleVbatMv.
  ///
  /// In en, this message translates to:
  /// **'{value} mV'**
  String dtuModuleVbatMv(String value);

  /// No description provided for @dtuModuleConnectionTitle.
  ///
  /// In en, this message translates to:
  /// **'Connection'**
  String get dtuModuleConnectionTitle;

  /// No description provided for @dtuModuleDtuChannel.
  ///
  /// In en, this message translates to:
  /// **'DTU link'**
  String get dtuModuleDtuChannel;

  /// No description provided for @dtuModuleAgcChannel.
  ///
  /// In en, this message translates to:
  /// **'AGC client'**
  String get dtuModuleAgcChannel;

  /// No description provided for @dtuModuleMgmtChannel.
  ///
  /// In en, this message translates to:
  /// **'Mgmt channel'**
  String get dtuModuleMgmtChannel;

  /// No description provided for @dtuModuleAgcOnline.
  ///
  /// In en, this message translates to:
  /// **'AGC online'**
  String get dtuModuleAgcOnline;

  /// No description provided for @dtuModuleAgcOffline.
  ///
  /// In en, this message translates to:
  /// **'AGC offline'**
  String get dtuModuleAgcOffline;

  /// No description provided for @dtuModuleGps.
  ///
  /// In en, this message translates to:
  /// **'GPS'**
  String get dtuModuleGps;

  /// No description provided for @dtuModuleGpsFormat.
  ///
  /// In en, this message translates to:
  /// **'{lat}, {lon}'**
  String dtuModuleGpsFormat(String lat, String lon);

  /// No description provided for @dtuModuleQuickRead.
  ///
  /// In en, this message translates to:
  /// **'Quick read'**
  String get dtuModuleQuickRead;

  /// No description provided for @dtuModuleQuickSet.
  ///
  /// In en, this message translates to:
  /// **'Quick set (tap to fill, then edit)'**
  String get dtuModuleQuickSet;

  /// No description provided for @dtuModuleCustomQuery.
  ///
  /// In en, this message translates to:
  /// **'Custom query'**
  String get dtuModuleCustomQuery;

  /// No description provided for @dtuModuleCustomSet.
  ///
  /// In en, this message translates to:
  /// **'Custom set'**
  String get dtuModuleCustomSet;

  /// No description provided for @dtuModuleReboot.
  ///
  /// In en, this message translates to:
  /// **'Reboot'**
  String get dtuModuleReboot;

  /// No description provided for @dtuModuleRebootViaDtuPair.
  ///
  /// In en, this message translates to:
  /// **'Remote reboot is available when data link is online, even if management channel has no uplink'**
  String get dtuModuleRebootViaDtuPair;

  /// No description provided for @dtuModuleInvalidToken.
  ///
  /// In en, this message translates to:
  /// **'Session expired. Please sign in again.'**
  String get dtuModuleInvalidToken;

  /// No description provided for @dtuModuleUpdatedAt.
  ///
  /// In en, this message translates to:
  /// **'Updated'**
  String get dtuModuleUpdatedAt;

  /// No description provided for @dtuModuleTapToExpand.
  ///
  /// In en, this message translates to:
  /// **'Module config'**
  String get dtuModuleTapToExpand;

  /// No description provided for @dtuImeiBindingTitle.
  ///
  /// In en, this message translates to:
  /// **'IMEI Bindings'**
  String get dtuImeiBindingTitle;

  /// No description provided for @dtuImeiAdd.
  ///
  /// In en, this message translates to:
  /// **'Add IMEI'**
  String get dtuImeiAdd;

  /// No description provided for @dtuImeiAlias.
  ///
  /// In en, this message translates to:
  /// **'Alias (optional)'**
  String get dtuImeiAlias;

  /// No description provided for @dtuImeiInputHint.
  ///
  /// In en, this message translates to:
  /// **'15-digit IMEI'**
  String get dtuImeiInputHint;

  /// No description provided for @dtuImeiBindSuccess.
  ///
  /// In en, this message translates to:
  /// **'IMEI bound successfully'**
  String get dtuImeiBindSuccess;

  /// No description provided for @dtuImeiBindFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to bind IMEI'**
  String get dtuImeiBindFailed;

  /// No description provided for @dtuImeiUnbindConfirm.
  ///
  /// In en, this message translates to:
  /// **'Unbind this IMEI?'**
  String get dtuImeiUnbindConfirm;

  /// No description provided for @dtuImeiUnbindSuccess.
  ///
  /// In en, this message translates to:
  /// **'Unbound'**
  String get dtuImeiUnbindSuccess;

  /// No description provided for @dtuImeiAlreadyBound.
  ///
  /// In en, this message translates to:
  /// **'This IMEI is already bound to another account'**
  String get dtuImeiAlreadyBound;

  /// No description provided for @dtuImeiMustBe15Digits.
  ///
  /// In en, this message translates to:
  /// **'IMEI must be exactly 15 digits'**
  String get dtuImeiMustBe15Digits;

  /// No description provided for @dtuImeiInvalid.
  ///
  /// In en, this message translates to:
  /// **'Invalid IMEI'**
  String get dtuImeiInvalid;

  /// No description provided for @dtuImeiBindingNotFound.
  ///
  /// In en, this message translates to:
  /// **'IMEI binding not found'**
  String get dtuImeiBindingNotFound;

  /// No description provided for @dtuImeiNotBoundToUser.
  ///
  /// In en, this message translates to:
  /// **'This IMEI is not bound to your account'**
  String get dtuImeiNotBoundToUser;

  /// No description provided for @dtuCloudRequestFailed.
  ///
  /// In en, this message translates to:
  /// **'Request failed'**
  String get dtuCloudRequestFailed;

  /// No description provided for @dtuModuleCmdTimeout.
  ///
  /// In en, this message translates to:
  /// **'Module command timed out. Please try again later.'**
  String get dtuModuleCmdTimeout;

  /// No description provided for @dtuModuleRebootUnverified.
  ///
  /// In en, this message translates to:
  /// **'Reboot command was sent, but the module did not disconnect. Enable remote control in Web UI (Basic → Remote control = On) and ensure channel 2 is connected on port 5002.'**
  String get dtuModuleRebootUnverified;

  /// No description provided for @dtuCloudApiOutdated.
  ///
  /// In en, this message translates to:
  /// **'4G data link service is outdated and missing module management APIs. Please ask the administrator to update the cloud server.'**
  String get dtuCloudApiOutdated;

  /// No description provided for @dtuModuleMgmtOfflineHint.
  ///
  /// In en, this message translates to:
  /// **'Management channel offline. Ensure DTU channel 2 is configured for port 5002 and remote control is enabled.'**
  String get dtuModuleMgmtOfflineHint;

  /// No description provided for @dtuCloudServiceUnavailable.
  ///
  /// In en, this message translates to:
  /// **'4G data link service temporarily unavailable ({status}). Please try again later.'**
  String dtuCloudServiceUnavailable(int status);

  /// No description provided for @dtuModuleStatusResponseError.
  ///
  /// In en, this message translates to:
  /// **'Unexpected status response'**
  String get dtuModuleStatusResponseError;

  /// No description provided for @dtuModuleCmdEmpty.
  ///
  /// In en, this message translates to:
  /// **'Command cannot be empty'**
  String get dtuModuleCmdEmpty;

  /// No description provided for @dtuModuleCmdNotAllowed.
  ///
  /// In en, this message translates to:
  /// **'Command not allowed'**
  String get dtuModuleCmdNotAllowed;

  /// No description provided for @dtuModuleCmdResponseError.
  ///
  /// In en, this message translates to:
  /// **'Unexpected command response'**
  String get dtuModuleCmdResponseError;

  /// No description provided for @dtuModuleTelemetryResponseError.
  ///
  /// In en, this message translates to:
  /// **'Unexpected telemetry response'**
  String get dtuModuleTelemetryResponseError;

  /// No description provided for @dtuCloudTrackStorageNotConfigured.
  ///
  /// In en, this message translates to:
  /// **'Track storage is not configured on the server'**
  String get dtuCloudTrackStorageNotConfigured;

  /// No description provided for @dtuCloudRankingsNotConfigured.
  ///
  /// In en, this message translates to:
  /// **'Speed rankings are not configured on the server'**
  String get dtuCloudRankingsNotConfigured;

  /// No description provided for @dtuSpeedTestUploadTitle.
  ///
  /// In en, this message translates to:
  /// **'Speed test complete'**
  String get dtuSpeedTestUploadTitle;

  /// No description provided for @dtuSpeedTestUploadMessage.
  ///
  /// In en, this message translates to:
  /// **'Max speed {speed} km/h{duration}. Upload to RC speed rankings?'**
  String dtuSpeedTestUploadMessage(String speed, String duration);

  /// No description provided for @dtuSpeedTestUploadConfirm.
  ///
  /// In en, this message translates to:
  /// **'Upload to rankings'**
  String get dtuSpeedTestUploadConfirm;

  /// No description provided for @dtuSpeedTestSkipUpload.
  ///
  /// In en, this message translates to:
  /// **'Not now'**
  String get dtuSpeedTestSkipUpload;

  /// No description provided for @dtuSpeedMyRecords.
  ///
  /// In en, this message translates to:
  /// **'My speed tests'**
  String get dtuSpeedMyRecords;

  /// No description provided for @dtuSpeedRecordUploaded.
  ///
  /// In en, this message translates to:
  /// **'Uploaded'**
  String get dtuSpeedRecordUploaded;

  /// No description provided for @dtuSpeedRecordPending.
  ///
  /// In en, this message translates to:
  /// **'Not uploaded'**
  String get dtuSpeedRecordPending;

  /// No description provided for @dtuSpeedRecordUpload.
  ///
  /// In en, this message translates to:
  /// **'Upload'**
  String get dtuSpeedRecordUpload;

  /// No description provided for @dtuSpeedRecordDelete.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get dtuSpeedRecordDelete;

  /// No description provided for @dtuSpeedRecordDeleteConfirm.
  ///
  /// In en, this message translates to:
  /// **'Delete this uploaded record? It will be removed from rankings.'**
  String get dtuSpeedRecordDeleteConfirm;

  /// No description provided for @dtuSpeedRecordDeleteLocalConfirm.
  ///
  /// In en, this message translates to:
  /// **'Delete this local record?'**
  String get dtuSpeedRecordDeleteLocalConfirm;

  /// No description provided for @dtuSpeedUploadSuccess.
  ///
  /// In en, this message translates to:
  /// **'Uploaded to rankings'**
  String get dtuSpeedUploadSuccess;

  /// No description provided for @dtuSpeedUploadFailed.
  ///
  /// In en, this message translates to:
  /// **'Upload failed, please retry'**
  String get dtuSpeedUploadFailed;

  /// No description provided for @dtuSpeedNoRecords.
  ///
  /// In en, this message translates to:
  /// **'No speed tests yet. Finish a test to see records here'**
  String get dtuSpeedNoRecords;

  /// No description provided for @pleaseEnterValidPort.
  ///
  /// In en, this message translates to:
  /// **'Please enter a valid port'**
  String get pleaseEnterValidPort;

  /// No description provided for @pleaseEnterHostAddress.
  ///
  /// In en, this message translates to:
  /// **'Please enter host address'**
  String get pleaseEnterHostAddress;

  /// No description provided for @udpConnectionSuccess.
  ///
  /// In en, this message translates to:
  /// **'UDP connection successful'**
  String get udpConnectionSuccess;

  /// No description provided for @udpConnectionFailed.
  ///
  /// In en, this message translates to:
  /// **'UDP connection failed'**
  String get udpConnectionFailed;

  /// No description provided for @disconnected.
  ///
  /// In en, this message translates to:
  /// **'Disconnected'**
  String get disconnected;

  /// No description provided for @disconnectErrorRetry.
  ///
  /// In en, this message translates to:
  /// **'An error occurred while disconnecting, please try again.'**
  String get disconnectErrorRetry;

  /// No description provided for @usbResetWithDtrRtsOnConnect.
  ///
  /// In en, this message translates to:
  /// **'Reset FC with DTR/RTS on connect (default: off)'**
  String get usbResetWithDtrRtsOnConnect;

  /// No description provided for @usbAutoConnectFlightController.
  ///
  /// In en, this message translates to:
  /// **'Auto-connect USB flight controller (Pixhawk/ArduPilot on plug-in or startup)'**
  String get usbAutoConnectFlightController;

  /// No description provided for @usbAutoConnectSikRadio.
  ///
  /// In en, this message translates to:
  /// **'Auto-connect USB SiK radio'**
  String get usbAutoConnectSikRadio;

  /// No description provided for @usbLatencyDebugHint.
  ///
  /// In en, this message translates to:
  /// **'Debug hint: disconnect non-USB link first for USB latency test.'**
  String get usbLatencyDebugHint;

  /// No description provided for @serverMode.
  ///
  /// In en, this message translates to:
  /// **'Server Mode'**
  String get serverMode;

  /// No description provided for @clientMode.
  ///
  /// In en, this message translates to:
  /// **'Client Mode'**
  String get clientMode;

  /// No description provided for @serverModeDescription.
  ///
  /// In en, this message translates to:
  /// **'Server Mode: Bind to specified port to receive data'**
  String get serverModeDescription;

  /// No description provided for @clientModeDescription.
  ///
  /// In en, this message translates to:
  /// **'Client Mode: Send data to specified address'**
  String get clientModeDescription;

  /// No description provided for @flightLogReplay.
  ///
  /// In en, this message translates to:
  /// **'Flight Log Replay'**
  String get flightLogReplay;

  /// No description provided for @back.
  ///
  /// In en, this message translates to:
  /// **'Back'**
  String get back;

  /// No description provided for @map.
  ///
  /// In en, this message translates to:
  /// **'Map'**
  String get map;

  /// No description provided for @goToStart.
  ///
  /// In en, this message translates to:
  /// **'Go to Start'**
  String get goToStart;

  /// No description provided for @play.
  ///
  /// In en, this message translates to:
  /// **'Play'**
  String get play;

  /// No description provided for @stop.
  ///
  /// In en, this message translates to:
  /// **'Stop'**
  String get stop;

  /// No description provided for @followAircraft.
  ///
  /// In en, this message translates to:
  /// **'Follow Aircraft'**
  String get followAircraft;

  /// No description provided for @closeFollow.
  ///
  /// In en, this message translates to:
  /// **'Close Follow'**
  String get closeFollow;

  /// No description provided for @fitPath.
  ///
  /// In en, this message translates to:
  /// **'Fit Path'**
  String get fitPath;

  /// No description provided for @parameterSelection.
  ///
  /// In en, this message translates to:
  /// **'Parameter Selection'**
  String get parameterSelection;

  /// No description provided for @viewChart.
  ///
  /// In en, this message translates to:
  /// **'View Chart'**
  String get viewChart;

  /// No description provided for @pleaseSelectParameterToDisplay.
  ///
  /// In en, this message translates to:
  /// **'Please select a parameter to display first'**
  String get pleaseSelectParameterToDisplay;

  /// No description provided for @noGps.
  ///
  /// In en, this message translates to:
  /// **'No GPS'**
  String get noGps;

  /// No description provided for @noLock.
  ///
  /// In en, this message translates to:
  /// **'No Lock'**
  String get noLock;

  /// No description provided for @parseTimeout.
  ///
  /// In en, this message translates to:
  /// **'Parse timeout, please check if file is corrupted or too large'**
  String get parseTimeout;

  /// No description provided for @loadLogFileFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to load log file'**
  String get loadLogFileFailed;

  /// No description provided for @unableToOpenUrl.
  ///
  /// In en, this message translates to:
  /// **'Unable to open URL\n\nPlease check network connection or if URL is valid.'**
  String get unableToOpenUrl;

  /// No description provided for @openSystemBrowserFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to open system browser'**
  String get openSystemBrowserFailed;

  /// No description provided for @loadFailed.
  ///
  /// In en, this message translates to:
  /// **'Load Failed'**
  String get loadFailed;

  /// No description provided for @unknownError.
  ///
  /// In en, this message translates to:
  /// **'Unknown Error'**
  String get unknownError;

  /// No description provided for @downloadWebview2Runtime.
  ///
  /// In en, this message translates to:
  /// **'Download WebView2 Runtime'**
  String get downloadWebview2Runtime;

  /// No description provided for @solution.
  ///
  /// In en, this message translates to:
  /// **'Solution'**
  String get solution;

  /// No description provided for @checkWebviewPlugin.
  ///
  /// In en, this message translates to:
  /// **'If the problem persists, please check if the webview_flutter_windows plugin is correctly installed.'**
  String get checkWebviewPlugin;

  /// No description provided for @lock2d.
  ///
  /// In en, this message translates to:
  /// **'2D Lock'**
  String get lock2d;

  /// No description provided for @lock3d.
  ///
  /// In en, this message translates to:
  /// **'3D Lock'**
  String get lock3d;

  /// No description provided for @dgps.
  ///
  /// In en, this message translates to:
  /// **'DGPS'**
  String get dgps;

  /// No description provided for @rtkFloat.
  ///
  /// In en, this message translates to:
  /// **'RTK Float'**
  String get rtkFloat;

  /// No description provided for @rtkFixed.
  ///
  /// In en, this message translates to:
  /// **'RTK Fixed'**
  String get rtkFixed;

  /// No description provided for @calibrationProgress.
  ///
  /// In en, this message translates to:
  /// **'Calibration Progress'**
  String get calibrationProgress;

  /// No description provided for @calibrationFailed.
  ///
  /// In en, this message translates to:
  /// **'Calibration Failed'**
  String get calibrationFailed;

  /// No description provided for @commandDenied.
  ///
  /// In en, this message translates to:
  /// **'Command denied (Possible reasons: Flight controller is unlocked, flight mode not allowed, other calibration in progress)'**
  String get commandDenied;

  /// No description provided for @levelCalibrationNotSupported.
  ///
  /// In en, this message translates to:
  /// **'Level calibration not supported\nThis firmware version may not support level calibration (param5=2)\nSuggestion: Try using \"6-Point Calibration\" feature, or update flight controller firmware to latest version'**
  String get levelCalibrationNotSupported;

  /// No description provided for @sixPointCalibrationNotSupported.
  ///
  /// In en, this message translates to:
  /// **'6-Point calibration not supported\nThis firmware version may not support 6-point calibration (param5=1)\n\nSuggestions:\n1. Try using \"Level Calibration\" feature\n2. Check if flight controller firmware is ArduPilot\n3. Update flight controller firmware to latest version\n4. Confirm flight controller hardware supports accelerometer calibration'**
  String get sixPointCalibrationNotSupported;

  /// No description provided for @commandNotSupported.
  ///
  /// In en, this message translates to:
  /// **'Command not supported (Possible reasons: Firmware version not supported, hardware not supported)'**
  String get commandNotSupported;

  /// No description provided for @commandExecutionFailed.
  ///
  /// In en, this message translates to:
  /// **'Command execution failed (Possible reasons: Sensor failure, calibration parameter error)'**
  String get commandExecutionFailed;

  /// No description provided for @commandExecutionFailedGeneral.
  ///
  /// In en, this message translates to:
  /// **'Command execution failed'**
  String get commandExecutionFailedGeneral;

  /// No description provided for @placeAircraftLevel.
  ///
  /// In en, this message translates to:
  /// **'Please place the aircraft level (right side up), keep still, and click \"Next Step\" when ready'**
  String get placeAircraftLevel;

  /// No description provided for @levelCalibrationSuccess.
  ///
  /// In en, this message translates to:
  /// **'Level calibration successful'**
  String get levelCalibrationSuccess;

  /// No description provided for @nextStep.
  ///
  /// In en, this message translates to:
  /// **'Next Step'**
  String get nextStep;

  /// No description provided for @currentStep.
  ///
  /// In en, this message translates to:
  /// **'Current Step'**
  String get currentStep;

  /// No description provided for @calibrationInstructions.
  ///
  /// In en, this message translates to:
  /// **'Calibration Instructions'**
  String get calibrationInstructions;

  /// No description provided for @calibrating.
  ///
  /// In en, this message translates to:
  /// **'Calibrating...'**
  String get calibrating;

  /// No description provided for @calibrationStatus.
  ///
  /// In en, this message translates to:
  /// **'Status'**
  String get calibrationStatus;

  /// No description provided for @calibrationInProgress.
  ///
  /// In en, this message translates to:
  /// **'Calibration in progress...'**
  String get calibrationInProgress;

  /// No description provided for @pleasePlaceAircraft.
  ///
  /// In en, this message translates to:
  /// **'Keep the current orientation stable, click the \"Next Step\" button on the left when ready'**
  String get pleasePlaceAircraft;

  /// No description provided for @fcPromptClickNext.
  ///
  /// In en, this message translates to:
  /// **'Flight controller prompt: Click the \"Next Step\" button on the left to continue'**
  String get fcPromptClickNext;

  /// No description provided for @accelCalStatusSucceededSuffix.
  ///
  /// In en, this message translates to:
  /// **'succeeded'**
  String get accelCalStatusSucceededSuffix;

  /// No description provided for @accelCalStatusFailedSuffix.
  ///
  /// In en, this message translates to:
  /// **'failed'**
  String get accelCalStatusFailedSuffix;

  /// No description provided for @accelCalPlaceLevelPressKey.
  ///
  /// In en, this message translates to:
  /// **'Place the vehicle level, then press any key to confirm.'**
  String get accelCalPlaceLevelPressKey;

  /// No description provided for @accelCalPlaceLeftPressKey.
  ///
  /// In en, this message translates to:
  /// **'Place the vehicle on its LEFT side down, then press any key to confirm.'**
  String get accelCalPlaceLeftPressKey;

  /// No description provided for @accelCalPlaceRightPressKey.
  ///
  /// In en, this message translates to:
  /// **'Place the vehicle on its RIGHT side down, then press any key to confirm.'**
  String get accelCalPlaceRightPressKey;

  /// No description provided for @accelCalPlaceNoseDownPressKey.
  ///
  /// In en, this message translates to:
  /// **'Place the vehicle nose DOWN, then press any key to confirm.'**
  String get accelCalPlaceNoseDownPressKey;

  /// No description provided for @accelCalPlaceNoseUpPressKey.
  ///
  /// In en, this message translates to:
  /// **'Place the vehicle nose UP, then press any key to confirm.'**
  String get accelCalPlaceNoseUpPressKey;

  /// No description provided for @accelCalPlaceOnBackPressKey.
  ///
  /// In en, this message translates to:
  /// **'Place the vehicle on its BACK (upside down), then press any key to confirm.'**
  String get accelCalPlaceOnBackPressKey;

  /// No description provided for @calibrationInstructions6Point.
  ///
  /// In en, this message translates to:
  /// **'6-Point Calibration Instructions:'**
  String get calibrationInstructions6Point;

  /// No description provided for @calibrationInstructions6PointContent.
  ///
  /// In en, this message translates to:
  /// **'1. Place the aircraft in 6 different orientations\n2. Click the \"Start Calibration\" button on the right\n3. Follow the flight controller prompts, place the aircraft in 6 positions in sequence\n4. Keep each position stable, click the \"Next Step\" button when ready'**
  String get calibrationInstructions6PointContent;

  /// No description provided for @levelCalibrationInstructions.
  ///
  /// In en, this message translates to:
  /// **'Level Calibration Instructions:'**
  String get levelCalibrationInstructions;

  /// No description provided for @levelCalibrationInstructionsContent.
  ///
  /// In en, this message translates to:
  /// **'1. Place the aircraft level (right side up)\n2. Click the \"Start Calibration\" button on the right\n3. Keep still, click the \"Next Step\" button when ready'**
  String get levelCalibrationInstructionsContent;

  /// No description provided for @compassCalibrationProgress.
  ///
  /// In en, this message translates to:
  /// **'Calibration Progress'**
  String get compassCalibrationProgress;

  /// No description provided for @compassCalibrationStep.
  ///
  /// In en, this message translates to:
  /// **'Step'**
  String get compassCalibrationStep;

  /// No description provided for @compassCalibrationPreparing.
  ///
  /// In en, this message translates to:
  /// **'Preparing...'**
  String get compassCalibrationPreparing;

  /// No description provided for @compassCalibrationInstructions.
  ///
  /// In en, this message translates to:
  /// **'Calibration Instructions:'**
  String get compassCalibrationInstructions;

  /// No description provided for @compassCalibrationInstructionsContent.
  ///
  /// In en, this message translates to:
  /// **'1. Place the aircraft on a level surface\n2. Rotate the aircraft as prompted by the flight controller\n3. Click the \"Start Calibration\" button'**
  String get compassCalibrationInstructionsContent;

  /// No description provided for @compassCalibrationFailedCommand.
  ///
  /// In en, this message translates to:
  /// **'Calibration failed: Command send failed'**
  String get compassCalibrationFailedCommand;

  /// No description provided for @compassCalibrationFallback.
  ///
  /// In en, this message translates to:
  /// **'Fell back to standard calibration method (424)...'**
  String get compassCalibrationFallback;

  /// No description provided for @compassCalibrationFallbackFailed.
  ///
  /// In en, this message translates to:
  /// **'Calibration failed: Fallback command failed'**
  String get compassCalibrationFallbackFailed;

  /// No description provided for @compassCalibrationAllFailed.
  ///
  /// In en, this message translates to:
  /// **'Calibration failed: All commands failed'**
  String get compassCalibrationAllFailed;

  /// No description provided for @compassCalibrationFallback241.
  ///
  /// In en, this message translates to:
  /// **'Fell back to basic calibration method (241)...'**
  String get compassCalibrationFallback241;

  /// No description provided for @compassCalibrationNotSupported.
  ///
  /// In en, this message translates to:
  /// **'Calibration failed: Flight controller does not support compass calibration command\n\nTried all fallback methods (42424 -> 424 -> 241), but all failed'**
  String get compassCalibrationNotSupported;

  /// No description provided for @compassCalFailureHeadlineGeneric.
  ///
  /// In en, this message translates to:
  /// **'Compass calibration could not be started.'**
  String get compassCalFailureHeadlineGeneric;

  /// No description provided for @compassCalFailureHeadlineDenied.
  ///
  /// In en, this message translates to:
  /// **'The flight controller denied the compass calibration request (often: must be disarmed, safety switch, or prearm checks).'**
  String get compassCalFailureHeadlineDenied;

  /// No description provided for @compassCalFailureHeadlineUnsupported.
  ///
  /// In en, this message translates to:
  /// **'The flight controller reports this start-calibration command is unsupported (firmware or vehicle type).'**
  String get compassCalFailureHeadlineUnsupported;

  /// No description provided for @compassCalFailureHeadlineFailed.
  ///
  /// In en, this message translates to:
  /// **'The flight controller returned FAILED and did not enter compass calibration.'**
  String get compassCalFailureHeadlineFailed;

  /// No description provided for @compassCalFailureCommandsLine.
  ///
  /// In en, this message translates to:
  /// **'Start commands actually sent this session: {commands}'**
  String compassCalFailureCommandsLine(String commands);

  /// No description provided for @compassCalFailureCommandsUnknown.
  ///
  /// In en, this message translates to:
  /// **'Could not record the sent command sequence (see debug log tag COMPASS_CAL_DIAG).'**
  String get compassCalFailureCommandsUnknown;

  /// No description provided for @compassCalFailureLastAckLine.
  ///
  /// In en, this message translates to:
  /// **'Last COMMAND_ACK: command {commandId}, result {resultCode} ({resultMeaning})'**
  String compassCalFailureLastAckLine(
      int commandId, int resultCode, String resultMeaning);

  /// No description provided for @compassCalMavlinkResultAccepted.
  ///
  /// In en, this message translates to:
  /// **'Accepted'**
  String get compassCalMavlinkResultAccepted;

  /// No description provided for @compassCalMavlinkResultTempRejected.
  ///
  /// In en, this message translates to:
  /// **'Temporarily rejected'**
  String get compassCalMavlinkResultTempRejected;

  /// No description provided for @compassCalMavlinkResultDenied.
  ///
  /// In en, this message translates to:
  /// **'Denied'**
  String get compassCalMavlinkResultDenied;

  /// No description provided for @compassCalMavlinkResultUnsupported.
  ///
  /// In en, this message translates to:
  /// **'Unsupported'**
  String get compassCalMavlinkResultUnsupported;

  /// No description provided for @compassCalMavlinkResultFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed'**
  String get compassCalMavlinkResultFailed;

  /// No description provided for @compassCalMavlinkResultInProgress.
  ///
  /// In en, this message translates to:
  /// **'In progress'**
  String get compassCalMavlinkResultInProgress;

  /// No description provided for @compassCalMavlinkResultCancelled.
  ///
  /// In en, this message translates to:
  /// **'Cancelled'**
  String get compassCalMavlinkResultCancelled;

  /// No description provided for @compassCalMavlinkResultUnknown.
  ///
  /// In en, this message translates to:
  /// **'Unlisted result code ({code})'**
  String compassCalMavlinkResultUnknown(int code);

  /// No description provided for @compassCalibrationAllCommandsFailed.
  ///
  /// In en, this message translates to:
  /// **'Calibration failed: All calibration commands failed'**
  String get compassCalibrationAllCommandsFailed;

  /// No description provided for @compassCalibrationSuccess.
  ///
  /// In en, this message translates to:
  /// **'Calibration successful'**
  String get compassCalibrationSuccess;

  /// No description provided for @compassCalibrationFailedStatus.
  ///
  /// In en, this message translates to:
  /// **'Calibration failed'**
  String get compassCalibrationFailedStatus;

  /// No description provided for @cancelCompassCalibration.
  ///
  /// In en, this message translates to:
  /// **'Cancel Calibration'**
  String get cancelCompassCalibration;

  /// No description provided for @airspeedCalibrationAccepted.
  ///
  /// In en, this message translates to:
  /// **'Calibration accepted'**
  String get airspeedCalibrationAccepted;

  /// No description provided for @airspeedCalibrationTemporarilyRejected.
  ///
  /// In en, this message translates to:
  /// **'Calibration temporarily rejected'**
  String get airspeedCalibrationTemporarilyRejected;

  /// No description provided for @airspeedCalibrationInProgress.
  ///
  /// In en, this message translates to:
  /// **'Calibration in progress'**
  String get airspeedCalibrationInProgress;

  /// No description provided for @airspeedCalibrationDenied.
  ///
  /// In en, this message translates to:
  /// **'Calibration denied'**
  String get airspeedCalibrationDenied;

  /// No description provided for @airspeedCalibrationUnsupported.
  ///
  /// In en, this message translates to:
  /// **'Calibration unsupported'**
  String get airspeedCalibrationUnsupported;

  /// No description provided for @airspeedCalibrationFailed.
  ///
  /// In en, this message translates to:
  /// **'Calibration failed'**
  String get airspeedCalibrationFailed;

  /// No description provided for @airspeedCalibrationFallbackFailed.
  ///
  /// In en, this message translates to:
  /// **'Calibration failed: Command send failed (fallback method)'**
  String get airspeedCalibrationFallbackFailed;

  /// No description provided for @airspeedCalibrationNotSupported.
  ///
  /// In en, this message translates to:
  /// **'Calibration failed: Flight controller does not support airspeed calibration command\n\nTried:\n1. param6=2.0 (Airspeed calibration)\n2. param3=1.0 (Barometer and airspeed calibration)\n\nSuggestions:\n1. Check flight controller firmware version\n2. Confirm airspeed sensor is properly connected\n3. Check if ARSPD_ENABLE parameter is enabled'**
  String get airspeedCalibrationNotSupported;

  /// No description provided for @airspeedCalibrationDeniedMessage.
  ///
  /// In en, this message translates to:
  /// **'Calibration failed: Flight controller denied airspeed calibration command'**
  String get airspeedCalibrationDeniedMessage;

  /// No description provided for @airspeedCalibrationSuccessBoth.
  ///
  /// In en, this message translates to:
  /// **'Calibration successful (Airspeed and barometer)'**
  String get airspeedCalibrationSuccessBoth;

  /// No description provided for @airspeedCalibrationSuccess.
  ///
  /// In en, this message translates to:
  /// **'Calibration successful'**
  String get airspeedCalibrationSuccess;

  /// No description provided for @flightRecord.
  ///
  /// In en, this message translates to:
  /// **'Flight Record'**
  String get flightRecord;

  /// No description provided for @recordingStopped.
  ///
  /// In en, this message translates to:
  /// **'Recording stopped'**
  String get recordingStopped;

  /// No description provided for @recordingStarted.
  ///
  /// In en, this message translates to:
  /// **'Recording started'**
  String get recordingStarted;

  /// No description provided for @flightLogAutoRecordByArm.
  ///
  /// In en, this message translates to:
  /// **'Start on arm, stop on disarm'**
  String get flightLogAutoRecordByArm;

  /// No description provided for @flightLogAutoRecordByArmSubtitle.
  ///
  /// In en, this message translates to:
  /// **'When off, use Start/Stop only'**
  String get flightLogAutoRecordByArmSubtitle;

  /// No description provided for @flightLogDisarmStopDelayLabel.
  ///
  /// In en, this message translates to:
  /// **'Delay after disarm before stopping'**
  String get flightLogDisarmStopDelayLabel;

  /// No description provided for @flightLogSecondUnit.
  ///
  /// In en, this message translates to:
  /// **'s'**
  String get flightLogSecondUnit;

  /// No description provided for @confirmDelete.
  ///
  /// In en, this message translates to:
  /// **'Confirm Delete'**
  String get confirmDelete;

  /// No description provided for @confirmDeleteFlightRecord.
  ///
  /// In en, this message translates to:
  /// **'Are you sure you want to delete this flight record?'**
  String get confirmDeleteFlightRecord;

  /// No description provided for @deleted.
  ///
  /// In en, this message translates to:
  /// **'Deleted'**
  String get deleted;

  /// No description provided for @recording.
  ///
  /// In en, this message translates to:
  /// **'Recording...'**
  String get recording;

  /// No description provided for @notRecording.
  ///
  /// In en, this message translates to:
  /// **'Not Recording'**
  String get notRecording;

  /// No description provided for @recordedEntries.
  ///
  /// In en, this message translates to:
  /// **'Recorded'**
  String get recordedEntries;

  /// No description provided for @entries.
  ///
  /// In en, this message translates to:
  /// **'entries'**
  String get entries;

  /// No description provided for @start.
  ///
  /// In en, this message translates to:
  /// **'Start'**
  String get start;

  /// No description provided for @loadBinFile.
  ///
  /// In en, this message translates to:
  /// **'Load BIN File'**
  String get loadBinFile;

  /// No description provided for @noFlightRecords.
  ///
  /// In en, this message translates to:
  /// **'No flight records'**
  String get noFlightRecords;

  /// No description provided for @clickStartToRecord.
  ///
  /// In en, this message translates to:
  /// **'Click the \"Start\" button to start recording flight data'**
  String get clickStartToRecord;

  /// No description provided for @selectMpFormatBinFile.
  ///
  /// In en, this message translates to:
  /// **'Select MP Format BIN File'**
  String get selectMpFormatBinFile;

  /// No description provided for @fileNotFound.
  ///
  /// In en, this message translates to:
  /// **'File not found'**
  String get fileNotFound;

  /// No description provided for @fileTooLarge.
  ///
  /// In en, this message translates to:
  /// **'File too large (over 100MB), please select a smaller file'**
  String get fileTooLarge;

  /// No description provided for @cannotParseBinFile.
  ///
  /// In en, this message translates to:
  /// **'Cannot parse BIN file, please confirm the file format is correct'**
  String get cannotParseBinFile;

  /// No description provided for @loadBinFileFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to load BIN file'**
  String get loadBinFileFailed;

  /// No description provided for @external.
  ///
  /// In en, this message translates to:
  /// **'External'**
  String get external;

  /// No description provided for @duration.
  ///
  /// In en, this message translates to:
  /// **'Duration'**
  String get duration;

  /// No description provided for @record.
  ///
  /// In en, this message translates to:
  /// **'Record'**
  String get record;

  /// No description provided for @replay.
  ///
  /// In en, this message translates to:
  /// **'Replay'**
  String get replay;

  /// No description provided for @removed.
  ///
  /// In en, this message translates to:
  /// **'Removed'**
  String get removed;

  /// No description provided for @localRecord.
  ///
  /// In en, this message translates to:
  /// **'Local Record'**
  String get localRecord;

  /// No description provided for @flightControllerLog.
  ///
  /// In en, this message translates to:
  /// **'Flight Controller Log'**
  String get flightControllerLog;

  /// No description provided for @refreshList.
  ///
  /// In en, this message translates to:
  /// **'Refresh List'**
  String get refreshList;

  /// No description provided for @noFlightControllerLogs.
  ///
  /// In en, this message translates to:
  /// **'No flight controller logs'**
  String get noFlightControllerLogs;

  /// No description provided for @downloadComplete.
  ///
  /// In en, this message translates to:
  /// **'Download complete, switched to local record'**
  String get downloadComplete;

  /// No description provided for @parametersCount.
  ///
  /// In en, this message translates to:
  /// **'parameters'**
  String get parametersCount;

  /// No description provided for @servoRollPid.
  ///
  /// In en, this message translates to:
  /// **'Servo Roll Pid'**
  String get servoRollPid;

  /// No description provided for @servoPitchPid.
  ///
  /// In en, this message translates to:
  /// **'Servo Pitch Pid'**
  String get servoPitchPid;

  /// No description provided for @servoYaw.
  ///
  /// In en, this message translates to:
  /// **'Servo Yaw'**
  String get servoYaw;

  /// No description provided for @stabilizeRoll.
  ///
  /// In en, this message translates to:
  /// **'Stabilize Roll'**
  String get stabilizeRoll;

  /// No description provided for @stabilizePitch.
  ///
  /// In en, this message translates to:
  /// **'Stabilize Pitch'**
  String get stabilizePitch;

  /// No description provided for @stabilizeYaw.
  ///
  /// In en, this message translates to:
  /// **'Stabilize Yaw'**
  String get stabilizeYaw;

  /// No description provided for @hoverPid.
  ///
  /// In en, this message translates to:
  /// **'Hover PID'**
  String get hoverPid;

  /// No description provided for @lockPitchAndRoll.
  ///
  /// In en, this message translates to:
  /// **'Lock Pitch and Roll values'**
  String get lockPitchAndRoll;

  /// No description provided for @maxClimbMs.
  ///
  /// In en, this message translates to:
  /// **'Max Climb (m/s)'**
  String get maxClimbMs;

  /// No description provided for @maxPitch.
  ///
  /// In en, this message translates to:
  /// **'Max Pitch'**
  String get maxPitch;

  /// No description provided for @minPitch.
  ///
  /// In en, this message translates to:
  /// **'Min Pitch'**
  String get minPitch;

  /// No description provided for @airspeedMs.
  ///
  /// In en, this message translates to:
  /// **'Airspeed m/s'**
  String get airspeedMs;

  /// No description provided for @ratio.
  ///
  /// In en, this message translates to:
  /// **'Ratio'**
  String get ratio;

  /// No description provided for @rcRollPitchSensitivity.
  ///
  /// In en, this message translates to:
  /// **'RC Roll/Pitch Sensitivity'**
  String get rcRollPitchSensitivity;

  /// No description provided for @rcRollPitchSensitivityDescription.
  ///
  /// In en, this message translates to:
  /// **'Slide left for gentler control feel, slide right for more responsive control feel.'**
  String get rcRollPitchSensitivityDescription;

  /// No description provided for @autoTuningAxis.
  ///
  /// In en, this message translates to:
  /// **'Auto tuning axis:'**
  String get autoTuningAxis;

  /// No description provided for @autoTuningSwitchChannel.
  ///
  /// In en, this message translates to:
  /// **'Auto tuning switch channel:'**
  String get autoTuningSwitchChannel;

  /// No description provided for @channelOption6Tuning.
  ///
  /// In en, this message translates to:
  /// **'Channel Option 6 (Tuning):'**
  String get channelOption6Tuning;

  /// No description provided for @waypointNavigationCms.
  ///
  /// In en, this message translates to:
  /// **'Waypoint Navigation (cm/s)'**
  String get waypointNavigationCms;

  /// No description provided for @parameterSaveFailed.
  ///
  /// In en, this message translates to:
  /// **'Parameter save failed, please check connection'**
  String get parameterSaveFailed;

  /// No description provided for @parameterSaveException.
  ///
  /// In en, this message translates to:
  /// **'Parameter save exception'**
  String get parameterSaveException;

  /// No description provided for @foundRelatedParameters.
  ///
  /// In en, this message translates to:
  /// **'Found related parameters: {params}\nBut cannot read FRAME_CLASS value\nmavType: {mavType}\nPlease ensure connected and parameters loaded'**
  String foundRelatedParameters(String params, String mavType);

  /// No description provided for @safetySettingsDescription.
  ///
  /// In en, this message translates to:
  /// **'Safety settings, used to set triggers for return-to-home and landing functions, as well as the return-to-home and landing functions themselves.'**
  String get safetySettingsDescription;

  /// No description provided for @battery1FailsafeTrigger.
  ///
  /// In en, this message translates to:
  /// **'Battery 1 Failsafe Trigger'**
  String get battery1FailsafeTrigger;

  /// No description provided for @battery2FailsafeTrigger.
  ///
  /// In en, this message translates to:
  /// **'Battery 2 Failsafe Trigger'**
  String get battery2FailsafeTrigger;

  /// No description provided for @criticalVoltageAction.
  ///
  /// In en, this message translates to:
  /// **'Critical Voltage Action'**
  String get criticalVoltageAction;

  /// No description provided for @lowVoltageThreshold.
  ///
  /// In en, this message translates to:
  /// **'Low Voltage Threshold'**
  String get lowVoltageThreshold;

  /// No description provided for @criticalVoltageThreshold.
  ///
  /// In en, this message translates to:
  /// **'Critical Voltage Threshold'**
  String get criticalVoltageThreshold;

  /// No description provided for @lowMahThreshold.
  ///
  /// In en, this message translates to:
  /// **'Low mAh Threshold'**
  String get lowMahThreshold;

  /// No description provided for @criticalMahThreshold.
  ///
  /// In en, this message translates to:
  /// **'Critical mAh Threshold'**
  String get criticalMahThreshold;

  /// No description provided for @throttlePwmThreshold.
  ///
  /// In en, this message translates to:
  /// **'Throttle PWM Threshold'**
  String get throttlePwmThreshold;

  /// No description provided for @enableThrottlePwmFailsafe.
  ///
  /// In en, this message translates to:
  /// **'Enable throttle PWM threshold failsafe (Fixed Wing: 0=Disabled, 1=Enabled)'**
  String get enableThrottlePwmFailsafe;

  /// No description provided for @throttlePwmThresholdDescription.
  ///
  /// In en, this message translates to:
  /// **'Trigger failsafe when throttle PWM value is below this threshold'**
  String get throttlePwmThresholdDescription;

  /// No description provided for @enableGroundStationFailsafe.
  ///
  /// In en, this message translates to:
  /// **'Enable ground station connection timeout failsafe (Fixed Wing: 0=Disabled, 1=Enabled). When enabled, short and long loss of control will be triggered when GCS heartbeat is lost'**
  String get enableGroundStationFailsafe;

  /// No description provided for @shortLossOfControlActionDescription.
  ///
  /// In en, this message translates to:
  /// **'Action to execute when short loss of control is triggered: 0=No change/CIRCLE, 1=Circle (CIRCLE), 2=Forward flight stabilize (FBWA, zero throttle), 3=Disabled, 4=Fly By Wire B (FBWB)'**
  String get shortLossOfControlActionDescription;

  /// No description provided for @longLossOfControlActionDescription.
  ///
  /// In en, this message translates to:
  /// **'Action to execute when long loss of control is triggered: 0=Continue, 1=Return to Home (RTL), 2=Glide (FBWA), 3=Open parachute'**
  String get longLossOfControlActionDescription;

  /// No description provided for @returnToLaunchRtl.
  ///
  /// In en, this message translates to:
  /// **'Return to Launch (RTL)'**
  String get returnToLaunchRtl;

  /// No description provided for @rtlSettings.
  ///
  /// In en, this message translates to:
  /// **'RTL Settings'**
  String get rtlSettings;

  /// No description provided for @maintainCurrentAltitudeRtl.
  ///
  /// In en, this message translates to:
  /// **'Maintain Current Altitude RTL'**
  String get maintainCurrentAltitudeRtl;

  /// No description provided for @climbToSpecificAltitudeRtl.
  ///
  /// In en, this message translates to:
  /// **'Climb to Specific Altitude RTL'**
  String get climbToSpecificAltitudeRtl;

  /// No description provided for @rtlOptionsDescription.
  ///
  /// In en, this message translates to:
  /// **'Set RTL mode: Maintain current altitude or climb to specific altitude'**
  String get rtlOptionsDescription;

  /// No description provided for @loiterAtRtlPoint.
  ///
  /// In en, this message translates to:
  /// **'Loiter at RTL point:'**
  String get loiterAtRtlPoint;

  /// No description provided for @descendAtSpeed.
  ///
  /// In en, this message translates to:
  /// **'Descend at speed:'**
  String get descendAtSpeed;

  /// No description provided for @armingCheck.
  ///
  /// In en, this message translates to:
  /// **'Arming Check'**
  String get armingCheck;

  /// No description provided for @armingCheckDescription.
  ///
  /// In en, this message translates to:
  /// **'Configure pre-flight safety check items'**
  String get armingCheckDescription;

  /// No description provided for @armingCheckWarning.
  ///
  /// In en, this message translates to:
  /// **'Warning: Disabling arming check may cause aircraft to lose control'**
  String get armingCheckWarning;

  /// No description provided for @warningDisableArmingCheck.
  ///
  /// In en, this message translates to:
  /// **'Warning: Disabling arming check may cause aircraft to lose control'**
  String get warningDisableArmingCheck;

  /// No description provided for @selectParameter.
  ///
  /// In en, this message translates to:
  /// **'Select Parameter'**
  String get selectParameter;

  /// No description provided for @onlyAlarm.
  ///
  /// In en, this message translates to:
  /// **'Alarm Only'**
  String get onlyAlarm;

  /// No description provided for @enableRtl.
  ///
  /// In en, this message translates to:
  /// **'Enable RTL'**
  String get enableRtl;

  /// No description provided for @alwaysRtl.
  ///
  /// In en, this message translates to:
  /// **'Always RTL'**
  String get alwaysRtl;

  /// No description provided for @continueMissionInAutoMode.
  ///
  /// In en, this message translates to:
  /// **'Continue Mission in Auto Mode'**
  String get continueMissionInAutoMode;

  /// No description provided for @alwaysLand.
  ///
  /// In en, this message translates to:
  /// **'Always Land'**
  String get alwaysLand;

  /// No description provided for @batteryFailsafe.
  ///
  /// In en, this message translates to:
  /// **'Battery Failsafe'**
  String get batteryFailsafe;

  /// No description provided for @platformNotSupportDfu.
  ///
  /// In en, this message translates to:
  /// **'Current platform does not support DFU functionality'**
  String get platformNotSupportDfu;

  /// No description provided for @pleaseSelectDfuDevice.
  ///
  /// In en, this message translates to:
  /// **'Please select a DFU device first'**
  String get pleaseSelectDfuDevice;

  /// No description provided for @noDfuDeviceDetected.
  ///
  /// In en, this message translates to:
  /// **'No DFU device detected'**
  String get noDfuDeviceDetected;

  /// No description provided for @firmwareUpgradeDescription.
  ///
  /// In en, this message translates to:
  /// **'Flash firmware to flight controller via USB cable'**
  String get firmwareUpgradeDescription;

  /// No description provided for @size.
  ///
  /// In en, this message translates to:
  /// **'Size'**
  String get size;

  /// No description provided for @date.
  ///
  /// In en, this message translates to:
  /// **'Date'**
  String get date;

  /// No description provided for @throttleFailsafe.
  ///
  /// In en, this message translates to:
  /// **'Throttle Failsafe'**
  String get throttleFailsafe;

  /// No description provided for @throttleFailsafeActionLabel.
  ///
  /// In en, this message translates to:
  /// **'Throttle Failsafe Action'**
  String get throttleFailsafeActionLabel;

  /// No description provided for @disabledAlarmOnly.
  ///
  /// In en, this message translates to:
  /// **'Disabled (Alarm Only)'**
  String get disabledAlarmOnly;

  /// No description provided for @throttlePwmThresholdEnable.
  ///
  /// In en, this message translates to:
  /// **'Enable Throttle PWM Threshold'**
  String get throttlePwmThresholdEnable;

  /// No description provided for @enableThrottlePwmFailsafeFixedWing.
  ///
  /// In en, this message translates to:
  /// **'Enable throttle PWM threshold failsafe (Fixed Wing: 0=Disabled, 1=Enabled)'**
  String get enableThrottlePwmFailsafeFixedWing;

  /// No description provided for @enableThrottlePwmFailsafeMultirotor.
  ///
  /// In en, this message translates to:
  /// **'Enable throttle PWM threshold failsafe (Multirotor: 0=Disabled, 1=Alarm Only, 2=Enable RTL)'**
  String get enableThrottlePwmFailsafeMultirotor;

  /// No description provided for @enableGroundStationFailsafeFixedWing.
  ///
  /// In en, this message translates to:
  /// **'Enable ground station connection timeout failsafe (Fixed Wing: 0=Disabled, 1=Enabled)'**
  String get enableGroundStationFailsafeFixedWing;

  /// No description provided for @enableGroundStationFailsafeMultirotor.
  ///
  /// In en, this message translates to:
  /// **'Enable ground station connection timeout failsafe (Multirotor: 0=Disabled, 1=Alarm Only, 2=Enable RTL)'**
  String get enableGroundStationFailsafeMultirotor;

  /// No description provided for @groundStationConnectionTimeoutDescription.
  ///
  /// In en, this message translates to:
  /// **'Ground station connection timeout. Failsafe will be triggered if no ground station data is received within this time'**
  String get groundStationConnectionTimeoutDescription;

  /// No description provided for @rtlClimbAltitude.
  ///
  /// In en, this message translates to:
  /// **'Target altitude to climb to during RTL'**
  String get rtlClimbAltitude;

  /// No description provided for @currentPlatformNotSupportDfu.
  ///
  /// In en, this message translates to:
  /// **'Current platform does not support DFU function'**
  String get currentPlatformNotSupportDfu;

  /// No description provided for @scanningDfuDevices.
  ///
  /// In en, this message translates to:
  /// **'Scanning DFU devices...'**
  String get scanningDfuDevices;

  /// No description provided for @noDfuDevicesDetected.
  ///
  /// In en, this message translates to:
  /// **'No DFU devices detected'**
  String get noDfuDevicesDetected;

  /// No description provided for @dfuDevicesDetected.
  ///
  /// In en, this message translates to:
  /// **'Detected'**
  String get dfuDevicesDetected;

  /// No description provided for @dfuDevices.
  ///
  /// In en, this message translates to:
  /// **'DFU devices'**
  String get dfuDevices;

  /// No description provided for @scanDevicesFailed.
  ///
  /// In en, this message translates to:
  /// **'Scan devices failed'**
  String get scanDevicesFailed;

  /// No description provided for @selectFileFailed.
  ///
  /// In en, this message translates to:
  /// **'Select file failed'**
  String get selectFileFailed;

  /// No description provided for @gettingFirmwareList.
  ///
  /// In en, this message translates to:
  /// **'Getting firmware list...'**
  String get gettingFirmwareList;

  /// No description provided for @getFirmwareDirectoryFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to get firmware directory'**
  String get getFirmwareDirectoryFailed;

  /// No description provided for @checkNetworkConnection.
  ///
  /// In en, this message translates to:
  /// **'Please check network connection'**
  String get checkNetworkConnection;

  /// No description provided for @noFirmwareDirectoryFound.
  ///
  /// In en, this message translates to:
  /// **'No available firmware directory found'**
  String get noFirmwareDirectoryFound;

  /// No description provided for @downloadingFirmware.
  ///
  /// In en, this message translates to:
  /// **'Downloading firmware...'**
  String get downloadingFirmware;

  /// No description provided for @fileNotFound404.
  ///
  /// In en, this message translates to:
  /// **'File not found (404)\nPlease check network connection or if firmware file exists'**
  String get fileNotFound404;

  /// No description provided for @noPermissionAccess.
  ///
  /// In en, this message translates to:
  /// **'No permission access'**
  String get noPermissionAccess;

  /// No description provided for @networkTimeout.
  ///
  /// In en, this message translates to:
  /// **'Network timeout\nPlease check network connection and retry'**
  String get networkTimeout;

  /// No description provided for @networkConnectionFailed.
  ///
  /// In en, this message translates to:
  /// **'Network connection failed\nPlease check network settings'**
  String get networkConnectionFailed;

  /// No description provided for @parseWebpageFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to parse webpage\nPlease retry later'**
  String get parseWebpageFailed;

  /// No description provided for @gettingDirectoryContent.
  ///
  /// In en, this message translates to:
  /// **'Getting directory content...'**
  String get gettingDirectoryContent;

  /// No description provided for @getDirectoryContentFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to get directory content'**
  String get getDirectoryContentFailed;

  /// No description provided for @upgradeFirmware.
  ///
  /// In en, this message translates to:
  /// **'Upgrade Firmware'**
  String get upgradeFirmware;

  /// No description provided for @flashFirmwareViaUsb.
  ///
  /// In en, this message translates to:
  /// **'Flash Firmware via USB'**
  String get flashFirmwareViaUsb;

  /// No description provided for @refreshDeviceList.
  ///
  /// In en, this message translates to:
  /// **'Refresh Device List'**
  String get refreshDeviceList;

  /// No description provided for @selectDevice.
  ///
  /// In en, this message translates to:
  /// **'Select Device'**
  String get selectDevice;

  /// No description provided for @startFlash.
  ///
  /// In en, this message translates to:
  /// **'Start Flash'**
  String get startFlash;

  /// No description provided for @clearAllData.
  ///
  /// In en, this message translates to:
  /// **'Clear All Data'**
  String get clearAllData;

  /// No description provided for @eraseEntireFlash.
  ///
  /// In en, this message translates to:
  /// **'When checked, will erase entire Flash memory, clearing all configuration and data'**
  String get eraseEntireFlash;

  /// No description provided for @firmwareFile.
  ///
  /// In en, this message translates to:
  /// **'Firmware File'**
  String get firmwareFile;

  /// No description provided for @fileNotSelected.
  ///
  /// In en, this message translates to:
  /// **'File not selected'**
  String get fileNotSelected;

  /// No description provided for @supportedFormats.
  ///
  /// In en, this message translates to:
  /// **'Supported formats: .bin, .hex'**
  String get supportedFormats;

  /// No description provided for @status.
  ///
  /// In en, this message translates to:
  /// **'Status'**
  String get status;

  /// No description provided for @pleaseEnsure.
  ///
  /// In en, this message translates to:
  /// **'Please ensure:'**
  String get pleaseEnsure;

  /// No description provided for @selectChannelSwitchOption.
  ///
  /// In en, this message translates to:
  /// **'Select channel switch option'**
  String get selectChannelSwitchOption;

  /// No description provided for @setChannelPositionsFlightModes.
  ///
  /// In en, this message translates to:
  /// **'Set 6 positions of channel to corresponding flight modes'**
  String get setChannelPositionsFlightModes;

  /// No description provided for @setChannelSwitchOptions.
  ///
  /// In en, this message translates to:
  /// **'Set switch options for channels 5~16 (arm, RTL, etc. Channels 1~4 are stick channels, no selection provided)'**
  String get setChannelSwitchOptions;

  /// No description provided for @rcAuxSwitchHighlightHint.
  ///
  /// In en, this message translates to:
  /// **'Blue highlight: channel has a non-zero RC option and live PWM is clearly above trim (not “function running”). Option \"Do nothing\" rows are never highlighted.'**
  String get rcAuxSwitchHighlightHint;

  /// No description provided for @noParametersData.
  ///
  /// In en, this message translates to:
  /// **'No parameter data\nPlease load parameters first'**
  String get noParametersData;

  /// No description provided for @connectingDevice.
  ///
  /// In en, this message translates to:
  /// **'Connecting device...'**
  String get connectingDevice;

  /// No description provided for @connectDeviceFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to connect device, please ensure USB permission is granted'**
  String get connectDeviceFailed;

  /// No description provided for @clickAllowInPermissionDialog.
  ///
  /// In en, this message translates to:
  /// **'Please click \"Allow\" in the permission dialog, then retry'**
  String get clickAllowInPermissionDialog;

  /// No description provided for @startUploadingFirmware.
  ///
  /// In en, this message translates to:
  /// **'Start uploading firmware...'**
  String get startUploadingFirmware;

  /// No description provided for @firmwareUploadCompleteRestart.
  ///
  /// In en, this message translates to:
  /// **'Firmware upload complete, please restart flight controller'**
  String get firmwareUploadCompleteRestart;

  /// No description provided for @erasing.
  ///
  /// In en, this message translates to:
  /// **'Erasing...'**
  String get erasing;

  /// No description provided for @flashing.
  ///
  /// In en, this message translates to:
  /// **'Flashing...'**
  String get flashing;

  /// No description provided for @verifying.
  ///
  /// In en, this message translates to:
  /// **'Verifying...'**
  String get verifying;

  /// No description provided for @completing.
  ///
  /// In en, this message translates to:
  /// **'Completing...'**
  String get completing;

  /// No description provided for @uploadError.
  ///
  /// In en, this message translates to:
  /// **'Error occurred during upload'**
  String get uploadError;

  /// No description provided for @uploadFailed.
  ///
  /// In en, this message translates to:
  /// **'Upload failed'**
  String get uploadFailed;

  /// No description provided for @firmwareUploadSuccess.
  ///
  /// In en, this message translates to:
  /// **'Firmware update successful.\n\nPlease disconnect USB, then reconnect flight controller to complete update.'**
  String get firmwareUploadSuccess;

  /// No description provided for @uploadFailedError.
  ///
  /// In en, this message translates to:
  /// **'Upload failed'**
  String get uploadFailedError;

  /// No description provided for @pleaseSelectFirmwareFileFirst.
  ///
  /// In en, this message translates to:
  /// **'Please select firmware file first'**
  String get pleaseSelectFirmwareFileFirst;

  /// No description provided for @connectingDeviceFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to connect device, please ensure USB permission is granted'**
  String get connectingDeviceFailed;

  /// No description provided for @uploadFirmwareFailed.
  ///
  /// In en, this message translates to:
  /// **'Upload failed'**
  String get uploadFirmwareFailed;

  /// No description provided for @uploadingFirmware.
  ///
  /// In en, this message translates to:
  /// **'Upgrading firmware'**
  String get uploadingFirmware;

  /// No description provided for @doNotDisconnect.
  ///
  /// In en, this message translates to:
  /// **'Do not disconnect!'**
  String get doNotDisconnect;

  /// No description provided for @connectTo.
  ///
  /// In en, this message translates to:
  /// **'Connect to'**
  String get connectTo;

  /// No description provided for @channelSet.
  ///
  /// In en, this message translates to:
  /// **'Channel set'**
  String get channelSet;

  /// No description provided for @getLocationFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to get location'**
  String get getLocationFailed;

  /// No description provided for @overviewDescription.
  ///
  /// In en, this message translates to:
  /// **'See subsystem health at a glance; expand below for device and configuration details.'**
  String get overviewDescription;

  /// No description provided for @overviewSystemStatus.
  ///
  /// In en, this message translates to:
  /// **'System status'**
  String get overviewSystemStatus;

  /// No description provided for @overviewHealthOk.
  ///
  /// In en, this message translates to:
  /// **'OK'**
  String get overviewHealthOk;

  /// No description provided for @overviewHealthFault.
  ///
  /// In en, this message translates to:
  /// **'Fault'**
  String get overviewHealthFault;

  /// No description provided for @overviewHealthDisabled.
  ///
  /// In en, this message translates to:
  /// **'Not enabled'**
  String get overviewHealthDisabled;

  /// No description provided for @overviewPrearmBannerOk.
  ///
  /// In en, this message translates to:
  /// **'Ready to arm'**
  String get overviewPrearmBannerOk;

  /// No description provided for @overviewPrearmBannerFail.
  ///
  /// In en, this message translates to:
  /// **'Not ready to arm'**
  String get overviewPrearmBannerFail;

  /// No description provided for @overviewDeviceDetails.
  ///
  /// In en, this message translates to:
  /// **'Device & configuration details'**
  String get overviewDeviceDetails;

  /// No description provided for @overviewHealthGoToSettings.
  ///
  /// In en, this message translates to:
  /// **'Go to settings'**
  String get overviewHealthGoToSettings;

  /// No description provided for @overviewHealthAndMore.
  ///
  /// In en, this message translates to:
  /// **'and {count} more'**
  String overviewHealthAndMore(int count);

  /// No description provided for @overviewHealthMotor.
  ///
  /// In en, this message translates to:
  /// **'Motors'**
  String get overviewHealthMotor;

  /// No description provided for @overviewHealthPrearm.
  ///
  /// In en, this message translates to:
  /// **'Pre-arm'**
  String get overviewHealthPrearm;

  /// No description provided for @overviewHealthLogging.
  ///
  /// In en, this message translates to:
  /// **'Logging'**
  String get overviewHealthLogging;

  /// No description provided for @overviewHealthAhrs.
  ///
  /// In en, this message translates to:
  /// **'AHRS'**
  String get overviewHealthAhrs;

  /// No description provided for @overviewHealthGeofence.
  ///
  /// In en, this message translates to:
  /// **'Geofence'**
  String get overviewHealthGeofence;

  /// No description provided for @overviewHealthObstacle.
  ///
  /// In en, this message translates to:
  /// **'Obstacle avoidance'**
  String get overviewHealthObstacle;

  /// No description provided for @overviewHealthRcNotConnected.
  ///
  /// In en, this message translates to:
  /// **'RC not connected'**
  String get overviewHealthRcNotConnected;

  /// No description provided for @overviewHealthBatteryLow.
  ///
  /// In en, this message translates to:
  /// **'Battery voltage or level low'**
  String get overviewHealthBatteryLow;

  /// No description provided for @overviewHealthLoggingNotReady.
  ///
  /// In en, this message translates to:
  /// **'Logging system not ready'**
  String get overviewHealthLoggingNotReady;

  /// No description provided for @overviewHealthNotConfigured.
  ///
  /// In en, this message translates to:
  /// **'Not configured'**
  String get overviewHealthNotConfigured;

  /// No description provided for @overviewHealthReferenceOnly.
  ///
  /// In en, this message translates to:
  /// **'Reference only'**
  String get overviewHealthReferenceOnly;

  /// No description provided for @overviewHealthCalibrateCompass.
  ///
  /// In en, this message translates to:
  /// **'Complete compass calibration'**
  String get overviewHealthCalibrateCompass;

  /// No description provided for @overviewHealthCalibrateAccel.
  ///
  /// In en, this message translates to:
  /// **'Complete accelerometer calibration'**
  String get overviewHealthCalibrateAccel;

  /// No description provided for @overviewHealthWaitGps.
  ///
  /// In en, this message translates to:
  /// **'Wait for GPS lock'**
  String get overviewHealthWaitGps;

  /// No description provided for @overviewHealthCheckRc.
  ///
  /// In en, this message translates to:
  /// **'Check RC receiver connection'**
  String get overviewHealthCheckRc;

  /// No description provided for @overviewHealthCheckPower.
  ///
  /// In en, this message translates to:
  /// **'Check battery and power monitor settings'**
  String get overviewHealthCheckPower;

  /// No description provided for @receiver.
  ///
  /// In en, this message translates to:
  /// **'Receiver'**
  String get receiver;

  /// No description provided for @noChangeCircle.
  ///
  /// In en, this message translates to:
  /// **'No change/Circle'**
  String get noChangeCircle;

  /// No description provided for @circle.
  ///
  /// In en, this message translates to:
  /// **'Circle (CIRCLE)'**
  String get circle;

  /// No description provided for @forwardFlightStabilize.
  ///
  /// In en, this message translates to:
  /// **'Forward flight stabilize (FBWA, zero throttle)'**
  String get forwardFlightStabilize;

  /// No description provided for @backwardFlightStabilize.
  ///
  /// In en, this message translates to:
  /// **'Fly By Wire B (FBWB)'**
  String get backwardFlightStabilize;

  /// No description provided for @continueAction.
  ///
  /// In en, this message translates to:
  /// **'Continue'**
  String get continueAction;

  /// No description provided for @glide.
  ///
  /// In en, this message translates to:
  /// **'Glide (FBWA)'**
  String get glide;

  /// No description provided for @openParachute.
  ///
  /// In en, this message translates to:
  /// **'Open parachute'**
  String get openParachute;

  /// No description provided for @allDisabled.
  ///
  /// In en, this message translates to:
  /// **'All Disabled'**
  String get allDisabled;

  /// No description provided for @allEnabled.
  ///
  /// In en, this message translates to:
  /// **'All Enabled'**
  String get allEnabled;

  /// No description provided for @itemsEnabled.
  ///
  /// In en, this message translates to:
  /// **'{count} items enabled'**
  String itemsEnabled(int count);

  /// No description provided for @loadCacheInformationFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to load cache information'**
  String get loadCacheInformationFailed;

  /// No description provided for @clearFailedError.
  ///
  /// In en, this message translates to:
  /// **'Clear failed'**
  String get clearFailedError;

  /// No description provided for @cacheInfoDescription.
  ///
  /// In en, this message translates to:
  /// **'• Map cache automatically saves map areas you have browsed\n• Cache files will automatically expire after 30 days\n• Cache size limit is 500MB, oldest cache will be automatically cleared when exceeded\n• After clearing cache, cached map areas need to be re-downloaded'**
  String get cacheInfoDescription;

  /// No description provided for @confirmDeleteDemDataFull.
  ///
  /// In en, this message translates to:
  /// **'Are you sure you want to delete DEM data for this region?\n\nRegion: {minLat}, {maxLat}\n      {minLon}, {maxLon}\n\nSize: {size} MB'**
  String confirmDeleteDemDataFull(
      String minLat, String maxLat, String minLon, String maxLon, String size);

  /// No description provided for @confirmClearUnusedDemCacheFull.
  ///
  /// In en, this message translates to:
  /// **'Are you sure you want to clear all unused DEM cache?\n\n(Data unused for more than 90 days will be deleted)'**
  String get confirmClearUnusedDemCacheFull;

  /// No description provided for @regionBounds.
  ///
  /// In en, this message translates to:
  /// **'Region'**
  String get regionBounds;

  /// No description provided for @longitudeRangeFull.
  ///
  /// In en, this message translates to:
  /// **'Longitude: {minLon} ~ {maxLon}'**
  String longitudeRangeFull(String minLon, String maxLon);

  /// No description provided for @sizeMB.
  ///
  /// In en, this message translates to:
  /// **'Size: {size} MB'**
  String sizeMB(String size);

  /// No description provided for @downloadTimeFull.
  ///
  /// In en, this message translates to:
  /// **'Download Time: {date}'**
  String downloadTimeFull(String date);

  /// No description provided for @cacheUsageFull.
  ///
  /// In en, this message translates to:
  /// **'Cache Usage: {used} MB / 1000 MB'**
  String cacheUsageFull(String used);

  /// No description provided for @setParameterFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to set parameter'**
  String get setParameterFailed;

  /// No description provided for @detailPage.
  ///
  /// In en, this message translates to:
  /// **'Detail Page'**
  String get detailPage;

  /// No description provided for @projectTitle.
  ///
  /// In en, this message translates to:
  /// **'Project Title'**
  String get projectTitle;

  /// No description provided for @projectDescription.
  ///
  /// In en, this message translates to:
  /// **'This is the detailed description of the project. More content can be displayed here, including various attributes and descriptions of the project.'**
  String get projectDescription;

  /// No description provided for @detailInformation.
  ///
  /// In en, this message translates to:
  /// **'Detail Information'**
  String get detailInformation;

  /// No description provided for @createTime.
  ///
  /// In en, this message translates to:
  /// **'Create Time'**
  String get createTime;

  /// No description provided for @inProgress.
  ///
  /// In en, this message translates to:
  /// **'In Progress'**
  String get inProgress;

  /// No description provided for @manager.
  ///
  /// In en, this message translates to:
  /// **'Manager'**
  String get manager;

  /// No description provided for @exampleName.
  ///
  /// In en, this message translates to:
  /// **'John Doe'**
  String get exampleName;

  /// No description provided for @operationSuccess.
  ///
  /// In en, this message translates to:
  /// **'Operation Successful'**
  String get operationSuccess;

  /// No description provided for @executeOperation.
  ///
  /// In en, this message translates to:
  /// **'Execute Operation'**
  String get executeOperation;

  /// No description provided for @homePage.
  ///
  /// In en, this message translates to:
  /// **'Home'**
  String get homePage;

  /// No description provided for @welcomeToAgcFlutter.
  ///
  /// In en, this message translates to:
  /// **'Welcome to AGC GCS'**
  String get welcomeToAgcFlutter;

  /// No description provided for @crossPlatformFramework.
  ///
  /// In en, this message translates to:
  /// **'Cross-platform Application Framework'**
  String get crossPlatformFramework;

  /// No description provided for @functionModule.
  ///
  /// In en, this message translates to:
  /// **'Function Module'**
  String get functionModule;

  /// No description provided for @dataManagement.
  ///
  /// In en, this message translates to:
  /// **'Data Management'**
  String get dataManagement;

  /// No description provided for @recentActivity.
  ///
  /// In en, this message translates to:
  /// **'Recent Activity'**
  String get recentActivity;

  /// No description provided for @activityItem.
  ///
  /// In en, this message translates to:
  /// **'Activity Item'**
  String get activityItem;

  /// No description provided for @activityDescription.
  ///
  /// In en, this message translates to:
  /// **'This is activity description'**
  String get activityDescription;

  /// No description provided for @clearAllOsdItems.
  ///
  /// In en, this message translates to:
  /// **'Are you sure you want to clear all OSD items? This will disable all OSD display items.'**
  String get clearAllOsdItems;

  /// No description provided for @allOsdItemsCleared.
  ///
  /// In en, this message translates to:
  /// **'All OSD items cleared and saved to EEPROM'**
  String get allOsdItemsCleared;

  /// No description provided for @selectOsdPreset.
  ///
  /// In en, this message translates to:
  /// **'Select OSD Preset'**
  String get selectOsdPreset;

  /// No description provided for @customPreset.
  ///
  /// In en, this message translates to:
  /// **'Custom Preset'**
  String get customPreset;

  /// No description provided for @deletePreset.
  ///
  /// In en, this message translates to:
  /// **'Delete Preset'**
  String get deletePreset;

  /// No description provided for @confirmDeletePreset.
  ///
  /// In en, this message translates to:
  /// **'Are you sure you want to delete preset \"{presetName}\"?'**
  String confirmDeletePreset(String presetName);

  /// No description provided for @standardLayout.
  ///
  /// In en, this message translates to:
  /// **'Standard Layout (30x16)'**
  String get standardLayout;

  /// No description provided for @shortLossOfControlTimeoutDescription.
  ///
  /// In en, this message translates to:
  /// **'Short loss of control timeout. When no signal is received for this duration, short loss of control is triggered (typically 1.5-2.5 seconds)'**
  String get shortLossOfControlTimeoutDescription;

  /// No description provided for @longLossOfControlTimeoutDescription.
  ///
  /// In en, this message translates to:
  /// **'Long loss of control timeout. When no signal is received for this duration, long loss of control is triggered (typically 5-20 seconds)'**
  String get longLossOfControlTimeoutDescription;

  /// No description provided for @refreshDevice.
  ///
  /// In en, this message translates to:
  /// **'Refresh Device'**
  String get refreshDevice;

  /// No description provided for @resetParameter.
  ///
  /// In en, this message translates to:
  /// **'Reset Parameter'**
  String get resetParameter;

  /// No description provided for @confirmReset.
  ///
  /// In en, this message translates to:
  /// **'Confirm Reset'**
  String get confirmReset;

  /// No description provided for @manageKnowledgeBase.
  ///
  /// In en, this message translates to:
  /// **'Manage Knowledge Base'**
  String get manageKnowledgeBase;

  /// No description provided for @visitDeepSeekPlatform.
  ///
  /// In en, this message translates to:
  /// **'Visit DeepSeek Platform'**
  String get visitDeepSeekPlatform;

  /// No description provided for @testConnection.
  ///
  /// In en, this message translates to:
  /// **'Test Connection'**
  String get testConnection;

  /// No description provided for @clearApiKey.
  ///
  /// In en, this message translates to:
  /// **'Clear API Key'**
  String get clearApiKey;

  /// No description provided for @flightControlArmedCannotCalibrate.
  ///
  /// In en, this message translates to:
  /// **'Flight control is armed. Please disarm the flight control before calibrating.\nCalibration must be performed in disarmed state.'**
  String get flightControlArmedCannotCalibrate;

  /// No description provided for @notConnectedCannotCalibrate.
  ///
  /// In en, this message translates to:
  /// **'Not connected to flight control. Please connect first before calibrating.'**
  String get notConnectedCannotCalibrate;

  /// No description provided for @confirmAccelerometerCalibration.
  ///
  /// In en, this message translates to:
  /// **'Confirm {calibrationMode}'**
  String confirmAccelerometerCalibration(String calibrationMode);

  /// No description provided for @startAccelerometerCalibration.
  ///
  /// In en, this message translates to:
  /// **'Are you sure you want to start accelerometer {calibrationMode}?\n\nCalibration mode: {modeText}\n\nPlease ensure:\n1. Aircraft is placed horizontally (face up)\n2. Aircraft is completely still\n3. Away from electromagnetic interference sources'**
  String startAccelerometerCalibration(String calibrationMode, String modeText);

  /// No description provided for @suggestCalibrateAccelerometerFirst.
  ///
  /// In en, this message translates to:
  /// **'Suggest Calibrate Accelerometer First'**
  String get suggestCalibrateAccelerometerFirst;

  /// No description provided for @accelerometerNotCalibratedSuggestion.
  ///
  /// In en, this message translates to:
  /// **'Accelerometer may not be calibrated.\n\nSuggestions:\n1. Perform accelerometer calibration first\n2. Then perform compass calibration\n\nThis is the standard calibration process recommended by QGC.\n\nContinue with compass calibration?'**
  String get accelerometerNotCalibratedSuggestion;

  /// No description provided for @confirmCompassCalibration.
  ///
  /// In en, this message translates to:
  /// **'Confirm Calibration'**
  String get confirmCompassCalibration;

  /// No description provided for @startCompassCalibration.
  ///
  /// In en, this message translates to:
  /// **'Are you sure you want to start compass calibration?\n\nPlease ensure:\n1. Accelerometer calibration has been completed first (recommended)\n2. Aircraft is away from metal objects'**
  String get startCompassCalibration;

  /// No description provided for @airspeedSensorNotDetected.
  ///
  /// In en, this message translates to:
  /// **'Airspeed Sensor Not Detected'**
  String get airspeedSensorNotDetected;

  /// No description provided for @airspeedSensorNotDetectedMessage.
  ///
  /// In en, this message translates to:
  /// **'Airspeed sensor device not detected (ARSPD_DEVID=0).\n\nPossible reasons:\n1. Airspeed sensor not connected\n2. Airspeed sensor not properly initialized\n3. Flight control firmware did not detect airspeed sensor\n\nSuggestions:\n1. Check airspeed sensor connection\n2. Restart flight control\n3. Check flight control firmware version'**
  String get airspeedSensorNotDetectedMessage;

  /// No description provided for @airspeedSensorNotEnabled.
  ///
  /// In en, this message translates to:
  /// **'Airspeed Sensor Not Enabled'**
  String get airspeedSensorNotEnabled;

  /// No description provided for @airspeedSensorNotEnabledMessage.
  ///
  /// In en, this message translates to:
  /// **'Airspeed sensor is currently not enabled (ARSPD_USE=0).\n\nDo you want to enable the airspeed sensor and continue calibration?'**
  String get airspeedSensorNotEnabledMessage;

  /// No description provided for @startAirspeedCalibration.
  ///
  /// In en, this message translates to:
  /// **'Are you sure you want to start airspeed calibration?\n\nPlease ensure:\n1. Airspeed sensor is properly connected\n2. Airspeed sensor is enabled (ARSPD_USE=1)\n3. Aircraft is in a still state'**
  String get startAirspeedCalibration;

  /// No description provided for @emergencyControlLog.
  ///
  /// In en, this message translates to:
  /// **'Emergency Control Log'**
  String get emergencyControlLog;

  /// No description provided for @flightSafetyMonitoringSettings.
  ///
  /// In en, this message translates to:
  /// **'Flight Safety Monitoring Settings'**
  String get flightSafetyMonitoringSettings;

  /// No description provided for @iUnderstandTheRisk.
  ///
  /// In en, this message translates to:
  /// **'I Understand the Risk'**
  String get iUnderstandTheRisk;

  /// No description provided for @overview.
  ///
  /// In en, this message translates to:
  /// **'Overview'**
  String get overview;

  /// No description provided for @flightControlSettingsOverview.
  ///
  /// In en, this message translates to:
  /// **'Flight Control Settings Overview'**
  String get flightControlSettingsOverview;

  /// No description provided for @flightControlCalibration.
  ///
  /// In en, this message translates to:
  /// **'Flight Control Calibration'**
  String get flightControlCalibration;

  /// No description provided for @accelerometerCompassRcCalibration.
  ///
  /// In en, this message translates to:
  /// **'Accelerometer, Compass and RC Calibration'**
  String get accelerometerCompassRcCalibration;

  /// No description provided for @quickSettings.
  ///
  /// In en, this message translates to:
  /// **'Quick Settings'**
  String get quickSettings;

  /// No description provided for @frameVideoTransmitterReceiverSettings.
  ///
  /// In en, this message translates to:
  /// **'Frame, Video Transmitter and Receiver Settings'**
  String get frameVideoTransmitterReceiverSettings;

  /// No description provided for @portDescription.
  ///
  /// In en, this message translates to:
  /// **'Port description'**
  String get portDescription;

  /// No description provided for @output.
  ///
  /// In en, this message translates to:
  /// **'Output'**
  String get output;

  /// No description provided for @channelOutputAndMotorTest.
  ///
  /// In en, this message translates to:
  /// **'Channel Output and Motor Test'**
  String get channelOutputAndMotorTest;

  /// No description provided for @modeDescription.
  ///
  /// In en, this message translates to:
  /// **'Mode description'**
  String get modeDescription;

  /// No description provided for @failsafeSettings.
  ///
  /// In en, this message translates to:
  /// **'Failsafe Settings'**
  String get failsafeSettings;

  /// No description provided for @failsafeSettingsDescription.
  ///
  /// In en, this message translates to:
  /// **'Failsafe settings description'**
  String get failsafeSettingsDescription;

  /// No description provided for @powerSettings.
  ///
  /// In en, this message translates to:
  /// **'Power Settings'**
  String get powerSettings;

  /// No description provided for @batteryMonitoringAndPowerConfiguration.
  ///
  /// In en, this message translates to:
  /// **'Battery Monitoring and Power Configuration'**
  String get batteryMonitoringAndPowerConfiguration;

  /// No description provided for @pidSettings.
  ///
  /// In en, this message translates to:
  /// **'PID Settings'**
  String get pidSettings;

  /// No description provided for @basicPidAndVtolPidSettings.
  ///
  /// In en, this message translates to:
  /// **'Basic PID and VTOL PID Settings'**
  String get basicPidAndVtolPidSettings;

  /// No description provided for @steeringSpeedBrakeSettings.
  ///
  /// In en, this message translates to:
  /// **'Steering, Speed, Brake and other Settings'**
  String get steeringSpeedBrakeSettings;

  /// No description provided for @rotorCollectiveSettings.
  ///
  /// In en, this message translates to:
  /// **'Rotor, Collective and other Settings'**
  String get rotorCollectiveSettings;

  /// No description provided for @allParameters.
  ///
  /// In en, this message translates to:
  /// **'All Parameters'**
  String get allParameters;

  /// No description provided for @flightControlParameterConfiguration.
  ///
  /// In en, this message translates to:
  /// **'Flight Control Parameter Configuration'**
  String get flightControlParameterConfiguration;

  /// No description provided for @hwidTitle.
  ///
  /// In en, this message translates to:
  /// **'HW ID'**
  String get hwidTitle;

  /// No description provided for @hwidDescription.
  ///
  /// In en, this message translates to:
  /// **'View flight controller sensor hardware device IDs and bus info'**
  String get hwidDescription;

  /// No description provided for @hwidNotConnected.
  ///
  /// In en, this message translates to:
  /// **'Not connected to flight controller; cannot read hardware info'**
  String get hwidNotConnected;

  /// No description provided for @hwidLoading.
  ///
  /// In en, this message translates to:
  /// **'Loading parameters, please wait…'**
  String get hwidLoading;

  /// No description provided for @hwidNoData.
  ///
  /// In en, this message translates to:
  /// **'No *_ID / *_DEVID hardware parameters found. Connect an ArduPilot FC and sync parameters.'**
  String get hwidNoData;

  /// No description provided for @hwidColumnParam.
  ///
  /// In en, this message translates to:
  /// **'Parameter'**
  String get hwidColumnParam;

  /// No description provided for @hwidColumnDevId.
  ///
  /// In en, this message translates to:
  /// **'DevID'**
  String get hwidColumnDevId;

  /// No description provided for @hwidColumnBusType.
  ///
  /// In en, this message translates to:
  /// **'Bus Type'**
  String get hwidColumnBusType;

  /// No description provided for @hwidColumnBus.
  ///
  /// In en, this message translates to:
  /// **'Bus'**
  String get hwidColumnBus;

  /// No description provided for @hwidColumnAddress.
  ///
  /// In en, this message translates to:
  /// **'Address'**
  String get hwidColumnAddress;

  /// No description provided for @hwidColumnDevType.
  ///
  /// In en, this message translates to:
  /// **'Device Type'**
  String get hwidColumnDevType;

  /// No description provided for @droneId.
  ///
  /// In en, this message translates to:
  /// **'Drone ID'**
  String get droneId;

  /// No description provided for @droneIdDescription.
  ///
  /// In en, this message translates to:
  /// **'OpenDroneID / Remote ID configuration'**
  String get droneIdDescription;

  /// No description provided for @droneCan.
  ///
  /// In en, this message translates to:
  /// **'DroneCAN'**
  String get droneCan;

  /// No description provided for @droneCanDescription.
  ///
  /// In en, this message translates to:
  /// **'CAN bus and DroneCAN node configuration (MAVLink connection required)'**
  String get droneCanDescription;

  /// No description provided for @droneCanConnectionMethod.
  ///
  /// In en, this message translates to:
  /// **'Connection'**
  String get droneCanConnectionMethod;

  /// No description provided for @droneCanNodeList.
  ///
  /// In en, this message translates to:
  /// **'Node list'**
  String get droneCanNodeList;

  /// No description provided for @droneCanNoNodes.
  ///
  /// In en, this message translates to:
  /// **'No nodes yet. Select CAN bus and wait for broadcasts'**
  String get droneCanNoNodes;

  /// No description provided for @droneCanNodeId.
  ///
  /// In en, this message translates to:
  /// **'Node ID'**
  String get droneCanNodeId;

  /// No description provided for @droneCanNodeName.
  ///
  /// In en, this message translates to:
  /// **'Name'**
  String get droneCanNodeName;

  /// No description provided for @droneCanHealth.
  ///
  /// In en, this message translates to:
  /// **'Health'**
  String get droneCanHealth;

  /// No description provided for @droneCanMode.
  ///
  /// In en, this message translates to:
  /// **'Mode'**
  String get droneCanMode;

  /// No description provided for @droneCanUptime.
  ///
  /// In en, this message translates to:
  /// **'Uptime'**
  String get droneCanUptime;

  /// No description provided for @droneCanDetail.
  ///
  /// In en, this message translates to:
  /// **'Detail'**
  String get droneCanDetail;

  /// No description provided for @droneCanRequestNodeInfo.
  ///
  /// In en, this message translates to:
  /// **'Request node info'**
  String get droneCanRequestNodeInfo;

  /// No description provided for @droneCanHealthOk.
  ///
  /// In en, this message translates to:
  /// **'OK'**
  String get droneCanHealthOk;

  /// No description provided for @droneCanHealthWarning.
  ///
  /// In en, this message translates to:
  /// **'Warning'**
  String get droneCanHealthWarning;

  /// No description provided for @droneCanHealthError.
  ///
  /// In en, this message translates to:
  /// **'Error'**
  String get droneCanHealthError;

  /// No description provided for @droneCanHealthCritical.
  ///
  /// In en, this message translates to:
  /// **'Critical'**
  String get droneCanHealthCritical;

  /// No description provided for @droneCanModeOperational.
  ///
  /// In en, this message translates to:
  /// **'Operational'**
  String get droneCanModeOperational;

  /// No description provided for @droneCanModeInit.
  ///
  /// In en, this message translates to:
  /// **'Initialization'**
  String get droneCanModeInit;

  /// No description provided for @droneCanModeMaintenance.
  ///
  /// In en, this message translates to:
  /// **'Maintenance'**
  String get droneCanModeMaintenance;

  /// No description provided for @droneCanModeSoftwareUpdate.
  ///
  /// In en, this message translates to:
  /// **'Software update'**
  String get droneCanModeSoftwareUpdate;

  /// No description provided for @droneCanModeOffline.
  ///
  /// In en, this message translates to:
  /// **'Offline'**
  String get droneCanModeOffline;

  /// No description provided for @droneCanHardwareVersion.
  ///
  /// In en, this message translates to:
  /// **'HW Version'**
  String get droneCanHardwareVersion;

  /// No description provided for @droneCanSoftwareVersion.
  ///
  /// In en, this message translates to:
  /// **'SW Version'**
  String get droneCanSoftwareVersion;

  /// No description provided for @droneCanSoftwareCrc.
  ///
  /// In en, this message translates to:
  /// **'SW CRC'**
  String get droneCanSoftwareCrc;

  /// No description provided for @droneCanQuickParamsTitle.
  ///
  /// In en, this message translates to:
  /// **'Common CAN parameters'**
  String get droneCanQuickParamsTitle;

  /// No description provided for @droneCanQuickParamsDescription.
  ///
  /// In en, this message translates to:
  /// **'Physical layer, protocol and bitrate, DroneCAN node/option/pool, ESC and servo bitmasks, rates, KDE/PiccoloCAN, test parameters, plus global CAN (logging, SLCAN). Only parameters already reported by the autopilot are shown.'**
  String get droneCanQuickParamsDescription;

  /// No description provided for @droneCanGlobalSection.
  ///
  /// In en, this message translates to:
  /// **'CAN (global)'**
  String get droneCanGlobalSection;

  /// No description provided for @droneCanBusSection.
  ///
  /// In en, this message translates to:
  /// **'CAN{busNumber} bus'**
  String droneCanBusSection(int busNumber);

  /// No description provided for @droneCanQuickParamsEmpty.
  ///
  /// In en, this message translates to:
  /// **'No common CAN parameters in the current list. Connect the vehicle, wait for parameters to sync, or use All Parameters to search for CAN_.'**
  String get droneCanQuickParamsEmpty;

  /// No description provided for @droneCanPhysicalDriverRebootHint.
  ///
  /// In en, this message translates to:
  /// **'Physical CAN driver (CAN_Px_DRIVER) was updated. Reboot the flight controller so dependent parameters appear correctly.'**
  String get droneCanPhysicalDriverRebootHint;

  /// No description provided for @droneCanConnectSlcan.
  ///
  /// In en, this message translates to:
  /// **'SLCAN (USB-CAN)'**
  String get droneCanConnectSlcan;

  /// No description provided for @droneCanConnectMulticast.
  ///
  /// In en, this message translates to:
  /// **'Multicast (UDP)'**
  String get droneCanConnectMulticast;

  /// No description provided for @droneCanSlcanNotSupported.
  ///
  /// In en, this message translates to:
  /// **'SLCAN serial is not supported on this platform (desktop Windows / Linux / macOS only).'**
  String get droneCanSlcanNotSupported;

  /// No description provided for @droneCanMulticastNotSupported.
  ///
  /// In en, this message translates to:
  /// **'UDP multicast is not supported on this platform.'**
  String get droneCanMulticastNotSupported;

  /// No description provided for @droneCanSlcanSerialPort.
  ///
  /// In en, this message translates to:
  /// **'Serial port'**
  String get droneCanSlcanSerialPort;

  /// No description provided for @droneCanSlcanBaudRate.
  ///
  /// In en, this message translates to:
  /// **'Baud rate'**
  String get droneCanSlcanBaudRate;

  /// No description provided for @droneCanSlcanRefreshPorts.
  ///
  /// In en, this message translates to:
  /// **'Refresh ports'**
  String get droneCanSlcanRefreshPorts;

  /// No description provided for @droneCanSlcanStart.
  ///
  /// In en, this message translates to:
  /// **'Start listening'**
  String get droneCanSlcanStart;

  /// No description provided for @droneCanSlcanStop.
  ///
  /// In en, this message translates to:
  /// **'Stop listening'**
  String get droneCanSlcanStop;

  /// No description provided for @droneCanMulticastAddress.
  ///
  /// In en, this message translates to:
  /// **'Multicast address'**
  String get droneCanMulticastAddress;

  /// No description provided for @droneCanMulticastPort.
  ///
  /// In en, this message translates to:
  /// **'Port'**
  String get droneCanMulticastPort;

  /// No description provided for @droneCanMulticastStart.
  ///
  /// In en, this message translates to:
  /// **'Start receiving'**
  String get droneCanMulticastStart;

  /// No description provided for @droneCanMulticastStop.
  ///
  /// In en, this message translates to:
  /// **'Stop receiving'**
  String get droneCanMulticastStop;

  /// No description provided for @droneCanSlcanSerialConflictHint.
  ///
  /// In en, this message translates to:
  /// **'Do not use the same serial port as the main link; it will conflict.'**
  String get droneCanSlcanSerialConflictHint;

  /// No description provided for @droneCanTapStartFirst.
  ///
  /// In en, this message translates to:
  /// **'Start receiving/listening first, then request node info.'**
  String get droneCanTapStartFirst;

  /// No description provided for @emergencyControlAuthorization.
  ///
  /// In en, this message translates to:
  /// **'Emergency Control Authorization'**
  String get emergencyControlAuthorization;

  /// No description provided for @anomalyDetectionThreshold.
  ///
  /// In en, this message translates to:
  /// **'Anomaly Detection Threshold'**
  String get anomalyDetectionThreshold;

  /// No description provided for @altitudeDescentRateThreshold.
  ///
  /// In en, this message translates to:
  /// **'Altitude Descent Rate Threshold'**
  String get altitudeDescentRateThreshold;

  /// No description provided for @attitudeAngleThreshold.
  ///
  /// In en, this message translates to:
  /// **'Attitude Angle Threshold'**
  String get attitudeAngleThreshold;

  /// No description provided for @angularVelocityThreshold.
  ///
  /// In en, this message translates to:
  /// **'Angular Velocity Threshold'**
  String get angularVelocityThreshold;

  /// No description provided for @helloAiAssistant.
  ///
  /// In en, this message translates to:
  /// **'Hello! I am an AI assistant and can help you with parameter settings, flight control status and other questions.'**
  String get helloAiAssistant;

  /// No description provided for @sorryErrorOccurred.
  ///
  /// In en, this message translates to:
  /// **'Sorry, an error occurred while processing your question: {error}'**
  String sorryErrorOccurred(String error);

  /// No description provided for @positionedToPhoneLocation.
  ///
  /// In en, this message translates to:
  /// **'Positioned to Phone Location'**
  String get positionedToPhoneLocation;

  /// No description provided for @positionedToDefaultLocation.
  ///
  /// In en, this message translates to:
  /// **'Positioned to Default Location (Yangcheng Lake)'**
  String get positionedToDefaultLocation;

  /// No description provided for @enterValidMeasuredVoltage.
  ///
  /// In en, this message translates to:
  /// **'Please enter a valid measured voltage value'**
  String get enterValidMeasuredVoltage;

  /// No description provided for @flightControlVoltageInvalid.
  ///
  /// In en, this message translates to:
  /// **'Flight control voltage is invalid, cannot calculate'**
  String get flightControlVoltageInvalid;

  /// No description provided for @calculatedVoltageMultiplierOutOfRange.
  ///
  /// In en, this message translates to:
  /// **'Calculated voltage multiplier is out of valid range (0.001-100)'**
  String get calculatedVoltageMultiplierOutOfRange;

  /// No description provided for @voltageMultiplierUpdated.
  ///
  /// In en, this message translates to:
  /// **'Voltage multiplier updated to: {value}'**
  String voltageMultiplierUpdated(String value);

  /// No description provided for @osdLayoutDjiV1V2.
  ///
  /// In en, this message translates to:
  /// **'Standard OSD layout for DJI V1/V2 goggles (HD 60x22)'**
  String get osdLayoutDjiV1V2;

  /// No description provided for @osdLayoutDjiV1RootWtfos.
  ///
  /// In en, this message translates to:
  /// **'OSD layout for DJI V1 root WTFOS (HD 60x22)'**
  String get osdLayoutDjiV1RootWtfos;

  /// No description provided for @osdLayoutCaddxAvatar.
  ///
  /// In en, this message translates to:
  /// **'OSD layout for Caddx Avatar digital video transmitter (HD 60x22)'**
  String get osdLayoutCaddxAvatar;

  /// No description provided for @osdLayoutDjiG2.
  ///
  /// In en, this message translates to:
  /// **'OSD layout for DJI G2 goggles (HD 60x22)'**
  String get osdLayoutDjiG2;

  /// No description provided for @osdLayoutAnalog.
  ///
  /// In en, this message translates to:
  /// **'Classic OSD layout for analog video transmitter (Standard 30x16)'**
  String get osdLayoutAnalog;

  /// No description provided for @logCleared.
  ///
  /// In en, this message translates to:
  /// **'Log Cleared'**
  String get logCleared;

  /// No description provided for @startRcCalibrationMessage.
  ///
  /// In en, this message translates to:
  /// **'Make sure your transmitter is on, receiver is powered and connected\n\nMake sure motors have NO power/NO propellers!!!\n\nAfter clicking OK, move all sticks and switches to their limits so the red bars reach the boundaries.'**
  String get startRcCalibrationMessage;

  /// No description provided for @recordTrimValues.
  ///
  /// In en, this message translates to:
  /// **'Record Trim Values'**
  String get recordTrimValues;

  /// No description provided for @recordTrimValuesMessage.
  ///
  /// In en, this message translates to:
  /// **'Make sure all sticks are centered, throttle is at minimum, click OK to continue'**
  String get recordTrimValuesMessage;

  /// No description provided for @rcCalibrationNote.
  ///
  /// In en, this message translates to:
  /// **'Note: Unconnected channels show as 1500 ±2\nNormal values are around 1100 | 1900'**
  String get rcCalibrationNote;

  /// No description provided for @enterValidMeasuredCurrent.
  ///
  /// In en, this message translates to:
  /// **'Please enter a valid measured current value'**
  String get enterValidMeasuredCurrent;

  /// No description provided for @flightControlCurrentInvalid.
  ///
  /// In en, this message translates to:
  /// **'Flight control current is invalid, cannot calculate'**
  String get flightControlCurrentInvalid;

  /// No description provided for @calculatedAmpPerVoltOutOfRange.
  ///
  /// In en, this message translates to:
  /// **'Calculated amp/volt is out of valid range (0.001-100)'**
  String get calculatedAmpPerVoltOutOfRange;

  /// No description provided for @ampPerVoltUpdated.
  ///
  /// In en, this message translates to:
  /// **'Amp/Volt updated to: {value} A/V'**
  String ampPerVoltUpdated(String value);

  /// No description provided for @addFromFile.
  ///
  /// In en, this message translates to:
  /// **'Add from File'**
  String get addFromFile;

  /// No description provided for @addFromUrl.
  ///
  /// In en, this message translates to:
  /// **'Add from URL'**
  String get addFromUrl;

  /// No description provided for @addKnowledgeBaseContent.
  ///
  /// In en, this message translates to:
  /// **'Add Knowledge Base Content'**
  String get addKnowledgeBaseContent;

  /// No description provided for @alignToAircraft.
  ///
  /// In en, this message translates to:
  /// **'Align to Aircraft'**
  String get alignToAircraft;

  /// No description provided for @alignToNorth.
  ///
  /// In en, this message translates to:
  /// **'Align to North'**
  String get alignToNorth;

  /// No description provided for @alignedToAircraft.
  ///
  /// In en, this message translates to:
  /// **'Aligned to Aircraft'**
  String get alignedToAircraft;

  /// No description provided for @alignedToNorth.
  ///
  /// In en, this message translates to:
  /// **'Aligned to North'**
  String get alignedToNorth;

  /// No description provided for @alreadyLatestVersion.
  ///
  /// In en, this message translates to:
  /// **'Already Latest Version'**
  String get alreadyLatestVersion;

  /// No description provided for @checkUpdateFailed.
  ///
  /// In en, this message translates to:
  /// **'Update check failed'**
  String get checkUpdateFailed;

  /// No description provided for @angleFineTune.
  ///
  /// In en, this message translates to:
  /// **'Angle Fine Tune'**
  String get angleFineTune;

  /// No description provided for @autoReceiveMavlinkData.
  ///
  /// In en, this message translates to:
  /// **'Auto Receive MAVLink Data from IPC Device (Port 14550)'**
  String get autoReceiveMavlinkData;

  /// No description provided for @mavlinkAutostreamWriteUrl.
  ///
  /// In en, this message translates to:
  /// **'MAVLink autostream (VIDEO_STREAM_INFORMATION writes to URL above)'**
  String get mavlinkAutostreamWriteUrl;

  /// No description provided for @mavlinkAutostreamAutoEnableVideo.
  ///
  /// In en, this message translates to:
  /// **'Auto-enable video when camera URL is received'**
  String get mavlinkAutostreamAutoEnableVideo;

  /// No description provided for @videoUdpRequiresGstreamer.
  ///
  /// In en, this message translates to:
  /// **'UDP/MPEG-TS/TCP video requires GStreamer (ExoPlayer supports RTSP only)'**
  String get videoUdpRequiresGstreamer;

  /// No description provided for @videoUdpListenNoTcpTest.
  ///
  /// In en, this message translates to:
  /// **'UDP listen mode needs no TCP test; GStreamer will wait for RTP on the local port after you start video'**
  String get videoUdpListenNoTcpTest;

  /// No description provided for @videoRtspConnectSuccess.
  ///
  /// In en, this message translates to:
  /// **'Connection successful ({hostPort}), RTSP server is reachable'**
  String videoRtspConnectSuccess(String hostPort);

  /// No description provided for @videoRtspUnableToConnect.
  ///
  /// In en, this message translates to:
  /// **'Unable to connect: {error}'**
  String videoRtspUnableToConnect(String error);

  /// No description provided for @videoRtspTestFailed.
  ///
  /// In en, this message translates to:
  /// **'Test failed: {error}'**
  String videoRtspTestFailed(String error);

  /// No description provided for @videoQgcVendorQuickPresets.
  ///
  /// In en, this message translates to:
  /// **'QGroundControl vendor quick presets'**
  String get videoQgcVendorQuickPresets;

  /// No description provided for @videoUvcUsbPreferenceHint.
  ///
  /// In en, this message translates to:
  /// **'USB capture card / UVC camera. Select a device, tap Connect USB Video, then return to the main screen to preview.'**
  String get videoUvcUsbPreferenceHint;

  /// No description provided for @videoUsbNicReinitSuccess.
  ///
  /// In en, this message translates to:
  /// **'USB NIC reinitialized successfully'**
  String get videoUsbNicReinitSuccess;

  /// No description provided for @videoUsbNicReinitFailed.
  ///
  /// In en, this message translates to:
  /// **'USB NIC reinitialization failed'**
  String get videoUsbNicReinitFailed;

  /// No description provided for @openIpcVideoSource.
  ///
  /// In en, this message translates to:
  /// **'OpenIPC Video Source'**
  String get openIpcVideoSource;

  /// No description provided for @videoBackendLabel.
  ///
  /// In en, this message translates to:
  /// **'Video backend'**
  String get videoBackendLabel;

  /// No description provided for @videoBackendAutoRecommended.
  ///
  /// In en, this message translates to:
  /// **'Auto (recommended)'**
  String get videoBackendAutoRecommended;

  /// No description provided for @videoBackendVlcCompatible.
  ///
  /// In en, this message translates to:
  /// **'VLC (compatible)'**
  String get videoBackendVlcCompatible;

  /// No description provided for @videoBackendExoPlayer.
  ///
  /// In en, this message translates to:
  /// **'ExoPlayer'**
  String get videoBackendExoPlayer;

  /// No description provided for @videoBackendGstreamerNative.
  ///
  /// In en, this message translates to:
  /// **'GStreamer native'**
  String get videoBackendGstreamerNative;

  /// No description provided for @videoBackendVlcLatencyHint.
  ///
  /// In en, this message translates to:
  /// **'Tip: VLC has relatively high latency (about 2-3 seconds). On the same device, QGC is near real-time because it uses GStreamer. On Android, choose \"Auto\" or \"ExoPlayer\" for lower latency closer to QGC.'**
  String get videoBackendVlcLatencyHint;

  /// No description provided for @videoLowLatencyModeHint.
  ///
  /// In en, this message translates to:
  /// **'Low latency mode (reduce about 200ms, per QGC reference)'**
  String get videoLowLatencyModeHint;

  /// No description provided for @videoForceRtspOverTcpHint.
  ///
  /// In en, this message translates to:
  /// **'Force RTSP over TCP (enable if the connection drops)'**
  String get videoForceRtspOverTcpHint;

  /// No description provided for @backgroundImportStarted.
  ///
  /// In en, this message translates to:
  /// **'Background Import Started, check progress in AI Settings'**
  String get backgroundImportStarted;

  /// No description provided for @bandwidthSettings.
  ///
  /// In en, this message translates to:
  /// **'Bandwidth Settings'**
  String get bandwidthSettings;

  /// No description provided for @batchImportFailed.
  ///
  /// In en, this message translates to:
  /// **'Batch Import Failed'**
  String get batchImportFailed;

  /// No description provided for @batchImportFullDescription.
  ///
  /// In en, this message translates to:
  /// **'Batch importing website content may take a long time (several minutes to tens of minutes) and will consume network traffic.\n\nSuggestions:\n• Ensure network connection is stable\n• Perform on WiFi\n• You can cancel the operation at any time\n\nContinue?'**
  String get batchImportFullDescription;

  /// No description provided for @batchImportInProgress.
  ///
  /// In en, this message translates to:
  /// **'Batch importing website content, please wait...'**
  String get batchImportInProgress;

  /// No description provided for @batchImportSuggestions.
  ///
  /// In en, this message translates to:
  /// **'Suggestions:\n- Choose smaller websites for testing\n- Perform batch import on WiFi\n- Ensure device has sufficient storage space'**
  String get batchImportSuggestions;

  /// No description provided for @batchImportTip.
  ///
  /// In en, this message translates to:
  /// **'Tip: Batch import will automatically fetch all sub-link content from the website, which may take a long time. It is recommended to perform this on WiFi.\nMax pages range: 1-10000 (default 500)'**
  String get batchImportTip;

  /// No description provided for @batchImportWebsite.
  ///
  /// In en, this message translates to:
  /// **'Batch Import Website'**
  String get batchImportWebsite;

  /// No description provided for @cacheCleared.
  ///
  /// In en, this message translates to:
  /// **'Cache Cleared'**
  String get cacheCleared;

  /// No description provided for @cacheFileCount.
  ///
  /// In en, this message translates to:
  /// **'{count} files'**
  String cacheFileCount(int count);

  /// No description provided for @cacheInformation.
  ///
  /// In en, this message translates to:
  /// **'Cache Information'**
  String get cacheInformation;

  /// No description provided for @cacheOperations.
  ///
  /// In en, this message translates to:
  /// **'Cache Operations'**
  String get cacheOperations;

  /// No description provided for @cachePath.
  ///
  /// In en, this message translates to:
  /// **'Cache Path'**
  String get cachePath;

  /// No description provided for @cacheSize.
  ///
  /// In en, this message translates to:
  /// **'Cache Size'**
  String get cacheSize;

  /// No description provided for @cacheUsage.
  ///
  /// In en, this message translates to:
  /// **'Cache Usage'**
  String get cacheUsage;

  /// No description provided for @channelSelection.
  ///
  /// In en, this message translates to:
  /// **'Channel Selection'**
  String get channelSelection;

  /// No description provided for @characters.
  ///
  /// In en, this message translates to:
  /// **'Characters'**
  String get characters;

  /// No description provided for @clearCache.
  ///
  /// In en, this message translates to:
  /// **'Clear Cache'**
  String get clearCache;

  /// No description provided for @clearExpiredCache30Days.
  ///
  /// In en, this message translates to:
  /// **'Clear Expired Cache (30+ Days)'**
  String get clearExpiredCache30Days;

  /// No description provided for @codec.
  ///
  /// In en, this message translates to:
  /// **'Codec'**
  String get codec;

  /// No description provided for @confirmClearApiKey.
  ///
  /// In en, this message translates to:
  /// **'Confirm Clear'**
  String get confirmClearApiKey;

  /// No description provided for @confirmClearUnusedDemCache.
  ///
  /// In en, this message translates to:
  /// **'Are you sure you want to clear all unused DEM cache?\n\nThis operation will delete all DEM cache files not associated with downloaded regions.'**
  String get confirmClearUnusedDemCache;

  /// No description provided for @confirmDeleteDemData.
  ///
  /// In en, this message translates to:
  /// **'Are you sure you want to delete the DEM data for this region?'**
  String get confirmDeleteDemData;

  /// No description provided for @confirmDeleteKnowledgeBaseEntry.
  ///
  /// In en, this message translates to:
  /// **'Are you sure you want to delete this knowledge base entry?'**
  String get confirmDeleteKnowledgeBaseEntry;

  /// No description provided for @confirmSetHomeLocation.
  ///
  /// In en, this message translates to:
  /// **'Confirm Set Home Location'**
  String get confirmSetHomeLocation;

  /// No description provided for @confirmUpgrade.
  ///
  /// In en, this message translates to:
  /// **'Confirm Upgrade'**
  String get confirmUpgrade;

  /// No description provided for @confirmUpgradeFirmware.
  ///
  /// In en, this message translates to:
  /// **'Confirm upgrade {type} firmware'**
  String confirmUpgradeFirmware(String type);

  /// No description provided for @confirmWriteOsdPositions.
  ///
  /// In en, this message translates to:
  /// **'Are you sure you want to write {count} OSD item position changes to flight controller and save to EEPROM?'**
  String confirmWriteOsdPositions(int count);

  /// No description provided for @contentLength.
  ///
  /// In en, this message translates to:
  /// **'Content Length'**
  String get contentLength;

  /// No description provided for @custom.
  ///
  /// In en, this message translates to:
  /// **'Custom'**
  String get custom;

  /// No description provided for @deleteDemData.
  ///
  /// In en, this message translates to:
  /// **'Delete DEM Data'**
  String get deleteDemData;

  /// No description provided for @deleteFailed.
  ///
  /// In en, this message translates to:
  /// **'Delete Failed'**
  String get deleteFailed;

  /// No description provided for @description.
  ///
  /// In en, this message translates to:
  /// **'Description'**
  String get description;

  /// No description provided for @document.
  ///
  /// In en, this message translates to:
  /// **'Document'**
  String get document;

  /// No description provided for @downloadTime.
  ///
  /// In en, this message translates to:
  /// **'Download Time'**
  String get downloadTime;

  /// No description provided for @enableVideoDisplay.
  ///
  /// In en, this message translates to:
  /// **'Enable Video Display'**
  String get enableVideoDisplay;

  /// No description provided for @enterRtspStreamUrl.
  ///
  /// In en, this message translates to:
  /// **'Enter RTSP Stream URL'**
  String get enterRtspStreamUrl;

  /// No description provided for @rtspUrlEmptyHint.
  ///
  /// In en, this message translates to:
  /// **'Please enter RTSP stream URL'**
  String get rtspUrlEmptyHint;

  /// No description provided for @rtspUsageHint.
  ///
  /// In en, this message translates to:
  /// **'Before use, enable \"Enable Video Display\" and enter a valid RTSP address'**
  String get rtspUsageHint;

  /// No description provided for @rtspTimeoutSeconds.
  ///
  /// In en, this message translates to:
  /// **'RTSP connection timeout (seconds)'**
  String get rtspTimeoutSeconds;

  /// No description provided for @videoStatusStarting.
  ///
  /// In en, this message translates to:
  /// **'Starting...'**
  String get videoStatusStarting;

  /// No description provided for @videoStreamConnectFailed.
  ///
  /// In en, this message translates to:
  /// **'Video stream connection failed'**
  String get videoStreamConnectFailed;

  /// No description provided for @videoRtspTimeoutCheckAddress.
  ///
  /// In en, this message translates to:
  /// **'Connection timed out. Please check RTSP address and network'**
  String get videoRtspTimeoutCheckAddress;

  /// No description provided for @videoRtspCannotPlayCheckAddress.
  ///
  /// In en, this message translates to:
  /// **'Cannot play stream. Please verify RTSP address'**
  String get videoRtspCannotPlayCheckAddress;

  /// No description provided for @videoRtspNetworkConnectFailed.
  ///
  /// In en, this message translates to:
  /// **'Network connection failed. Check address/port or try RTSP over TCP'**
  String get videoRtspNetworkConnectFailed;

  /// No description provided for @videoRtspNetworkUnreachable.
  ///
  /// In en, this message translates to:
  /// **'Network unreachable. Please check device network connection'**
  String get videoRtspNetworkUnreachable;

  /// No description provided for @videoRtspAddressInvalid.
  ///
  /// In en, this message translates to:
  /// **'Invalid RTSP address format. Please verify input'**
  String get videoRtspAddressInvalid;

  /// No description provided for @videoRtspConnectionResetHint.
  ///
  /// In en, this message translates to:
  /// **'RTSP connection was reset by the server. Try H.264, enable RTSP over TCP, and ensure both devices are on the same network'**
  String get videoRtspConnectionResetHint;

  /// No description provided for @videoRtspConnectionFailedQgcHint.
  ///
  /// In en, this message translates to:
  /// **'RTSP connection failed. If QGC works but AGC fails, try H.264 or enable RTSP over TCP'**
  String get videoRtspConnectionFailedQgcHint;

  /// No description provided for @videoStreamInitTimeout.
  ///
  /// In en, this message translates to:
  /// **'Video stream initialization timed out. Please check RTSP address/network'**
  String get videoStreamInitTimeout;

  /// No description provided for @videoPlaybackError.
  ///
  /// In en, this message translates to:
  /// **'Video playback error: {error}'**
  String videoPlaybackError(Object error);

  /// No description provided for @enterStandbyMode.
  ///
  /// In en, this message translates to:
  /// **'Enter Standby Mode'**
  String get enterStandbyMode;

  /// No description provided for @fileNotExists.
  ///
  /// In en, this message translates to:
  /// **'File Not Exists'**
  String get fileNotExists;

  /// No description provided for @homeCommandSent.
  ///
  /// In en, this message translates to:
  /// **'Home Command Sent'**
  String get homeCommandSent;

  /// No description provided for @horizontalMotorUnlocked.
  ///
  /// In en, this message translates to:
  /// **'Horizontal Motor Unlocked'**
  String get horizontalMotorUnlocked;

  /// No description provided for @knowledgeBaseEntries.
  ///
  /// In en, this message translates to:
  /// **'Knowledge Base Entries'**
  String get knowledgeBaseEntries;

  /// No description provided for @knowledgeBaseEntryDeleted.
  ///
  /// In en, this message translates to:
  /// **'Knowledge Base Entry Deleted'**
  String get knowledgeBaseEntryDeleted;

  /// No description provided for @knowledgeBaseManagement.
  ///
  /// In en, this message translates to:
  /// **'Knowledge Base Management'**
  String get knowledgeBaseManagement;

  /// No description provided for @knowledgeBaseTip.
  ///
  /// In en, this message translates to:
  /// **'Tip:\n• Support automatic content fetching from web URLs\n• Support adding from local Markdown/Text files\n• Knowledge base content will be used for AI Q&A, can answer common questions without API Key\n• It is recommended to use the quick import button to import common documents first'**
  String get knowledgeBaseTip;

  /// No description provided for @leftLarge.
  ///
  /// In en, this message translates to:
  /// **'Left Large'**
  String get leftLarge;

  /// No description provided for @leftSmall.
  ///
  /// In en, this message translates to:
  /// **'Left Small'**
  String get leftSmall;

  /// No description provided for @loadFromFileFailed.
  ///
  /// In en, this message translates to:
  /// **'Load From File Failed'**
  String get loadFromFileFailed;

  /// No description provided for @loadingContentFromFile.
  ///
  /// In en, this message translates to:
  /// **'Loading content from file...'**
  String get loadingContentFromFile;

  /// No description provided for @longitudeRange.
  ///
  /// In en, this message translates to:
  /// **'Longitude Range'**
  String get longitudeRange;

  /// No description provided for @maxPages.
  ///
  /// In en, this message translates to:
  /// **'Max Pages:'**
  String get maxPages;

  /// No description provided for @motorTestInstructions.
  ///
  /// In en, this message translates to:
  /// **'After setting the test duration and throttle percentage, click the \"Test\" button to start motor testing. Please ensure you have removed all propellers first.'**
  String get motorTestInstructions;

  /// No description provided for @motorsDetected.
  ///
  /// In en, this message translates to:
  /// **'Detected {count} motors: {channels}'**
  String motorsDetected(int count, String channels);

  /// No description provided for @noAvailableFrequencyScanned.
  ///
  /// In en, this message translates to:
  /// **'No Available Frequency Scanned'**
  String get noAvailableFrequencyScanned;

  /// No description provided for @noAvailableOsdItems.
  ///
  /// In en, this message translates to:
  /// **'No Available OSD Items'**
  String get noAvailableOsdItems;

  /// No description provided for @noDownloadedDemData.
  ///
  /// In en, this message translates to:
  /// **'No downloaded DEM data yet.\nTap \"Download All\" to start.'**
  String get noDownloadedDemData;

  /// No description provided for @noKnowledgeBaseEntries.
  ///
  /// In en, this message translates to:
  /// **'No Knowledge Base Entries\nClick \"Add from URL\" or \"Add from File\" above to add content'**
  String get noKnowledgeBaseEntries;

  /// No description provided for @noMotorConfigurationDetected.
  ///
  /// In en, this message translates to:
  /// **'No testable motor outputs found. Set SERVO*_FUNCTION to Motor1–8 (33–40). Motor test supports multirotor or VTOL lift motors only; fixed-wing cruise throttle is not supported.'**
  String get noMotorConfigurationDetected;

  /// No description provided for @motorTestScopeNote.
  ///
  /// In en, this message translates to:
  /// **'Motor test supports multirotor or QuadPlane VTOL lift motors (SERVO*_FUNCTION=Motor1–8) only. Fixed-wing cruise throttle outputs cannot be tested here.'**
  String get motorTestScopeNote;

  /// No description provided for @notConnectedCannotUpgrade.
  ///
  /// In en, this message translates to:
  /// **'Device not connected, cannot upgrade firmware'**
  String get notConnectedCannotUpgrade;

  /// No description provided for @osdLayoutChangesCancelled.
  ///
  /// In en, this message translates to:
  /// **'OSD Layout Changes Cancelled'**
  String get osdLayoutChangesCancelled;

  /// No description provided for @parameter.
  ///
  /// In en, this message translates to:
  /// **'Parameter'**
  String get parameter;

  /// No description provided for @pleaseEnterApiKey.
  ///
  /// In en, this message translates to:
  /// **'Please Enter API Key'**
  String get pleaseEnterApiKey;

  /// No description provided for @preparingUpgrade.
  ///
  /// In en, this message translates to:
  /// **'Preparing Upgrade'**
  String get preparingUpgrade;

  /// No description provided for @privacyPolicyText.
  ///
  /// In en, this message translates to:
  /// **'Welcome to AGC Ground Station (the \"App\"). This policy explains what personal information we collect, how we use, store and protect it, and the rights you have. By using the App you confirm that you have read and agree to this policy.\n\n1. Information we collect\na) Account information: email address, phone number, nickname and password provided at registration (passwords are stored encrypted and cannot be read by us). You may optionally upload an avatar.\nb) Location: with your permission, we access your device\'s precise location while you are using the App, to show your position on the map, plan waypoints and scan for nearby devices. The App does not track your location in the background.\nc) Flight and device data: flight logs, parameter configuration files and firmware files you import or upload, plus device identifiers and telemetry produced when connecting to an aircraft.\nd) Community content: posts, images, shared configurations and comments you publish in the community.\ne) After-sales information: order number, contact name, phone number, shipping address and photos you submit with a service ticket.\nf) Diagnostics: crash logs generated locally on your device, uploaded only when you actively export or report them.\n\n2. How we use information\n- To provide core features: sign-in, device connection, flight control, parameter tuning and firmware updates;\n- To display your community content and to operate reporting and blocking mechanisms;\n- To process after-sales tickets, point redemptions and order enquiries;\n- To diagnose crashes and improve stability.\n\n3. Third-party services and data sharing\nWe do not sell your personal information. Necessary data is sent to third parties only in the following cases:\n- Tencent Yuanqi (AI assistant): the question text and related context you send, used to generate answers. Please do not include sensitive personal information in your questions.\n- Tianditu / Google Maps: map tile requests carry the current map viewport.\n- CAAC UOM system: only after you enable \"UOM reporting\" and enter your own credentials, flight identification and location data is reported at the frequency you configure. The reporting entity and compliance responsibility remain yours.\n- Terrain elevation services (open-elevation / SRTM): coordinate points are sent to query elevation during waypoint planning and terrain analysis. These requests may reach servers outside your region; no request is made when offline DEM data is available on the device.\n- Our own servers: for sign-in, community, after-sales and configuration sharing.\n- System services: when you use system share, map navigation and similar features.\n\n4. Storage and retention\n- Account data is retained until you delete your account; deleted or anonymised within 30 days afterwards.\n- Community content is retained until you delete it or close your account.\n- After-sales tickets, orders and redemption records are retained for the period required by law.\n- Crash logs remain on your device by default.\n\n5. Your rights\n- Access and correction: view and edit your nickname, avatar, phone number and password in Account Settings.\n- Deletion: Account Settings > Delete Account permanently deletes your account and associated personal data (except transaction records we are legally required to keep).\n- Withdraw consent: you can disable location, photo library, microphone and Bluetooth permissions in system settings. The related features will stop working, other features are unaffected.\n- Community controls: delete your own posts and comments, and block other users.\n\n6. Minors\nThe App is intended for adult users capable of operating a drone. Users under 18 must use it under the guidance of a guardian and comply with local rules on minors operating drones.\n\n7. Data security\nWe protect your information with access controls and encrypted password storage. Please note that video transmission and local-network device communication may rely on the device\'s own security mechanisms.\n\n8. Contact us\nFor questions about this policy, to exercise your rights, or to check the status of a deletion request, contact contact@example.com. We respond within 15 business days.\n\n9. Changes\nUpdated versions are published in the App, and material changes are announced with an in-app dialog. Continued use constitutes acceptance.'**
  String get privacyPolicyText;

  /// No description provided for @prompt.
  ///
  /// In en, this message translates to:
  /// **'Prompt'**
  String get prompt;

  /// No description provided for @quickImportArduPilot.
  ///
  /// In en, this message translates to:
  /// **'Quick Import: ArduPilot'**
  String get quickImportArduPilot;

  /// No description provided for @quickImportFeidan.
  ///
  /// In en, this message translates to:
  /// **'Quick Import: Feidan Technology'**
  String get quickImportFeidan;

  /// No description provided for @recommendedVersion.
  ///
  /// In en, this message translates to:
  /// **'Recommended Version'**
  String get recommendedVersion;

  /// No description provided for @refresh.
  ///
  /// In en, this message translates to:
  /// **'Refresh'**
  String get refresh;

  /// No description provided for @refreshCacheInformation.
  ///
  /// In en, this message translates to:
  /// **'Refresh Cache Information'**
  String get refreshCacheInformation;

  /// No description provided for @relayBoard.
  ///
  /// In en, this message translates to:
  /// **'Relay Board'**
  String get relayBoard;

  /// No description provided for @returnToZero.
  ///
  /// In en, this message translates to:
  /// **'Return to Zero'**
  String get returnToZero;

  /// No description provided for @rightLarge.
  ///
  /// In en, this message translates to:
  /// **'Right Large'**
  String get rightLarge;

  /// No description provided for @rightSmall.
  ///
  /// In en, this message translates to:
  /// **'Right Small'**
  String get rightSmall;

  /// No description provided for @saveFailedPleaseRetry.
  ///
  /// In en, this message translates to:
  /// **'Save Failed, Please Retry'**
  String get saveFailedPleaseRetry;

  /// No description provided for @scan.
  ///
  /// In en, this message translates to:
  /// **'Scan'**
  String get scan;

  /// No description provided for @scanTimeoutPleaseRetry.
  ///
  /// In en, this message translates to:
  /// **'Scan Timeout, Please Retry'**
  String get scanTimeoutPleaseRetry;

  /// No description provided for @scanning.
  ///
  /// In en, this message translates to:
  /// **'Scanning'**
  String get scanning;

  /// No description provided for @scanningPleaseWait.
  ///
  /// In en, this message translates to:
  /// **'Scanning, Please Wait'**
  String get scanningPleaseWait;

  /// No description provided for @screenUi.
  ///
  /// In en, this message translates to:
  /// **'Screen UI'**
  String get screenUi;

  /// No description provided for @selectDemDownloadRegion.
  ///
  /// In en, this message translates to:
  /// **'Select DEM Download Region'**
  String get selectDemDownloadRegion;

  /// No description provided for @selectFirmwareFileFor.
  ///
  /// In en, this message translates to:
  /// **'Select firmware file for {type}'**
  String selectFirmwareFileFor(String type);

  /// No description provided for @selectFrequency.
  ///
  /// In en, this message translates to:
  /// **'Select Frequency'**
  String get selectFrequency;

  /// No description provided for @selectRegionToDownload.
  ///
  /// In en, this message translates to:
  /// **'Select Region to Download'**
  String get selectRegionToDownload;

  /// No description provided for @downloadAllDemData.
  ///
  /// In en, this message translates to:
  /// **'Download All'**
  String get downloadAllDemData;

  /// No description provided for @confirmDownloadAllDemData.
  ///
  /// In en, this message translates to:
  /// **'Download DEM data for the full China region (about {size} MB) for 3D flight log terrain?\n\nContinue?'**
  String confirmDownloadAllDemData(String size);

  /// No description provided for @sendFailedPleaseCheckConnection.
  ///
  /// In en, this message translates to:
  /// **'Send Failed, Please Check Connection'**
  String get sendFailedPleaseCheckConnection;

  /// No description provided for @setHome.
  ///
  /// In en, this message translates to:
  /// **'Set Home'**
  String get setHome;

  /// No description provided for @setHomeLocation.
  ///
  /// In en, this message translates to:
  /// **'Set Home Location'**
  String get setHomeLocation;

  /// No description provided for @signal.
  ///
  /// In en, this message translates to:
  /// **'Signal'**
  String get signal;

  /// No description provided for @standby.
  ///
  /// In en, this message translates to:
  /// **'Standby'**
  String get standby;

  /// No description provided for @standbyCommandSent.
  ///
  /// In en, this message translates to:
  /// **'Standby Command Sent'**
  String get standbyCommandSent;

  /// No description provided for @standbyMode.
  ///
  /// In en, this message translates to:
  /// **'Standby Mode'**
  String get standbyMode;

  /// No description provided for @startBatchImport.
  ///
  /// In en, this message translates to:
  /// **'Start Batch Import'**
  String get startBatchImport;

  /// No description provided for @successfullyAddedFromFile.
  ///
  /// In en, this message translates to:
  /// **'Add from File'**
  String get successfullyAddedFromFile;

  /// No description provided for @systemStatus.
  ///
  /// In en, this message translates to:
  /// **'System Status'**
  String get systemStatus;

  /// No description provided for @tagsHint.
  ///
  /// In en, this message translates to:
  /// **'parameter,settings,calibration'**
  String get tagsHint;

  /// No description provided for @tagsOptional.
  ///
  /// In en, this message translates to:
  /// **'Tags (optional, comma-separated)'**
  String get tagsOptional;

  /// No description provided for @titleOptional.
  ///
  /// In en, this message translates to:
  /// **'Title (Optional, auto-extracted from webpage)'**
  String get titleOptional;

  /// No description provided for @unableToOpenWebPage.
  ///
  /// In en, this message translates to:
  /// **'Unable to Open Web Page'**
  String get unableToOpenWebPage;

  /// No description provided for @unlockFailed.
  ///
  /// In en, this message translates to:
  /// **'Unlock Failed'**
  String get unlockFailed;

  /// No description provided for @upgradeComplete.
  ///
  /// In en, this message translates to:
  /// **'Upgrade Complete'**
  String get upgradeComplete;

  /// No description provided for @upgradeFailed.
  ///
  /// In en, this message translates to:
  /// **'Upgrade Failed'**
  String get upgradeFailed;

  /// No description provided for @upgradeInProgressDoNotRepeat.
  ///
  /// In en, this message translates to:
  /// **'Upgrade in progress, do not repeat operation'**
  String get upgradeInProgressDoNotRepeat;

  /// No description provided for @upgrading.
  ///
  /// In en, this message translates to:
  /// **'Upgrading: {progress}%'**
  String upgrading(int progress);

  /// No description provided for @upgradingFirmware.
  ///
  /// In en, this message translates to:
  /// **'Upgrading {type} firmware'**
  String upgradingFirmware(String type);

  /// No description provided for @verificationError.
  ///
  /// In en, this message translates to:
  /// **'Verification process error'**
  String get verificationError;

  /// No description provided for @videoSourceType.
  ///
  /// In en, this message translates to:
  /// **'Video Source Type'**
  String get videoSourceType;

  /// No description provided for @warningDoNotDisconnectDuringUpgrade.
  ///
  /// In en, this message translates to:
  /// **'Warning: Do not disconnect during upgrade!'**
  String get warningDoNotDisconnectDuringUpgrade;

  /// No description provided for @webUrl.
  ///
  /// In en, this message translates to:
  /// **'Web URL'**
  String get webUrl;

  /// No description provided for @webpage.
  ///
  /// In en, this message translates to:
  /// **'Webpage'**
  String get webpage;

  /// No description provided for @websiteUrl.
  ///
  /// In en, this message translates to:
  /// **'Website URL (will automatically fetch all sub-links)'**
  String get websiteUrl;

  /// No description provided for @success.
  ///
  /// In en, this message translates to:
  /// **'Success'**
  String get success;

  /// No description provided for @failed.
  ///
  /// In en, this message translates to:
  /// **'Failed'**
  String get failed;

  /// No description provided for @disarm.
  ///
  /// In en, this message translates to:
  /// **'Disarm'**
  String get disarm;

  /// No description provided for @noEmergencyControlRecords.
  ///
  /// In en, this message translates to:
  /// **'No Emergency Control Records'**
  String get noEmergencyControlRecords;

  /// No description provided for @reason.
  ///
  /// In en, this message translates to:
  /// **'Reason'**
  String get reason;

  /// No description provided for @daysAgo.
  ///
  /// In en, this message translates to:
  /// **'{days} days ago'**
  String daysAgo(int days);

  /// No description provided for @hoursAgo.
  ///
  /// In en, this message translates to:
  /// **'{hours} hours ago'**
  String hoursAgo(int hours);

  /// No description provided for @minutesAgo.
  ///
  /// In en, this message translates to:
  /// **'{minutes} minutes ago'**
  String minutesAgo(int minutes);

  /// No description provided for @justNow.
  ///
  /// In en, this message translates to:
  /// **'Just now'**
  String get justNow;

  /// No description provided for @flightControllerCalibrationComplete.
  ///
  /// In en, this message translates to:
  /// **'Flight Controller Calibration Complete'**
  String get flightControllerCalibrationComplete;

  /// No description provided for @xCoordinate.
  ///
  /// In en, this message translates to:
  /// **'X Coordinate'**
  String get xCoordinate;

  /// No description provided for @yCoordinate.
  ///
  /// In en, this message translates to:
  /// **'Y Coordinate'**
  String get yCoordinate;

  /// No description provided for @parameterRange.
  ///
  /// In en, this message translates to:
  /// **'Range'**
  String get parameterRange;

  /// No description provided for @setButton.
  ///
  /// In en, this message translates to:
  /// **'Set'**
  String get setButton;

  /// No description provided for @dfuDevice.
  ///
  /// In en, this message translates to:
  /// **'DFU Device'**
  String get dfuDevice;

  /// No description provided for @rtspStream.
  ///
  /// In en, this message translates to:
  /// **'RTSP Stream'**
  String get rtspStream;

  /// No description provided for @openIpcSettings.
  ///
  /// In en, this message translates to:
  /// **'OpenIpc Settings'**
  String get openIpcSettings;

  /// No description provided for @mavlinkData.
  ///
  /// In en, this message translates to:
  /// **'MAVLink Data'**
  String get mavlinkData;

  /// No description provided for @aiSettings.
  ///
  /// In en, this message translates to:
  /// **'AI Settings'**
  String get aiSettings;

  /// No description provided for @afterSales.
  ///
  /// In en, this message translates to:
  /// **'After-Sales'**
  String get afterSales;

  /// No description provided for @afterSalesSubmit.
  ///
  /// In en, this message translates to:
  /// **'Submit'**
  String get afterSalesSubmit;

  /// No description provided for @afterSalesQuery.
  ///
  /// In en, this message translates to:
  /// **'Query Progress'**
  String get afterSalesQuery;

  /// No description provided for @afterSalesOrderNo.
  ///
  /// In en, this message translates to:
  /// **'Order No.'**
  String get afterSalesOrderNo;

  /// No description provided for @afterSalesOrderNoHint.
  ///
  /// In en, this message translates to:
  /// **'Enter order number'**
  String get afterSalesOrderNoHint;

  /// No description provided for @afterSalesOrderNoRequired.
  ///
  /// In en, this message translates to:
  /// **'Please enter order number'**
  String get afterSalesOrderNoRequired;

  /// No description provided for @afterSalesProductType.
  ///
  /// In en, this message translates to:
  /// **'Product Type'**
  String get afterSalesProductType;

  /// No description provided for @afterSalesProductTypeHint.
  ///
  /// In en, this message translates to:
  /// **'Enter product type'**
  String get afterSalesProductTypeHint;

  /// No description provided for @afterSalesProductTypeRequired.
  ///
  /// In en, this message translates to:
  /// **'Please enter product type'**
  String get afterSalesProductTypeRequired;

  /// No description provided for @afterSalesReturnTrackingNo.
  ///
  /// In en, this message translates to:
  /// **'Return Tracking No.'**
  String get afterSalesReturnTrackingNo;

  /// No description provided for @afterSalesReturnTrackingHint.
  ///
  /// In en, this message translates to:
  /// **'Enter return tracking number'**
  String get afterSalesReturnTrackingHint;

  /// No description provided for @afterSalesReturnTrackingRequired.
  ///
  /// In en, this message translates to:
  /// **'Please enter return tracking number'**
  String get afterSalesReturnTrackingRequired;

  /// No description provided for @afterSalesProductPhotos.
  ///
  /// In en, this message translates to:
  /// **'Product Photos'**
  String get afterSalesProductPhotos;

  /// No description provided for @afterSalesPhotoProductPhysical.
  ///
  /// In en, this message translates to:
  /// **'Product Photo (Required)'**
  String get afterSalesPhotoProductPhysical;

  /// No description provided for @afterSalesPhotoOrderScreenshot.
  ///
  /// In en, this message translates to:
  /// **'Order Screenshot (Required)'**
  String get afterSalesPhotoOrderScreenshot;

  /// No description provided for @afterSalesPhotoExtras.
  ///
  /// In en, this message translates to:
  /// **'Extra Photos (Optional)'**
  String get afterSalesPhotoExtras;

  /// No description provided for @afterSalesPhotosRequired.
  ///
  /// In en, this message translates to:
  /// **'Please upload product photo and order screenshot'**
  String get afterSalesPhotosRequired;

  /// No description provided for @afterSalesSelectPhoto.
  ///
  /// In en, this message translates to:
  /// **'Select Photo'**
  String get afterSalesSelectPhoto;

  /// No description provided for @afterSalesSelectPhotos.
  ///
  /// In en, this message translates to:
  /// **'Select Photos'**
  String get afterSalesSelectPhotos;

  /// No description provided for @afterSalesSubmitButton.
  ///
  /// In en, this message translates to:
  /// **'Submit'**
  String get afterSalesSubmitButton;

  /// No description provided for @afterSalesSubmitSuccess.
  ///
  /// In en, this message translates to:
  /// **'Submitted successfully'**
  String get afterSalesSubmitSuccess;

  /// No description provided for @afterSalesSubmitFailed.
  ///
  /// In en, this message translates to:
  /// **'Submit failed'**
  String get afterSalesSubmitFailed;

  /// No description provided for @afterSalesQueryButton.
  ///
  /// In en, this message translates to:
  /// **'Query'**
  String get afterSalesQueryButton;

  /// No description provided for @afterSalesMyList.
  ///
  /// In en, this message translates to:
  /// **'My After-Sales'**
  String get afterSalesMyList;

  /// No description provided for @afterSalesStatusSubmitted.
  ///
  /// In en, this message translates to:
  /// **'Submitted'**
  String get afterSalesStatusSubmitted;

  /// No description provided for @afterSalesStatusReturningToService.
  ///
  /// In en, this message translates to:
  /// **'Returning to Factory'**
  String get afterSalesStatusReturningToService;

  /// No description provided for @afterSalesStatusInspecting.
  ///
  /// In en, this message translates to:
  /// **'Inspecting'**
  String get afterSalesStatusInspecting;

  /// No description provided for @afterSalesStatusReturningToCustomer.
  ///
  /// In en, this message translates to:
  /// **'On the Way Back'**
  String get afterSalesStatusReturningToCustomer;

  /// No description provided for @afterSalesStatusCompleted.
  ///
  /// In en, this message translates to:
  /// **'Completed'**
  String get afterSalesStatusCompleted;

  /// No description provided for @afterSalesConfirmComplete.
  ///
  /// In en, this message translates to:
  /// **'Confirm Complete'**
  String get afterSalesConfirmComplete;

  /// No description provided for @afterSalesRepairResult.
  ///
  /// In en, this message translates to:
  /// **'Repair Result'**
  String get afterSalesRepairResult;

  /// No description provided for @afterSalesContactName.
  ///
  /// In en, this message translates to:
  /// **'Contact Name'**
  String get afterSalesContactName;

  /// No description provided for @afterSalesContactNameHint.
  ///
  /// In en, this message translates to:
  /// **'Enter contact name'**
  String get afterSalesContactNameHint;

  /// No description provided for @afterSalesContactPhone.
  ///
  /// In en, this message translates to:
  /// **'Phone'**
  String get afterSalesContactPhone;

  /// No description provided for @afterSalesContactPhoneHint.
  ///
  /// In en, this message translates to:
  /// **'Enter phone number'**
  String get afterSalesContactPhoneHint;

  /// No description provided for @afterSalesShippingAddress.
  ///
  /// In en, this message translates to:
  /// **'Shipping Address'**
  String get afterSalesShippingAddress;

  /// No description provided for @afterSalesShippingAddressHint.
  ///
  /// In en, this message translates to:
  /// **'Enter shipping address for return'**
  String get afterSalesShippingAddressHint;

  /// No description provided for @afterSalesDamageDescription.
  ///
  /// In en, this message translates to:
  /// **'Problem Description'**
  String get afterSalesDamageDescription;

  /// No description provided for @afterSalesDamageDescriptionHint.
  ///
  /// In en, this message translates to:
  /// **'Describe the fault, damage, etc. to help us process quickly'**
  String get afterSalesDamageDescriptionHint;

  /// No description provided for @afterSalesContactInfoSection.
  ///
  /// In en, this message translates to:
  /// **'Contact & Shipping'**
  String get afterSalesContactInfoSection;

  /// No description provided for @aiServiceType.
  ///
  /// In en, this message translates to:
  /// **'AI Service Type'**
  String get aiServiceType;

  /// No description provided for @localKnowledgeBase.
  ///
  /// In en, this message translates to:
  /// **'Local Knowledge Base (Free)'**
  String get localKnowledgeBase;

  /// No description provided for @localKnowledgeBaseTitle.
  ///
  /// In en, this message translates to:
  /// **'Local Knowledge Base'**
  String get localKnowledgeBaseTitle;

  /// No description provided for @localKnowledgeBaseDescription.
  ///
  /// In en, this message translates to:
  /// **'Use local knowledge base to answer questions, no API Key needed, completely free'**
  String get localKnowledgeBaseDescription;

  /// No description provided for @deepSeekAI.
  ///
  /// In en, this message translates to:
  /// **'DeepSeek AI (Requires API Key)'**
  String get deepSeekAI;

  /// No description provided for @deepSeekAIDescription.
  ///
  /// In en, this message translates to:
  /// **'Use DeepSeek AI for enhanced answers, requires API Key configuration'**
  String get deepSeekAIDescription;

  /// No description provided for @localKnowledgeBaseMode.
  ///
  /// In en, this message translates to:
  /// **'Local Knowledge Base Mode:\n• Completely free, no API Key needed\n• Based on imported documents and web content\n• Recommended to import ArduPilot and Feidan Technology documents in batches first\n• More content can be added in \"Knowledge Base Management\"'**
  String get localKnowledgeBaseMode;

  /// No description provided for @deepSeekAIMode.
  ///
  /// In en, this message translates to:
  /// **'DeepSeek AI Mode:\n• Requires API Key configuration\n• Provides more intelligent answers\n• Can be used in combination with local knowledge base'**
  String get deepSeekAIMode;

  /// No description provided for @rollChannel.
  ///
  /// In en, this message translates to:
  /// **'Roll'**
  String get rollChannel;

  /// No description provided for @pitchChannel.
  ///
  /// In en, this message translates to:
  /// **'Pitch'**
  String get pitchChannel;

  /// No description provided for @yawChannel.
  ///
  /// In en, this message translates to:
  /// **'Yaw'**
  String get yawChannel;

  /// No description provided for @throttleChannel.
  ///
  /// In en, this message translates to:
  /// **'Throttle'**
  String get throttleChannel;

  /// No description provided for @aileronChannel.
  ///
  /// In en, this message translates to:
  /// **'Aileron'**
  String get aileronChannel;

  /// No description provided for @elevatorChannel.
  ///
  /// In en, this message translates to:
  /// **'Elevator'**
  String get elevatorChannel;

  /// No description provided for @rudderChannel.
  ///
  /// In en, this message translates to:
  /// **'Rudder'**
  String get rudderChannel;

  /// No description provided for @flightModeNotSet.
  ///
  /// In en, this message translates to:
  /// **'Not Set'**
  String get flightModeNotSet;

  /// No description provided for @gyroscope.
  ///
  /// In en, this message translates to:
  /// **'Gyroscope'**
  String get gyroscope;

  /// No description provided for @gyroscope2.
  ///
  /// In en, this message translates to:
  /// **'Gyroscope 2'**
  String get gyroscope2;

  /// No description provided for @accelerometer.
  ///
  /// In en, this message translates to:
  /// **'Accelerometer'**
  String get accelerometer;

  /// No description provided for @accelerometer2.
  ///
  /// In en, this message translates to:
  /// **'Accelerometer 2'**
  String get accelerometer2;

  /// No description provided for @compass.
  ///
  /// In en, this message translates to:
  /// **'Compass'**
  String get compass;

  /// No description provided for @esc.
  ///
  /// In en, this message translates to:
  /// **'ESC'**
  String get esc;

  /// No description provided for @compass2.
  ///
  /// In en, this message translates to:
  /// **'Compass 2'**
  String get compass2;

  /// No description provided for @barometer.
  ///
  /// In en, this message translates to:
  /// **'Barometer'**
  String get barometer;

  /// No description provided for @gps.
  ///
  /// In en, this message translates to:
  /// **'GPS'**
  String get gps;

  /// No description provided for @calibrated.
  ///
  /// In en, this message translates to:
  /// **'Calibrated'**
  String get calibrated;

  /// No description provided for @notCalibrated.
  ///
  /// In en, this message translates to:
  /// **'Not Calibrated'**
  String get notCalibrated;

  /// No description provided for @statusUnknown.
  ///
  /// In en, this message translates to:
  /// **'Status unknown'**
  String get statusUnknown;

  /// No description provided for @detectedStatusUnknown.
  ///
  /// In en, this message translates to:
  /// **'Detected (Status unknown)'**
  String get detectedStatusUnknown;

  /// No description provided for @detectedNotEnabled.
  ///
  /// In en, this message translates to:
  /// **'Detected (Not Enabled)'**
  String get detectedNotEnabled;

  /// No description provided for @battery1Monitor.
  ///
  /// In en, this message translates to:
  /// **'Battery 1 Monitor'**
  String get battery1Monitor;

  /// No description provided for @battery2Monitor.
  ///
  /// In en, this message translates to:
  /// **'Battery 2 Monitor'**
  String get battery2Monitor;

  /// No description provided for @battery1Capacity.
  ///
  /// In en, this message translates to:
  /// **'Battery 1 Capacity'**
  String get battery1Capacity;

  /// No description provided for @battery2Capacity.
  ///
  /// In en, this message translates to:
  /// **'Battery 2 Capacity'**
  String get battery2Capacity;

  /// No description provided for @gcsFailsafe.
  ///
  /// In en, this message translates to:
  /// **'GCS Failsafe'**
  String get gcsFailsafe;

  /// No description provided for @ekfFailsafe.
  ///
  /// In en, this message translates to:
  /// **'EKF Failsafe'**
  String get ekfFailsafe;

  /// No description provided for @battery1LowFailsafe.
  ///
  /// In en, this message translates to:
  /// **'Battery 1 Low Failsafe'**
  String get battery1LowFailsafe;

  /// No description provided for @battery1CriticalFailsafe.
  ///
  /// In en, this message translates to:
  /// **'Battery 1 Critical Failsafe'**
  String get battery1CriticalFailsafe;

  /// No description provided for @battery2LowFailsafe.
  ///
  /// In en, this message translates to:
  /// **'Battery 2 Low Failsafe'**
  String get battery2LowFailsafe;

  /// No description provided for @battery2CriticalFailsafe.
  ///
  /// In en, this message translates to:
  /// **'Battery 2 Critical Failsafe'**
  String get battery2CriticalFailsafe;

  /// No description provided for @rtl.
  ///
  /// In en, this message translates to:
  /// **'RTL'**
  String get rtl;

  /// No description provided for @gpsLocked.
  ///
  /// In en, this message translates to:
  /// **'Locked'**
  String get gpsLocked;

  /// No description provided for @gpsNotLocked.
  ///
  /// In en, this message translates to:
  /// **'Not Locked'**
  String get gpsNotLocked;

  /// No description provided for @satellites.
  ///
  /// In en, this message translates to:
  /// **'satellites'**
  String get satellites;

  /// No description provided for @compassSelection.
  ///
  /// In en, this message translates to:
  /// **'Compass Selection (Multiple):'**
  String get compassSelection;

  /// No description provided for @compassNotDetected.
  ///
  /// In en, this message translates to:
  /// **'No Compass Detected'**
  String get compassNotDetected;

  /// No description provided for @defaultValue.
  ///
  /// In en, this message translates to:
  /// **'Default'**
  String get defaultValue;

  /// No description provided for @aircraftOrientation.
  ///
  /// In en, this message translates to:
  /// **'Aircraft Orientation (AHRS_ORIENTATION):'**
  String get aircraftOrientation;

  /// No description provided for @airspeedInformation.
  ///
  /// In en, this message translates to:
  /// **'Airspeed Information:'**
  String get airspeedInformation;

  /// No description provided for @model.
  ///
  /// In en, this message translates to:
  /// **'Model'**
  String get model;

  /// No description provided for @enableAirspeed.
  ///
  /// In en, this message translates to:
  /// **'Enable Airspeed'**
  String get enableAirspeed;

  /// No description provided for @airspeedCalibrationInstruction1.
  ///
  /// In en, this message translates to:
  /// **'1. Ensure the airspeed tube is not blocked and connected properly'**
  String get airspeedCalibrationInstruction1;

  /// No description provided for @airspeedCalibrationInstruction2.
  ///
  /// In en, this message translates to:
  /// **'2. The aircraft is in a stationary state'**
  String get airspeedCalibrationInstruction2;

  /// No description provided for @airspeedCalibrationInstruction3.
  ///
  /// In en, this message translates to:
  /// **'3. Calibrate in a windless environment (wind speed < 3 m/s)'**
  String get airspeedCalibrationInstruction3;

  /// No description provided for @airspeedCalibrationInstruction4.
  ///
  /// In en, this message translates to:
  /// **'4. Click \"Start Calibration\"'**
  String get airspeedCalibrationInstruction4;

  /// No description provided for @airspeedCalibrationInstruction5.
  ///
  /// In en, this message translates to:
  /// **'5. Important: The airspeed tube must remain open and not be blocked'**
  String get airspeedCalibrationInstruction5;

  /// No description provided for @airspeedCalibrationInstruction6.
  ///
  /// In en, this message translates to:
  /// **'6. Until calibration is complete (usually takes 5-10 seconds)'**
  String get airspeedCalibrationInstruction6;

  /// No description provided for @rcCalibrationInstructions.
  ///
  /// In en, this message translates to:
  /// **'Calibration Instructions'**
  String get rcCalibrationInstructions;

  /// No description provided for @rcCalibrationInstruction1.
  ///
  /// In en, this message translates to:
  /// **'1. After clicking \"Start Calibration\", move all joysticks and switches to their extreme positions'**
  String get rcCalibrationInstruction1;

  /// No description provided for @rcCalibrationInstruction2.
  ///
  /// In en, this message translates to:
  /// **'2. Observe the red bar reaching the boundary, record the maximum and minimum values'**
  String get rcCalibrationInstruction2;

  /// No description provided for @rcCalibrationInstruction3.
  ///
  /// In en, this message translates to:
  /// **'3. Click the \"Save Calibration\" button, the system will automatically record the mid-value and save the result'**
  String get rcCalibrationInstruction3;

  /// No description provided for @saving.
  ///
  /// In en, this message translates to:
  /// **'Saving...'**
  String get saving;

  /// No description provided for @statusColon.
  ///
  /// In en, this message translates to:
  /// **'Status: '**
  String get statusColon;

  /// No description provided for @voiceRecognized.
  ///
  /// In en, this message translates to:
  /// **'Recognized: {text}'**
  String voiceRecognized(String text);

  /// No description provided for @voiceCommand.
  ///
  /// In en, this message translates to:
  /// **'Command: {command}'**
  String voiceCommand(String command);

  /// No description provided for @voiceError.
  ///
  /// In en, this message translates to:
  /// **'Error: {error}'**
  String voiceError(String error);

  /// No description provided for @voiceCommandLeft.
  ///
  /// In en, this message translates to:
  /// **'Turn Left'**
  String get voiceCommandLeft;

  /// No description provided for @voiceCommandRight.
  ///
  /// In en, this message translates to:
  /// **'Turn Right'**
  String get voiceCommandRight;

  /// No description provided for @voiceCommandForward.
  ///
  /// In en, this message translates to:
  /// **'Forward'**
  String get voiceCommandForward;

  /// No description provided for @voiceCommandBackward.
  ///
  /// In en, this message translates to:
  /// **'Backward'**
  String get voiceCommandBackward;

  /// No description provided for @voiceCommandAscend.
  ///
  /// In en, this message translates to:
  /// **'Ascend'**
  String get voiceCommandAscend;

  /// No description provided for @voiceCommandDescend.
  ///
  /// In en, this message translates to:
  /// **'Descend'**
  String get voiceCommandDescend;

  /// No description provided for @voiceCommandHoldAltitude.
  ///
  /// In en, this message translates to:
  /// **'Hold Altitude'**
  String get voiceCommandHoldAltitude;

  /// No description provided for @voiceCommandRtl.
  ///
  /// In en, this message translates to:
  /// **'Return to Launch'**
  String get voiceCommandRtl;

  /// No description provided for @voiceCommandLand.
  ///
  /// In en, this message translates to:
  /// **'Land'**
  String get voiceCommandLand;

  /// No description provided for @voiceCommandHover.
  ///
  /// In en, this message translates to:
  /// **'Hover'**
  String get voiceCommandHover;

  /// No description provided for @voiceCommandAltHold.
  ///
  /// In en, this message translates to:
  /// **'Altitude Hold'**
  String get voiceCommandAltHold;

  /// No description provided for @voiceCommandGuided.
  ///
  /// In en, this message translates to:
  /// **'Guided'**
  String get voiceCommandGuided;

  /// No description provided for @voiceCommandArm.
  ///
  /// In en, this message translates to:
  /// **'Arm'**
  String get voiceCommandArm;

  /// No description provided for @voiceCommandDisarm.
  ///
  /// In en, this message translates to:
  /// **'Disarm'**
  String get voiceCommandDisarm;

  /// No description provided for @voiceCommandUnknown.
  ///
  /// In en, this message translates to:
  /// **'Unknown Command'**
  String get voiceCommandUnknown;

  /// No description provided for @voiceCommandValidationFailed.
  ///
  /// In en, this message translates to:
  /// **'Command validation failed: Current state does not allow this command'**
  String get voiceCommandValidationFailed;

  /// No description provided for @voiceCommandExecutionSuccess.
  ///
  /// In en, this message translates to:
  /// **'Execution successful'**
  String get voiceCommandExecutionSuccess;

  /// No description provided for @voiceCommandExecutionFailed.
  ///
  /// In en, this message translates to:
  /// **'Execution failed'**
  String get voiceCommandExecutionFailed;

  /// No description provided for @voiceListening.
  ///
  /// In en, this message translates to:
  /// **'Listening...'**
  String get voiceListening;

  /// No description provided for @voiceNotListening.
  ///
  /// In en, this message translates to:
  /// **'Not Listening'**
  String get voiceNotListening;

  /// No description provided for @voiceStopListening.
  ///
  /// In en, this message translates to:
  /// **'Stop Listening'**
  String get voiceStopListening;

  /// No description provided for @voiceStartListening.
  ///
  /// In en, this message translates to:
  /// **'Start Listening'**
  String get voiceStartListening;

  /// No description provided for @webviewInitFailed.
  ///
  /// In en, this message translates to:
  /// **'WebView initialization failed'**
  String get webviewInitFailed;

  /// No description provided for @webviewWindowsRequiresWebview2.
  ///
  /// In en, this message translates to:
  /// **'Windows platform requires WebView2 runtime support.'**
  String get webviewWindowsRequiresWebview2;

  /// No description provided for @webviewInstallWebview2Step1.
  ///
  /// In en, this message translates to:
  /// **'1. Ensure Microsoft Edge WebView2 runtime is installed'**
  String get webviewInstallWebview2Step1;

  /// No description provided for @webviewInstallWebview2Step2.
  ///
  /// In en, this message translates to:
  /// **'2. Run: flutter pub get'**
  String get webviewInstallWebview2Step2;

  /// No description provided for @webviewInstallWebview2Step3.
  ///
  /// In en, this message translates to:
  /// **'3. Rebuild and launch the app'**
  String get webviewInstallWebview2Step3;

  /// No description provided for @setupFailedCheckConnection.
  ///
  /// In en, this message translates to:
  /// **'Setup failed, please check connection'**
  String get setupFailedCheckConnection;

  /// No description provided for @firmwareUpgradeComplete.
  ///
  /// In en, this message translates to:
  /// **'Firmware upgrade complete!'**
  String get firmwareUpgradeComplete;

  /// No description provided for @deviceWillAutoReboot.
  ///
  /// In en, this message translates to:
  /// **'Device will automatically reboot'**
  String get deviceWillAutoReboot;

  /// No description provided for @gpsStatus.
  ///
  /// In en, this message translates to:
  /// **'GPS Status'**
  String get gpsStatus;

  /// No description provided for @satellitesUnit.
  ///
  /// In en, this message translates to:
  /// **'satellites'**
  String get satellitesUnit;

  /// No description provided for @loadingBinFile.
  ///
  /// In en, this message translates to:
  /// **'Load BIN File'**
  String get loadingBinFile;

  /// No description provided for @loadingBinFileProgress.
  ///
  /// In en, this message translates to:
  /// **'Loading...'**
  String get loadingBinFileProgress;

  /// No description provided for @binFileLoadSuccess.
  ///
  /// In en, this message translates to:
  /// **'BIN file loaded successfully'**
  String get binFileLoadSuccess;

  /// No description provided for @demDataDownloadComplete.
  ///
  /// In en, this message translates to:
  /// **'DEM data download complete'**
  String get demDataDownloadComplete;

  /// No description provided for @demTerrainDataManagement.
  ///
  /// In en, this message translates to:
  /// **'DEM Terrain Data Management'**
  String get demTerrainDataManagement;

  /// No description provided for @terrainDataManagement.
  ///
  /// In en, this message translates to:
  /// **'Terrain Data Management'**
  String get terrainDataManagement;

  /// No description provided for @demTerrainTab.
  ///
  /// In en, this message translates to:
  /// **'DEM (3D replay)'**
  String get demTerrainTab;

  /// No description provided for @srtmTerrainTab.
  ///
  /// In en, this message translates to:
  /// **'SRTM (FC terrain)'**
  String get srtmTerrainTab;

  /// No description provided for @terrainLoadProgress.
  ///
  /// In en, this message translates to:
  /// **'Terrain load progress'**
  String get terrainLoadProgress;

  /// No description provided for @terrainLoadComplete.
  ///
  /// In en, this message translates to:
  /// **'Complete'**
  String get terrainLoadComplete;

  /// No description provided for @terrainLoadFailed.
  ///
  /// In en, this message translates to:
  /// **'Terrain load failed'**
  String get terrainLoadFailed;

  /// No description provided for @srtmPrefetchChina.
  ///
  /// In en, this message translates to:
  /// **'Prefetch China region'**
  String get srtmPrefetchChina;

  /// No description provided for @srtmPrefetchChinaTitle.
  ///
  /// In en, this message translates to:
  /// **'Prefetch SRTM tiles'**
  String get srtmPrefetchChinaTitle;

  /// No description provided for @srtmPrefetchChinaMessage.
  ///
  /// In en, this message translates to:
  /// **'Download SRTM3 elevation tiles needed for mainland China (about one 1°×1° tile per degree). Used for the MAVLink terrain protocol. Large download; use Wi-Fi if possible. Continue?'**
  String get srtmPrefetchChinaMessage;

  /// No description provided for @srtmDownloading.
  ///
  /// In en, this message translates to:
  /// **'Downloading SRTM tiles…'**
  String get srtmDownloading;

  /// No description provided for @srtmDownloadComplete.
  ///
  /// In en, this message translates to:
  /// **'SRTM tiles downloaded'**
  String get srtmDownloadComplete;

  /// No description provided for @srtmNoTilesCached.
  ///
  /// In en, this message translates to:
  /// **'No SRTM tiles cached'**
  String get srtmNoTilesCached;

  /// No description provided for @srtmConfirmClearCache.
  ///
  /// In en, this message translates to:
  /// **'Clear all cached SRTM tiles?'**
  String get srtmConfirmClearCache;

  /// No description provided for @srtmCacheSummary.
  ///
  /// In en, this message translates to:
  /// **'{count} tiles cached, {sizeMb} MB total'**
  String srtmCacheSummary(int count, String sizeMb);

  /// No description provided for @daysAgoUsed.
  ///
  /// In en, this message translates to:
  /// **'Used {days} days ago'**
  String daysAgoUsed(int days);

  /// No description provided for @urlFormatIncorrect.
  ///
  /// In en, this message translates to:
  /// **'URL format is incorrect, please start with http:// or https://'**
  String get urlFormatIncorrect;

  /// No description provided for @aiAssistant.
  ///
  /// In en, this message translates to:
  /// **'AI Assistant'**
  String get aiAssistant;

  /// No description provided for @aiTutorial.
  ///
  /// In en, this message translates to:
  /// **'AI Tuning Tutorial'**
  String get aiTutorial;

  /// No description provided for @aiTuning.
  ///
  /// In en, this message translates to:
  /// **'AI Tuning'**
  String get aiTuning;

  /// No description provided for @openInSystemBrowser.
  ///
  /// In en, this message translates to:
  /// **'Open in System Browser'**
  String get openInSystemBrowser;

  /// No description provided for @inputYourQuestion.
  ///
  /// In en, this message translates to:
  /// **'Enter your question...'**
  String get inputYourQuestion;

  /// No description provided for @send.
  ///
  /// In en, this message translates to:
  /// **'Send'**
  String get send;

  /// No description provided for @view3d.
  ///
  /// In en, this message translates to:
  /// **'3D View'**
  String get view3d;

  /// No description provided for @channelConfigNotImplemented.
  ///
  /// In en, this message translates to:
  /// **'Channel configuration for {modelName} is not yet implemented'**
  String channelConfigNotImplemented(String modelName);

  /// No description provided for @quad4Plus1Tail.
  ///
  /// In en, this message translates to:
  /// **'4+1 VTOL (Tail)'**
  String get quad4Plus1Tail;

  /// No description provided for @quad4Plus2Tilt.
  ///
  /// In en, this message translates to:
  /// **'4+2 Tilt (Tail)'**
  String get quad4Plus2Tilt;

  /// No description provided for @apiKeyValidationSuccess.
  ///
  /// In en, this message translates to:
  /// **'API Key validation successful!'**
  String get apiKeyValidationSuccess;

  /// No description provided for @apiKeyValidationFailed.
  ///
  /// In en, this message translates to:
  /// **'API Key validation failed, please check if it is correct'**
  String get apiKeyValidationFailed;

  /// No description provided for @apiKeyValidationError.
  ///
  /// In en, this message translates to:
  /// **'Validation error: {error}'**
  String apiKeyValidationError(String error);

  /// No description provided for @apiKeySaved.
  ///
  /// In en, this message translates to:
  /// **'API Key saved'**
  String get apiKeySaved;

  /// No description provided for @apiKeyCleared.
  ///
  /// In en, this message translates to:
  /// **'API Key cleared'**
  String get apiKeyCleared;

  /// No description provided for @confirmClearApiKeyMessage.
  ///
  /// In en, this message translates to:
  /// **'Are you sure you want to clear the API Key? AI features will be unavailable after clearing.'**
  String get confirmClearApiKeyMessage;

  /// No description provided for @featureSwitches.
  ///
  /// In en, this message translates to:
  /// **'Feature Switches'**
  String get featureSwitches;

  /// No description provided for @enableAIFeature.
  ///
  /// In en, this message translates to:
  /// **'Enable AI Feature'**
  String get enableAIFeature;

  /// No description provided for @enableAIFeatureDescription.
  ///
  /// In en, this message translates to:
  /// **'When enabled, AI assistant floating button and related features will be displayed'**
  String get enableAIFeatureDescription;

  /// No description provided for @aiParameterValidation.
  ///
  /// In en, this message translates to:
  /// **'AI Parameter Validation'**
  String get aiParameterValidation;

  /// No description provided for @aiParameterValidationDescription.
  ///
  /// In en, this message translates to:
  /// **'When enabled, parameter detection will use AI for deep analysis'**
  String get aiParameterValidationDescription;

  /// No description provided for @aiParameterValidationNotSupported.
  ///
  /// In en, this message translates to:
  /// **'This page does not support AI parameter validation'**
  String get aiParameterValidationNotSupported;

  /// No description provided for @aiSmartQA.
  ///
  /// In en, this message translates to:
  /// **'AI Smart Q&A'**
  String get aiSmartQA;

  /// No description provided for @aiSmartQADescription.
  ///
  /// In en, this message translates to:
  /// **'When enabled, smart Q&A will use AI to enhance answers'**
  String get aiSmartQADescription;

  /// No description provided for @aiReplySpeech.
  ///
  /// In en, this message translates to:
  /// **'Speak AI replies'**
  String get aiReplySpeech;

  /// No description provided for @aiReplySpeechDescription.
  ///
  /// In en, this message translates to:
  /// **'After each AI answer, read it aloud with text-to-speech. Requires voice broadcast enabled and device TTS support.'**
  String get aiReplySpeechDescription;

  /// No description provided for @aiVoiceInput.
  ///
  /// In en, this message translates to:
  /// **'Voice input'**
  String get aiVoiceInput;

  /// No description provided for @aiVoiceInputStop.
  ///
  /// In en, this message translates to:
  /// **'Stop listening'**
  String get aiVoiceInputStop;

  /// No description provided for @aiVoiceInputUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Voice input is not available on this platform'**
  String get aiVoiceInputUnavailable;

  /// No description provided for @aiVoiceInputInitFailed.
  ///
  /// In en, this message translates to:
  /// **'Speech recognition unavailable. Check microphone and permissions.'**
  String get aiVoiceInputInitFailed;

  /// No description provided for @aiRequiresLogin.
  ///
  /// In en, this message translates to:
  /// **'Please sign in'**
  String get aiRequiresLogin;

  /// No description provided for @aiRequiresLoginDescription.
  ///
  /// In en, this message translates to:
  /// **'After signing in, you can enable and use AI Q&A, parameter validation, tuning suggestions, and more.'**
  String get aiRequiresLoginDescription;

  /// No description provided for @aiRequiresLoginToUse.
  ///
  /// In en, this message translates to:
  /// **'Please sign in to use AI features.'**
  String get aiRequiresLoginToUse;

  /// No description provided for @knowledgeBaseSupportedContent.
  ///
  /// In en, this message translates to:
  /// **'Supported content:\n• Auto-fetch content from web URLs\n• Add from local Markdown/Text files\n• Manually add custom content'**
  String get knowledgeBaseSupportedContent;

  /// No description provided for @deepSeekProvidesPowerfulAI.
  ///
  /// In en, this message translates to:
  /// **'DeepSeek provides powerful AI capabilities:'**
  String get deepSeekProvidesPowerfulAI;

  /// No description provided for @enhancedParameterValidation.
  ///
  /// In en, this message translates to:
  /// **'Enhanced parameter validation with more accurate suggestions'**
  String get enhancedParameterValidation;

  /// No description provided for @smartQA.
  ///
  /// In en, this message translates to:
  /// **'Smart Q&A to answer flight controller related questions'**
  String get smartQA;

  /// No description provided for @sufficientFreeQuota.
  ///
  /// In en, this message translates to:
  /// **'Sufficient free quota, suitable for daily use'**
  String get sufficientFreeQuota;

  /// No description provided for @apiKeyConfiguration.
  ///
  /// In en, this message translates to:
  /// **'API Key Configuration'**
  String get apiKeyConfiguration;

  /// No description provided for @configured.
  ///
  /// In en, this message translates to:
  /// **'Configured'**
  String get configured;

  /// No description provided for @notConfigured.
  ///
  /// In en, this message translates to:
  /// **'Not Configured'**
  String get notConfigured;

  /// No description provided for @pleaseEnterDeepSeekApiKey.
  ///
  /// In en, this message translates to:
  /// **'Please enter DeepSeek API Key'**
  String get pleaseEnterDeepSeekApiKey;

  /// No description provided for @knowledgeBaseImportProgress.
  ///
  /// In en, this message translates to:
  /// **'Knowledge Base Import Progress'**
  String get knowledgeBaseImportProgress;

  /// No description provided for @importing.
  ///
  /// In en, this message translates to:
  /// **'Importing...'**
  String get importing;

  /// No description provided for @instructions.
  ///
  /// In en, this message translates to:
  /// **'Instructions'**
  String get instructions;

  /// No description provided for @instructionStep1.
  ///
  /// In en, this message translates to:
  /// **'Visit DeepSeek platform to register an account'**
  String get instructionStep1;

  /// No description provided for @instructionStep2.
  ///
  /// In en, this message translates to:
  /// **'Create API Key on API Keys page'**
  String get instructionStep2;

  /// No description provided for @instructionStep3.
  ///
  /// In en, this message translates to:
  /// **'Copy API Key and paste it into the input field above'**
  String get instructionStep3;

  /// No description provided for @instructionStep4.
  ///
  /// In en, this message translates to:
  /// **'Click \"Test Connection\" to validate API Key'**
  String get instructionStep4;

  /// No description provided for @instructionStep5.
  ///
  /// In en, this message translates to:
  /// **'Click \"Save\" after successful validation'**
  String get instructionStep5;

  /// No description provided for @apiKeySecurityNotice.
  ///
  /// In en, this message translates to:
  /// **'API Key will be securely stored locally on the device and will not be uploaded to the server. Please keep your API Key safe and do not share it with others.'**
  String get apiKeySecurityNotice;

  /// No description provided for @apiProvider.
  ///
  /// In en, this message translates to:
  /// **'API Provider'**
  String get apiProvider;

  /// No description provided for @apiProviderSwitchedTo.
  ///
  /// In en, this message translates to:
  /// **'API provider switched to: {name}'**
  String apiProviderSwitchedTo(String name);

  /// No description provided for @takeoffSettings.
  ///
  /// In en, this message translates to:
  /// **'Takeoff Settings'**
  String get takeoffSettings;

  /// No description provided for @landingSettings.
  ///
  /// In en, this message translates to:
  /// **'Landing Settings'**
  String get landingSettings;

  /// No description provided for @otherSettings.
  ///
  /// In en, this message translates to:
  /// **'Other Settings'**
  String get otherSettings;

  /// No description provided for @tiltSettings.
  ///
  /// In en, this message translates to:
  /// **'Tilt Settings'**
  String get tiltSettings;

  /// No description provided for @transitionSettings.
  ///
  /// In en, this message translates to:
  /// **'Transition Settings'**
  String get transitionSettings;

  /// No description provided for @assistSettings.
  ///
  /// In en, this message translates to:
  /// **'Assist Settings'**
  String get assistSettings;

  /// No description provided for @motorSettings.
  ///
  /// In en, this message translates to:
  /// **'Motor Settings'**
  String get motorSettings;

  /// No description provided for @rateLimitSettings.
  ///
  /// In en, this message translates to:
  /// **'Rate Limits'**
  String get rateLimitSettings;

  /// No description provided for @speedAndAngleSettings.
  ///
  /// In en, this message translates to:
  /// **'Speed and Angle Settings'**
  String get speedAndAngleSettings;

  /// No description provided for @loiterSettings.
  ///
  /// In en, this message translates to:
  /// **'Loiter Settings'**
  String get loiterSettings;

  /// No description provided for @verticalSpeedSettings.
  ///
  /// In en, this message translates to:
  /// **'Vertical Speed Settings'**
  String get verticalSpeedSettings;

  /// No description provided for @waypointNavigationSettings.
  ///
  /// In en, this message translates to:
  /// **'Waypoint Navigation Settings'**
  String get waypointNavigationSettings;

  /// No description provided for @copterPilotModeSettings.
  ///
  /// In en, this message translates to:
  /// **'Pilot mode speeds'**
  String get copterPilotModeSettings;

  /// No description provided for @copterPilotSpeedHorizontal.
  ///
  /// In en, this message translates to:
  /// **'Max horizontal speed (pilot)'**
  String get copterPilotSpeedHorizontal;

  /// No description provided for @copterPilotSpeedHorizontalDescription.
  ///
  /// In en, this message translates to:
  /// **'PILOT_SPEED: maximum horizontal speed in Stabilize/AltHold/Loiter pilot input (cm/s, ArduCopter).'**
  String get copterPilotSpeedHorizontalDescription;

  /// No description provided for @copterPilotClimbSpeed.
  ///
  /// In en, this message translates to:
  /// **'Max climb speed (pilot)'**
  String get copterPilotClimbSpeed;

  /// No description provided for @copterPilotClimbSpeedDescription.
  ///
  /// In en, this message translates to:
  /// **'PILOT_SPEED_UP: maximum climb rate from pilot stick (cm/s).'**
  String get copterPilotClimbSpeedDescription;

  /// No description provided for @copterPilotDescentSpeed.
  ///
  /// In en, this message translates to:
  /// **'Max descent speed (pilot)'**
  String get copterPilotDescentSpeed;

  /// No description provided for @copterPilotDescentSpeedDescription.
  ///
  /// In en, this message translates to:
  /// **'PILOT_SPEED_DN: maximum descent rate from pilot stick (cm/s).'**
  String get copterPilotDescentSpeedDescription;

  /// No description provided for @copterPilotAccelVertical.
  ///
  /// In en, this message translates to:
  /// **'Max vertical acceleration (pilot)'**
  String get copterPilotAccelVertical;

  /// No description provided for @copterPilotAccelVerticalDescription.
  ///
  /// In en, this message translates to:
  /// **'PILOT_ACCEL_Z: maximum vertical acceleration from pilot stick (cm/s²).'**
  String get copterPilotAccelVerticalDescription;

  /// No description provided for @copterRtlReturnSpeed.
  ///
  /// In en, this message translates to:
  /// **'RTL return speed'**
  String get copterRtlReturnSpeed;

  /// No description provided for @copterRtlReturnSpeedDescription.
  ///
  /// In en, this message translates to:
  /// **'RTL_SPEED: horizontal speed when RTL is active (cm/s). 0 means use WPNAV speed.'**
  String get copterRtlReturnSpeedDescription;

  /// No description provided for @copterLandSettings.
  ///
  /// In en, this message translates to:
  /// **'Landing settings'**
  String get copterLandSettings;

  /// No description provided for @copterLandSpeed.
  ///
  /// In en, this message translates to:
  /// **'Land speed'**
  String get copterLandSpeed;

  /// No description provided for @copterLandSpeedDescription.
  ///
  /// In en, this message translates to:
  /// **'Final-stage vertical descent speed in LAND/RTL (LAND_SPD_MS in m/s; legacy LAND_SPEED in cm/s)'**
  String get copterLandSpeedDescription;

  /// No description provided for @copterLandSpeedHigh.
  ///
  /// In en, this message translates to:
  /// **'Land speed (high phase)'**
  String get copterLandSpeedHigh;

  /// No description provided for @copterLandSpeedHighDescription.
  ///
  /// In en, this message translates to:
  /// **'First-stage descent speed; 0 uses waypoint descent speed (WPNAV_SPEED_DN)'**
  String get copterLandSpeedHighDescription;

  /// No description provided for @copterAcroRateSettings.
  ///
  /// In en, this message translates to:
  /// **'Acro rate limits'**
  String get copterAcroRateSettings;

  /// No description provided for @copterAcroRollRate.
  ///
  /// In en, this message translates to:
  /// **'Acro max roll rate'**
  String get copterAcroRollRate;

  /// No description provided for @copterAcroRollRateDescription.
  ///
  /// In en, this message translates to:
  /// **'MC_ACRO_R_RATE: maximum roll rate in Acro mode (deg/s).'**
  String get copterAcroRollRateDescription;

  /// No description provided for @copterAcroPitchRate.
  ///
  /// In en, this message translates to:
  /// **'Acro max pitch rate'**
  String get copterAcroPitchRate;

  /// No description provided for @copterAcroPitchRateDescription.
  ///
  /// In en, this message translates to:
  /// **'MC_ACRO_P_RATE: maximum pitch rate in Acro mode (deg/s).'**
  String get copterAcroPitchRateDescription;

  /// No description provided for @copterAcroYawRate.
  ///
  /// In en, this message translates to:
  /// **'Acro max yaw rate'**
  String get copterAcroYawRate;

  /// No description provided for @copterAcroYawRateDescription.
  ///
  /// In en, this message translates to:
  /// **'MC_ACRO_Y_RATE: maximum yaw rate in Acro mode (deg/s).'**
  String get copterAcroYawRateDescription;

  /// No description provided for @inavTabSetup.
  ///
  /// In en, this message translates to:
  /// **'Status'**
  String get inavTabSetup;

  /// No description provided for @inavTabCalibration.
  ///
  /// In en, this message translates to:
  /// **'Calibration'**
  String get inavTabCalibration;

  /// No description provided for @inavTabMixer.
  ///
  /// In en, this message translates to:
  /// **'Mixer'**
  String get inavTabMixer;

  /// No description provided for @inavTabOutputs.
  ///
  /// In en, this message translates to:
  /// **'Outputs'**
  String get inavTabOutputs;

  /// No description provided for @inavTabPorts.
  ///
  /// In en, this message translates to:
  /// **'Ports'**
  String get inavTabPorts;

  /// No description provided for @inavTabConfiguration.
  ///
  /// In en, this message translates to:
  /// **'Configuration'**
  String get inavTabConfiguration;

  /// No description provided for @inavTabFailsafe.
  ///
  /// In en, this message translates to:
  /// **'Failsafe'**
  String get inavTabFailsafe;

  /// No description provided for @inavTabPidTuning.
  ///
  /// In en, this message translates to:
  /// **'Tuning'**
  String get inavTabPidTuning;

  /// No description provided for @inavTabAdvancedTuning.
  ///
  /// In en, this message translates to:
  /// **'Advanced Tuning'**
  String get inavTabAdvancedTuning;

  /// No description provided for @inavTabProgramming.
  ///
  /// In en, this message translates to:
  /// **'Programming'**
  String get inavTabProgramming;

  /// No description provided for @inavTabReceiver.
  ///
  /// In en, this message translates to:
  /// **'Receiver'**
  String get inavTabReceiver;

  /// No description provided for @inavTabModes.
  ///
  /// In en, this message translates to:
  /// **'Modes'**
  String get inavTabModes;

  /// No description provided for @inavTabAdjustments.
  ///
  /// In en, this message translates to:
  /// **'Adjustments'**
  String get inavTabAdjustments;

  /// No description provided for @inavTabGps.
  ///
  /// In en, this message translates to:
  /// **'GPS'**
  String get inavTabGps;

  /// No description provided for @inavTabMagnetometer.
  ///
  /// In en, this message translates to:
  /// **'Magnetometer'**
  String get inavTabMagnetometer;

  /// No description provided for @inavMagHelp.
  ///
  /// In en, this message translates to:
  /// **'Board alignment and compass calibration. Heading/Pitch/Roll values according to saved settings. North=0, East=90, South=180, West=270. Rotate the craft slowly on all axes when calibrating.'**
  String get inavMagHelp;

  /// No description provided for @inavMagCalibrate.
  ///
  /// In en, this message translates to:
  /// **'Calibrate compass'**
  String get inavMagCalibrate;

  /// No description provided for @inavMagBoardAlignment.
  ///
  /// In en, this message translates to:
  /// **'Board alignment (align_board_*)'**
  String get inavMagBoardAlignment;

  /// No description provided for @inavMagBoardInfo.
  ///
  /// In en, this message translates to:
  /// **'Board sensor orientation: align_board_roll, align_board_pitch, align_board_yaw.'**
  String get inavMagBoardInfo;

  /// No description provided for @inavMagRoll.
  ///
  /// In en, this message translates to:
  /// **'Roll'**
  String get inavMagRoll;

  /// No description provided for @inavMagPitch.
  ///
  /// In en, this message translates to:
  /// **'Pitch'**
  String get inavMagPitch;

  /// No description provided for @inavMagYaw.
  ///
  /// In en, this message translates to:
  /// **'Yaw'**
  String get inavMagYaw;

  /// No description provided for @inavTabMissionControl.
  ///
  /// In en, this message translates to:
  /// **'Mission Control'**
  String get inavTabMissionControl;

  /// No description provided for @inavTabOsd.
  ///
  /// In en, this message translates to:
  /// **'OSD'**
  String get inavTabOsd;

  /// No description provided for @inavTabLedStrip.
  ///
  /// In en, this message translates to:
  /// **'LED Strip'**
  String get inavTabLedStrip;

  /// No description provided for @inavTabSensors.
  ///
  /// In en, this message translates to:
  /// **'Sensors'**
  String get inavTabSensors;

  /// No description provided for @inavTabLogging.
  ///
  /// In en, this message translates to:
  /// **'Tethered Logging'**
  String get inavTabLogging;

  /// No description provided for @inavLoggingNote.
  ///
  /// In en, this message translates to:
  /// **'Data will be logged in this tab <span style=\"color: red\">only</span>, leaving the tab will <span style=\"color: red\">cancel</span> logging and application will return to its normal <strong>\"configurator\"</strong> state.<br /> You are free to select the global update period, data will be written into the log file every <strong>1</strong> second for performance reasons.'**
  String get inavLoggingNote;

  /// No description provided for @inavLoggingSamplesSaved.
  ///
  /// In en, this message translates to:
  /// **'Samples Saved:'**
  String get inavLoggingSamplesSaved;

  /// No description provided for @inavLoggingLogSize.
  ///
  /// In en, this message translates to:
  /// **'Log Size:'**
  String get inavLoggingLogSize;

  /// No description provided for @inavLoggingSpeed.
  ///
  /// In en, this message translates to:
  /// **'Sample interval'**
  String get inavLoggingSpeed;

  /// No description provided for @inavLoggingStart.
  ///
  /// In en, this message translates to:
  /// **'Start Logging'**
  String get inavLoggingStart;

  /// No description provided for @inavLoggingStop.
  ///
  /// In en, this message translates to:
  /// **'Stop Logging'**
  String get inavLoggingStop;

  /// No description provided for @inavLoggingButtonLogFile.
  ///
  /// In en, this message translates to:
  /// **'Select Log File'**
  String get inavLoggingButtonLogFile;

  /// No description provided for @inavLoggingErrorOneProperty.
  ///
  /// In en, this message translates to:
  /// **'Please select at least one property to log'**
  String get inavLoggingErrorOneProperty;

  /// No description provided for @inavLoggingErrorLogFile.
  ///
  /// In en, this message translates to:
  /// **'Please select log file'**
  String get inavLoggingErrorLogFile;

  /// No description provided for @inavLoggingErrorNotConnected.
  ///
  /// In en, this message translates to:
  /// **'You need to <strong>connect</strong> first'**
  String get inavLoggingErrorNotConnected;

  /// No description provided for @inavTabOnboardLogging.
  ///
  /// In en, this message translates to:
  /// **'Blackbox'**
  String get inavTabOnboardLogging;

  /// No description provided for @inavTabCli.
  ///
  /// In en, this message translates to:
  /// **'CLI'**
  String get inavTabCli;

  /// No description provided for @inavRefresh.
  ///
  /// In en, this message translates to:
  /// **'Refresh'**
  String get inavRefresh;

  /// No description provided for @inavSave.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get inavSave;

  /// No description provided for @inavSaving.
  ///
  /// In en, this message translates to:
  /// **'Saving…'**
  String get inavSaving;

  /// No description provided for @inavReadOnly.
  ///
  /// In en, this message translates to:
  /// **'Read only'**
  String get inavReadOnly;

  /// No description provided for @inavCapabilities.
  ///
  /// In en, this message translates to:
  /// **'Capabilities'**
  String get inavCapabilities;

  /// No description provided for @inavConfiguratorVersion.
  ///
  /// In en, this message translates to:
  /// **'Configurator version'**
  String get inavConfiguratorVersion;

  /// No description provided for @inavFcFirmwareVersion.
  ///
  /// In en, this message translates to:
  /// **'FC firmware version'**
  String get inavFcFirmwareVersion;

  /// No description provided for @inavSensorStatusGyro.
  ///
  /// In en, this message translates to:
  /// **'Gyroscope'**
  String get inavSensorStatusGyro;

  /// No description provided for @inavSensorStatusGyroShort.
  ///
  /// In en, this message translates to:
  /// **'Gyro'**
  String get inavSensorStatusGyroShort;

  /// No description provided for @inavSensorStatusAccel.
  ///
  /// In en, this message translates to:
  /// **'Accelerometer'**
  String get inavSensorStatusAccel;

  /// No description provided for @inavSensorStatusAccelShort.
  ///
  /// In en, this message translates to:
  /// **'Accel'**
  String get inavSensorStatusAccelShort;

  /// No description provided for @inavSensorStatusBaro.
  ///
  /// In en, this message translates to:
  /// **'Barometer'**
  String get inavSensorStatusBaro;

  /// No description provided for @inavSensorStatusBaroShort.
  ///
  /// In en, this message translates to:
  /// **'Baro'**
  String get inavSensorStatusBaroShort;

  /// No description provided for @inavSensorStatusMag.
  ///
  /// In en, this message translates to:
  /// **'Magnetometer'**
  String get inavSensorStatusMag;

  /// No description provided for @inavSensorStatusMagShort.
  ///
  /// In en, this message translates to:
  /// **'Mag'**
  String get inavSensorStatusMagShort;

  /// No description provided for @inavSensorStatusGps.
  ///
  /// In en, this message translates to:
  /// **'GPS'**
  String get inavSensorStatusGps;

  /// No description provided for @inavSensorStatusGpsShort.
  ///
  /// In en, this message translates to:
  /// **'GPS'**
  String get inavSensorStatusGpsShort;

  /// No description provided for @inavSensorStatusSonar.
  ///
  /// In en, this message translates to:
  /// **'Sonar / Range finder'**
  String get inavSensorStatusSonar;

  /// No description provided for @inavSensorStatusSonarShort.
  ///
  /// In en, this message translates to:
  /// **'Sonar'**
  String get inavSensorStatusSonarShort;

  /// No description provided for @inavSensorAirspeed.
  ///
  /// In en, this message translates to:
  /// **'Airspeed'**
  String get inavSensorAirspeed;

  /// No description provided for @inavSensorAirspeedShort.
  ///
  /// In en, this message translates to:
  /// **'Speed'**
  String get inavSensorAirspeedShort;

  /// No description provided for @inavSensorOpticalFlow.
  ///
  /// In en, this message translates to:
  /// **'Optical flow'**
  String get inavSensorOpticalFlow;

  /// No description provided for @inavSensorOpticalFlowShort.
  ///
  /// In en, this message translates to:
  /// **'Flow'**
  String get inavSensorOpticalFlowShort;

  /// No description provided for @inavSensorDataFlashNotFound.
  ///
  /// In en, this message translates to:
  /// **'No dataflash chip found'**
  String get inavSensorDataFlashNotFound;

  /// No description provided for @inavSensorDataFlashFreeSpace.
  ///
  /// In en, this message translates to:
  /// **'Dataflash: free '**
  String get inavSensorDataFlashFreeSpace;

  /// No description provided for @inavGpsStatus.
  ///
  /// In en, this message translates to:
  /// **'GPS status'**
  String get inavGpsStatus;

  /// No description provided for @inavSensorsTitle.
  ///
  /// In en, this message translates to:
  /// **'Sensors'**
  String get inavSensorsTitle;

  /// No description provided for @inavBlackboxTitle.
  ///
  /// In en, this message translates to:
  /// **'Blackbox'**
  String get inavBlackboxTitle;

  /// No description provided for @inavPortsTitle.
  ///
  /// In en, this message translates to:
  /// **'Ports'**
  String get inavPortsTitle;

  /// No description provided for @inavFailsafeTitle.
  ///
  /// In en, this message translates to:
  /// **'Failsafe'**
  String get inavFailsafeTitle;

  /// No description provided for @inavOsdTitle.
  ///
  /// In en, this message translates to:
  /// **'OSD'**
  String get inavOsdTitle;

  /// No description provided for @inavAdjustmentsTitle.
  ///
  /// In en, this message translates to:
  /// **'Adjustments'**
  String get inavAdjustmentsTitle;

  /// No description provided for @inavAdjustmentsNoDataHint.
  ///
  /// In en, this message translates to:
  /// **'No adjustment data. Check connection or refresh.'**
  String get inavAdjustmentsNoDataHint;

  /// No description provided for @inavProgrammingPlaceholder.
  ///
  /// In en, this message translates to:
  /// **'INAV Programming: JavaScript script editing and upload not implemented yet.'**
  String get inavProgrammingPlaceholder;

  /// No description provided for @inavTabSearch.
  ///
  /// In en, this message translates to:
  /// **'Search'**
  String get inavTabSearch;

  /// No description provided for @inavSearchHint.
  ///
  /// In en, this message translates to:
  /// **'Search settings...'**
  String get inavSearchHint;

  /// No description provided for @inavSearchNoResults.
  ///
  /// In en, this message translates to:
  /// **'No matching settings found'**
  String get inavSearchNoResults;

  /// No description provided for @inavProgrammingLogicConditions.
  ///
  /// In en, this message translates to:
  /// **'Logic Conditions'**
  String get inavProgrammingLogicConditions;

  /// No description provided for @inavProgrammingPidControllers.
  ///
  /// In en, this message translates to:
  /// **'PID Controllers'**
  String get inavProgrammingPidControllers;

  /// No description provided for @inavNoLogicConditions.
  ///
  /// In en, this message translates to:
  /// **'No logic conditions'**
  String get inavNoLogicConditions;

  /// No description provided for @inavNoProgrammablePids.
  ///
  /// In en, this message translates to:
  /// **'No programmable PIDs'**
  String get inavNoProgrammablePids;

  /// No description provided for @inavLogicId.
  ///
  /// In en, this message translates to:
  /// **'#'**
  String get inavLogicId;

  /// No description provided for @inavLogicEnabled.
  ///
  /// In en, this message translates to:
  /// **'Enabled'**
  String get inavLogicEnabled;

  /// No description provided for @inavLogicOp.
  ///
  /// In en, this message translates to:
  /// **'Op'**
  String get inavLogicOp;

  /// No description provided for @inavLogicAType.
  ///
  /// In en, this message translates to:
  /// **'AType'**
  String get inavLogicAType;

  /// No description provided for @inavLogicAVal.
  ///
  /// In en, this message translates to:
  /// **'AVal'**
  String get inavLogicAVal;

  /// No description provided for @inavLogicBType.
  ///
  /// In en, this message translates to:
  /// **'BType'**
  String get inavLogicBType;

  /// No description provided for @inavLogicBVal.
  ///
  /// In en, this message translates to:
  /// **'BVal'**
  String get inavLogicBVal;

  /// No description provided for @inavLogicActivator.
  ///
  /// In en, this message translates to:
  /// **'Activator'**
  String get inavLogicActivator;

  /// No description provided for @inavLogicFlags.
  ///
  /// In en, this message translates to:
  /// **'Flags'**
  String get inavLogicFlags;

  /// No description provided for @inavPidId.
  ///
  /// In en, this message translates to:
  /// **'#'**
  String get inavPidId;

  /// No description provided for @inavPidEnabled.
  ///
  /// In en, this message translates to:
  /// **'Enabled'**
  String get inavPidEnabled;

  /// No description provided for @inavPidSetpoint.
  ///
  /// In en, this message translates to:
  /// **'Setpoint'**
  String get inavPidSetpoint;

  /// No description provided for @inavPidMeasurement.
  ///
  /// In en, this message translates to:
  /// **'Measurement'**
  String get inavPidMeasurement;

  /// No description provided for @inavPidP.
  ///
  /// In en, this message translates to:
  /// **'P'**
  String get inavPidP;

  /// No description provided for @inavPidI.
  ///
  /// In en, this message translates to:
  /// **'I'**
  String get inavPidI;

  /// No description provided for @inavPidD.
  ///
  /// In en, this message translates to:
  /// **'D'**
  String get inavPidD;

  /// No description provided for @inavPidFF.
  ///
  /// In en, this message translates to:
  /// **'FF'**
  String get inavPidFF;

  /// No description provided for @inavPidOutput.
  ///
  /// In en, this message translates to:
  /// **'Output'**
  String get inavPidOutput;

  /// No description provided for @inavPidTabMain.
  ///
  /// In en, this message translates to:
  /// **'Main PID Gain'**
  String get inavPidTabMain;

  /// No description provided for @inavPidTabOther.
  ///
  /// In en, this message translates to:
  /// **'Additional PID Gain'**
  String get inavPidTabOther;

  /// No description provided for @inavPidTabRates.
  ///
  /// In en, this message translates to:
  /// **'Rates & Expo'**
  String get inavPidTabRates;

  /// No description provided for @inavPidTabFilters.
  ///
  /// In en, this message translates to:
  /// **'Filters'**
  String get inavPidTabFilters;

  /// No description provided for @inavPidTabMechanics.
  ///
  /// In en, this message translates to:
  /// **'Mechanics'**
  String get inavPidTabMechanics;

  /// No description provided for @inavPidSelectDefaults.
  ///
  /// In en, this message translates to:
  /// **'Select defaults'**
  String get inavPidSelectDefaults;

  /// No description provided for @inavPidResetController.
  ///
  /// In en, this message translates to:
  /// **'Reset PID'**
  String get inavPidResetController;

  /// No description provided for @inavPidAxisRoll.
  ///
  /// In en, this message translates to:
  /// **'Roll'**
  String get inavPidAxisRoll;

  /// No description provided for @inavPidAxisPitch.
  ///
  /// In en, this message translates to:
  /// **'Pitch'**
  String get inavPidAxisPitch;

  /// No description provided for @inavPidAxisYaw.
  ///
  /// In en, this message translates to:
  /// **'Yaw'**
  String get inavPidAxisYaw;

  /// No description provided for @inavPidProportional.
  ///
  /// In en, this message translates to:
  /// **'Proportional (P)'**
  String get inavPidProportional;

  /// No description provided for @inavPidIntegral.
  ///
  /// In en, this message translates to:
  /// **'Integral (I)'**
  String get inavPidIntegral;

  /// No description provided for @inavPidDerivative.
  ///
  /// In en, this message translates to:
  /// **'Derivative (D)'**
  String get inavPidDerivative;

  /// No description provided for @inavPidFeedForward.
  ///
  /// In en, this message translates to:
  /// **'Feedforward'**
  String get inavPidFeedForward;

  /// No description provided for @inavPidNoData.
  ///
  /// In en, this message translates to:
  /// **'PID data not loaded'**
  String get inavPidNoData;

  /// No description provided for @inavPidOtherTitle.
  ///
  /// In en, this message translates to:
  /// **'Other PIDs'**
  String get inavPidOtherTitle;

  /// No description provided for @inavPidFiltersTitle.
  ///
  /// In en, this message translates to:
  /// **'Filters'**
  String get inavPidFiltersTitle;

  /// No description provided for @inavPidMechanicsTitle.
  ///
  /// In en, this message translates to:
  /// **'Mechanics'**
  String get inavPidMechanicsTitle;

  /// No description provided for @inavPidRatesTitle.
  ///
  /// In en, this message translates to:
  /// **'Rates & Expo'**
  String get inavPidRatesTitle;

  /// No description provided for @inavEzTuneTitle.
  ///
  /// In en, this message translates to:
  /// **'EZ Tune'**
  String get inavEzTuneTitle;

  /// No description provided for @inavEzTuneEnabledTips.
  ///
  /// In en, this message translates to:
  /// **'When enabled, Ez Tune overrides multiple INAV settings to simplify tuning with 7 sliders. Good for new users and quick tuning. Not recommended for advanced builds as it overrides all settings; PID settings on this tab will be overridden when Ez Tune is enabled.'**
  String get inavEzTuneEnabledTips;

  /// No description provided for @inavEzTuneEnable.
  ///
  /// In en, this message translates to:
  /// **'Enable'**
  String get inavEzTuneEnable;

  /// No description provided for @inavPreview.
  ///
  /// In en, this message translates to:
  /// **'Preview'**
  String get inavPreview;

  /// No description provided for @inavConfiguration.
  ///
  /// In en, this message translates to:
  /// **'Configuration'**
  String get inavConfiguration;

  /// No description provided for @inavEscProtocol.
  ///
  /// In en, this message translates to:
  /// **'ESC protocol'**
  String get inavEscProtocol;

  /// No description provided for @inavServoRate.
  ///
  /// In en, this message translates to:
  /// **'Servo rate'**
  String get inavServoRate;

  /// No description provided for @inav3dDeadbandLow.
  ///
  /// In en, this message translates to:
  /// **'3D deadband low'**
  String get inav3dDeadbandLow;

  /// No description provided for @inav3dDeadbandHigh.
  ///
  /// In en, this message translates to:
  /// **'3D deadband high'**
  String get inav3dDeadbandHigh;

  /// No description provided for @inav3dNeutral.
  ///
  /// In en, this message translates to:
  /// **'3D neutral'**
  String get inav3dNeutral;

  /// No description provided for @inavMotors.
  ///
  /// In en, this message translates to:
  /// **'Motors'**
  String get inavMotors;

  /// No description provided for @inavMaster.
  ///
  /// In en, this message translates to:
  /// **'Master'**
  String get inavMaster;

  /// No description provided for @inavName.
  ///
  /// In en, this message translates to:
  /// **'Name'**
  String get inavName;

  /// No description provided for @inavMiddle.
  ///
  /// In en, this message translates to:
  /// **'Middle'**
  String get inavMiddle;

  /// No description provided for @inavMin.
  ///
  /// In en, this message translates to:
  /// **'Min'**
  String get inavMin;

  /// No description provided for @inavMax.
  ///
  /// In en, this message translates to:
  /// **'Max'**
  String get inavMax;

  /// No description provided for @inavRate.
  ///
  /// In en, this message translates to:
  /// **'Rate'**
  String get inavRate;

  /// No description provided for @inavReverse.
  ///
  /// In en, this message translates to:
  /// **'Reverse'**
  String get inavReverse;

  /// No description provided for @inavMotor.
  ///
  /// In en, this message translates to:
  /// **'Motor'**
  String get inavMotor;

  /// No description provided for @inavServo.
  ///
  /// In en, this message translates to:
  /// **'Servo'**
  String get inavServo;

  /// No description provided for @inavServos.
  ///
  /// In en, this message translates to:
  /// **'Servos'**
  String get inavServos;

  /// No description provided for @inavLiveMode.
  ///
  /// In en, this message translates to:
  /// **'Live mode'**
  String get inavLiveMode;

  /// No description provided for @inavUpdate.
  ///
  /// In en, this message translates to:
  /// **'Update'**
  String get inavUpdate;

  /// No description provided for @inavAccelerationNoiseRms.
  ///
  /// In en, this message translates to:
  /// **'Acceleration noise RMS'**
  String get inavAccelerationNoiseRms;

  /// No description provided for @inavCurrentA.
  ///
  /// In en, this message translates to:
  /// **'Current'**
  String get inavCurrentA;

  /// No description provided for @inavVoltageV.
  ///
  /// In en, this message translates to:
  /// **'Voltage [V]'**
  String get inavVoltageV;

  /// No description provided for @inavMappingTable.
  ///
  /// In en, this message translates to:
  /// **'Mapping table'**
  String get inavMappingTable;

  /// No description provided for @inavOutputMappingNotLoaded.
  ///
  /// In en, this message translates to:
  /// **'Output mapping not loaded'**
  String get inavOutputMappingNotLoaded;

  /// No description provided for @inavFunction.
  ///
  /// In en, this message translates to:
  /// **'Function'**
  String get inavFunction;

  /// No description provided for @inavMotorMixer.
  ///
  /// In en, this message translates to:
  /// **'Motor mixer'**
  String get inavMotorMixer;

  /// No description provided for @inavThrottle.
  ///
  /// In en, this message translates to:
  /// **'Throttle'**
  String get inavThrottle;

  /// No description provided for @inavRoll.
  ///
  /// In en, this message translates to:
  /// **'Roll'**
  String get inavRoll;

  /// No description provided for @inavPitch.
  ///
  /// In en, this message translates to:
  /// **'Pitch'**
  String get inavPitch;

  /// No description provided for @inavYaw.
  ///
  /// In en, this message translates to:
  /// **'Yaw'**
  String get inavYaw;

  /// No description provided for @inavAdd.
  ///
  /// In en, this message translates to:
  /// **'Add'**
  String get inavAdd;

  /// No description provided for @inavInput.
  ///
  /// In en, this message translates to:
  /// **'Input'**
  String get inavInput;

  /// No description provided for @inavFixedValue.
  ///
  /// In en, this message translates to:
  /// **'Fixed value'**
  String get inavFixedValue;

  /// No description provided for @inavWeight.
  ///
  /// In en, this message translates to:
  /// **'Weight'**
  String get inavWeight;

  /// No description provided for @inavSpeed.
  ///
  /// In en, this message translates to:
  /// **'Speed'**
  String get inavSpeed;

  /// No description provided for @inavActive.
  ///
  /// In en, this message translates to:
  /// **'Active'**
  String get inavActive;

  /// No description provided for @inavServoMixer.
  ///
  /// In en, this message translates to:
  /// **'Servo mixer'**
  String get inavServoMixer;

  /// No description provided for @inavPwmOutputDisabledWarning.
  ///
  /// In en, this message translates to:
  /// **'PWM output is disabled, and motor/servo outputs will not work. Please enable PWM_OUTPUT_ENABLE below.'**
  String get inavPwmOutputDisabledWarning;

  /// No description provided for @inavPwmOutputEnableDetailed.
  ///
  /// In en, this message translates to:
  /// **'Enable PWM output (PWM_OUTPUT_ENABLE)'**
  String get inavPwmOutputEnableDetailed;

  /// No description provided for @inavMotorStopConfigMismatchWarning.
  ///
  /// In en, this message translates to:
  /// **'Motor stop configuration does not match the current platform type. Please check MOTOR_STOP (motorstop_on_low).'**
  String get inavMotorStopConfigMismatchWarning;

  /// No description provided for @inavMotorStopDetailed.
  ///
  /// In en, this message translates to:
  /// **'Motor stop (MOTOR_STOP / motorstop_on_low)'**
  String get inavMotorStopDetailed;

  /// No description provided for @inavIdleThrottleDetailed.
  ///
  /// In en, this message translates to:
  /// **'Idle throttle (throttle_idle)'**
  String get inavIdleThrottleDetailed;

  /// No description provided for @inavThrottleScaleDetailed.
  ///
  /// In en, this message translates to:
  /// **'Throttle scale (throttle_scale)'**
  String get inavThrottleScaleDetailed;

  /// No description provided for @inavMotorPolesDetailed.
  ///
  /// In en, this message translates to:
  /// **'Motor poles (motor_poles)'**
  String get inavMotorPolesDetailed;

  /// No description provided for @inavIdleThrottleDigitalTip.
  ///
  /// In en, this message translates to:
  /// **'Tip: digital protocols (such as DShot) recommend idle throttle > 7% (current {currentPercent}%).'**
  String inavIdleThrottleDigitalTip(Object currentPercent);

  /// No description provided for @inavIdleThrottleAnalogTip.
  ///
  /// In en, this message translates to:
  /// **'Tip: analog protocols recommend idle throttle > 10% (current {currentPercent}%).'**
  String inavIdleThrottleAnalogTip(Object currentPercent);

  /// No description provided for @inavReversibleMotorsDetailed.
  ///
  /// In en, this message translates to:
  /// **'Reversible motors (REVERSIBLE_MOTORS)'**
  String get inavReversibleMotorsDetailed;

  /// No description provided for @inavReversibleMotorsTip.
  ///
  /// In en, this message translates to:
  /// **'Tip: enabling reversible motors requires ESC support for 3D/Reversible mode and proper deadband/neutral settings.'**
  String get inavReversibleMotorsTip;

  /// No description provided for @inavMotorIndexShort.
  ///
  /// In en, this message translates to:
  /// **'M{index}'**
  String inavMotorIndexShort(Object index);

  /// No description provided for @inavMotorTestModeNotes.
  ///
  /// In en, this message translates to:
  /// **'Motor test mode notes:\nRemove propellers and keep a safe distance.\nEntering test mode is not allowed while armed.'**
  String get inavMotorTestModeNotes;

  /// No description provided for @inavTestModeDisabledWhileArmed.
  ///
  /// In en, this message translates to:
  /// **'Test mode (disabled while armed)'**
  String get inavTestModeDisabledWhileArmed;

  /// No description provided for @inavEnableMotorOutputControlTestMode.
  ///
  /// In en, this message translates to:
  /// **'Enable motor output control (Enable test mode)'**
  String get inavEnableMotorOutputControlTestMode;

  /// No description provided for @inavOutputTimerLabel.
  ///
  /// In en, this message translates to:
  /// **'S{outputIndex}{ledSuffix} (Timer {timerIndex})'**
  String inavOutputTimerLabel(
      Object ledSuffix, Object outputIndex, Object timerIndex);

  /// No description provided for @inavThrottleRangeWarning.
  ///
  /// In en, this message translates to:
  /// **'Throttle value should be in [0..1]'**
  String get inavThrottleRangeWarning;

  /// No description provided for @inavWizardAssignMotorIndexHint.
  ///
  /// In en, this message translates to:
  /// **'Assign motor index for each motor position.\nEach index must be unique.'**
  String get inavWizardAssignMotorIndexHint;

  /// No description provided for @inavMotorPosition.
  ///
  /// In en, this message translates to:
  /// **'Motor position {index}'**
  String inavMotorPosition(Object index);

  /// No description provided for @inavInvalidMotorMappingDuplicate.
  ///
  /// In en, this message translates to:
  /// **'Invalid mapping (duplicate motor index).'**
  String get inavInvalidMotorMappingDuplicate;

  /// No description provided for @inavApply.
  ///
  /// In en, this message translates to:
  /// **'Apply'**
  String get inavApply;

  /// No description provided for @inavMotorHash.
  ///
  /// In en, this message translates to:
  /// **'Motor #{index}'**
  String inavMotorHash(Object index);

  /// No description provided for @inavEzTunePreview.
  ///
  /// In en, this message translates to:
  /// **'PID preview'**
  String get inavEzTunePreview;

  /// No description provided for @inavEzTuneRatePreview.
  ///
  /// In en, this message translates to:
  /// **'Rate preview'**
  String get inavEzTuneRatePreview;

  /// No description provided for @inavPidStabilizedRates.
  ///
  /// In en, this message translates to:
  /// **'Stabilized rates'**
  String get inavPidStabilizedRates;

  /// No description provided for @inavPidStabilizedExpo.
  ///
  /// In en, this message translates to:
  /// **'Stabilized expo'**
  String get inavPidStabilizedExpo;

  /// No description provided for @inavPidManualRates.
  ///
  /// In en, this message translates to:
  /// **'Manual rates'**
  String get inavPidManualRates;

  /// No description provided for @inavPidManualExpo.
  ///
  /// In en, this message translates to:
  /// **'Manual expo'**
  String get inavPidManualExpo;

  /// No description provided for @inavPidLimits.
  ///
  /// In en, this message translates to:
  /// **'Limits'**
  String get inavPidLimits;

  /// No description provided for @inavPidRateDynamics.
  ///
  /// In en, this message translates to:
  /// **'Rate dynamics'**
  String get inavPidRateDynamics;

  /// No description provided for @inavPidMainFilters.
  ///
  /// In en, this message translates to:
  /// **'Main filters'**
  String get inavPidMainFilters;

  /// No description provided for @inavPidAdvancedFilters.
  ///
  /// In en, this message translates to:
  /// **'Advanced filters'**
  String get inavPidAdvancedFilters;

  /// No description provided for @inavPidDtermFilters.
  ///
  /// In en, this message translates to:
  /// **'D-term filters'**
  String get inavPidDtermFilters;

  /// No description provided for @inavPidRpmFilters.
  ///
  /// In en, this message translates to:
  /// **'RPM filters'**
  String get inavPidRpmFilters;

  /// No description provided for @inavPidITermMechanics.
  ///
  /// In en, this message translates to:
  /// **'I-term mechanics'**
  String get inavPidITermMechanics;

  /// No description provided for @inavPidDTermMechanics.
  ///
  /// In en, this message translates to:
  /// **'D-term mechanics'**
  String get inavPidDTermMechanics;

  /// No description provided for @inavPidTpaMechanics.
  ///
  /// In en, this message translates to:
  /// **'Thrust PID Attenuation'**
  String get inavPidTpaMechanics;

  /// No description provided for @inavPidFwLevelTrim.
  ///
  /// In en, this message translates to:
  /// **'FW level trim'**
  String get inavPidFwLevelTrim;

  /// No description provided for @inavPidNoRates.
  ///
  /// In en, this message translates to:
  /// **'Rates data not loaded'**
  String get inavPidNoRates;

  /// No description provided for @inavPidNoRateProfile.
  ///
  /// In en, this message translates to:
  /// **'Rate profile not loaded.'**
  String get inavPidNoRateProfile;

  /// No description provided for @inavPidNoRateDynamics.
  ///
  /// In en, this message translates to:
  /// **'Firmware did not return rate dynamics.'**
  String get inavPidNoRateDynamics;

  /// No description provided for @inavAdvTuningSectionLaunch.
  ///
  /// In en, this message translates to:
  /// **'Launch'**
  String get inavAdvTuningSectionLaunch;

  /// No description provided for @inavAdvTuningSectionFixedWingLanding.
  ///
  /// In en, this message translates to:
  /// **'Fixed wing landing configuration'**
  String get inavAdvTuningSectionFixedWingLanding;

  /// No description provided for @inavAdvTuningSectionPower.
  ///
  /// In en, this message translates to:
  /// **'Power configuration'**
  String get inavAdvTuningSectionPower;

  /// No description provided for @inavAdvTuningSectionFixedWingNav.
  ///
  /// In en, this message translates to:
  /// **'Fixed wing navigation configuration'**
  String get inavAdvTuningSectionFixedWingNav;

  /// No description provided for @inavAdvTuningSectionMultiRotorNav.
  ///
  /// In en, this message translates to:
  /// **'Multi-rotor navigation configuration'**
  String get inavAdvTuningSectionMultiRotorNav;

  /// No description provided for @inavAdvTuningSectionMultirotorBraking.
  ///
  /// In en, this message translates to:
  /// **'Multirotor braking configuration'**
  String get inavAdvTuningSectionMultirotorBraking;

  /// No description provided for @inavAdvTuningSectionRth.
  ///
  /// In en, this message translates to:
  /// **'RTH configuration'**
  String get inavAdvTuningSectionRth;

  /// No description provided for @inavAdvTuningSectionGeozone.
  ///
  /// In en, this message translates to:
  /// **'Geozone settings'**
  String get inavAdvTuningSectionGeozone;

  /// No description provided for @inavAdvTuningSectionGeneralNav.
  ///
  /// In en, this message translates to:
  /// **'General navigation settings'**
  String get inavAdvTuningSectionGeneralNav;

  /// No description provided for @inavAdvTuningSectionWaypoint.
  ///
  /// In en, this message translates to:
  /// **'Waypoint configuration'**
  String get inavAdvTuningSectionWaypoint;

  /// No description provided for @inavAdvTuningSectionAutoLanding.
  ///
  /// In en, this message translates to:
  /// **'Auto landing settings'**
  String get inavAdvTuningSectionAutoLanding;

  /// No description provided for @inavAdvTuningLaunchIdleThr.
  ///
  /// In en, this message translates to:
  /// **'Idle throttle'**
  String get inavAdvTuningLaunchIdleThr;

  /// No description provided for @inavAdvTuningLaunchIdleDelay.
  ///
  /// In en, this message translates to:
  /// **'Idle motor delay'**
  String get inavAdvTuningLaunchIdleDelay;

  /// No description provided for @inavAdvTuningWiggleWakeIdle.
  ///
  /// In en, this message translates to:
  /// **'Wiggle to wake idle'**
  String get inavAdvTuningWiggleWakeIdle;

  /// No description provided for @inavAdvTuningLaunchMaxAngle.
  ///
  /// In en, this message translates to:
  /// **'Max angle'**
  String get inavAdvTuningLaunchMaxAngle;

  /// No description provided for @inavAdvTuningLaunchMotorDelay.
  ///
  /// In en, this message translates to:
  /// **'Motor delay'**
  String get inavAdvTuningLaunchMotorDelay;

  /// No description provided for @inavAdvTuningLaunchMinTime.
  ///
  /// In en, this message translates to:
  /// **'Min time'**
  String get inavAdvTuningLaunchMinTime;

  /// No description provided for @inavAdvTuningLaunchSpinupTime.
  ///
  /// In en, this message translates to:
  /// **'Spinup time'**
  String get inavAdvTuningLaunchSpinupTime;

  /// No description provided for @inavAdvTuningLaunchThr.
  ///
  /// In en, this message translates to:
  /// **'Launch throttle'**
  String get inavAdvTuningLaunchThr;

  /// No description provided for @inavAdvTuningLaunchClimbAngle.
  ///
  /// In en, this message translates to:
  /// **'Climb angle'**
  String get inavAdvTuningLaunchClimbAngle;

  /// No description provided for @inavAdvTuningLaunchTimeout.
  ///
  /// In en, this message translates to:
  /// **'Timeout'**
  String get inavAdvTuningLaunchTimeout;

  /// No description provided for @inavAdvTuningLaunchMaxAltitude.
  ///
  /// In en, this message translates to:
  /// **'Max altitude'**
  String get inavAdvTuningLaunchMaxAltitude;

  /// No description provided for @inavAdvTuningLaunchEndTime.
  ///
  /// In en, this message translates to:
  /// **'End time'**
  String get inavAdvTuningLaunchEndTime;

  /// No description provided for @inavAdvTuningFwLandApproachLength.
  ///
  /// In en, this message translates to:
  /// **'Approach length'**
  String get inavAdvTuningFwLandApproachLength;

  /// No description provided for @inavAdvTuningFwLandFinalApproachPitch2throttle.
  ///
  /// In en, this message translates to:
  /// **'Final approach pitch2throttle'**
  String get inavAdvTuningFwLandFinalApproachPitch2throttle;

  /// No description provided for @inavAdvTuningFwLandGlideAlt.
  ///
  /// In en, this message translates to:
  /// **'Glide altitude'**
  String get inavAdvTuningFwLandGlideAlt;

  /// No description provided for @inavAdvTuningFwLandFlareAlt.
  ///
  /// In en, this message translates to:
  /// **'Flare altitude'**
  String get inavAdvTuningFwLandFlareAlt;

  /// No description provided for @inavAdvTuningFwLandGlidePitch.
  ///
  /// In en, this message translates to:
  /// **'Glide pitch'**
  String get inavAdvTuningFwLandGlidePitch;

  /// No description provided for @inavAdvTuningFwLandFlarePitch.
  ///
  /// In en, this message translates to:
  /// **'Flare pitch'**
  String get inavAdvTuningFwLandFlarePitch;

  /// No description provided for @inavAdvTuningFwLandMaxTailwind.
  ///
  /// In en, this message translates to:
  /// **'Max tailwind'**
  String get inavAdvTuningFwLandMaxTailwind;

  /// No description provided for @inavAdvTuningIdlePower.
  ///
  /// In en, this message translates to:
  /// **'Idle power'**
  String get inavAdvTuningIdlePower;

  /// No description provided for @inavAdvTuningCruisePower.
  ///
  /// In en, this message translates to:
  /// **'Cruise power'**
  String get inavAdvTuningCruisePower;

  /// No description provided for @inavAdvTuningCruiseSpeed.
  ///
  /// In en, this message translates to:
  /// **'Cruise speed'**
  String get inavAdvTuningCruiseSpeed;

  /// No description provided for @inavAdvTuningRthEnergyMargin.
  ///
  /// In en, this message translates to:
  /// **'RTH energy margin'**
  String get inavAdvTuningRthEnergyMargin;

  /// No description provided for @inavAdvTuningMinThrottle.
  ///
  /// In en, this message translates to:
  /// **'Min throttle'**
  String get inavAdvTuningMinThrottle;

  /// No description provided for @inavAdvTuningMaxThrottle.
  ///
  /// In en, this message translates to:
  /// **'Max throttle'**
  String get inavAdvTuningMaxThrottle;

  /// No description provided for @inavAdvTuningCruiseThrottle.
  ///
  /// In en, this message translates to:
  /// **'Cruise throttle'**
  String get inavAdvTuningCruiseThrottle;

  /// No description provided for @inavAdvTuningAllowManualThrIncrease.
  ///
  /// In en, this message translates to:
  /// **'Allow manual throttle increase'**
  String get inavAdvTuningAllowManualThrIncrease;

  /// No description provided for @inavAdvTuningMinThrottleDownPitch.
  ///
  /// In en, this message translates to:
  /// **'Min throttle down pitch'**
  String get inavAdvTuningMinThrottleDownPitch;

  /// No description provided for @inavAdvTuningPitchToThrottle.
  ///
  /// In en, this message translates to:
  /// **'Pitch to throttle'**
  String get inavAdvTuningPitchToThrottle;

  /// No description provided for @inavAdvTuningPitch2thrSmoothing.
  ///
  /// In en, this message translates to:
  /// **'Pitch2thr smoothing'**
  String get inavAdvTuningPitch2thrSmoothing;

  /// No description provided for @inavAdvTuningPitch2thrThreshold.
  ///
  /// In en, this message translates to:
  /// **'Pitch2thr threshold'**
  String get inavAdvTuningPitch2thrThreshold;

  /// No description provided for @inavAdvTuningMaxBankAngle.
  ///
  /// In en, this message translates to:
  /// **'Max bank angle'**
  String get inavAdvTuningMaxBankAngle;

  /// No description provided for @inavAdvTuningNavManualClimbRate.
  ///
  /// In en, this message translates to:
  /// **'Manual climb rate'**
  String get inavAdvTuningNavManualClimbRate;

  /// No description provided for @inavAdvTuningMaxClimbAngle.
  ///
  /// In en, this message translates to:
  /// **'Max climb angle'**
  String get inavAdvTuningMaxClimbAngle;

  /// No description provided for @inavAdvTuningMaxDiveAngle.
  ///
  /// In en, this message translates to:
  /// **'Max dive angle'**
  String get inavAdvTuningMaxDiveAngle;

  /// No description provided for @inavAdvTuningCruiseYawRate.
  ///
  /// In en, this message translates to:
  /// **'Cruise yaw rate'**
  String get inavAdvTuningCruiseYawRate;

  /// No description provided for @inavAdvTuningLoiterRadius.
  ///
  /// In en, this message translates to:
  /// **'Loiter radius'**
  String get inavAdvTuningLoiterRadius;

  /// No description provided for @inavAdvTuningLoiterDirection.
  ///
  /// In en, this message translates to:
  /// **'Loiter direction'**
  String get inavAdvTuningLoiterDirection;

  /// No description provided for @inavAdvTuningControlSmoothness.
  ///
  /// In en, this message translates to:
  /// **'Control smoothness'**
  String get inavAdvTuningControlSmoothness;

  /// No description provided for @inavAdvTuningSoaringMotorStop.
  ///
  /// In en, this message translates to:
  /// **'Soaring motor stop'**
  String get inavAdvTuningSoaringMotorStop;

  /// No description provided for @inavAdvTuningSoaringPitchDeadband.
  ///
  /// In en, this message translates to:
  /// **'Soaring pitch deadband'**
  String get inavAdvTuningSoaringPitchDeadband;

  /// No description provided for @inavAdvTuningAltControlResponse.
  ///
  /// In en, this message translates to:
  /// **'Alt control response'**
  String get inavAdvTuningAltControlResponse;

  /// No description provided for @inavAdvTuningUserControlMode.
  ///
  /// In en, this message translates to:
  /// **'User control mode'**
  String get inavAdvTuningUserControlMode;

  /// No description provided for @inavAdvTuningDefaultAutoSpeed.
  ///
  /// In en, this message translates to:
  /// **'Default auto speed'**
  String get inavAdvTuningDefaultAutoSpeed;

  /// No description provided for @inavAdvTuningMaxAutoSpeed.
  ///
  /// In en, this message translates to:
  /// **'Max auto speed'**
  String get inavAdvTuningMaxAutoSpeed;

  /// No description provided for @inavAdvTuningMaxManualSpeed.
  ///
  /// In en, this message translates to:
  /// **'Max manual speed'**
  String get inavAdvTuningMaxManualSpeed;

  /// No description provided for @inavAdvTuningNavAutoClimbRate.
  ///
  /// In en, this message translates to:
  /// **'Auto climb rate'**
  String get inavAdvTuningNavAutoClimbRate;

  /// No description provided for @inavAdvTuningAltholdThrottle.
  ///
  /// In en, this message translates to:
  /// **'Alt-hold throttle'**
  String get inavAdvTuningAltholdThrottle;

  /// No description provided for @inavAdvTuningHoverThrottle.
  ///
  /// In en, this message translates to:
  /// **'Hover throttle'**
  String get inavAdvTuningHoverThrottle;

  /// No description provided for @inavAdvTuningWpSlowdown.
  ///
  /// In en, this message translates to:
  /// **'WP slowdown'**
  String get inavAdvTuningWpSlowdown;

  /// No description provided for @inavAdvTuningBrakingSpeedThreshold.
  ///
  /// In en, this message translates to:
  /// **'Braking speed threshold'**
  String get inavAdvTuningBrakingSpeedThreshold;

  /// No description provided for @inavAdvTuningBrakingDisengageSpeed.
  ///
  /// In en, this message translates to:
  /// **'Braking disengage speed'**
  String get inavAdvTuningBrakingDisengageSpeed;

  /// No description provided for @inavAdvTuningBrakingTimeout.
  ///
  /// In en, this message translates to:
  /// **'Braking timeout'**
  String get inavAdvTuningBrakingTimeout;

  /// No description provided for @inavAdvTuningBrakingBoostFactor.
  ///
  /// In en, this message translates to:
  /// **'Braking boost factor'**
  String get inavAdvTuningBrakingBoostFactor;

  /// No description provided for @inavAdvTuningBrakingBoostTimeout.
  ///
  /// In en, this message translates to:
  /// **'Braking boost timeout'**
  String get inavAdvTuningBrakingBoostTimeout;

  /// No description provided for @inavAdvTuningBoostSpeedThreshold.
  ///
  /// In en, this message translates to:
  /// **'Boost speed threshold'**
  String get inavAdvTuningBoostSpeedThreshold;

  /// No description provided for @inavAdvTuningBoostDisengageSpeed.
  ///
  /// In en, this message translates to:
  /// **'Boost disengage speed'**
  String get inavAdvTuningBoostDisengageSpeed;

  /// No description provided for @inavAdvTuningBrakingBankAngle.
  ///
  /// In en, this message translates to:
  /// **'Braking bank angle'**
  String get inavAdvTuningBrakingBankAngle;

  /// No description provided for @inavAdvTuningRthAltMode.
  ///
  /// In en, this message translates to:
  /// **'RTH alt control mode'**
  String get inavAdvTuningRthAltMode;

  /// No description provided for @inavAdvTuningRthAltitude.
  ///
  /// In en, this message translates to:
  /// **'RTH altitude'**
  String get inavAdvTuningRthAltitude;

  /// No description provided for @inavAdvTuningRthHomeAltitude.
  ///
  /// In en, this message translates to:
  /// **'RTH home altitude'**
  String get inavAdvTuningRthHomeAltitude;

  /// No description provided for @inavAdvTuningClimbFirst.
  ///
  /// In en, this message translates to:
  /// **'Climb first'**
  String get inavAdvTuningClimbFirst;

  /// No description provided for @inavAdvTuningTwoStageClimbMode.
  ///
  /// In en, this message translates to:
  /// **'Two stage climb mode'**
  String get inavAdvTuningTwoStageClimbMode;

  /// No description provided for @inavAdvTuningTwoStageAltitude.
  ///
  /// In en, this message translates to:
  /// **'Two stage altitude'**
  String get inavAdvTuningTwoStageAltitude;

  /// No description provided for @inavAdvTuningUseLinearDescent.
  ///
  /// In en, this message translates to:
  /// **'Use linear descent'**
  String get inavAdvTuningUseLinearDescent;

  /// No description provided for @inavAdvTuningLinearDescentStartDistance.
  ///
  /// In en, this message translates to:
  /// **'Linear descent start distance'**
  String get inavAdvTuningLinearDescentStartDistance;

  /// No description provided for @inavAdvTuningClimbIgnoreEmerg.
  ///
  /// In en, this message translates to:
  /// **'Climb ignore emergency'**
  String get inavAdvTuningClimbIgnoreEmerg;

  /// No description provided for @inavAdvTuningAltControlOverride.
  ///
  /// In en, this message translates to:
  /// **'Alt control override'**
  String get inavAdvTuningAltControlOverride;

  /// No description provided for @inavAdvTuningTrackbackMode.
  ///
  /// In en, this message translates to:
  /// **'Trackback mode'**
  String get inavAdvTuningTrackbackMode;

  /// No description provided for @inavAdvTuningTrackbackDistance.
  ///
  /// In en, this message translates to:
  /// **'Trackback distance'**
  String get inavAdvTuningTrackbackDistance;

  /// No description provided for @inavAdvTuningSafehomeUsageMode.
  ///
  /// In en, this message translates to:
  /// **'Safehome usage mode'**
  String get inavAdvTuningSafehomeUsageMode;

  /// No description provided for @inavAdvTuningSafehomeMaxDistance.
  ///
  /// In en, this message translates to:
  /// **'Safehome max distance'**
  String get inavAdvTuningSafehomeMaxDistance;

  /// No description provided for @inavAdvTuningTailFirst.
  ///
  /// In en, this message translates to:
  /// **'Tail first'**
  String get inavAdvTuningTailFirst;

  /// No description provided for @inavAdvTuningAllowLanding.
  ///
  /// In en, this message translates to:
  /// **'Allow landing'**
  String get inavAdvTuningAllowLanding;

  /// No description provided for @inavAdvTuningMinRthDistance.
  ///
  /// In en, this message translates to:
  /// **'Min RTH distance'**
  String get inavAdvTuningMinRthDistance;

  /// No description provided for @inavAdvTuningAbortThreshold.
  ///
  /// In en, this message translates to:
  /// **'Abort threshold'**
  String get inavAdvTuningAbortThreshold;

  /// No description provided for @inavAdvTuningFailsafeMissionDelay.
  ///
  /// In en, this message translates to:
  /// **'Failsafe mission delay'**
  String get inavAdvTuningFailsafeMissionDelay;

  /// No description provided for @inavAdvTuningDetectionDistance.
  ///
  /// In en, this message translates to:
  /// **'Detection distance'**
  String get inavAdvTuningDetectionDistance;

  /// No description provided for @inavAdvTuningAvoidAltitudeRange.
  ///
  /// In en, this message translates to:
  /// **'Avoid altitude range'**
  String get inavAdvTuningAvoidAltitudeRange;

  /// No description provided for @inavAdvTuningSafeAltitudeDistance.
  ///
  /// In en, this message translates to:
  /// **'Safe altitude distance'**
  String get inavAdvTuningSafeAltitudeDistance;

  /// No description provided for @inavAdvTuningSafehomeAsInclusive.
  ///
  /// In en, this message translates to:
  /// **'Safehome as inclusive'**
  String get inavAdvTuningSafehomeAsInclusive;

  /// No description provided for @inavAdvTuningSafehomeZoneAction.
  ///
  /// In en, this message translates to:
  /// **'Safehome zone action'**
  String get inavAdvTuningSafehomeZoneAction;

  /// No description provided for @inavAdvTuningMrStopDistance.
  ///
  /// In en, this message translates to:
  /// **'MR stop distance'**
  String get inavAdvTuningMrStopDistance;

  /// No description provided for @inavAdvTuningNoWayHomeAction.
  ///
  /// In en, this message translates to:
  /// **'No way home action'**
  String get inavAdvTuningNoWayHomeAction;

  /// No description provided for @inavAdvTuningMaxAltitude.
  ///
  /// In en, this message translates to:
  /// **'Max altitude'**
  String get inavAdvTuningMaxAltitude;

  /// No description provided for @inavAdvTuningOverridesMotorStop.
  ///
  /// In en, this message translates to:
  /// **'Overrides motor stop'**
  String get inavAdvTuningOverridesMotorStop;

  /// No description provided for @inavAdvTuningWaypointRadius.
  ///
  /// In en, this message translates to:
  /// **'Waypoint radius'**
  String get inavAdvTuningWaypointRadius;

  /// No description provided for @inavAdvTuningWaypointSafeDistance.
  ///
  /// In en, this message translates to:
  /// **'Waypoint safe distance'**
  String get inavAdvTuningWaypointSafeDistance;

  /// No description provided for @inavAdvTuningLoadOnBoot.
  ///
  /// In en, this message translates to:
  /// **'Load on boot'**
  String get inavAdvTuningLoadOnBoot;

  /// No description provided for @inavAdvTuningEnforceAltitude.
  ///
  /// In en, this message translates to:
  /// **'Enforce altitude'**
  String get inavAdvTuningEnforceAltitude;

  /// No description provided for @inavAdvTuningFwTrackingAccuracy.
  ///
  /// In en, this message translates to:
  /// **'FW tracking accuracy'**
  String get inavAdvTuningFwTrackingAccuracy;

  /// No description provided for @inavAdvTuningFwTrackingMaxAngle.
  ///
  /// In en, this message translates to:
  /// **'FW tracking max angle'**
  String get inavAdvTuningFwTrackingMaxAngle;

  /// No description provided for @inavAdvTuningFwTurnSmoothing.
  ///
  /// In en, this message translates to:
  /// **'FW turn smoothing'**
  String get inavAdvTuningFwTurnSmoothing;

  /// No description provided for @inavAdvTuningMissionRestart.
  ///
  /// In en, this message translates to:
  /// **'Mission restart'**
  String get inavAdvTuningMissionRestart;

  /// No description provided for @inavAdvTuningMaxAltVspd.
  ///
  /// In en, this message translates to:
  /// **'Max alt VSPD'**
  String get inavAdvTuningMaxAltVspd;

  /// No description provided for @inavAdvTuningSlowdownMaxAlt.
  ///
  /// In en, this message translates to:
  /// **'Slowdown max alt'**
  String get inavAdvTuningSlowdownMaxAlt;

  /// No description provided for @inavAdvTuningSlowdownMinAlt.
  ///
  /// In en, this message translates to:
  /// **'Slowdown min alt'**
  String get inavAdvTuningSlowdownMinAlt;

  /// No description provided for @inavAdvTuningMinAltVspd.
  ///
  /// In en, this message translates to:
  /// **'Min alt VSPD'**
  String get inavAdvTuningMinAltVspd;

  /// No description provided for @inavAdvTuningEmergencyDescentRate.
  ///
  /// In en, this message translates to:
  /// **'Emergency descent rate'**
  String get inavAdvTuningEmergencyDescentRate;

  /// No description provided for @inavAdvTuningHeadingHoldRateLimit.
  ///
  /// In en, this message translates to:
  /// **'Heading hold rate limit'**
  String get inavAdvTuningHeadingHoldRateLimit;

  /// No description provided for @inavGvarLabel.
  ///
  /// In en, this message translates to:
  /// **'GVAR {index}'**
  String inavGvarLabel(String index);

  /// No description provided for @inavMixerWizard.
  ///
  /// In en, this message translates to:
  /// **'Motor Mixer Wizard'**
  String get inavMixerWizard;

  /// No description provided for @inavApplyPresetTitle.
  ///
  /// In en, this message translates to:
  /// **'Apply preset rules'**
  String get inavApplyPresetTitle;

  /// No description provided for @inavApplyPresetContent.
  ///
  /// In en, this message translates to:
  /// **'This will load the preset mixer rules and apply them to the flight controller. The controller will reboot after saving.'**
  String get inavApplyPresetContent;

  /// No description provided for @inavSaveAndReboot.
  ///
  /// In en, this message translates to:
  /// **'Save & Reboot'**
  String get inavSaveAndReboot;

  /// No description provided for @inavPlatformConfig.
  ///
  /// In en, this message translates to:
  /// **'Platform configuration'**
  String get inavPlatformConfig;

  /// No description provided for @inavPlatformType.
  ///
  /// In en, this message translates to:
  /// **'Platform type'**
  String get inavPlatformType;

  /// No description provided for @inavMotorDirection.
  ///
  /// In en, this message translates to:
  /// **'Motor direction'**
  String get inavMotorDirection;

  /// No description provided for @inavNormal.
  ///
  /// In en, this message translates to:
  /// **'Normal'**
  String get inavNormal;

  /// No description provided for @inavReversed.
  ///
  /// In en, this message translates to:
  /// **'Reversed'**
  String get inavReversed;

  /// No description provided for @inavMixerControlProfileLinking.
  ///
  /// In en, this message translates to:
  /// **'Mixer control profile linking'**
  String get inavMixerControlProfileLinking;

  /// No description provided for @inavTimerOutputs.
  ///
  /// In en, this message translates to:
  /// **'Timer outputs'**
  String get inavTimerOutputs;

  /// No description provided for @inavTimerAuto.
  ///
  /// In en, this message translates to:
  /// **'AUTO'**
  String get inavTimerAuto;

  /// No description provided for @inavTimerMotors.
  ///
  /// In en, this message translates to:
  /// **'MOTORS'**
  String get inavTimerMotors;

  /// No description provided for @inavTimerServos.
  ///
  /// In en, this message translates to:
  /// **'SERVOS'**
  String get inavTimerServos;

  /// No description provided for @inavMixerPreset.
  ///
  /// In en, this message translates to:
  /// **'Mixer preset'**
  String get inavMixerPreset;

  /// No description provided for @inavPreset.
  ///
  /// In en, this message translates to:
  /// **'Preset'**
  String get inavPreset;

  /// No description provided for @inavMixerNotLoaded.
  ///
  /// In en, this message translates to:
  /// **'Mixer not loaded'**
  String get inavMixerNotLoaded;

  /// No description provided for @inavLogicConditions.
  ///
  /// In en, this message translates to:
  /// **'Logic conditions'**
  String get inavLogicConditions;

  /// No description provided for @inavLogicConditionsNotSupported.
  ///
  /// In en, this message translates to:
  /// **'Firmware did not return Logic conditions (or not supported).'**
  String get inavLogicConditionsNotSupported;

  /// No description provided for @inavLogicConditionsSimplifiedNote.
  ///
  /// In en, this message translates to:
  /// **'Simplified editor: Enabled / Activator / Operation / OperandA/B type+value / Flags. (Operand type UI can be refined later.)'**
  String get inavLogicConditionsSimplifiedNote;

  /// No description provided for @inavLoadAndApply.
  ///
  /// In en, this message translates to:
  /// **'Load & Apply'**
  String get inavLoadAndApply;

  /// No description provided for @inavLoad.
  ///
  /// In en, this message translates to:
  /// **'Load'**
  String get inavLoad;

  /// No description provided for @inavTimerOutputsNotRead.
  ///
  /// In en, this message translates to:
  /// **'Output mapping not read (or firmware did not return available timers)'**
  String get inavTimerOutputsNotRead;

  /// No description provided for @inavTimerLabel.
  ///
  /// In en, this message translates to:
  /// **'Timer {n}'**
  String inavTimerLabel(String n);

  /// No description provided for @inavCopy.
  ///
  /// In en, this message translates to:
  /// **'Copy'**
  String get inavCopy;

  /// No description provided for @inavPaste.
  ///
  /// In en, this message translates to:
  /// **'Paste'**
  String get inavPaste;

  /// No description provided for @inavClear.
  ///
  /// In en, this message translates to:
  /// **'Clear'**
  String get inavClear;

  /// No description provided for @inavSend.
  ///
  /// In en, this message translates to:
  /// **'Send'**
  String get inavSend;

  /// No description provided for @inavSearch.
  ///
  /// In en, this message translates to:
  /// **'Search'**
  String get inavSearch;

  /// No description provided for @inavCliPlaceholder.
  ///
  /// In en, this message translates to:
  /// **'Write your command here'**
  String get inavCliPlaceholder;

  /// No description provided for @inavMissionSafehomeGeozone.
  ///
  /// In en, this message translates to:
  /// **'Safehome / Geozone'**
  String get inavMissionSafehomeGeozone;

  /// No description provided for @inavPageNotAvailable.
  ///
  /// In en, this message translates to:
  /// **'This page is not available with the current firmware'**
  String get inavPageNotAvailable;

  /// No description provided for @inavSensorConnected.
  ///
  /// In en, this message translates to:
  /// **'Connected'**
  String get inavSensorConnected;

  /// No description provided for @inavSensorDisconnected.
  ///
  /// In en, this message translates to:
  /// **'Not connected'**
  String get inavSensorDisconnected;

  /// No description provided for @inavSaveEeprom.
  ///
  /// In en, this message translates to:
  /// **'Save EEPROM'**
  String get inavSaveEeprom;

  /// No description provided for @inavLoadOsdData.
  ///
  /// In en, this message translates to:
  /// **'Load OSD Data'**
  String get inavLoadOsdData;

  /// No description provided for @inavOsdLoading.
  ///
  /// In en, this message translates to:
  /// **'Loading OSD data (requires MSP2 OSD API)…'**
  String get inavOsdLoading;

  /// No description provided for @inavGpsNavigateToPorts.
  ///
  /// In en, this message translates to:
  /// **'Go to Ports'**
  String get inavGpsNavigateToPorts;

  /// No description provided for @inavGpsStatusHint.
  ///
  /// In en, this message translates to:
  /// **'GPS status and position info. Configure port and protocol in Ports page.'**
  String get inavGpsStatusHint;

  /// No description provided for @inavGpsStatusHintWithPorts.
  ///
  /// In en, this message translates to:
  /// **'GPS status and position info. Tap \"Go to Ports\" or the Ports menu to configure port and protocol.'**
  String get inavGpsStatusHintWithPorts;

  /// No description provided for @inavUnsavedChanges.
  ///
  /// In en, this message translates to:
  /// **'Unsaved changes'**
  String get inavUnsavedChanges;

  /// No description provided for @inavSynchronized.
  ///
  /// In en, this message translates to:
  /// **'Synchronized'**
  String get inavSynchronized;

  /// No description provided for @inavError.
  ///
  /// In en, this message translates to:
  /// **'Error'**
  String get inavError;

  /// No description provided for @inavReadOnlyPrefix.
  ///
  /// In en, this message translates to:
  /// **'Read only'**
  String get inavReadOnlyPrefix;

  /// No description provided for @inavPortsIdentifier.
  ///
  /// In en, this message translates to:
  /// **'Identifier'**
  String get inavPortsIdentifier;

  /// No description provided for @inavPortsConfiguration.
  ///
  /// In en, this message translates to:
  /// **'Configuration'**
  String get inavPortsConfiguration;

  /// No description provided for @inavPortsTelemetry.
  ///
  /// In en, this message translates to:
  /// **'Telemetry'**
  String get inavPortsTelemetry;

  /// No description provided for @inavPortsSerialRx.
  ///
  /// In en, this message translates to:
  /// **'Serial RX'**
  String get inavPortsSerialRx;

  /// No description provided for @inavPortsSensors.
  ///
  /// In en, this message translates to:
  /// **'Sensors'**
  String get inavPortsSensors;

  /// No description provided for @inavPortsPeripherals.
  ///
  /// In en, this message translates to:
  /// **'Peripherals'**
  String get inavPortsPeripherals;

  /// No description provided for @inavPortsFunction.
  ///
  /// In en, this message translates to:
  /// **'Function'**
  String get inavPortsFunction;

  /// No description provided for @inavDisabled.
  ///
  /// In en, this message translates to:
  /// **'Disabled'**
  String get inavDisabled;

  /// No description provided for @inavMspBaud.
  ///
  /// In en, this message translates to:
  /// **'MSP baud'**
  String get inavMspBaud;

  /// No description provided for @inavTelemetryBaud.
  ///
  /// In en, this message translates to:
  /// **'Telemetry baud'**
  String get inavTelemetryBaud;

  /// No description provided for @inavBaud.
  ///
  /// In en, this message translates to:
  /// **'Baud'**
  String get inavBaud;

  /// No description provided for @inavAuto.
  ///
  /// In en, this message translates to:
  /// **'AUTO'**
  String get inavAuto;

  /// No description provided for @inavPortsHelpLead.
  ///
  /// In en, this message translates to:
  /// **'Note:'**
  String get inavPortsHelpLead;

  /// No description provided for @inavPortsHelpBody.
  ///
  /// In en, this message translates to:
  /// **'not all combinations are valid.  When the flight controller firmware detects this the serial port configuration will be reset.'**
  String get inavPortsHelpBody;

  /// No description provided for @inavPortsHelpDanger.
  ///
  /// In en, this message translates to:
  /// **''**
  String get inavPortsHelpDanger;

  /// No description provided for @inavPortsNoConfig.
  ///
  /// In en, this message translates to:
  /// **'No port configuration read.'**
  String get inavPortsNoConfig;

  /// No description provided for @inavMspPortWarning.
  ///
  /// In en, this message translates to:
  /// **'MSP Port Warning'**
  String get inavMspPortWarning;

  /// No description provided for @inavMspPortWarningLead.
  ///
  /// In en, this message translates to:
  /// **'Caution:'**
  String get inavMspPortWarningLead;

  /// No description provided for @inavMspPortWarningText.
  ///
  /// In en, this message translates to:
  /// **'Putting MSP on more than two UART ports may interfere with USB communication. Consider removing MSP from a port where it is not needed.'**
  String get inavMspPortWarningText;

  /// No description provided for @inavLedStripLoading.
  ///
  /// In en, this message translates to:
  /// **'Loading LED Strip data (requires MSP2 LED_STRIP_CONFIG_EX)…'**
  String get inavLedStripLoading;

  /// No description provided for @inavLoadLedStrip.
  ///
  /// In en, this message translates to:
  /// **'Load LED Strip config'**
  String get inavLoadLedStrip;

  /// No description provided for @inavLedStripNoData.
  ///
  /// In en, this message translates to:
  /// **'Firmware did not return LED strip data.'**
  String get inavLedStripNoData;

  /// No description provided for @inavLedGrid.
  ///
  /// In en, this message translates to:
  /// **'LED grid (16×16)'**
  String get inavLedGrid;

  /// No description provided for @inavProperties.
  ///
  /// In en, this message translates to:
  /// **'Properties'**
  String get inavProperties;

  /// No description provided for @inavLedStripHint.
  ///
  /// In en, this message translates to:
  /// **'Grid edit, function, direction/color; save writes to EEPROM, optional reboot.'**
  String get inavLedStripHint;

  /// No description provided for @inavBaseFunction.
  ///
  /// In en, this message translates to:
  /// **'Base function'**
  String get inavBaseFunction;

  /// No description provided for @inavOverlays.
  ///
  /// In en, this message translates to:
  /// **'Overlays'**
  String get inavOverlays;

  /// No description provided for @inavDirections.
  ///
  /// In en, this message translates to:
  /// **'Directions'**
  String get inavDirections;

  /// No description provided for @inavColorIndex.
  ///
  /// In en, this message translates to:
  /// **'Color index'**
  String get inavColorIndex;

  /// No description provided for @inavParams.
  ///
  /// In en, this message translates to:
  /// **'Params (0..63)'**
  String get inavParams;

  /// No description provided for @inavBlackboxHint.
  ///
  /// In en, this message translates to:
  /// **'Storage status, Blackbox config; save writes to EEPROM. Confirm before erasing Dataflash.'**
  String get inavBlackboxHint;

  /// No description provided for @inavEraseDataflash.
  ///
  /// In en, this message translates to:
  /// **'Erase Dataflash'**
  String get inavEraseDataflash;

  /// No description provided for @inavDataflash.
  ///
  /// In en, this message translates to:
  /// **'Dataflash'**
  String get inavDataflash;

  /// No description provided for @inavSdcard.
  ///
  /// In en, this message translates to:
  /// **'SDCard'**
  String get inavSdcard;

  /// No description provided for @inavBlackboxNotSupported.
  ///
  /// In en, this message translates to:
  /// **'Firmware unsupported or not read'**
  String get inavBlackboxNotSupported;

  /// No description provided for @inavDevice.
  ///
  /// In en, this message translates to:
  /// **'Device'**
  String get inavDevice;

  /// No description provided for @inavRateNum.
  ///
  /// In en, this message translates to:
  /// **'Rate Num'**
  String get inavRateNum;

  /// No description provided for @inavRateDen.
  ///
  /// In en, this message translates to:
  /// **'Rate Den'**
  String get inavRateDen;

  /// No description provided for @inavIncludeFlagsHex.
  ///
  /// In en, this message translates to:
  /// **'Include flags (hex)'**
  String get inavIncludeFlagsHex;

  /// No description provided for @inavResetSettings.
  ///
  /// In en, this message translates to:
  /// **'Restore default settings'**
  String get inavResetSettings;

  /// No description provided for @inavSoftSerialWarning.
  ///
  /// In en, this message translates to:
  /// **'SoftSerial may be timing sensitive'**
  String get inavSoftSerialWarning;

  /// No description provided for @inavMsp.
  ///
  /// In en, this message translates to:
  /// **'MSP'**
  String get inavMsp;

  /// No description provided for @inavSetupHint.
  ///
  /// In en, this message translates to:
  /// **'Check attitude/sensor status and battery/GPS. Reset will reboot the FC; app will auto-reconnect.'**
  String get inavSetupHint;

  /// No description provided for @inavCalibMagTitle.
  ///
  /// In en, this message translates to:
  /// **'Compass calibration'**
  String get inavCalibMagTitle;

  /// No description provided for @inavCalibOpflowTitle.
  ///
  /// In en, this message translates to:
  /// **'Optic Flow Calibration'**
  String get inavCalibOpflowTitle;

  /// No description provided for @inavProcessing.
  ///
  /// In en, this message translates to:
  /// **'Processing…'**
  String get inavProcessing;

  /// No description provided for @inavCalibAccStartTitle.
  ///
  /// In en, this message translates to:
  /// **'Accelerometer Calibration'**
  String get inavCalibAccStartTitle;

  /// No description provided for @inavCalibAccStartContent.
  ///
  /// In en, this message translates to:
  /// **'Place flight controller in a position showed in image, then press \"Calibrate\" button again. Repeat for each of 6 position. Keep it stable during calibration.'**
  String get inavCalibAccStartContent;

  /// No description provided for @inavCalibAccDoneTitle.
  ///
  /// In en, this message translates to:
  /// **'Calibration finished'**
  String get inavCalibAccDoneTitle;

  /// No description provided for @inavCalibAccDoneContent.
  ///
  /// In en, this message translates to:
  /// **'Accelerometer calibration finished, check if values have been saved.'**
  String get inavCalibAccDoneContent;

  /// No description provided for @inavCalibAccTitle.
  ///
  /// In en, this message translates to:
  /// **'Accelerometer calibration'**
  String get inavCalibAccTitle;

  /// No description provided for @inavCalibAccNote.
  ///
  /// In en, this message translates to:
  /// **'Note: If the IMU is mounted in another angle or on the underside of the flight controller. Do the calibration steps with the IMU pointing as shown in the pictures, not the quad (otherwise calibration won´t work).'**
  String get inavCalibAccNote;

  /// No description provided for @inavCalibAccValues.
  ///
  /// In en, this message translates to:
  /// **'Accelerometer values'**
  String get inavCalibAccValues;

  /// No description provided for @inavCalibAccCalibrate.
  ///
  /// In en, this message translates to:
  /// **'Calibrate accelerometer'**
  String get inavCalibAccCalibrate;

  /// No description provided for @inavCalibAccReset.
  ///
  /// In en, this message translates to:
  /// **'Reset Accelerometer Calibration'**
  String get inavCalibAccReset;

  /// No description provided for @inavCalibMagStart.
  ///
  /// In en, this message translates to:
  /// **'Start compass calibration'**
  String get inavCalibMagStart;

  /// No description provided for @inavCalibOpflowStart.
  ///
  /// In en, this message translates to:
  /// **'Start optical flow calibration'**
  String get inavCalibOpflowStart;

  /// No description provided for @inavCalibMagButton.
  ///
  /// In en, this message translates to:
  /// **'Calibrate compass'**
  String get inavCalibMagButton;

  /// No description provided for @inavCalibOpflowButton.
  ///
  /// In en, this message translates to:
  /// **'Calibrate Optic Flow Sensor'**
  String get inavCalibOpflowButton;

  /// No description provided for @inavCalibMagHint.
  ///
  /// In en, this message translates to:
  /// **'After pressing the button you have 30 seconds to hold the model in the air and rotate it so that each side (front, back, left, right, top and bottom) points down towards the earth. Be sure that your compass is not near magnets or electromagnets when installed in the craft or performing the calibration.'**
  String get inavCalibMagHint;

  /// No description provided for @inavCalibOpflowHint.
  ///
  /// In en, this message translates to:
  /// **'After pressing the button you have 30 seconds to hold the model in the air and tilt it to the sides without moving it horizontally. The optic flow sensor needs to observe the surface at all times.'**
  String get inavCalibOpflowHint;

  /// No description provided for @inavModesHint.
  ///
  /// In en, this message translates to:
  /// **'Configure AUX channel and PWM range for each mode (Box). Save writes to EEPROM without reboot.'**
  String get inavModesHint;

  /// No description provided for @inavAddRange.
  ///
  /// In en, this message translates to:
  /// **'Add range'**
  String get inavAddRange;

  /// No description provided for @inavModeId.
  ///
  /// In en, this message translates to:
  /// **'Mode ID'**
  String get inavModeId;

  /// No description provided for @inavAuxChannel.
  ///
  /// In en, this message translates to:
  /// **'AUX channel'**
  String get inavAuxChannel;

  /// No description provided for @inavRange.
  ///
  /// In en, this message translates to:
  /// **'Range'**
  String get inavRange;

  /// No description provided for @inavFailsafeStage2Title.
  ///
  /// In en, this message translates to:
  /// **'Stage 2 failsafe settings'**
  String get inavFailsafeStage2Title;

  /// No description provided for @inavNoData.
  ///
  /// In en, this message translates to:
  /// **'No data'**
  String get inavNoData;

  /// No description provided for @inavFailsafeStage2Action.
  ///
  /// In en, this message translates to:
  /// **'Stage 2 failsafe action'**
  String get inavFailsafeStage2Action;

  /// No description provided for @inavFailsafeDelay.
  ///
  /// In en, this message translates to:
  /// **'Failsafe delay (dsec)'**
  String get inavFailsafeDelay;

  /// No description provided for @inavFailsafeThrottle.
  ///
  /// In en, this message translates to:
  /// **'Failsafe throttle (us)'**
  String get inavFailsafeThrottle;

  /// No description provided for @inavFailsafeOffDelay.
  ///
  /// In en, this message translates to:
  /// **'Failsafe off delay (dsec)'**
  String get inavFailsafeOffDelay;

  /// No description provided for @inavMinDistanceLimit.
  ///
  /// In en, this message translates to:
  /// **'Enable min distance limit'**
  String get inavMinDistanceLimit;

  /// No description provided for @inavMinDistanceCm.
  ///
  /// In en, this message translates to:
  /// **'Minimum distance (cm)'**
  String get inavMinDistanceCm;

  /// No description provided for @inavMinDistanceProc.
  ///
  /// In en, this message translates to:
  /// **'Minimum distance procedure'**
  String get inavMinDistanceProc;

  /// No description provided for @inavUseStage2.
  ///
  /// In en, this message translates to:
  /// **'Use Stage 2'**
  String get inavUseStage2;

  /// No description provided for @inavResetAndReboot.
  ///
  /// In en, this message translates to:
  /// **'Reset & Reboot'**
  String get inavResetAndReboot;

  /// No description provided for @inavConfirmReset.
  ///
  /// In en, this message translates to:
  /// **'Confirm reset settings'**
  String get inavConfirmReset;

  /// No description provided for @inavConfirmResetContent.
  ///
  /// In en, this message translates to:
  /// **'This will restore defaults and reboot the FC. Config may be lost. Continue?'**
  String get inavConfirmResetContent;

  /// No description provided for @inavCancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get inavCancel;

  /// No description provided for @inavClose.
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get inavClose;

  /// No description provided for @inavArmingChecks.
  ///
  /// In en, this message translates to:
  /// **'Pre-arm checks'**
  String get inavArmingChecks;

  /// No description provided for @inavBlockedUavNotLevel.
  ///
  /// In en, this message translates to:
  /// **'UAV level'**
  String get inavBlockedUavNotLevel;

  /// No description provided for @inavBlockedSensorsCalibrating.
  ///
  /// In en, this message translates to:
  /// **'Sensors calibrating'**
  String get inavBlockedSensorsCalibrating;

  /// No description provided for @inavBlockedSystemOverloaded.
  ///
  /// In en, this message translates to:
  /// **'CPU load'**
  String get inavBlockedSystemOverloaded;

  /// No description provided for @inavBlockedNavigationSafety.
  ///
  /// In en, this message translates to:
  /// **'Navigation safety'**
  String get inavBlockedNavigationSafety;

  /// No description provided for @inavBlockedCompassNotCalibrated.
  ///
  /// In en, this message translates to:
  /// **'Compass calibrated'**
  String get inavBlockedCompassNotCalibrated;

  /// No description provided for @inavBlockedAccelerometerNotCalibrated.
  ///
  /// In en, this message translates to:
  /// **'Accelerometer calibrated'**
  String get inavBlockedAccelerometerNotCalibrated;

  /// No description provided for @inavBlockedInvalidSetting.
  ///
  /// In en, this message translates to:
  /// **'Settings verified'**
  String get inavBlockedInvalidSetting;

  /// No description provided for @inavBlockedHardwareFailure.
  ///
  /// In en, this message translates to:
  /// **'Hardware OK'**
  String get inavBlockedHardwareFailure;

  /// No description provided for @inavItem.
  ///
  /// In en, this message translates to:
  /// **'Item'**
  String get inavItem;

  /// No description provided for @inavValue.
  ///
  /// In en, this message translates to:
  /// **'Value'**
  String get inavValue;

  /// No description provided for @inavCellCount.
  ///
  /// In en, this message translates to:
  /// **'Cell count'**
  String get inavCellCount;

  /// No description provided for @inavBatteryVoltage.
  ///
  /// In en, this message translates to:
  /// **'Battery voltage'**
  String get inavBatteryVoltage;

  /// No description provided for @inavBatteryPercent.
  ///
  /// In en, this message translates to:
  /// **'Battery percent'**
  String get inavBatteryPercent;

  /// No description provided for @inavBatteryRemaining.
  ///
  /// In en, this message translates to:
  /// **'Battery remaining'**
  String get inavBatteryRemaining;

  /// No description provided for @inavBatteryFullWhenPlugged.
  ///
  /// In en, this message translates to:
  /// **'Battery full when plugged'**
  String get inavBatteryFullWhenPlugged;

  /// No description provided for @inavUseCapacityThresholds.
  ///
  /// In en, this message translates to:
  /// **'Use capacity thresholds'**
  String get inavUseCapacityThresholds;

  /// No description provided for @inavPowerW.
  ///
  /// In en, this message translates to:
  /// **'Power'**
  String get inavPowerW;

  /// No description provided for @inavMahDrawn.
  ///
  /// In en, this message translates to:
  /// **'mAh drawn'**
  String get inavMahDrawn;

  /// No description provided for @inavWhDrawn.
  ///
  /// In en, this message translates to:
  /// **'Wh drawn'**
  String get inavWhDrawn;

  /// No description provided for @inavGpsFixType.
  ///
  /// In en, this message translates to:
  /// **'Fix type'**
  String get inavGpsFixType;

  /// No description provided for @inavGpsSatCount.
  ///
  /// In en, this message translates to:
  /// **'Satellites'**
  String get inavGpsSatCount;

  /// No description provided for @inavGpsLat.
  ///
  /// In en, this message translates to:
  /// **'Latitude'**
  String get inavGpsLat;

  /// No description provided for @inavGpsLon.
  ///
  /// In en, this message translates to:
  /// **'Longitude'**
  String get inavGpsLon;

  /// No description provided for @inavGpsFixNone.
  ///
  /// In en, this message translates to:
  /// **'NONE'**
  String get inavGpsFixNone;

  /// No description provided for @inavGpsFix2d.
  ///
  /// In en, this message translates to:
  /// **'2D'**
  String get inavGpsFix2d;

  /// No description provided for @inavGpsFix3d.
  ///
  /// In en, this message translates to:
  /// **'3D'**
  String get inavGpsFix3d;

  /// No description provided for @inavGpsStats.
  ///
  /// In en, this message translates to:
  /// **'GPS stats'**
  String get inavGpsStats;

  /// No description provided for @inavMap.
  ///
  /// In en, this message translates to:
  /// **'Map'**
  String get inavMap;

  /// No description provided for @inavGpsWaiting.
  ///
  /// In en, this message translates to:
  /// **'Waiting for GPS data…'**
  String get inavGpsWaiting;

  /// No description provided for @inavGpsAlt.
  ///
  /// In en, this message translates to:
  /// **'Altitude'**
  String get inavGpsAlt;

  /// No description provided for @inavGpsSpeed.
  ///
  /// In en, this message translates to:
  /// **'Speed'**
  String get inavGpsSpeed;

  /// No description provided for @inavGpsDistanceToHome.
  ///
  /// In en, this message translates to:
  /// **'Distance to home'**
  String get inavGpsDistanceToHome;

  /// No description provided for @inavGpsHdop.
  ///
  /// In en, this message translates to:
  /// **'HDOP'**
  String get inavGpsHdop;

  /// No description provided for @inavGpsEph.
  ///
  /// In en, this message translates to:
  /// **'EPH'**
  String get inavGpsEph;

  /// No description provided for @inavGpsEpv.
  ///
  /// In en, this message translates to:
  /// **'EPV'**
  String get inavGpsEpv;

  /// No description provided for @inavGpsUnknown.
  ///
  /// In en, this message translates to:
  /// **'Unknown ({n})'**
  String inavGpsUnknown(String n);

  /// No description provided for @inavGpsNotFound.
  ///
  /// In en, this message translates to:
  /// **'GPS not detected or disabled'**
  String get inavGpsNotFound;

  /// No description provided for @inavGpsNotRead.
  ///
  /// In en, this message translates to:
  /// **'GPS data not read'**
  String get inavGpsNotRead;

  /// No description provided for @inavWebView2Required.
  ///
  /// In en, this message translates to:
  /// **'3D requires WebView2 Runtime (Windows)'**
  String get inavWebView2Required;

  /// No description provided for @inavWebView2Hint.
  ///
  /// In en, this message translates to:
  /// **'Install Microsoft Edge WebView2 Runtime.'**
  String get inavWebView2Hint;

  /// No description provided for @inavSwitchTo2d.
  ///
  /// In en, this message translates to:
  /// **'Switch to 2D'**
  String get inavSwitchTo2d;

  /// No description provided for @inav3dLoadFailed.
  ///
  /// In en, this message translates to:
  /// **'3D load failed'**
  String get inav3dLoadFailed;

  /// No description provided for @inavRetry.
  ///
  /// In en, this message translates to:
  /// **'Retry'**
  String get inavRetry;

  /// No description provided for @inavInfo.
  ///
  /// In en, this message translates to:
  /// **'Info'**
  String get inavInfo;

  /// No description provided for @inavInstruments.
  ///
  /// In en, this message translates to:
  /// **'Instruments'**
  String get inavInstruments;

  /// No description provided for @inavSwitchTo3d.
  ///
  /// In en, this message translates to:
  /// **'Switch to 3D'**
  String get inavSwitchTo3d;

  /// No description provided for @inavAttitudeNotLoaded.
  ///
  /// In en, this message translates to:
  /// **'Attitude not loaded (requires MSP_ATTITUDE)'**
  String get inavAttitudeNotLoaded;

  /// No description provided for @inavAttitudeModel.
  ///
  /// In en, this message translates to:
  /// **'Attitude / Model'**
  String get inavAttitudeModel;

  /// No description provided for @inavSetupItem.
  ///
  /// In en, this message translates to:
  /// **'Item'**
  String get inavSetupItem;

  /// No description provided for @inavSetupX.
  ///
  /// In en, this message translates to:
  /// **'X'**
  String get inavSetupX;

  /// No description provided for @inavSetupY.
  ///
  /// In en, this message translates to:
  /// **'Y'**
  String get inavSetupY;

  /// No description provided for @inavSetupZ.
  ///
  /// In en, this message translates to:
  /// **'Z'**
  String get inavSetupZ;

  /// No description provided for @inavConfigHelpNote.
  ///
  /// In en, this message translates to:
  /// **'Configuration tree from INAV Setting API. Tap a group to expand. Save writes to EEPROM and reboots.'**
  String get inavConfigHelpNote;

  /// No description provided for @inavConfigPageHelp.
  ///
  /// In en, this message translates to:
  /// **'Configure sensor hardware, features, voltage/current meter, VTX, gimbal, headtracker, etc. Save writes to EEPROM and reboots; app will auto-reconnect.'**
  String get inavConfigPageHelp;

  /// No description provided for @inavReceiverHint.
  ///
  /// In en, this message translates to:
  /// **'Receiver type, channel map, RC smoothing. Save writes to EEPROM and reboots. Virtual joystick only when type is MSP.'**
  String get inavReceiverHint;

  /// No description provided for @inavRcChannels.
  ///
  /// In en, this message translates to:
  /// **'RC channels'**
  String get inavRcChannels;

  /// No description provided for @inavChannelMap.
  ///
  /// In en, this message translates to:
  /// **'Channel map (RC Map)'**
  String get inavChannelMap;

  /// No description provided for @inavVirtualJoystick.
  ///
  /// In en, this message translates to:
  /// **'Virtual joystick'**
  String get inavVirtualJoystick;

  /// No description provided for @inavVirtualJoystickTitle.
  ///
  /// In en, this message translates to:
  /// **'Virtual joystick'**
  String get inavVirtualJoystickTitle;

  /// No description provided for @inavVirtualJoystickHint.
  ///
  /// In en, this message translates to:
  /// **'INAV opens the virtual joystick in a new browser window for testing without a transmitter. This app does not provide a standalone joystick window; please use a real receiver or simulator when connecting.'**
  String get inavVirtualJoystickHint;

  /// No description provided for @inavOk.
  ///
  /// In en, this message translates to:
  /// **'OK'**
  String get inavOk;

  /// No description provided for @inavChannelShort.
  ///
  /// In en, this message translates to:
  /// **'CH{number}'**
  String inavChannelShort(String number);

  /// No description provided for @inavAxisRoll.
  ///
  /// In en, this message translates to:
  /// **'ROLL'**
  String get inavAxisRoll;

  /// No description provided for @inavAxisPitch.
  ///
  /// In en, this message translates to:
  /// **'PITCH'**
  String get inavAxisPitch;

  /// No description provided for @inavAxisYaw.
  ///
  /// In en, this message translates to:
  /// **'YAW'**
  String get inavAxisYaw;

  /// No description provided for @inavAxisThrottle.
  ///
  /// In en, this message translates to:
  /// **'THROTTLE'**
  String get inavAxisThrottle;

  /// No description provided for @inavNotRead.
  ///
  /// In en, this message translates to:
  /// **'Not read'**
  String get inavNotRead;

  /// No description provided for @inavStep.
  ///
  /// In en, this message translates to:
  /// **'Step'**
  String get inavStep;

  /// No description provided for @inavStepNumber.
  ///
  /// In en, this message translates to:
  /// **'Step {number}'**
  String inavStepNumber(Object number);

  /// No description provided for @inavProject.
  ///
  /// In en, this message translates to:
  /// **'Project'**
  String get inavProject;

  /// No description provided for @inavMagCalibrated.
  ///
  /// In en, this message translates to:
  /// **'Compass calibrated'**
  String get inavMagCalibrated;

  /// No description provided for @inavCfgSensors.
  ///
  /// In en, this message translates to:
  /// **'Sensors'**
  String get inavCfgSensors;

  /// No description provided for @inavCfgAccelerometer.
  ///
  /// In en, this message translates to:
  /// **'Accelerometer'**
  String get inavCfgAccelerometer;

  /// No description provided for @inavCfgMagnetometer.
  ///
  /// In en, this message translates to:
  /// **'Magnetometer'**
  String get inavCfgMagnetometer;

  /// No description provided for @inavCfgBarometer.
  ///
  /// In en, this message translates to:
  /// **'Barometer'**
  String get inavCfgBarometer;

  /// No description provided for @inavCfgPitot.
  ///
  /// In en, this message translates to:
  /// **'Pitot'**
  String get inavCfgPitot;

  /// No description provided for @inavCfgRangefinder.
  ///
  /// In en, this message translates to:
  /// **'Rangefinder'**
  String get inavCfgRangefinder;

  /// No description provided for @inavCfgOpticalFlow.
  ///
  /// In en, this message translates to:
  /// **'Optical flow'**
  String get inavCfgOpticalFlow;

  /// No description provided for @inavCfgI2cSpeed.
  ///
  /// In en, this message translates to:
  /// **'I2C speed'**
  String get inavCfgI2cSpeed;

  /// No description provided for @inavCfgI2c400Warning.
  ///
  /// In en, this message translates to:
  /// **'Use 800KHZ recommended (some hardware may have I2C errors at 400KHZ).'**
  String get inavCfgI2c400Warning;

  /// No description provided for @inavCfgI2cLowWarning.
  ///
  /// In en, this message translates to:
  /// **'I2C speed too low, may cause sensor communication issues.'**
  String get inavCfgI2cLowWarning;

  /// No description provided for @inavCfgFeatures.
  ///
  /// In en, this message translates to:
  /// **'Features'**
  String get inavCfgFeatures;

  /// No description provided for @inavCfgVoltageCurrent.
  ///
  /// In en, this message translates to:
  /// **'Voltage / Current sensor'**
  String get inavCfgVoltageCurrent;

  /// No description provided for @inavCfgVoltageMeterType.
  ///
  /// In en, this message translates to:
  /// **'Voltage meter type'**
  String get inavCfgVoltageMeterType;

  /// No description provided for @inavCfgBatteryScale.
  ///
  /// In en, this message translates to:
  /// **'Battery scale (vbatscale)'**
  String get inavCfgBatteryScale;

  /// No description provided for @inavCfgBatteryVoltage.
  ///
  /// In en, this message translates to:
  /// **'Battery voltage'**
  String get inavCfgBatteryVoltage;

  /// No description provided for @inavCfgBatteryCurrent.
  ///
  /// In en, this message translates to:
  /// **'Battery current'**
  String get inavCfgBatteryCurrent;

  /// No description provided for @inavCfgVoltageSource.
  ///
  /// In en, this message translates to:
  /// **'Voltage source'**
  String get inavCfgVoltageSource;

  /// No description provided for @inavCfgRaw.
  ///
  /// In en, this message translates to:
  /// **'Raw'**
  String get inavCfgRaw;

  /// No description provided for @inavCfgSagCompensated.
  ///
  /// In en, this message translates to:
  /// **'Sag compensated'**
  String get inavCfgSagCompensated;

  /// No description provided for @inavCfgCurrentMeterType.
  ///
  /// In en, this message translates to:
  /// **'Current meter type'**
  String get inavCfgCurrentMeterType;

  /// No description provided for @inavCfgCurrentScale.
  ///
  /// In en, this message translates to:
  /// **'Current scale'**
  String get inavCfgCurrentScale;

  /// No description provided for @inavCfgCurrentOffset.
  ///
  /// In en, this message translates to:
  /// **'Current offset'**
  String get inavCfgCurrentOffset;

  /// No description provided for @inavCfgCurrentMeterNotRead.
  ///
  /// In en, this message translates to:
  /// **'Firmware did not return CURRENT_METER_CONFIG.'**
  String get inavCfgCurrentMeterNotRead;

  /// No description provided for @inavCfgBatterySettings.
  ///
  /// In en, this message translates to:
  /// **'Battery settings'**
  String get inavCfgBatterySettings;

  /// No description provided for @inavCfgMiscNotRead.
  ///
  /// In en, this message translates to:
  /// **'MISC config not read.'**
  String get inavCfgMiscNotRead;

  /// No description provided for @inavCfgCells.
  ///
  /// In en, this message translates to:
  /// **'Cells (bat_cells)'**
  String get inavCfgCells;

  /// No description provided for @inavCfgCellDetectVoltage.
  ///
  /// In en, this message translates to:
  /// **'Cell detect voltage'**
  String get inavCfgCellDetectVoltage;

  /// No description provided for @inavCfgMinCellVoltage.
  ///
  /// In en, this message translates to:
  /// **'Min cell voltage'**
  String get inavCfgMinCellVoltage;

  /// No description provided for @inavCfgMaxCellVoltage.
  ///
  /// In en, this message translates to:
  /// **'Max cell voltage'**
  String get inavCfgMaxCellVoltage;

  /// No description provided for @inavCfgWarningCellVoltage.
  ///
  /// In en, this message translates to:
  /// **'Warning cell voltage'**
  String get inavCfgWarningCellVoltage;

  /// No description provided for @inavCfgCapacityUnit.
  ///
  /// In en, this message translates to:
  /// **'Capacity unit'**
  String get inavCfgCapacityUnit;

  /// No description provided for @inavCfgMah.
  ///
  /// In en, this message translates to:
  /// **'mAh'**
  String get inavCfgMah;

  /// No description provided for @inavCfgMwh.
  ///
  /// In en, this message translates to:
  /// **'mWh'**
  String get inavCfgMwh;

  /// No description provided for @inavCfgCapacity.
  ///
  /// In en, this message translates to:
  /// **'Capacity'**
  String get inavCfgCapacity;

  /// No description provided for @inavCfgCapacityWarning.
  ///
  /// In en, this message translates to:
  /// **'Capacity warning (%)'**
  String get inavCfgCapacityWarning;

  /// No description provided for @inavCfgCapacityCritical.
  ///
  /// In en, this message translates to:
  /// **'Capacity critical (%)'**
  String get inavCfgCapacityCritical;

  /// No description provided for @inavCfgVtx.
  ///
  /// In en, this message translates to:
  /// **'VTX'**
  String get inavCfgVtx;

  /// No description provided for @inavCfgVtxNote.
  ///
  /// In en, this message translates to:
  /// **'Only fly with a VTX where it is legal to do so. Always consult the VTX user manual and local regulations!'**
  String get inavCfgVtxNote;

  /// No description provided for @inavCfgVtxBand.
  ///
  /// In en, this message translates to:
  /// **'Band'**
  String get inavCfgVtxBand;

  /// No description provided for @inavCfgVtxChannel.
  ///
  /// In en, this message translates to:
  /// **'Channel'**
  String get inavCfgVtxChannel;

  /// No description provided for @inavCfgVtxPower.
  ///
  /// In en, this message translates to:
  /// **'Power level'**
  String get inavCfgVtxPower;

  /// No description provided for @inavCfgVtxLowPowerDisarm.
  ///
  /// In en, this message translates to:
  /// **'Switch to low power on disarm'**
  String get inavCfgVtxLowPowerDisarm;

  /// No description provided for @inavCfgGimbal.
  ///
  /// In en, this message translates to:
  /// **'Gimbal'**
  String get inavCfgGimbal;

  /// No description provided for @inavCfgSensitivity.
  ///
  /// In en, this message translates to:
  /// **'Sensitivity'**
  String get inavCfgSensitivity;

  /// No description provided for @inavCfgPanChannel.
  ///
  /// In en, this message translates to:
  /// **'Pan channel'**
  String get inavCfgPanChannel;

  /// No description provided for @inavCfgTiltChannel.
  ///
  /// In en, this message translates to:
  /// **'Tilt channel'**
  String get inavCfgTiltChannel;

  /// No description provided for @inavCfgRollChannel.
  ///
  /// In en, this message translates to:
  /// **'Roll channel'**
  String get inavCfgRollChannel;

  /// No description provided for @inavCfgHeadtracker.
  ///
  /// In en, this message translates to:
  /// **'Headtracker'**
  String get inavCfgHeadtracker;

  /// No description provided for @inavCfgType.
  ///
  /// In en, this message translates to:
  /// **'Type'**
  String get inavCfgType;

  /// No description provided for @inavCfgPanRatio.
  ///
  /// In en, this message translates to:
  /// **'Pan ratio'**
  String get inavCfgPanRatio;

  /// No description provided for @inavCfgTiltRatio.
  ///
  /// In en, this message translates to:
  /// **'Tilt ratio'**
  String get inavCfgTiltRatio;

  /// No description provided for @inavCfgRollRatio.
  ///
  /// In en, this message translates to:
  /// **'Roll ratio'**
  String get inavCfgRollRatio;

  /// No description provided for @inavCfgNotSupported.
  ///
  /// In en, this message translates to:
  /// **'not supported'**
  String get inavCfgNotSupported;

  /// No description provided for @inavCfgLabelNotRead.
  ///
  /// In en, this message translates to:
  /// **'{label} not read'**
  String inavCfgLabelNotRead(Object label);

  /// No description provided for @inavRcReceiverType.
  ///
  /// In en, this message translates to:
  /// **'Receiver type'**
  String get inavRcReceiverType;

  /// No description provided for @inavRcSerialRx.
  ///
  /// In en, this message translates to:
  /// **'Serial RX'**
  String get inavRcSerialRx;

  /// No description provided for @inavRcSerialRxInverted.
  ///
  /// In en, this message translates to:
  /// **'Serial RX inverted'**
  String get inavRcSerialRxInverted;

  /// No description provided for @inavRcSerialRxHalfduplex.
  ///
  /// In en, this message translates to:
  /// **'Serial RX half-duplex'**
  String get inavRcSerialRxHalfduplex;

  /// No description provided for @inavRcFrSkyOptions.
  ///
  /// In en, this message translates to:
  /// **'FrSky options'**
  String get inavRcFrSkyOptions;

  /// No description provided for @inavRcFrskyPitchRoll.
  ///
  /// In en, this message translates to:
  /// **'FrSky pitch/roll'**
  String get inavRcFrskyPitchRoll;

  /// No description provided for @inavRcSmartportFuelUnit.
  ///
  /// In en, this message translates to:
  /// **'SmartPort fuel unit'**
  String get inavRcSmartportFuelUnit;

  /// No description provided for @inavRcMapNote.
  ///
  /// In en, this message translates to:
  /// **'Map ROLL/PITCH/YAW/THROTTLE to RC channels. Save writes MSP_RX_MAP and reboots.'**
  String get inavRcMapNote;

  /// No description provided for @inavRcConfigNotRead.
  ///
  /// In en, this message translates to:
  /// **'Receiver config not read'**
  String get inavRcConfigNotRead;

  /// No description provided for @inavRcNoData.
  ///
  /// In en, this message translates to:
  /// **'No RC data'**
  String get inavRcNoData;

  /// No description provided for @inavRcMapTo.
  ///
  /// In en, this message translates to:
  /// **'Map to'**
  String get inavRcMapTo;

  /// No description provided for @inavRcDeadband.
  ///
  /// In en, this message translates to:
  /// **'RC deadband'**
  String get inavRcDeadband;

  /// No description provided for @inavRcDeadbandLabel.
  ///
  /// In en, this message translates to:
  /// **'Remote control deadband'**
  String get inavRcDeadbandLabel;

  /// No description provided for @inavRcYawDeadband.
  ///
  /// In en, this message translates to:
  /// **'Yaw deadband'**
  String get inavRcYawDeadband;

  /// No description provided for @inavRcRssiSmooth.
  ///
  /// In en, this message translates to:
  /// **'RSSI & RC smoothing'**
  String get inavRcRssiSmooth;

  /// No description provided for @inavRcRssiChannel.
  ///
  /// In en, this message translates to:
  /// **'RSSI channel'**
  String get inavRcRssiChannel;

  /// No description provided for @inavRcRssiSource.
  ///
  /// In en, this message translates to:
  /// **'RSSI source'**
  String get inavRcRssiSource;

  /// No description provided for @inavRcSmoothing.
  ///
  /// In en, this message translates to:
  /// **'RC smoothing'**
  String get inavRcSmoothing;

  /// No description provided for @inavRcThrottle.
  ///
  /// In en, this message translates to:
  /// **'Throttle'**
  String get inavRcThrottle;

  /// No description provided for @inavRcThrottleMid.
  ///
  /// In en, this message translates to:
  /// **'Throttle midpoint'**
  String get inavRcThrottleMid;

  /// No description provided for @inavRcThrottleExpo.
  ///
  /// In en, this message translates to:
  /// **'Throttle expo'**
  String get inavRcThrottleExpo;

  /// No description provided for @inavModesHideUnused.
  ///
  /// In en, this message translates to:
  /// **'Hide unused modes'**
  String get inavModesHideUnused;

  /// No description provided for @inavModesConfig.
  ///
  /// In en, this message translates to:
  /// **'Mode configuration'**
  String get inavModesConfig;

  /// No description provided for @inavModesOther.
  ///
  /// In en, this message translates to:
  /// **'Other'**
  String get inavModesOther;

  /// No description provided for @inavModesNoData.
  ///
  /// In en, this message translates to:
  /// **'No mode data'**
  String get inavModesNoData;

  /// No description provided for @inavModesNoDataHint.
  ///
  /// In en, this message translates to:
  /// **'Tap refresh or add a mode range'**
  String get inavModesNoDataHint;

  /// No description provided for @inavCfgFeatureGeozone.
  ///
  /// In en, this message translates to:
  /// **'Geozone'**
  String get inavCfgFeatureGeozone;

  /// No description provided for @inavCfgFeatureFwAutotrim.
  ///
  /// In en, this message translates to:
  /// **'FW Autotrim'**
  String get inavCfgFeatureFwAutotrim;

  /// No description provided for @inavCfgFeatureBatProfileAutoswitch.
  ///
  /// In en, this message translates to:
  /// **'Battery profile autoswitch'**
  String get inavCfgFeatureBatProfileAutoswitch;

  /// No description provided for @inavCfgFeatureThrVbatComp.
  ///
  /// In en, this message translates to:
  /// **'Throttle VBAT compensation'**
  String get inavCfgFeatureThrVbatComp;

  /// No description provided for @inavCfgFeatureTxProfSel.
  ///
  /// In en, this message translates to:
  /// **'TX profile select'**
  String get inavCfgFeatureTxProfSel;

  /// No description provided for @inavCfgFeatureFwLaunch.
  ///
  /// In en, this message translates to:
  /// **'FW launch'**
  String get inavCfgFeatureFwLaunch;

  /// No description provided for @inavCfgFeatureAirmode.
  ///
  /// In en, this message translates to:
  /// **'Airmode'**
  String get inavCfgFeatureAirmode;

  /// No description provided for @inavCfgFeatureOsd.
  ///
  /// In en, this message translates to:
  /// **'OSD'**
  String get inavCfgFeatureOsd;

  /// No description provided for @inavCfgFeatureSoftspi.
  ///
  /// In en, this message translates to:
  /// **'Soft SPI'**
  String get inavCfgFeatureSoftspi;

  /// No description provided for @inavCfgFeaturePwmOutputEnable.
  ///
  /// In en, this message translates to:
  /// **'PWM output enable'**
  String get inavCfgFeaturePwmOutputEnable;

  /// No description provided for @inavCfgFeatureBlackbox.
  ///
  /// In en, this message translates to:
  /// **'Blackbox'**
  String get inavCfgFeatureBlackbox;

  /// No description provided for @inavCfgFeatureDashboard.
  ///
  /// In en, this message translates to:
  /// **'Dashboard'**
  String get inavCfgFeatureDashboard;

  /// No description provided for @inavCfgFeatureLedStrip.
  ///
  /// In en, this message translates to:
  /// **'LED strip'**
  String get inavCfgFeatureLedStrip;

  /// No description provided for @inavCfgFeatureRssiAdc.
  ///
  /// In en, this message translates to:
  /// **'RSSI ADC'**
  String get inavCfgFeatureRssiAdc;

  /// No description provided for @inavCfgFeatureReversibleMotors.
  ///
  /// In en, this message translates to:
  /// **'Reversible motors'**
  String get inavCfgFeatureReversibleMotors;

  /// No description provided for @inavCfgFeatureTelemetry.
  ///
  /// In en, this message translates to:
  /// **'Telemetry'**
  String get inavCfgFeatureTelemetry;

  /// No description provided for @inavCfgFeatureGps.
  ///
  /// In en, this message translates to:
  /// **'GPS'**
  String get inavCfgFeatureGps;

  /// No description provided for @inavCfgFeatureSoftserial.
  ///
  /// In en, this message translates to:
  /// **'Soft serial'**
  String get inavCfgFeatureSoftserial;

  /// No description provided for @inavCfgFeatureVbat.
  ///
  /// In en, this message translates to:
  /// **'VBAT'**
  String get inavCfgFeatureVbat;

  /// No description provided for @inavCfgFeatureCurrentMeter.
  ///
  /// In en, this message translates to:
  /// **'Current meter'**
  String get inavCfgFeatureCurrentMeter;

  /// No description provided for @inavAdvTuningTitle.
  ///
  /// In en, this message translates to:
  /// **'Advanced tuning'**
  String get inavAdvTuningTitle;

  /// No description provided for @inavAdvTuningRefresh.
  ///
  /// In en, this message translates to:
  /// **'Refresh'**
  String get inavAdvTuningRefresh;

  /// No description provided for @inavAdvTuningRefreshBusy.
  ///
  /// In en, this message translates to:
  /// **'Refreshing…'**
  String get inavAdvTuningRefreshBusy;

  /// No description provided for @inavAdvTuningSaveReboot.
  ///
  /// In en, this message translates to:
  /// **'Save and reboot'**
  String get inavAdvTuningSaveReboot;

  /// No description provided for @inavAdvTuningSaveBusy.
  ///
  /// In en, this message translates to:
  /// **'Saving…'**
  String get inavAdvTuningSaveBusy;

  /// No description provided for @inavAdvTuningSubtitleFw.
  ///
  /// In en, this message translates to:
  /// **'Fixed wing tuning'**
  String get inavAdvTuningSubtitleFw;

  /// No description provided for @inavAdvTuningSubtitleMr.
  ///
  /// In en, this message translates to:
  /// **'Multirotor tuning'**
  String get inavAdvTuningSubtitleMr;

  /// No description provided for @inavAdvTuningSubtitleGeneric.
  ///
  /// In en, this message translates to:
  /// **'Generic tuning'**
  String get inavAdvTuningSubtitleGeneric;

  /// No description provided for @inavAdvTuningHeaderAirplane.
  ///
  /// In en, this message translates to:
  /// **'Airplane advanced tuning'**
  String get inavAdvTuningHeaderAirplane;

  /// No description provided for @inavAdvTuningHeaderMultirotor.
  ///
  /// In en, this message translates to:
  /// **'Multirotor advanced tuning'**
  String get inavAdvTuningHeaderMultirotor;

  /// No description provided for @inavAdvTuningHeaderGeneric.
  ///
  /// In en, this message translates to:
  /// **'Advanced tuning: Generic settings'**
  String get inavAdvTuningHeaderGeneric;

  /// No description provided for @inavConfigurationFeatureEnabled.
  ///
  /// In en, this message translates to:
  /// **'Enabled'**
  String get inavConfigurationFeatureEnabled;

  /// No description provided for @speedNavigationSettings.
  ///
  /// In en, this message translates to:
  /// **'Speed and Navigation'**
  String get speedNavigationSettings;

  /// No description provided for @cruiseSpeed.
  ///
  /// In en, this message translates to:
  /// **'Cruise Speed'**
  String get cruiseSpeed;

  /// No description provided for @cruiseSpeedDescription.
  ///
  /// In en, this message translates to:
  /// **'Target speed in auto mode'**
  String get cruiseSpeedDescription;

  /// No description provided for @waypointOvershoot.
  ///
  /// In en, this message translates to:
  /// **'Waypoint Overshoot'**
  String get waypointOvershoot;

  /// No description provided for @waypointOvershootDescription.
  ///
  /// In en, this message translates to:
  /// **'Maximum distance allowed to pass waypoint'**
  String get waypointOvershootDescription;

  /// No description provided for @navl1Period.
  ///
  /// In en, this message translates to:
  /// **'L1 Period'**
  String get navl1Period;

  /// No description provided for @navl1PeriodDescription.
  ///
  /// In en, this message translates to:
  /// **'L1 controller period, affects turn smoothness'**
  String get navl1PeriodDescription;

  /// No description provided for @navl1Damping.
  ///
  /// In en, this message translates to:
  /// **'L1 Damping'**
  String get navl1Damping;

  /// No description provided for @navl1DampingDescription.
  ///
  /// In en, this message translates to:
  /// **'L1 controller damping factor'**
  String get navl1DampingDescription;

  /// No description provided for @turnRadius.
  ///
  /// In en, this message translates to:
  /// **'Turn Radius'**
  String get turnRadius;

  /// No description provided for @turnRadiusDescription.
  ///
  /// In en, this message translates to:
  /// **'Vehicle minimum turn radius, 0 for default'**
  String get turnRadiusDescription;

  /// No description provided for @turnMaxG.
  ///
  /// In en, this message translates to:
  /// **'Max Turn G-Force'**
  String get turnMaxG;

  /// No description provided for @turnMaxGDescription.
  ///
  /// In en, this message translates to:
  /// **'Maximum lateral acceleration during turns'**
  String get turnMaxGDescription;

  /// No description provided for @throttleSettings.
  ///
  /// In en, this message translates to:
  /// **'Throttle Settings'**
  String get throttleSettings;

  /// No description provided for @cruiseThrottle.
  ///
  /// In en, this message translates to:
  /// **'Cruise Throttle'**
  String get cruiseThrottle;

  /// No description provided for @cruiseThrottleDescription.
  ///
  /// In en, this message translates to:
  /// **'Cruise throttle in auto mode'**
  String get cruiseThrottleDescription;

  /// No description provided for @throttleMin.
  ///
  /// In en, this message translates to:
  /// **'Min Throttle'**
  String get throttleMin;

  /// No description provided for @throttleMinDescription.
  ///
  /// In en, this message translates to:
  /// **'Minimum throttle output'**
  String get throttleMinDescription;

  /// No description provided for @throttleMax.
  ///
  /// In en, this message translates to:
  /// **'Max Throttle'**
  String get throttleMax;

  /// No description provided for @throttleMaxDescription.
  ///
  /// In en, this message translates to:
  /// **'Maximum throttle output'**
  String get throttleMaxDescription;

  /// No description provided for @auxChannelSettings.
  ///
  /// In en, this message translates to:
  /// **'Aux Channel Settings'**
  String get auxChannelSettings;

  /// No description provided for @ch7Option.
  ///
  /// In en, this message translates to:
  /// **'Channel 7 Option'**
  String get ch7Option;

  /// No description provided for @ch7OptionDescription.
  ///
  /// In en, this message translates to:
  /// **'RC7/AUX1 channel function option'**
  String get ch7OptionDescription;

  /// No description provided for @ch8Option.
  ///
  /// In en, this message translates to:
  /// **'Channel 8 Option'**
  String get ch8Option;

  /// No description provided for @ch8OptionDescription.
  ///
  /// In en, this message translates to:
  /// **'RC8/AUX2 channel function option'**
  String get ch8OptionDescription;

  /// No description provided for @ch9Option.
  ///
  /// In en, this message translates to:
  /// **'Channel 9 Option'**
  String get ch9Option;

  /// No description provided for @ch9OptionDescription.
  ///
  /// In en, this message translates to:
  /// **'RC9/AUX3 channel function option'**
  String get ch9OptionDescription;

  /// No description provided for @ch10Option.
  ///
  /// In en, this message translates to:
  /// **'Channel 10 Option'**
  String get ch10Option;

  /// No description provided for @ch10OptionDescription.
  ///
  /// In en, this message translates to:
  /// **'RC10/AUX4 channel function option'**
  String get ch10OptionDescription;

  /// No description provided for @roverPresetTitle.
  ///
  /// In en, this message translates to:
  /// **'Rover/Boat Preset'**
  String get roverPresetTitle;

  /// No description provided for @roverPresetSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Select vehicle type and size, apply optimized parameters'**
  String get roverPresetSubtitle;

  /// No description provided for @roverPresetSelectType.
  ///
  /// In en, this message translates to:
  /// **'1. Select Vehicle Type'**
  String get roverPresetSelectType;

  /// No description provided for @roverPresetSelectSteering.
  ///
  /// In en, this message translates to:
  /// **'2. Select Steering Mode'**
  String get roverPresetSelectSteering;

  /// No description provided for @roverPresetSelectDrive.
  ///
  /// In en, this message translates to:
  /// **'3. Select Drive Mode'**
  String get roverPresetSelectDrive;

  /// No description provided for @roverPresetSelectSize.
  ///
  /// In en, this message translates to:
  /// **'4. Select Size'**
  String get roverPresetSelectSize;

  /// No description provided for @roverPresetPreview.
  ///
  /// In en, this message translates to:
  /// **'Parameter Preview'**
  String get roverPresetPreview;

  /// No description provided for @roverPresetWiring.
  ///
  /// In en, this message translates to:
  /// **'Wiring Instructions'**
  String get roverPresetWiring;

  /// No description provided for @roverPresetApply.
  ///
  /// In en, this message translates to:
  /// **'Apply Parameters'**
  String get roverPresetApply;

  /// No description provided for @roverPresetApplying.
  ///
  /// In en, this message translates to:
  /// **'Applying...'**
  String get roverPresetApplying;

  /// No description provided for @roverPresetCancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get roverPresetCancel;

  /// No description provided for @roverPresetServo1.
  ///
  /// In en, this message translates to:
  /// **'SERVO1'**
  String get roverPresetServo1;

  /// No description provided for @roverPresetServo2.
  ///
  /// In en, this message translates to:
  /// **'SERVO2'**
  String get roverPresetServo2;

  /// No description provided for @roverPresetServo3.
  ///
  /// In en, this message translates to:
  /// **'SERVO3'**
  String get roverPresetServo3;

  /// No description provided for @roverPresetServo4.
  ///
  /// In en, this message translates to:
  /// **'SERVO4'**
  String get roverPresetServo4;

  /// No description provided for @roverPresetWiringDiagram.
  ///
  /// In en, this message translates to:
  /// **'Servo Wiring Layout'**
  String get roverPresetWiringDiagram;

  /// No description provided for @roverPresetServoConfig.
  ///
  /// In en, this message translates to:
  /// **'SERVO Channel Configuration'**
  String get roverPresetServoConfig;

  /// No description provided for @roverPresetParamCount.
  ///
  /// In en, this message translates to:
  /// **'{count} parameters will be applied'**
  String roverPresetParamCount(Object count);

  /// No description provided for @missionTemplate.
  ///
  /// In en, this message translates to:
  /// **'Template'**
  String get missionTemplate;

  /// No description provided for @missionTemplateEditorTitle.
  ///
  /// In en, this message translates to:
  /// **'Template Editor'**
  String get missionTemplateEditorTitle;

  /// No description provided for @missionTemplateEditorSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Configure preset geometry and generate waypoints'**
  String get missionTemplateEditorSubtitle;

  /// No description provided for @missionTemplateShapeType.
  ///
  /// In en, this message translates to:
  /// **'Shape'**
  String get missionTemplateShapeType;

  /// No description provided for @missionTemplateShapeParams.
  ///
  /// In en, this message translates to:
  /// **'Parameters'**
  String get missionTemplateShapeParams;

  /// No description provided for @missionTemplateReferencePoint.
  ///
  /// In en, this message translates to:
  /// **'Reference Point'**
  String get missionTemplateReferencePoint;

  /// No description provided for @missionTemplateReferenceHome.
  ///
  /// In en, this message translates to:
  /// **'HOME'**
  String get missionTemplateReferenceHome;

  /// No description provided for @missionTemplateReferenceMapCenter.
  ///
  /// In en, this message translates to:
  /// **'Map Center'**
  String get missionTemplateReferenceMapCenter;

  /// No description provided for @missionTemplateReferenceSelectedWaypoint.
  ///
  /// In en, this message translates to:
  /// **'Selected Waypoint'**
  String get missionTemplateReferenceSelectedWaypoint;

  /// No description provided for @missionTemplateBasicSettings.
  ///
  /// In en, this message translates to:
  /// **'Basic Settings'**
  String get missionTemplateBasicSettings;

  /// No description provided for @missionTemplateWaypointAltitude.
  ///
  /// In en, this message translates to:
  /// **'Waypoint Altitude'**
  String get missionTemplateWaypointAltitude;

  /// No description provided for @missionTemplateHorizontalSpeed.
  ///
  /// In en, this message translates to:
  /// **'Horizontal Speed'**
  String get missionTemplateHorizontalSpeed;

  /// No description provided for @missionTemplateVerticalSpeed.
  ///
  /// In en, this message translates to:
  /// **'Vertical Speed'**
  String get missionTemplateVerticalSpeed;

  /// No description provided for @missionTemplateShapeCircle.
  ///
  /// In en, this message translates to:
  /// **'Circle'**
  String get missionTemplateShapeCircle;

  /// No description provided for @missionTemplateShapeHexagon.
  ///
  /// In en, this message translates to:
  /// **'Hexagon'**
  String get missionTemplateShapeHexagon;

  /// No description provided for @missionTemplateShapeBow.
  ///
  /// In en, this message translates to:
  /// **'Bow'**
  String get missionTemplateShapeBow;

  /// No description provided for @missionTemplateShapeStar.
  ///
  /// In en, this message translates to:
  /// **'Star'**
  String get missionTemplateShapeStar;

  /// No description provided for @missionTemplateDiameter.
  ///
  /// In en, this message translates to:
  /// **'Circle Diameter'**
  String get missionTemplateDiameter;

  /// No description provided for @missionTemplateSideLength.
  ///
  /// In en, this message translates to:
  /// **'Side Length'**
  String get missionTemplateSideLength;

  /// No description provided for @missionTemplateLength.
  ///
  /// In en, this message translates to:
  /// **'Length'**
  String get missionTemplateLength;

  /// No description provided for @missionTemplateWidth.
  ///
  /// In en, this message translates to:
  /// **'Width'**
  String get missionTemplateWidth;

  /// No description provided for @missionTemplateWaypointCount.
  ///
  /// In en, this message translates to:
  /// **'Waypoint Count'**
  String get missionTemplateWaypointCount;

  /// No description provided for @missionTemplateDirection.
  ///
  /// In en, this message translates to:
  /// **'Direction'**
  String get missionTemplateDirection;

  /// No description provided for @missionTemplateClockwise.
  ///
  /// In en, this message translates to:
  /// **'Clockwise'**
  String get missionTemplateClockwise;

  /// No description provided for @missionTemplateCounterClockwise.
  ///
  /// In en, this message translates to:
  /// **'Counterclockwise'**
  String get missionTemplateCounterClockwise;

  /// No description provided for @missionTemplateStartPoint.
  ///
  /// In en, this message translates to:
  /// **'Start Point'**
  String get missionTemplateStartPoint;

  /// No description provided for @missionTemplateTop.
  ///
  /// In en, this message translates to:
  /// **'Top'**
  String get missionTemplateTop;

  /// No description provided for @missionTemplateRight.
  ///
  /// In en, this message translates to:
  /// **'Right'**
  String get missionTemplateRight;

  /// No description provided for @missionTemplateBottom.
  ///
  /// In en, this message translates to:
  /// **'Bottom'**
  String get missionTemplateBottom;

  /// No description provided for @missionTemplateLeft.
  ///
  /// In en, this message translates to:
  /// **'Left'**
  String get missionTemplateLeft;

  /// No description provided for @missionTemplateType.
  ///
  /// In en, this message translates to:
  /// **'Type'**
  String get missionTemplateType;

  /// No description provided for @missionTemplateHexFlatTop.
  ///
  /// In en, this message translates to:
  /// **'Flat Top'**
  String get missionTemplateHexFlatTop;

  /// No description provided for @missionTemplateHexPointyTop.
  ///
  /// In en, this message translates to:
  /// **'Pointy Top'**
  String get missionTemplateHexPointyTop;

  /// No description provided for @missionTemplateTopLeft.
  ///
  /// In en, this message translates to:
  /// **'Top Left'**
  String get missionTemplateTopLeft;

  /// No description provided for @missionTemplateTopRight.
  ///
  /// In en, this message translates to:
  /// **'Top Right'**
  String get missionTemplateTopRight;

  /// No description provided for @missionTemplateBottomLeft.
  ///
  /// In en, this message translates to:
  /// **'Bottom Left'**
  String get missionTemplateBottomLeft;

  /// No description provided for @missionTemplateBottomRight.
  ///
  /// In en, this message translates to:
  /// **'Bottom Right'**
  String get missionTemplateBottomRight;

  /// No description provided for @missionTemplateGenerateWaypoints.
  ///
  /// In en, this message translates to:
  /// **'Generate Waypoints'**
  String get missionTemplateGenerateWaypoints;

  /// No description provided for @missionTemplateNeedFinishDrawingArea.
  ///
  /// In en, this message translates to:
  /// **'Please finish or cancel area drawing first'**
  String get missionTemplateNeedFinishDrawingArea;

  /// No description provided for @missionTemplateInvalidParams.
  ///
  /// In en, this message translates to:
  /// **'Invalid template parameters, please adjust'**
  String get missionTemplateInvalidParams;

  /// No description provided for @missionTemplateGeneratedCount.
  ///
  /// In en, this message translates to:
  /// **'Generated {count} template waypoints'**
  String missionTemplateGeneratedCount(int count);

  /// No description provided for @compassCalibrationWarning.
  ///
  /// In en, this message translates to:
  /// **'Calibration Warning'**
  String get compassCalibrationWarning;

  /// No description provided for @compassCalibrationWarningContent.
  ///
  /// In en, this message translates to:
  /// **'Please calibrate in an open area away from strong magnetic devices to avoid interference.'**
  String get compassCalibrationWarningContent;

  /// No description provided for @magneticDeclinationSettings.
  ///
  /// In en, this message translates to:
  /// **'Magnetic Declination'**
  String get magneticDeclinationSettings;

  /// No description provided for @autoMagneticDeclination.
  ///
  /// In en, this message translates to:
  /// **'Auto Declination'**
  String get autoMagneticDeclination;

  /// No description provided for @autoMagneticDeclinationDescription.
  ///
  /// In en, this message translates to:
  /// **'Automatically calculate declination based on GPS position'**
  String get autoMagneticDeclinationDescription;

  /// No description provided for @manualMagneticDeclination.
  ///
  /// In en, this message translates to:
  /// **'Manual Declination'**
  String get manualMagneticDeclination;

  /// No description provided for @manualMagneticDeclinationDescription.
  ///
  /// In en, this message translates to:
  /// **'Set declination manually (degrees)'**
  String get manualMagneticDeclinationDescription;

  /// No description provided for @compassConfiguration.
  ///
  /// In en, this message translates to:
  /// **'Compass Configuration'**
  String get compassConfiguration;

  /// No description provided for @compassLearningMode.
  ///
  /// In en, this message translates to:
  /// **'Learning Mode'**
  String get compassLearningMode;

  /// No description provided for @compassLearningModeDescription.
  ///
  /// In en, this message translates to:
  /// **'Auto-learn magnetometer calibration during flight'**
  String get compassLearningModeDescription;

  /// No description provided for @primaryCompass.
  ///
  /// In en, this message translates to:
  /// **'Primary Compass'**
  String get primaryCompass;

  /// No description provided for @primaryCompassDescription.
  ///
  /// In en, this message translates to:
  /// **'Select main compass to use'**
  String get primaryCompassDescription;

  /// No description provided for @compass3.
  ///
  /// In en, this message translates to:
  /// **'Compass 3'**
  String get compass3;

  /// No description provided for @calibrationFitness.
  ///
  /// In en, this message translates to:
  /// **'Calibration Fitness'**
  String get calibrationFitness;

  /// No description provided for @calibrationFitnessDescription.
  ///
  /// In en, this message translates to:
  /// **'Calibration quality requirement, lower value = stricter'**
  String get calibrationFitnessDescription;

  /// No description provided for @fitnessNormal.
  ///
  /// In en, this message translates to:
  /// **'Normal'**
  String get fitnessNormal;

  /// No description provided for @fitnessStrict.
  ///
  /// In en, this message translates to:
  /// **'Strict'**
  String get fitnessStrict;

  /// No description provided for @fitnessRelaxed.
  ///
  /// In en, this message translates to:
  /// **'Relaxed'**
  String get fitnessRelaxed;

  /// No description provided for @compassList.
  ///
  /// In en, this message translates to:
  /// **'Compass List'**
  String get compassList;

  /// No description provided for @compassDetectedCount.
  ///
  /// In en, this message translates to:
  /// **'Detected: {count}'**
  String compassDetectedCount(int count);

  /// No description provided for @compassTypeInternal.
  ///
  /// In en, this message translates to:
  /// **'Internal'**
  String get compassTypeInternal;

  /// No description provided for @compassTypeExternal.
  ///
  /// In en, this message translates to:
  /// **'External'**
  String get compassTypeExternal;

  /// No description provided for @compassStatusActive.
  ///
  /// In en, this message translates to:
  /// **'Active'**
  String get compassStatusActive;

  /// No description provided for @compassStatusInactive.
  ///
  /// In en, this message translates to:
  /// **'Inactive'**
  String get compassStatusInactive;

  /// No description provided for @compassCalibrationTitle.
  ///
  /// In en, this message translates to:
  /// **'Compass Calibration'**
  String get compassCalibrationTitle;

  /// No description provided for @compassCalibrationDescription.
  ///
  /// In en, this message translates to:
  /// **'Calibrate compass sensor for accurate heading data'**
  String get compassCalibrationDescription;

  /// No description provided for @enableKeyboardControl.
  ///
  /// In en, this message translates to:
  /// **'Enable Keyboard Control'**
  String get enableKeyboardControl;

  /// No description provided for @keyMappingDescription.
  ///
  /// In en, this message translates to:
  /// **'Key Mappings'**
  String get keyMappingDescription;

  /// No description provided for @keyUp.
  ///
  /// In en, this message translates to:
  /// **'Ascend'**
  String get keyUp;

  /// No description provided for @keyDown.
  ///
  /// In en, this message translates to:
  /// **'Descend'**
  String get keyDown;

  /// No description provided for @keyLeft.
  ///
  /// In en, this message translates to:
  /// **'Rotate Left'**
  String get keyLeft;

  /// No description provided for @keyRight.
  ///
  /// In en, this message translates to:
  /// **'Rotate Right'**
  String get keyRight;

  /// No description provided for @keyForward.
  ///
  /// In en, this message translates to:
  /// **'Forward'**
  String get keyForward;

  /// No description provided for @keyBackward.
  ///
  /// In en, this message translates to:
  /// **'Backward'**
  String get keyBackward;

  /// No description provided for @keyMoveLeft.
  ///
  /// In en, this message translates to:
  /// **'Move Left'**
  String get keyMoveLeft;

  /// No description provided for @keyMoveRight.
  ///
  /// In en, this message translates to:
  /// **'Move Right'**
  String get keyMoveRight;

  /// No description provided for @keyW.
  ///
  /// In en, this message translates to:
  /// **'W'**
  String get keyW;

  /// No description provided for @keyS.
  ///
  /// In en, this message translates to:
  /// **'S'**
  String get keyS;

  /// No description provided for @keyA.
  ///
  /// In en, this message translates to:
  /// **'A'**
  String get keyA;

  /// No description provided for @keyD.
  ///
  /// In en, this message translates to:
  /// **'D'**
  String get keyD;

  /// No description provided for @keyUpArrow.
  ///
  /// In en, this message translates to:
  /// **'↑'**
  String get keyUpArrow;

  /// No description provided for @keyDownArrow.
  ///
  /// In en, this message translates to:
  /// **'↓'**
  String get keyDownArrow;

  /// No description provided for @keyLeftArrow.
  ///
  /// In en, this message translates to:
  /// **'←'**
  String get keyLeftArrow;

  /// No description provided for @keyRightArrow.
  ///
  /// In en, this message translates to:
  /// **'→'**
  String get keyRightArrow;

  /// No description provided for @remoteId.
  ///
  /// In en, this message translates to:
  /// **'Remote ID'**
  String get remoteId;

  /// No description provided for @remoteIdScreenSubtitle.
  ///
  /// In en, this message translates to:
  /// **'OpenDroneID: send operator location and aircraft ID to the flight controller over MAVLink (requires onboard Remote ID support).'**
  String get remoteIdScreenSubtitle;

  /// No description provided for @remoteIdSendWhenConnected.
  ///
  /// In en, this message translates to:
  /// **'Send Remote ID data when connected'**
  String get remoteIdSendWhenConnected;

  /// No description provided for @remoteIdRequireArmStatus.
  ///
  /// In en, this message translates to:
  /// **'Only send after OPEN_DRONE_ID_ARM_STATUS received (recommended)'**
  String get remoteIdRequireArmStatus;

  /// No description provided for @remoteIdUaGrade.
  ///
  /// In en, this message translates to:
  /// **'UA type'**
  String get remoteIdUaGrade;

  /// No description provided for @remoteIdUasId.
  ///
  /// In en, this message translates to:
  /// **'Aircraft / UAS ID'**
  String get remoteIdUasId;

  /// No description provided for @remoteIdSendOperatorId.
  ///
  /// In en, this message translates to:
  /// **'Send operator ID'**
  String get remoteIdSendOperatorId;

  /// No description provided for @remoteIdOperatorId.
  ///
  /// In en, this message translates to:
  /// **'Operator ID'**
  String get remoteIdOperatorId;

  /// No description provided for @remoteIdSendSelfId.
  ///
  /// In en, this message translates to:
  /// **'Send self ID (purpose)'**
  String get remoteIdSendSelfId;

  /// No description provided for @remoteIdSelfId.
  ///
  /// In en, this message translates to:
  /// **'Self ID text'**
  String get remoteIdSelfId;

  /// No description provided for @remoteIdGroundStationPosition.
  ///
  /// In en, this message translates to:
  /// **'Ground station position'**
  String get remoteIdGroundStationPosition;

  /// No description provided for @remoteIdLatitude.
  ///
  /// In en, this message translates to:
  /// **'Latitude'**
  String get remoteIdLatitude;

  /// No description provided for @remoteIdLongitude.
  ///
  /// In en, this message translates to:
  /// **'Longitude'**
  String get remoteIdLongitude;

  /// No description provided for @remoteIdAltitude.
  ///
  /// In en, this message translates to:
  /// **'Altitude (m)'**
  String get remoteIdAltitude;

  /// No description provided for @remoteIdHeading.
  ///
  /// In en, this message translates to:
  /// **'Heading'**
  String get remoteIdHeading;

  /// No description provided for @remoteIdHorizontalAccuracy.
  ///
  /// In en, this message translates to:
  /// **'Horizontal accuracy (m)'**
  String get remoteIdHorizontalAccuracy;

  /// No description provided for @remoteIdHeadingNA.
  ///
  /// In en, this message translates to:
  /// **'N/A'**
  String get remoteIdHeadingNA;

  /// No description provided for @remoteIdLocationLiveGnss.
  ///
  /// In en, this message translates to:
  /// **'Live GNSS (this device)'**
  String get remoteIdLocationLiveGnss;

  /// No description provided for @remoteIdLocationFixed.
  ///
  /// In en, this message translates to:
  /// **'Fixed position'**
  String get remoteIdLocationFixed;

  /// No description provided for @remoteIdFixedLat.
  ///
  /// In en, this message translates to:
  /// **'Fixed latitude'**
  String get remoteIdFixedLat;

  /// No description provided for @remoteIdFixedLon.
  ///
  /// In en, this message translates to:
  /// **'Fixed longitude'**
  String get remoteIdFixedLon;

  /// No description provided for @remoteIdFixedAlt.
  ///
  /// In en, this message translates to:
  /// **'Fixed altitude (m, WGS84)'**
  String get remoteIdFixedAlt;

  /// No description provided for @remoteIdArmStatusTitle.
  ///
  /// In en, this message translates to:
  /// **'Remote ID arm status'**
  String get remoteIdArmStatusTitle;

  /// No description provided for @remoteIdArmGood.
  ///
  /// In en, this message translates to:
  /// **'Good to arm (Remote ID)'**
  String get remoteIdArmGood;

  /// No description provided for @remoteIdArmBlocked.
  ///
  /// In en, this message translates to:
  /// **'Pre-arm blocked'**
  String get remoteIdArmBlocked;

  /// No description provided for @remoteIdArmTooltipOk.
  ///
  /// In en, this message translates to:
  /// **'Remote ID: ready'**
  String get remoteIdArmTooltipOk;

  /// No description provided for @remoteIdArmTooltipPreArm.
  ///
  /// In en, this message translates to:
  /// **'Remote ID: pre-arm / not ready'**
  String get remoteIdArmTooltipPreArm;

  /// No description provided for @remoteIdArmErrorHintPrefix.
  ///
  /// In en, this message translates to:
  /// **'Hint: '**
  String get remoteIdArmErrorHintPrefix;

  /// No description provided for @remoteIdArmErrorHintGeneric.
  ///
  /// In en, this message translates to:
  /// **'See your Remote ID module docs. Usually: fix phone/tablet GNSS lock, keep sending Remote ID from the GCS, check telemetry uplink, and ensure the aircraft has a valid GPS fix.'**
  String get remoteIdArmErrorHintGeneric;

  /// No description provided for @remoteIdArmErrorTokenLqc.
  ///
  /// In en, this message translates to:
  /// **'Location quality class may not meet the module or ASTM requirements (accuracy / GNSS).'**
  String get remoteIdArmErrorTokenLqc;

  /// No description provided for @remoteIdArmErrorTokenLoc.
  ///
  /// In en, this message translates to:
  /// **'Aircraft location (OPEN_DRONE_ID_LOCATION) is missing, stale, or failed validation.'**
  String get remoteIdArmErrorTokenLoc;

  /// No description provided for @remoteIdArmErrorTokenOpLoc.
  ///
  /// In en, this message translates to:
  /// **'Operator location from the GCS (OPEN_DRONE_ID_SYSTEM) is missing, stale, inaccurate, or not updating in time.'**
  String get remoteIdArmErrorTokenOpLoc;

  /// No description provided for @remoteIdArmErrBadLocData.
  ///
  /// In en, this message translates to:
  /// **'Aircraft location message failed packing/validation. Check latitude/longitude, altitude, speed, timestamp, and that the FC keeps sending LOCATION.'**
  String get remoteIdArmErrBadLocData;

  /// No description provided for @remoteIdArmErrBadSysData.
  ///
  /// In en, this message translates to:
  /// **'System / operator-area message failed packing/validation. Check OPEN_DRONE_ID_SYSTEM fields and timestamps.'**
  String get remoteIdArmErrBadSysData;

  /// No description provided for @remoteIdArmErrBadId.
  ///
  /// In en, this message translates to:
  /// **'Basic ID message failed packing/validation. Check UAS ID length and allowed characters.'**
  String get remoteIdArmErrBadId;

  /// No description provided for @remoteIdArmErrBadSelfId.
  ///
  /// In en, this message translates to:
  /// **'Self ID message failed packing/validation. Check description length and characters.'**
  String get remoteIdArmErrBadSelfId;

  /// No description provided for @remoteIdArmErrBadOpId.
  ///
  /// In en, this message translates to:
  /// **'Operator ID message failed packing/validation. Check operator ID length and characters.'**
  String get remoteIdArmErrBadOpId;

  /// No description provided for @remoteIdArmErrArmStatusNotAvailable.
  ///
  /// In en, this message translates to:
  /// **'No recent ARM_STATUS from the Remote ID transmitter. Check module wiring, power, serial/CAN baud, and DID_* parameters.'**
  String get remoteIdArmErrArmStatusNotAvailable;

  /// No description provided for @remoteIdArmErrSystemNotAvailable.
  ///
  /// In en, this message translates to:
  /// **'No recent SYSTEM (operator location) data at the module. Ensure the GCS sends OPEN_DRONE_ID_SYSTEM about 1 Hz while connected.'**
  String get remoteIdArmErrSystemNotAvailable;

  /// No description provided for @remoteIdArmErrOperatorLocation.
  ///
  /// In en, this message translates to:
  /// **'Operator location is required but not set. Enable GNSS on the GCS device or use a fixed operator position in Remote ID settings.'**
  String get remoteIdArmErrOperatorLocation;

  /// No description provided for @remoteIdArmErrUaTypeBasicId.
  ///
  /// In en, this message translates to:
  /// **'UA type is required in Basic ID. Set aircraft type / Basic ID on the GCS or in FC DID_* parameters.'**
  String get remoteIdArmErrUaTypeBasicId;

  /// No description provided for @remoteIdArmErrLostTransmitter.
  ///
  /// In en, this message translates to:
  /// **'Lost heartbeat from the Remote ID transmitter for several seconds. Check module connection and firmware.'**
  String get remoteIdArmErrLostTransmitter;

  /// No description provided for @remoteIdWaitingArmStatus.
  ///
  /// In en, this message translates to:
  /// **'Waiting for OPEN_DRONE_ID_ARM_STATUS from aircraft…'**
  String get remoteIdWaitingArmStatus;

  /// No description provided for @remoteIdLocationPermissionHint.
  ///
  /// In en, this message translates to:
  /// **'Location permission is required for live GNSS.'**
  String get remoteIdLocationPermissionHint;

  /// No description provided for @remoteIdDroneIdBanner.
  ///
  /// In en, this message translates to:
  /// **'This page configures onboard DID_* parameters. GCS Remote ID broadcast is in Main menu → Remote ID.'**
  String get remoteIdDroneIdBanner;

  /// No description provided for @remoteIdOpenFullPage.
  ///
  /// In en, this message translates to:
  /// **'Open Remote ID page'**
  String get remoteIdOpenFullPage;

  /// No description provided for @remoteIdUaTypeNone.
  ///
  /// In en, this message translates to:
  /// **'None / undeclared'**
  String get remoteIdUaTypeNone;

  /// No description provided for @remoteIdUaTypeAeroplane.
  ///
  /// In en, this message translates to:
  /// **'Aeroplane'**
  String get remoteIdUaTypeAeroplane;

  /// No description provided for @remoteIdUaTypeMultirotor.
  ///
  /// In en, this message translates to:
  /// **'Helicopter or multirotor'**
  String get remoteIdUaTypeMultirotor;

  /// No description provided for @remoteIdUaTypeOther.
  ///
  /// In en, this message translates to:
  /// **'Other'**
  String get remoteIdUaTypeOther;

  /// No description provided for @ridScannerTitle.
  ///
  /// In en, this message translates to:
  /// **'Nearby Remote ID'**
  String get ridScannerTitle;

  /// No description provided for @uomRegistrationTitle.
  ///
  /// In en, this message translates to:
  /// **'UOM Registration'**
  String get uomRegistrationTitle;

  /// No description provided for @uomRegistrationFcSerialTitle.
  ///
  /// In en, this message translates to:
  /// **'Flight controller serial'**
  String get uomRegistrationFcSerialTitle;

  /// No description provided for @uomRegistrationConnectFcToView.
  ///
  /// In en, this message translates to:
  /// **'Connect the flight controller to view'**
  String get uomRegistrationConnectFcToView;

  /// No description provided for @uomRegistrationCopySerial.
  ///
  /// In en, this message translates to:
  /// **'Copy serial number'**
  String get uomRegistrationCopySerial;

  /// No description provided for @uomRegistrationSerialCopied.
  ///
  /// In en, this message translates to:
  /// **'Serial number copied to clipboard'**
  String get uomRegistrationSerialCopied;

  /// No description provided for @uomRegistrationSerialCopyNeedConnection.
  ///
  /// In en, this message translates to:
  /// **'Connect the flight controller and wait for the FC ID before copying'**
  String get uomRegistrationSerialCopyNeedConnection;

  /// No description provided for @uomRegistrationUomOfficialTitle.
  ///
  /// In en, this message translates to:
  /// **'UOM official website'**
  String get uomRegistrationUomOfficialTitle;

  /// No description provided for @uomRegistrationOpenOfficial.
  ///
  /// In en, this message translates to:
  /// **'Open website'**
  String get uomRegistrationOpenOfficial;

  /// No description provided for @uomRegistrationTutorialTitle.
  ///
  /// In en, this message translates to:
  /// **'Real-name registration tutorial'**
  String get uomRegistrationTutorialTitle;

  /// No description provided for @uomRegistrationWatchTutorial.
  ///
  /// In en, this message translates to:
  /// **'Watch tutorial'**
  String get uomRegistrationWatchTutorial;

  /// No description provided for @uomRegistrationCannotOpenLink.
  ///
  /// In en, this message translates to:
  /// **'Could not open the link. Check network or browser.'**
  String get uomRegistrationCannotOpenLink;

  /// No description provided for @ridScannerSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Receive OpenDroneID over BLE and Wi‑Fi (Android).'**
  String get ridScannerSubtitle;

  /// No description provided for @ridScannerStartSearch.
  ///
  /// In en, this message translates to:
  /// **'Start search'**
  String get ridScannerStartSearch;

  /// No description provided for @ridScannerStopSearch.
  ///
  /// In en, this message translates to:
  /// **'Stop search'**
  String get ridScannerStopSearch;

  /// No description provided for @ridScannerNoAircraft.
  ///
  /// In en, this message translates to:
  /// **'No aircraft detected yet.'**
  String get ridScannerNoAircraft;

  /// No description provided for @ridScannerSourceBle.
  ///
  /// In en, this message translates to:
  /// **'Bluetooth'**
  String get ridScannerSourceBle;

  /// No description provided for @ridScannerSourceWifi.
  ///
  /// In en, this message translates to:
  /// **'Wi‑Fi'**
  String get ridScannerSourceWifi;

  /// No description provided for @ridScannerSourceWifiNan.
  ///
  /// In en, this message translates to:
  /// **'Wi‑Fi NaN'**
  String get ridScannerSourceWifiNan;

  /// No description provided for @ridScannerSetAsMine.
  ///
  /// In en, this message translates to:
  /// **'Set as mine'**
  String get ridScannerSetAsMine;

  /// No description provided for @ridScannerDroneId.
  ///
  /// In en, this message translates to:
  /// **'Aircraft ID'**
  String get ridScannerDroneId;

  /// No description provided for @ridScannerDroneLocation.
  ///
  /// In en, this message translates to:
  /// **'Aircraft location'**
  String get ridScannerDroneLocation;

  /// No description provided for @ridScannerOperatorLocation.
  ///
  /// In en, this message translates to:
  /// **'Operator location'**
  String get ridScannerOperatorLocation;

  /// No description provided for @ridScannerStatus.
  ///
  /// In en, this message translates to:
  /// **'Status'**
  String get ridScannerStatus;

  /// No description provided for @ridScannerHeading.
  ///
  /// In en, this message translates to:
  /// **'Heading'**
  String get ridScannerHeading;

  /// No description provided for @ridScannerRelativeAlt.
  ///
  /// In en, this message translates to:
  /// **'Relative altitude'**
  String get ridScannerRelativeAlt;

  /// No description provided for @ridScannerSeaAlt.
  ///
  /// In en, this message translates to:
  /// **'Altitude (WGS84)'**
  String get ridScannerSeaAlt;

  /// No description provided for @ridScannerOpLocType.
  ///
  /// In en, this message translates to:
  /// **'Location type'**
  String get ridScannerOpLocType;

  /// No description provided for @ridScannerUnknown.
  ///
  /// In en, this message translates to:
  /// **'Unknown'**
  String get ridScannerUnknown;

  /// No description provided for @ridScannerNone.
  ///
  /// In en, this message translates to:
  /// **'None'**
  String get ridScannerNone;

  /// No description provided for @ridScannerPermissionHint.
  ///
  /// In en, this message translates to:
  /// **'Location is required. On Android 12+ Bluetooth scan and connect are also required.'**
  String get ridScannerPermissionHint;

  /// No description provided for @ridScannerNearbyWifiOptional.
  ///
  /// In en, this message translates to:
  /// **'Nearby Wi‑Fi device permission not granted: Remote ID over Wi‑Fi may be unavailable; Bluetooth scanning still runs.'**
  String get ridScannerNearbyWifiOptional;

  /// No description provided for @ridScannerLegacyAndroidBleOnlyNote.
  ///
  /// In en, this message translates to:
  /// **'Below Android 13, Wi‑Fi Beacon vendor data is not readable from scans. This app uses Bluetooth plus Wi‑Fi NaN (Aware) if the phone supports it; aircraft must broadcast on NaN for Wi‑Fi on these versions.'**
  String get ridScannerLegacyAndroidBleOnlyNote;

  /// No description provided for @ridScannerMapOverlayTitle.
  ///
  /// In en, this message translates to:
  /// **'Show on main map'**
  String get ridScannerMapOverlayTitle;

  /// No description provided for @ridScannerMapOverlaySubtitle.
  ///
  /// In en, this message translates to:
  /// **'When on, scanning starts automatically; keeps running in the background and plots nearby aircraft on the ground station map with a distinct icon. Turn off to save battery.'**
  String get ridScannerMapOverlaySubtitle;

  /// No description provided for @ridScannerHelpTitle.
  ///
  /// In en, this message translates to:
  /// **'Nearby Remote ID'**
  String get ridScannerHelpTitle;

  /// No description provided for @ridScannerHelpBody.
  ///
  /// In en, this message translates to:
  /// **'Android: Bluetooth plus Wi‑Fi (Beacon / NaN) for nearby OpenDroneID broadcasts.\n\niPhone / iPad: Bluetooth scanning for nearby broadcasts (OS limits which advertisement fields are visible; detection varies by device).\n\nWindows / macOS / Linux desktop: this version does not support hardware scanning for nearby Remote ID; use an Android phone or tablet.\n\nBelow Android 13, Wi‑Fi Beacon vendor data is not readable from system scans; on Android the app uses Bluetooth and, when supported, Wi‑Fi NaN (Aware).\n\nWhen Show on main map is enabled, scanning can continue after you leave this page.'**
  String get ridScannerHelpBody;

  /// No description provided for @ridScannerHelpClose.
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get ridScannerHelpClose;

  /// No description provided for @ridScannerDeviceAddress.
  ///
  /// In en, this message translates to:
  /// **'Device address'**
  String get ridScannerDeviceAddress;

  /// No description provided for @ridScannerDetailTitle.
  ///
  /// In en, this message translates to:
  /// **'Details'**
  String get ridScannerDetailTitle;

  /// No description provided for @ridScannerEmptyWhenSwitchOff.
  ///
  /// In en, this message translates to:
  /// **'Turn on \"Show on main map\" above to start scanning and mark nearby aircraft on the ground station map.'**
  String get ridScannerEmptyWhenSwitchOff;

  /// No description provided for @ridScannerNonAndroidBleNote.
  ///
  /// In en, this message translates to:
  /// **'This device uses Bluetooth scanning. Wi‑Fi (Beacon / NaN) passive reception is only available on Android.'**
  String get ridScannerNonAndroidBleNote;

  /// No description provided for @ridScannerIosBleOnlyNote.
  ///
  /// In en, this message translates to:
  /// **'On iPhone / iPad, nearby Remote ID can be received over Bluetooth. Wi‑Fi (Beacon / NaN) is only available on Android.'**
  String get ridScannerIosBleOnlyNote;

  /// No description provided for @ridScannerDesktopNoScanNote.
  ///
  /// In en, this message translates to:
  /// **'Desktop (Windows / macOS / Linux) does not support Bluetooth or Wi‑Fi hardware scanning for nearby Remote ID in this version. Use an Android phone or tablet.'**
  String get ridScannerDesktopNoScanNote;

  /// No description provided for @ridScannerScanModeTitle.
  ///
  /// In en, this message translates to:
  /// **'Scan sources'**
  String get ridScannerScanModeTitle;

  /// No description provided for @ridScannerScanModeSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Wi‑Fi needs “Nearby Wi‑Fi devices” on Android 13+. Changing mode clears the list below.'**
  String get ridScannerScanModeSubtitle;

  /// No description provided for @ridScannerScanModeBle.
  ///
  /// In en, this message translates to:
  /// **'Bluetooth'**
  String get ridScannerScanModeBle;

  /// No description provided for @ridScannerScanModeWifi.
  ///
  /// In en, this message translates to:
  /// **'Wi‑Fi'**
  String get ridScannerScanModeWifi;

  /// No description provided for @ridScannerScanModeBoth.
  ///
  /// In en, this message translates to:
  /// **'Both'**
  String get ridScannerScanModeBoth;

  /// No description provided for @ridScannerProximityAlertTitle.
  ///
  /// In en, this message translates to:
  /// **'Proximity alert'**
  String get ridScannerProximityAlertTitle;

  /// No description provided for @ridScannerProximityAlertSubtitle.
  ///
  /// In en, this message translates to:
  /// **'While scanning is active, if any decoded aircraft with a valid broadcast position is closer than the distance below to this device’s GNSS position, the app repeats a system alert sound until you are outside that radius.'**
  String get ridScannerProximityAlertSubtitle;

  /// No description provided for @ridScannerProximityDistanceLabel.
  ///
  /// In en, this message translates to:
  /// **'Distance (m)'**
  String get ridScannerProximityDistanceLabel;

  /// No description provided for @ridScannerProximityDistanceHint.
  ///
  /// In en, this message translates to:
  /// **'10–10000 meters'**
  String get ridScannerProximityDistanceHint;

  /// No description provided for @ardupilotPidTuneAnalysisTitle.
  ///
  /// In en, this message translates to:
  /// **'PID log analysis'**
  String get ardupilotPidTuneAnalysisTitle;

  /// No description provided for @ardupilotPidTuneMenuEntry.
  ///
  /// In en, this message translates to:
  /// **'PID tune (log)'**
  String get ardupilotPidTuneMenuEntry;

  /// No description provided for @ardupilotPidTuneDisclaimer.
  ///
  /// In en, this message translates to:
  /// **'Offline assistant only. Results are not guaranteed optimal and do not replace in-flight AUTOTUNE. Verify on bench before flight.'**
  String get ardupilotPidTuneDisclaimer;

  /// No description provided for @ardupilotPidTuneExportParam.
  ///
  /// In en, this message translates to:
  /// **'Export .param'**
  String get ardupilotPidTuneExportParam;

  /// No description provided for @ardupilotPidTuneUseAi.
  ///
  /// In en, this message translates to:
  /// **'Include AI'**
  String get ardupilotPidTuneUseAi;

  /// No description provided for @ardupilotPidTuneAiPrivacyHint.
  ///
  /// In en, this message translates to:
  /// **'When enabled, summarized metrics and PID names/values are sent to the AI backend. Requires AI to be turned on in Settings.'**
  String get ardupilotPidTuneAiPrivacyHint;

  /// No description provided for @ardupilotPidTuneReanalyze.
  ///
  /// In en, this message translates to:
  /// **'Re-analyze'**
  String get ardupilotPidTuneReanalyze;

  /// No description provided for @ardupilotPidTuneCurrentValue.
  ///
  /// In en, this message translates to:
  /// **'Current'**
  String get ardupilotPidTuneCurrentValue;

  /// No description provided for @ardupilotPidTuneSuggestedValue.
  ///
  /// In en, this message translates to:
  /// **'Suggested'**
  String get ardupilotPidTuneSuggestedValue;

  /// No description provided for @ardupilotPidTuneChangePercent.
  ///
  /// In en, this message translates to:
  /// **'Change %'**
  String get ardupilotPidTuneChangePercent;

  /// No description provided for @ardupilotPidTuneStartAnalysis.
  ///
  /// In en, this message translates to:
  /// **'Start analysis'**
  String get ardupilotPidTuneStartAnalysis;

  /// No description provided for @ardupilotPidTuneSendFullParms.
  ///
  /// In en, this message translates to:
  /// **'Send full PARM to AI'**
  String get ardupilotPidTuneSendFullParms;

  /// No description provided for @ardupilotPidTuneSendExtendedLog.
  ///
  /// In en, this message translates to:
  /// **'Send extended log summary to AI'**
  String get ardupilotPidTuneSendExtendedLog;

  /// No description provided for @ardupilotPidTuneAdvancedAiTitle.
  ///
  /// In en, this message translates to:
  /// **'AI and uploads'**
  String get ardupilotPidTuneAdvancedAiTitle;

  /// No description provided for @ardupilotPidTuneFullParmsSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Uploads final PARM state (truncated if very large). Sent only after you tap Start analysis.'**
  String get ardupilotPidTuneFullParmsSubtitle;

  /// No description provided for @ardupilotPidTuneExtendedLogSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Aggregates MODE/VIBE/CTUN. Rescans the log when you tap Start analysis.'**
  String get ardupilotPidTuneExtendedLogSubtitle;

  /// No description provided for @ardupilotPidTuneResultsTab.
  ///
  /// In en, this message translates to:
  /// **'Results'**
  String get ardupilotPidTuneResultsTab;

  /// No description provided for @ardupilotPidTuneLogEvalTitle.
  ///
  /// In en, this message translates to:
  /// **'Log & tracking assessment'**
  String get ardupilotPidTuneLogEvalTitle;

  /// No description provided for @ardupilotPidTuneEvalFootnote.
  ///
  /// In en, this message translates to:
  /// **'Heuristic hints from local metrics only—interpret with your flight segment and conditions.'**
  String get ardupilotPidTuneEvalFootnote;

  /// No description provided for @ardupilotPidTunePidCompareSection.
  ///
  /// In en, this message translates to:
  /// **'Suggested PID comparison'**
  String get ardupilotPidTunePidCompareSection;

  /// No description provided for @ardupilotPidTuneParseWarningsTitle.
  ///
  /// In en, this message translates to:
  /// **'Parser / data notes'**
  String get ardupilotPidTuneParseWarningsTitle;

  /// No description provided for @ardupilotPidTuneEvalVehicleMulticopter.
  ///
  /// In en, this message translates to:
  /// **'Multicopter (copter-style rate log)'**
  String get ardupilotPidTuneEvalVehicleMulticopter;

  /// No description provided for @ardupilotPidTuneEvalVehicleQuadplane.
  ///
  /// In en, this message translates to:
  /// **'QuadPlane (dual fixed-wing + Q rate PID tables)'**
  String get ardupilotPidTuneEvalVehicleQuadplane;

  /// No description provided for @ardupilotPidTuneEvalVehiclePlane.
  ///
  /// In en, this message translates to:
  /// **'Fixed-wing or other (non-copter rate log)'**
  String get ardupilotPidTuneEvalVehiclePlane;

  /// No description provided for @ardupilotPidTuneEvalVehicleLine.
  ///
  /// In en, this message translates to:
  /// **'Vehicle (inferred): {vehicle}'**
  String ardupilotPidTuneEvalVehicleLine(String vehicle);

  /// No description provided for @ardupilotPidTuneEvalRateSamples.
  ///
  /// In en, this message translates to:
  /// **'RATE samples: {count} (~{hz} Hz).'**
  String ardupilotPidTuneEvalRateSamples(String count, String hz);

  /// No description provided for @ardupilotPidTuneEvalParmCount.
  ///
  /// In en, this message translates to:
  /// **'Parameters parsed from log: {count}.'**
  String ardupilotPidTuneEvalParmCount(String count);

  /// No description provided for @ardupilotPidTuneEvalLowData.
  ///
  /// In en, this message translates to:
  /// **'Very few RATE samples—charts and metrics may be unreliable.'**
  String get ardupilotPidTuneEvalLowData;

  /// No description provided for @ardupilotPidTuneEvalAxisWorst.
  ///
  /// In en, this message translates to:
  /// **'Largest RMS tracking error is on {axis} ({rms} °/s)—check damping, filtering and mechanical play on that axis first.'**
  String ardupilotPidTuneEvalAxisWorst(String axis, String rms);

  /// No description provided for @ardupilotPidTuneEvalHighFreq.
  ///
  /// In en, this message translates to:
  /// **'{axis}: high-frequency error share is high ({pct} %); check resonance, gyro noise, D-term and filtering.'**
  String ardupilotPidTuneEvalHighFreq(String axis, String pct);

  /// No description provided for @ardupilotPidTuneEvalLargeRms.
  ///
  /// In en, this message translates to:
  /// **'{axis}: RMS rate error is elevated ({rms} °/s); possible under-damping, windup or disturbance.'**
  String ardupilotPidTuneEvalLargeRms(String axis, String rms);

  /// No description provided for @ardupilotPidTuneEvalVeryLargeRms.
  ///
  /// In en, this message translates to:
  /// **'{axis}: RMS error is very high ({rms} °/s); confirm this segment is under rate control and review gains.'**
  String ardupilotPidTuneEvalVeryLargeRms(String axis, String rms);

  /// No description provided for @ardupilotPidTuneEvalPeakSpike.
  ///
  /// In en, this message translates to:
  /// **'{axis}: peak error {peak} °/s (~{ratio}× RMS); expect mode changes, saturation or short spikes.'**
  String ardupilotPidTuneEvalPeakSpike(String axis, String peak, String ratio);

  /// No description provided for @ardupilotPidTuneEvalDominant.
  ///
  /// In en, this message translates to:
  /// **'{axis}: dominant error frequency ~{hz} Hz—compare with prop/motor/mechanical lines in the spectrum.'**
  String ardupilotPidTuneEvalDominant(String axis, String hz);

  /// No description provided for @ardupilotPidTuneEvalAiConfidence.
  ///
  /// In en, this message translates to:
  /// **'AI confidence: {value}'**
  String ardupilotPidTuneEvalAiConfidence(String value);

  /// No description provided for @ardupilotPidTuneEvalAiWarningsTitle.
  ///
  /// In en, this message translates to:
  /// **'AI warnings'**
  String get ardupilotPidTuneEvalAiWarningsTitle;

  /// No description provided for @ardupilotPidTuneDataNotes.
  ///
  /// In en, this message translates to:
  /// **'Data notes'**
  String get ardupilotPidTuneDataNotes;

  /// No description provided for @ardupilotPidTuneDataNotesCountTap.
  ///
  /// In en, this message translates to:
  /// **'Data notes ({count}) - Tap for details'**
  String ardupilotPidTuneDataNotesCountTap(int count);

  /// No description provided for @pidWriteSuccessAndSavedToFcStorage.
  ///
  /// In en, this message translates to:
  /// **'Wrote {count} parameters and attempted save to FC storage'**
  String pidWriteSuccessAndSavedToFcStorage(int count);

  /// No description provided for @pidWritePartialFailure.
  ///
  /// In en, this message translates to:
  /// **'Success {okCount} items, failed {failedCount} items: {failedNames}'**
  String pidWritePartialFailure(
      int okCount, int failedCount, String failedNames);

  /// No description provided for @pidNoData.
  ///
  /// In en, this message translates to:
  /// **'No data'**
  String get pidNoData;

  /// No description provided for @pidWriteToFc.
  ///
  /// In en, this message translates to:
  /// **'Write to FC'**
  String get pidWriteToFc;

  /// No description provided for @pidMore.
  ///
  /// In en, this message translates to:
  /// **'More'**
  String get pidMore;

  /// No description provided for @pidAiEnableRequiredHint.
  ///
  /// In en, this message translates to:
  /// **'Please sign in and enable AI in System Settings -> AI Settings'**
  String get pidAiEnableRequiredHint;

  /// No description provided for @pidAiPreviewHint.
  ///
  /// In en, this message translates to:
  /// **'Sign in and enable AI in \"System Settings -> AI Settings\" before using cloud analysis. You can preview switches and notes here.'**
  String get pidAiPreviewHint;

  /// No description provided for @pidAxisSummary.
  ///
  /// In en, this message translates to:
  /// **'RMS error {rms} deg/s | Dominant frequency {hz} Hz | High-band energy ratio {ratio}%'**
  String pidAxisSummary(String rms, String hz, String ratio);

  /// No description provided for @pidCurveApproximationHint.
  ///
  /// In en, this message translates to:
  /// **'Curve is approximated from ATT/CTUN angular rates (without RATE), not equivalent to angular-rate loop logs.'**
  String get pidCurveApproximationHint;

  /// No description provided for @pidNoTimeDomainData.
  ///
  /// In en, this message translates to:
  /// **'No time-domain data'**
  String get pidNoTimeDomainData;

  /// No description provided for @pidErrorPowerSpectrumRelative.
  ///
  /// In en, this message translates to:
  /// **'Error power spectrum (relative)'**
  String get pidErrorPowerSpectrumRelative;

  /// No description provided for @pidNoFrequencyDomainData.
  ///
  /// In en, this message translates to:
  /// **'No frequency-domain data'**
  String get pidNoFrequencyDomainData;

  /// No description provided for @pidHertzUnit.
  ///
  /// In en, this message translates to:
  /// **'Hz'**
  String get pidHertzUnit;

  /// No description provided for @pidAiNotes.
  ///
  /// In en, this message translates to:
  /// **'AI notes'**
  String get pidAiNotes;

  /// No description provided for @pidLegendText.
  ///
  /// In en, this message translates to:
  /// **'Legend: blue=target orange=actual green=error'**
  String get pidLegendText;

  /// No description provided for @pidFixedWingRateLoopTitle.
  ///
  /// In en, this message translates to:
  /// **'Fixed wing (rate loop: RLL_RATE / PTCH_RATE / YAW_RATE)'**
  String get pidFixedWingRateLoopTitle;

  /// No description provided for @pidVtolQModeTitle.
  ///
  /// In en, this message translates to:
  /// **'VTOL / Q mode (Q_A_RAT)'**
  String get pidVtolQModeTitle;

  /// No description provided for @pidNoParametersToDisplay.
  ///
  /// In en, this message translates to:
  /// **'No parameters to display'**
  String get pidNoParametersToDisplay;

  /// No description provided for @pidNoParametersToDisplayInSection.
  ///
  /// In en, this message translates to:
  /// **'{title}: No parameters to display'**
  String pidNoParametersToDisplayInSection(String title);

  /// No description provided for @pidRuleSuggestion.
  ///
  /// In en, this message translates to:
  /// **'Rule suggestion'**
  String get pidRuleSuggestion;

  /// No description provided for @pidFinalSuggestion.
  ///
  /// In en, this message translates to:
  /// **'Final suggestion'**
  String get pidFinalSuggestion;

  /// No description provided for @authLogin.
  ///
  /// In en, this message translates to:
  /// **'Sign in'**
  String get authLogin;

  /// No description provided for @authRegister.
  ///
  /// In en, this message translates to:
  /// **'Register'**
  String get authRegister;

  /// No description provided for @authSkipLogin.
  ///
  /// In en, this message translates to:
  /// **'Skip for now'**
  String get authSkipLogin;

  /// No description provided for @authSnackEnterEmailPhonePassword.
  ///
  /// In en, this message translates to:
  /// **'Enter email or phone and password'**
  String get authSnackEnterEmailPhonePassword;

  /// No description provided for @authLoginFailed.
  ///
  /// In en, this message translates to:
  /// **'Sign-in failed'**
  String get authLoginFailed;

  /// No description provided for @authEnterEmail.
  ///
  /// In en, this message translates to:
  /// **'Please enter your email'**
  String get authEnterEmail;

  /// No description provided for @authInvalidEmailFormat.
  ///
  /// In en, this message translates to:
  /// **'Invalid email format'**
  String get authInvalidEmailFormat;

  /// No description provided for @authEnterValidPhone.
  ///
  /// In en, this message translates to:
  /// **'Enter a valid phone number'**
  String get authEnterValidPhone;

  /// No description provided for @authEnterNickname.
  ///
  /// In en, this message translates to:
  /// **'Please enter a nickname'**
  String get authEnterNickname;

  /// No description provided for @authPasswordMinLength6.
  ///
  /// In en, this message translates to:
  /// **'Password must be at least 6 characters'**
  String get authPasswordMinLength6;

  /// No description provided for @authPasswordMismatch.
  ///
  /// In en, this message translates to:
  /// **'Passwords do not match'**
  String get authPasswordMismatch;

  /// No description provided for @authEnterVerificationCode.
  ///
  /// In en, this message translates to:
  /// **'Enter the verification code'**
  String get authEnterVerificationCode;

  /// No description provided for @authRegisterFailed.
  ///
  /// In en, this message translates to:
  /// **'Registration failed'**
  String get authRegisterFailed;

  /// No description provided for @authLabelEmailOrPhone.
  ///
  /// In en, this message translates to:
  /// **'Email or phone'**
  String get authLabelEmailOrPhone;

  /// No description provided for @authHintPhoneDigitsOnly.
  ///
  /// In en, this message translates to:
  /// **'Digits only for phone number'**
  String get authHintPhoneDigitsOnly;

  /// No description provided for @authLabelPassword.
  ///
  /// In en, this message translates to:
  /// **'Password'**
  String get authLabelPassword;

  /// No description provided for @authForgotPasswordLink.
  ///
  /// In en, this message translates to:
  /// **'Forgot password?'**
  String get authForgotPasswordLink;

  /// No description provided for @authNoAccountGoRegister.
  ///
  /// In en, this message translates to:
  /// **'No account yet? Register'**
  String get authNoAccountGoRegister;

  /// No description provided for @authLabelEmail.
  ///
  /// In en, this message translates to:
  /// **'Email'**
  String get authLabelEmail;

  /// No description provided for @authHintEmailForLogin.
  ///
  /// In en, this message translates to:
  /// **'Used to sign in'**
  String get authHintEmailForLogin;

  /// No description provided for @authLabelVerificationCode.
  ///
  /// In en, this message translates to:
  /// **'Verification code'**
  String get authLabelVerificationCode;

  /// No description provided for @authHintVerificationCode6Digits.
  ///
  /// In en, this message translates to:
  /// **'6 digits'**
  String get authHintVerificationCode6Digits;

  /// No description provided for @authPleaseEnterEmailFirst.
  ///
  /// In en, this message translates to:
  /// **'Please enter your email first'**
  String get authPleaseEnterEmailFirst;

  /// No description provided for @authVerificationSentCheckEmail.
  ///
  /// In en, this message translates to:
  /// **'Verification code sent. Check your email.'**
  String get authVerificationSentCheckEmail;

  /// No description provided for @authSendFailed.
  ///
  /// In en, this message translates to:
  /// **'Send failed'**
  String get authSendFailed;

  /// No description provided for @authGetVerificationCode.
  ///
  /// In en, this message translates to:
  /// **'Get code'**
  String get authGetVerificationCode;

  /// No description provided for @authLabelPhone.
  ///
  /// In en, this message translates to:
  /// **'Phone'**
  String get authLabelPhone;

  /// No description provided for @authHintPhoneInputDigitsOnly.
  ///
  /// In en, this message translates to:
  /// **'Digits only'**
  String get authHintPhoneInputDigitsOnly;

  /// No description provided for @authLabelNickname.
  ///
  /// In en, this message translates to:
  /// **'Nickname'**
  String get authLabelNickname;

  /// No description provided for @authHintPasswordAtLeast6.
  ///
  /// In en, this message translates to:
  /// **'At least 6 characters'**
  String get authHintPasswordAtLeast6;

  /// No description provided for @authLabelConfirmPassword.
  ///
  /// In en, this message translates to:
  /// **'Confirm password'**
  String get authLabelConfirmPassword;

  /// No description provided for @authRecoverPasswordTitle.
  ///
  /// In en, this message translates to:
  /// **'Reset password'**
  String get authRecoverPasswordTitle;

  /// No description provided for @authRecoverPasswordIntro.
  ///
  /// In en, this message translates to:
  /// **'Enter the email you registered with. We will send a verification code to that address.'**
  String get authRecoverPasswordIntro;

  /// No description provided for @authHintEmailReceiveCode.
  ///
  /// In en, this message translates to:
  /// **'For receiving the code'**
  String get authHintEmailReceiveCode;

  /// No description provided for @authLabelNewPassword.
  ///
  /// In en, this message translates to:
  /// **'New password'**
  String get authLabelNewPassword;

  /// No description provided for @authLabelConfirmNewPassword.
  ///
  /// In en, this message translates to:
  /// **'Confirm new password'**
  String get authLabelConfirmNewPassword;

  /// No description provided for @authButtonResetPassword.
  ///
  /// In en, this message translates to:
  /// **'Reset password'**
  String get authButtonResetPassword;

  /// No description provided for @authEnterValidEmail.
  ///
  /// In en, this message translates to:
  /// **'Please enter a valid email'**
  String get authEnterValidEmail;

  /// No description provided for @authPasswordResetSuccess.
  ///
  /// In en, this message translates to:
  /// **'Password updated. Please sign in.'**
  String get authPasswordResetSuccess;

  /// No description provided for @authResetFailed.
  ///
  /// In en, this message translates to:
  /// **'Reset failed'**
  String get authResetFailed;

  /// No description provided for @authWrongCredentials.
  ///
  /// In en, this message translates to:
  /// **'Incorrect email/phone or password'**
  String get authWrongCredentials;

  /// No description provided for @authProvideEmailPhonePassword.
  ///
  /// In en, this message translates to:
  /// **'Email or phone and password are required'**
  String get authProvideEmailPhonePassword;

  /// No description provided for @authEmailAlreadyRegistered.
  ///
  /// In en, this message translates to:
  /// **'This email is already registered'**
  String get authEmailAlreadyRegistered;

  /// No description provided for @authPhoneAlreadyRegistered.
  ///
  /// In en, this message translates to:
  /// **'This phone number is already registered'**
  String get authPhoneAlreadyRegistered;

  /// No description provided for @authUsernameAlreadyRegistered.
  ///
  /// In en, this message translates to:
  /// **'This username is already registered'**
  String get authUsernameAlreadyRegistered;

  /// No description provided for @authNicknameTaken.
  ///
  /// In en, this message translates to:
  /// **'This nickname is already taken'**
  String get authNicknameTaken;

  /// No description provided for @authVerificationWrongOrExpired.
  ///
  /// In en, this message translates to:
  /// **'Invalid or expired verification code'**
  String get authVerificationWrongOrExpired;

  /// No description provided for @authVerificationExpired.
  ///
  /// In en, this message translates to:
  /// **'Verification code has expired'**
  String get authVerificationExpired;

  /// No description provided for @authSendVerificationFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to send verification code'**
  String get authSendVerificationFailed;

  /// No description provided for @authSendCodeTooFrequent.
  ///
  /// In en, this message translates to:
  /// **'Too many requests. Please try again in 60 seconds.'**
  String get authSendCodeTooFrequent;

  /// No description provided for @authProvidePhoneAndCode.
  ///
  /// In en, this message translates to:
  /// **'Phone number and verification code are required'**
  String get authProvidePhoneAndCode;

  /// No description provided for @authPhoneInvalid.
  ///
  /// In en, this message translates to:
  /// **'Invalid phone number'**
  String get authPhoneInvalid;

  /// No description provided for @authEmailNotRegistered.
  ///
  /// In en, this message translates to:
  /// **'This email is not registered'**
  String get authEmailNotRegistered;

  /// No description provided for @authInvalidScene.
  ///
  /// In en, this message translates to:
  /// **'Invalid request'**
  String get authInvalidScene;

  /// No description provided for @authSessionExpired.
  ///
  /// In en, this message translates to:
  /// **'Session expired. Please sign in again.'**
  String get authSessionExpired;

  /// No description provided for @authProvideCurrentAndNewPassword.
  ///
  /// In en, this message translates to:
  /// **'Current password and new password are required'**
  String get authProvideCurrentAndNewPassword;

  /// No description provided for @authCurrentPasswordWrong.
  ///
  /// In en, this message translates to:
  /// **'Current password is incorrect'**
  String get authCurrentPasswordWrong;

  /// No description provided for @authNewPasswordMinLength6.
  ///
  /// In en, this message translates to:
  /// **'New password must be at least 6 characters'**
  String get authNewPasswordMinLength6;

  /// No description provided for @authProvidePasswordAndNewPhone.
  ///
  /// In en, this message translates to:
  /// **'Password and new phone number are required'**
  String get authProvidePasswordAndNewPhone;

  /// No description provided for @authWrongPassword.
  ///
  /// In en, this message translates to:
  /// **'Incorrect password'**
  String get authWrongPassword;

  /// No description provided for @authEnter11DigitPhone.
  ///
  /// In en, this message translates to:
  /// **'Enter an 11-digit phone number'**
  String get authEnter11DigitPhone;

  /// No description provided for @authPhoneUsedByOtherAccount.
  ///
  /// In en, this message translates to:
  /// **'This phone number is already used by another account'**
  String get authPhoneUsedByOtherAccount;

  /// No description provided for @pointsRedeemScreenTitle.
  ///
  /// In en, this message translates to:
  /// **'Points redemption'**
  String get pointsRedeemScreenTitle;

  /// No description provided for @pointsRedeemRewardCoupon50.
  ///
  /// In en, this message translates to:
  /// **'¥50 no-threshold coupon'**
  String get pointsRedeemRewardCoupon50;

  /// No description provided for @pointsRedeemRewardAet405aWing.
  ///
  /// In en, this message translates to:
  /// **'AET-405A-WING'**
  String get pointsRedeemRewardAet405aWing;

  /// No description provided for @pointsRedeemRewardAetH743Basic.
  ///
  /// In en, this message translates to:
  /// **'AET-H743-BASIC'**
  String get pointsRedeemRewardAetH743Basic;

  /// No description provided for @pointsRedeemRewardAetU7.
  ///
  /// In en, this message translates to:
  /// **'AET-U7 flight controller'**
  String get pointsRedeemRewardAetU7;

  /// No description provided for @pointsRedeemConfirmTitle.
  ///
  /// In en, this message translates to:
  /// **'Confirm redemption'**
  String get pointsRedeemConfirmTitle;

  /// No description provided for @pointsRedeemConfirmMessage.
  ///
  /// In en, this message translates to:
  /// **'Use {points} points to redeem “{title}”?\n{points} points will be deducted and a redemption code will be generated.'**
  String pointsRedeemConfirmMessage(int points, String title);

  /// No description provided for @pointsRedeemConfirmSubmit.
  ///
  /// In en, this message translates to:
  /// **'Redeem'**
  String get pointsRedeemConfirmSubmit;

  /// No description provided for @pointsRedeemSuccessSnack.
  ///
  /// In en, this message translates to:
  /// **'Redeemed successfully. Copy the code and contact support.'**
  String get pointsRedeemSuccessSnack;

  /// No description provided for @pointsRedeemFailed.
  ///
  /// In en, this message translates to:
  /// **'Redemption failed: {error}'**
  String pointsRedeemFailed(String error);

  /// No description provided for @pointsRedeemCopied.
  ///
  /// In en, this message translates to:
  /// **'Copied to clipboard'**
  String get pointsRedeemCopied;

  /// No description provided for @pointsRedeemCurrentPoints.
  ///
  /// In en, this message translates to:
  /// **'Current points: {total}'**
  String pointsRedeemCurrentPoints(int total);

  /// No description provided for @pointsRedeemCodeUsageHint.
  ///
  /// In en, this message translates to:
  /// **'You can copy the redemption code for customer support.'**
  String get pointsRedeemCodeUsageHint;

  /// No description provided for @pointsRedeemPointsCost.
  ///
  /// In en, this message translates to:
  /// **'{points} points'**
  String pointsRedeemPointsCost(int points);

  /// No description provided for @pointsRedeemAction.
  ///
  /// In en, this message translates to:
  /// **'Redeem'**
  String get pointsRedeemAction;

  /// No description provided for @pointsRedeemInsufficient.
  ///
  /// In en, this message translates to:
  /// **'Not enough points'**
  String get pointsRedeemInsufficient;

  /// No description provided for @pointsRedeemLastRedemption.
  ///
  /// In en, this message translates to:
  /// **'This redemption: {title}'**
  String pointsRedeemLastRedemption(String title);

  /// No description provided for @pointsRedeemRedeemedAt.
  ///
  /// In en, this message translates to:
  /// **'Redeemed at: {time}'**
  String pointsRedeemRedeemedAt(String time);

  /// No description provided for @pointsRedeemCopy.
  ///
  /// In en, this message translates to:
  /// **'Copy'**
  String get pointsRedeemCopy;

  /// No description provided for @pointsRedeemHistoryTitle.
  ///
  /// In en, this message translates to:
  /// **'Redemption history'**
  String get pointsRedeemHistoryTitle;

  /// No description provided for @pointsRedeemEmptyHistory.
  ///
  /// In en, this message translates to:
  /// **'No redemption history yet'**
  String get pointsRedeemEmptyHistory;

  /// No description provided for @pointsRedeemStatusVerified.
  ///
  /// In en, this message translates to:
  /// **'Verified'**
  String get pointsRedeemStatusVerified;

  /// No description provided for @pointsRedeemVerifiedAt.
  ///
  /// In en, this message translates to:
  /// **'Verified at: {time}'**
  String pointsRedeemVerifiedAt(String time);

  /// No description provided for @pointsRedeemUnknownReward.
  ///
  /// In en, this message translates to:
  /// **'Redemption'**
  String get pointsRedeemUnknownReward;

  /// No description provided for @fcRouterNotConnectedCannotOpen.
  ///
  /// In en, this message translates to:
  /// **'Not connected. Cannot open flight controller settings.'**
  String get fcRouterNotConnectedCannotOpen;

  /// No description provided for @fcRouterProbingMsp.
  ///
  /// In en, this message translates to:
  /// **'Detecting MSP…'**
  String get fcRouterProbingMsp;

  /// No description provided for @fcRouterDetectingProtocol.
  ///
  /// In en, this message translates to:
  /// **'Detecting protocol…'**
  String get fcRouterDetectingProtocol;

  /// No description provided for @bfTabSetup.
  ///
  /// In en, this message translates to:
  /// **'Setup'**
  String get bfTabSetup;

  /// No description provided for @bfTabPorts.
  ///
  /// In en, this message translates to:
  /// **'Ports'**
  String get bfTabPorts;

  /// No description provided for @bfTabConfiguration.
  ///
  /// In en, this message translates to:
  /// **'Configuration'**
  String get bfTabConfiguration;

  /// No description provided for @bfTabReceiver.
  ///
  /// In en, this message translates to:
  /// **'Receiver'**
  String get bfTabReceiver;

  /// No description provided for @bfTabModes.
  ///
  /// In en, this message translates to:
  /// **'Modes'**
  String get bfTabModes;

  /// No description provided for @bfTabPidTuning.
  ///
  /// In en, this message translates to:
  /// **'PID Tuning'**
  String get bfTabPidTuning;

  /// No description provided for @bfTabCli.
  ///
  /// In en, this message translates to:
  /// **'CLI'**
  String get bfTabCli;

  /// No description provided for @bfPlaceholderMspBody.
  ///
  /// In en, this message translates to:
  /// **'Betaflight configurator (MSP) — this page is a placeholder; features will be ported from the betaflight-configurator source tree.'**
  String get bfPlaceholderMspBody;

  /// No description provided for @bfPlaceholderNotMspBody.
  ///
  /// In en, this message translates to:
  /// **'Not connected to an MSP flight controller, or the link is not Betaflight.'**
  String get bfPlaceholderNotMspBody;

  /// No description provided for @bfPlaceholderRefNote.
  ///
  /// In en, this message translates to:
  /// **'Reference: clone betaflight-configurator and align MSP handling and each tab with its src directory.'**
  String get bfPlaceholderRefNote;

  /// No description provided for @bfPlaceholderCliNote.
  ///
  /// In en, this message translates to:
  /// **'CLI: INAV CLI page logic may be reused (MSP passthrough or EEPROM writes), adapted to Betaflight’s CLI command set.'**
  String get bfPlaceholderCliNote;

  /// No description provided for @bfPlaceholderRefButtonLabel.
  ///
  /// In en, this message translates to:
  /// **'Port from betaflight-configurator (D: drive)'**
  String get bfPlaceholderRefButtonLabel;

  /// No description provided for @inavSettingsLoadCatalog.
  ///
  /// In en, this message translates to:
  /// **'Load catalog'**
  String get inavSettingsLoadCatalog;

  /// No description provided for @inavSettingsSaveEeprom.
  ///
  /// In en, this message translates to:
  /// **'Save EEPROM'**
  String get inavSettingsSaveEeprom;

  /// No description provided for @inavSettingsReboot.
  ///
  /// In en, this message translates to:
  /// **'Reboot'**
  String get inavSettingsReboot;

  /// No description provided for @inavSettingsSearchHint.
  ///
  /// In en, this message translates to:
  /// **'Search setting name…'**
  String get inavSettingsSearchHint;

  /// No description provided for @inavSettingsLoading.
  ///
  /// In en, this message translates to:
  /// **'Loading…'**
  String get inavSettingsLoading;

  /// No description provided for @inavSettingsEmptyList.
  ///
  /// In en, this message translates to:
  /// **'No settings yet (tap Load catalog)'**
  String get inavSettingsEmptyList;

  /// No description provided for @inavSettingsNoSearchMatch.
  ///
  /// In en, this message translates to:
  /// **'No matches (tap Load catalog first)'**
  String get inavSettingsNoSearchMatch;

  /// No description provided for @inavSettingsRowMeta.
  ///
  /// In en, this message translates to:
  /// **'index={index}  pg={pgId}  type={type}'**
  String inavSettingsRowMeta(String index, String pgId, String type);

  /// No description provided for @inavSettingsEditorMeta.
  ///
  /// In en, this message translates to:
  /// **'type={type}  range=[{min}, {max}]  index={index}'**
  String inavSettingsEditorMeta(
      String type, String min, String max, String index);

  /// No description provided for @inavSettingsEditorWrite.
  ///
  /// In en, this message translates to:
  /// **'Write'**
  String get inavSettingsEditorWrite;

  /// No description provided for @inavSettingsEditorSelect.
  ///
  /// In en, this message translates to:
  /// **'Select'**
  String get inavSettingsEditorSelect;

  /// No description provided for @inavSettingsEditorValue.
  ///
  /// In en, this message translates to:
  /// **'Value'**
  String get inavSettingsEditorValue;

  /// No description provided for @inavSettingsEnterValidDecimal.
  ///
  /// In en, this message translates to:
  /// **'Enter a valid decimal number'**
  String get inavSettingsEnterValidDecimal;

  /// No description provided for @inavSettingsEnterValidInteger.
  ///
  /// In en, this message translates to:
  /// **'Enter a valid integer'**
  String get inavSettingsEnterValidInteger;

  /// No description provided for @roverConfigTitle.
  ///
  /// In en, this message translates to:
  /// **'Rover / boat configuration'**
  String get roverConfigTitle;

  /// No description provided for @roverConfigSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Choose vehicle type and size, then apply tuned parameters'**
  String get roverConfigSubtitle;

  /// No description provided for @roverConfigApplyParams.
  ///
  /// In en, this message translates to:
  /// **'Apply parameters'**
  String get roverConfigApplyParams;

  /// No description provided for @roverConfigTabPreview.
  ///
  /// In en, this message translates to:
  /// **'Parameter preview'**
  String get roverConfigTabPreview;

  /// No description provided for @roverConfigTabWiring.
  ///
  /// In en, this message translates to:
  /// **'Wiring'**
  String get roverConfigTabWiring;

  /// No description provided for @roverConfigStep1ChooseType.
  ///
  /// In en, this message translates to:
  /// **'1. Choose vehicle type'**
  String get roverConfigStep1ChooseType;

  /// No description provided for @roverConfigStep2SteeringDrive.
  ///
  /// In en, this message translates to:
  /// **'2. Choose steering and drive'**
  String get roverConfigStep2SteeringDrive;

  /// No description provided for @roverConfigStep2OmniType.
  ///
  /// In en, this message translates to:
  /// **'2. Choose omni layout'**
  String get roverConfigStep2OmniType;

  /// No description provided for @roverConfigChooseBoatSize.
  ///
  /// In en, this message translates to:
  /// **'Choose boat size'**
  String get roverConfigChooseBoatSize;

  /// No description provided for @roverConfigChooseSizeNumbered.
  ///
  /// In en, this message translates to:
  /// **'{step}. Choose size'**
  String roverConfigChooseSizeNumbered(String step);

  /// No description provided for @roverConfigSelectVehicleFirst.
  ///
  /// In en, this message translates to:
  /// **'Please select a vehicle configuration'**
  String get roverConfigSelectVehicleFirst;

  /// No description provided for @roverConfigParamsToApply.
  ///
  /// In en, this message translates to:
  /// **'{count} parameters will be applied'**
  String roverConfigParamsToApply(int count);

  /// No description provided for @roverConfigParamsCountItems.
  ///
  /// In en, this message translates to:
  /// **'{count} items'**
  String roverConfigParamsCountItems(int count);

  /// No description provided for @roverParamCategoryBase.
  ///
  /// In en, this message translates to:
  /// **'Base'**
  String get roverParamCategoryBase;

  /// No description provided for @roverParamCategorySteeringPid.
  ///
  /// In en, this message translates to:
  /// **'Steering PID'**
  String get roverParamCategorySteeringPid;

  /// No description provided for @roverParamCategoryFilter.
  ///
  /// In en, this message translates to:
  /// **'Filters'**
  String get roverParamCategoryFilter;

  /// No description provided for @roverParamCategoryNavigation.
  ///
  /// In en, this message translates to:
  /// **'Navigation'**
  String get roverParamCategoryNavigation;

  /// No description provided for @roverParamCategoryThrottle.
  ///
  /// In en, this message translates to:
  /// **'Throttle'**
  String get roverParamCategoryThrottle;

  /// No description provided for @roverParamCategorySpeed.
  ///
  /// In en, this message translates to:
  /// **'Speed limits'**
  String get roverParamCategorySpeed;

  /// No description provided for @roverParamCategoryTurn.
  ///
  /// In en, this message translates to:
  /// **'Turning'**
  String get roverParamCategoryTurn;

  /// No description provided for @roverParamCategoryServo.
  ///
  /// In en, this message translates to:
  /// **'Servos'**
  String get roverParamCategoryServo;

  /// No description provided for @roverParamCategoryFailsafe.
  ///
  /// In en, this message translates to:
  /// **'Failsafe'**
  String get roverParamCategoryFailsafe;

  /// No description provided for @roverParamCategoryBrake.
  ///
  /// In en, this message translates to:
  /// **'Brakes'**
  String get roverParamCategoryBrake;

  /// No description provided for @roverParamCategoryOther.
  ///
  /// In en, this message translates to:
  /// **'Other'**
  String get roverParamCategoryOther;

  /// No description provided for @roverConfigServoLayoutTitle.
  ///
  /// In en, this message translates to:
  /// **'Servo wiring layout'**
  String get roverConfigServoLayoutTitle;

  /// No description provided for @roverConfigWiringCaption.
  ///
  /// In en, this message translates to:
  /// **'Wiring notes'**
  String get roverConfigWiringCaption;

  /// No description provided for @roverConfigServoChannelTitle.
  ///
  /// In en, this message translates to:
  /// **'SERVO channel map'**
  String get roverConfigServoChannelTitle;

  /// No description provided for @roverConfigServoUnconfigured.
  ///
  /// In en, this message translates to:
  /// **'Unconfigured'**
  String get roverConfigServoUnconfigured;

  /// No description provided for @roverConfigServoFunctionN.
  ///
  /// In en, this message translates to:
  /// **'Function {n}'**
  String roverConfigServoFunctionN(int n);

  /// No description provided for @roverConfigSetParamFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to set parameter {name}'**
  String roverConfigSetParamFailed(String name);

  /// No description provided for @heliConfigTitle.
  ///
  /// In en, this message translates to:
  /// **'Helicopter configuration'**
  String get heliConfigTitle;

  /// No description provided for @heliConfigSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Choose type and size, then apply tuned parameters'**
  String get heliConfigSubtitle;

  /// No description provided for @heliConfigApplyParams.
  ///
  /// In en, this message translates to:
  /// **'Apply parameters'**
  String get heliConfigApplyParams;

  /// No description provided for @heliConfigStep1MainType.
  ///
  /// In en, this message translates to:
  /// **'1. Choose main type'**
  String get heliConfigStep1MainType;

  /// No description provided for @heliConfigTraditionalMobileTitle.
  ///
  /// In en, this message translates to:
  /// **'Traditional single rotor'**
  String get heliConfigTraditionalMobileTitle;

  /// No description provided for @heliConfigTraditionalMobileSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Tail rotor control'**
  String get heliConfigTraditionalMobileSubtitle;

  /// No description provided for @heliConfigDualMobileTitle.
  ///
  /// In en, this message translates to:
  /// **'Dual rotor (no tail)'**
  String get heliConfigDualMobileTitle;

  /// No description provided for @heliConfigDualMobileSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Coaxial / tandem / transverse'**
  String get heliConfigDualMobileSubtitle;

  /// No description provided for @heliConfigStep2Size.
  ///
  /// In en, this message translates to:
  /// **'2. Choose size'**
  String get heliConfigStep2Size;

  /// No description provided for @heliSizeSmall.
  ///
  /// In en, this message translates to:
  /// **'S'**
  String get heliSizeSmall;

  /// No description provided for @heliSizeMedium.
  ///
  /// In en, this message translates to:
  /// **'M'**
  String get heliSizeMedium;

  /// No description provided for @heliSizeLarge.
  ///
  /// In en, this message translates to:
  /// **'L'**
  String get heliSizeLarge;

  /// No description provided for @heliDualModeCoaxial.
  ///
  /// In en, this message translates to:
  /// **'Coaxial'**
  String get heliDualModeCoaxial;

  /// No description provided for @heliDualModeTandem.
  ///
  /// In en, this message translates to:
  /// **'Tandem'**
  String get heliDualModeTandem;

  /// No description provided for @heliDualModeTransverse.
  ///
  /// In en, this message translates to:
  /// **'Transverse'**
  String get heliDualModeTransverse;

  /// No description provided for @heliConfigTraditionalDesktopTitle.
  ///
  /// In en, this message translates to:
  /// **'Traditional single rotor with tail'**
  String get heliConfigTraditionalDesktopTitle;

  /// No description provided for @heliConfigTraditionalDesktopDesc.
  ///
  /// In en, this message translates to:
  /// **'Most common helicopter layout; tail rotor counters main rotor torque.'**
  String get heliConfigTraditionalDesktopDesc;

  /// No description provided for @heliConfigDualDesktopTitle.
  ///
  /// In en, this message translates to:
  /// **'Dual rotor (no tail)'**
  String get heliConfigDualDesktopTitle;

  /// No description provided for @heliConfigDualDesktopDesc.
  ///
  /// In en, this message translates to:
  /// **'Coaxial, tandem or transverse layouts without a tail rotor.'**
  String get heliConfigDualDesktopDesc;

  /// No description provided for @heliConfigStep2SizeDesktop.
  ///
  /// In en, this message translates to:
  /// **'2. Choose size'**
  String get heliConfigStep2SizeDesktop;

  /// No description provided for @heliSizeCardSmallTitle.
  ///
  /// In en, this message translates to:
  /// **'Small electric'**
  String get heliSizeCardSmallTitle;

  /// No description provided for @heliSizeCardSmallSub.
  ///
  /// In en, this message translates to:
  /// **'450–500 class | 1–2 kg'**
  String get heliSizeCardSmallSub;

  /// No description provided for @heliSizeCardMediumTitle.
  ///
  /// In en, this message translates to:
  /// **'Medium electric / nitro'**
  String get heliSizeCardMediumTitle;

  /// No description provided for @heliSizeCardMediumSub.
  ///
  /// In en, this message translates to:
  /// **'600–700 class | 3–6 kg'**
  String get heliSizeCardMediumSub;

  /// No description provided for @heliSizeCardLargeTitle.
  ///
  /// In en, this message translates to:
  /// **'Large nitro / turbine'**
  String get heliSizeCardLargeTitle;

  /// No description provided for @heliSizeCardLargeSub.
  ///
  /// In en, this message translates to:
  /// **'800+ class | 8 kg+'**
  String get heliSizeCardLargeSub;

  /// No description provided for @heliConfigStep2DualMode.
  ///
  /// In en, this message translates to:
  /// **'2. Choose dual-rotor mode'**
  String get heliConfigStep2DualMode;

  /// No description provided for @heliDualModeCardCoaxDesc.
  ///
  /// In en, this message translates to:
  /// **'Upper and lower rotors, coaxial counter-rotation'**
  String get heliDualModeCardCoaxDesc;

  /// No description provided for @heliDualModeCardTandemDesc.
  ///
  /// In en, this message translates to:
  /// **'Fore and aft rotors (e.g. Chinook)'**
  String get heliDualModeCardTandemDesc;

  /// No description provided for @heliDualModeCardTransverseDesc.
  ///
  /// In en, this message translates to:
  /// **'Left/right rotors (e.g. V-22)'**
  String get heliDualModeCardTransverseDesc;

  /// No description provided for @heliConfigStep3DualSize.
  ///
  /// In en, this message translates to:
  /// **'3. Choose size'**
  String get heliConfigStep3DualSize;

  /// No description provided for @heliConfigSelectTypeHint.
  ///
  /// In en, this message translates to:
  /// **'Choose helicopter type and size to preview parameters'**
  String get heliConfigSelectTypeHint;

  /// No description provided for @heliConfigParamsToApply.
  ///
  /// In en, this message translates to:
  /// **'{count} parameters will be applied'**
  String heliConfigParamsToApply(int count);

  /// No description provided for @heliConfigParamsCountItems.
  ///
  /// In en, this message translates to:
  /// **'{count} items'**
  String heliConfigParamsCountItems(int count);

  /// No description provided for @heliConfigWiringHint.
  ///
  /// In en, this message translates to:
  /// **'Choose helicopter type and size to view wiring'**
  String get heliConfigWiringHint;

  /// No description provided for @heliConfigServoOutputWiring.
  ///
  /// In en, this message translates to:
  /// **'Servo / output wiring'**
  String get heliConfigServoOutputWiring;

  /// No description provided for @heliConfigPhysicalConnection.
  ///
  /// In en, this message translates to:
  /// **'Physical: {detail}'**
  String heliConfigPhysicalConnection(String detail);

  /// No description provided for @heliConfigServoUnused.
  ///
  /// In en, this message translates to:
  /// **'Unused'**
  String get heliConfigServoUnused;

  /// No description provided for @heliConfigWiringTipTraditional.
  ///
  /// In en, this message translates to:
  /// **'Traditional single-rotor wiring:\\n• Main motor → SERVO1\\n• Swash servos → SERVO3–5 (three servos)\\n• Tail servo → SERVO6\\n• Match ESC signal wires to FC outputs\\n• Check throws/direction; use SERVOx_REVERSED if needed'**
  String get heliConfigWiringTipTraditional;

  /// No description provided for @heliConfigWiringTipDual.
  ///
  /// In en, this message translates to:
  /// **'Dual-rotor wiring:\\n• Main motor → SERVO1\\n• Secondary motor → SERVO2\\n• Main swash → SERVO3–5\\n• Secondary swash → SERVO6–8\\n• Coaxial: motors counter-rotate for yaw\\n• Ensure main/secondary rotors oppose torque'**
  String get heliConfigWiringTipDual;

  /// No description provided for @heliParamCategoryBase.
  ///
  /// In en, this message translates to:
  /// **'Base'**
  String get heliParamCategoryBase;

  /// No description provided for @heliParamCategoryPid.
  ///
  /// In en, this message translates to:
  /// **'PID control'**
  String get heliParamCategoryPid;

  /// No description provided for @heliParamCategoryFilter.
  ///
  /// In en, this message translates to:
  /// **'Filters'**
  String get heliParamCategoryFilter;

  /// No description provided for @heliParamCategoryAccel.
  ///
  /// In en, this message translates to:
  /// **'Acceleration limits'**
  String get heliParamCategoryAccel;

  /// No description provided for @heliParamCategorySwash.
  ///
  /// In en, this message translates to:
  /// **'Swash / collective'**
  String get heliParamCategorySwash;

  /// No description provided for @heliParamCategoryRsc.
  ///
  /// In en, this message translates to:
  /// **'RSC governor'**
  String get heliParamCategoryRsc;

  /// No description provided for @heliParamCategoryThrottleCurve.
  ///
  /// In en, this message translates to:
  /// **'Throttle curve'**
  String get heliParamCategoryThrottleCurve;

  /// No description provided for @heliParamCategoryGovernor.
  ///
  /// In en, this message translates to:
  /// **'Governor'**
  String get heliParamCategoryGovernor;

  /// No description provided for @heliParamCategoryTail.
  ///
  /// In en, this message translates to:
  /// **'Tail rotor'**
  String get heliParamCategoryTail;

  /// No description provided for @heliParamCategoryDdfp.
  ///
  /// In en, this message translates to:
  /// **'DDFP tail'**
  String get heliParamCategoryDdfp;

  /// No description provided for @heliParamCategoryDualRotor.
  ///
  /// In en, this message translates to:
  /// **'Dual rotor'**
  String get heliParamCategoryDualRotor;

  /// No description provided for @heliParamCategoryHover.
  ///
  /// In en, this message translates to:
  /// **'Hover'**
  String get heliParamCategoryHover;

  /// No description provided for @heliParamCategoryOther.
  ///
  /// In en, this message translates to:
  /// **'Other'**
  String get heliParamCategoryOther;

  /// No description provided for @heliParamCategoryVibration.
  ///
  /// In en, this message translates to:
  /// **'Vibration'**
  String get heliParamCategoryVibration;

  /// No description provided for @heliConfigSetParamFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to set parameter {name}'**
  String heliConfigSetParamFailed(String name);

  /// No description provided for @rtkNtripTitle.
  ///
  /// In en, this message translates to:
  /// **'RTK / NTRIP corrections'**
  String get rtkNtripTitle;

  /// No description provided for @rtkNtripTargetPrefix.
  ///
  /// In en, this message translates to:
  /// **'MAVLink target (sys/comp)'**
  String get rtkNtripTargetPrefix;

  /// No description provided for @rtkNtripCasterUrl.
  ///
  /// In en, this message translates to:
  /// **'Caster URL'**
  String get rtkNtripCasterUrl;

  /// No description provided for @rtkNtripUrlHint.
  ///
  /// In en, this message translates to:
  /// **'http://user:pass@host:2101/mount'**
  String get rtkNtripUrlHint;

  /// No description provided for @rtkNtripV1.
  ///
  /// In en, this message translates to:
  /// **'NTRIP 1.0 (HTTP/1.0 GET)'**
  String get rtkNtripV1;

  /// No description provided for @rtkNtripGgaSource.
  ///
  /// In en, this message translates to:
  /// **'GGA approximate position'**
  String get rtkNtripGgaSource;

  /// No description provided for @rtkNtripGgaMissionHome.
  ///
  /// In en, this message translates to:
  /// **'Mission planning HOME'**
  String get rtkNtripGgaMissionHome;

  /// No description provided for @rtkNtripGgaTelemetryHome.
  ///
  /// In en, this message translates to:
  /// **'HOME_POSITION from vehicle'**
  String get rtkNtripGgaTelemetryHome;

  /// No description provided for @rtkNtripGgaManual.
  ///
  /// In en, this message translates to:
  /// **'Manual lat / lon / alt (m)'**
  String get rtkNtripGgaManual;

  /// No description provided for @rtkNtripLat.
  ///
  /// In en, this message translates to:
  /// **'Latitude (deg)'**
  String get rtkNtripLat;

  /// No description provided for @rtkNtripLon.
  ///
  /// In en, this message translates to:
  /// **'Longitude (deg)'**
  String get rtkNtripLon;

  /// No description provided for @rtkNtripAltM.
  ///
  /// In en, this message translates to:
  /// **'Alt (m)'**
  String get rtkNtripAltM;

  /// No description provided for @rtkNtripStatCaster.
  ///
  /// In en, this message translates to:
  /// **'Bytes from caster: '**
  String get rtkNtripStatCaster;

  /// No description provided for @rtkNtripStatVehicle.
  ///
  /// In en, this message translates to:
  /// **'RTCM payload to FC: '**
  String get rtkNtripStatVehicle;

  /// No description provided for @rtkNtripError.
  ///
  /// In en, this message translates to:
  /// **'Error'**
  String get rtkNtripError;

  /// No description provided for @rtkNtripStart.
  ///
  /// In en, this message translates to:
  /// **'Start inject'**
  String get rtkNtripStart;

  /// No description provided for @rtkNtripStop.
  ///
  /// In en, this message translates to:
  /// **'Stop'**
  String get rtkNtripStop;

  /// No description provided for @rtkNtripMenu.
  ///
  /// In en, this message translates to:
  /// **'RTK'**
  String get rtkNtripMenu;

  /// No description provided for @rtkTopBarRtk1.
  ///
  /// In en, this message translates to:
  /// **'RTK1'**
  String get rtkTopBarRtk1;

  /// No description provided for @rtkTopBarRtk2.
  ///
  /// In en, this message translates to:
  /// **'RTK2'**
  String get rtkTopBarRtk2;

  /// No description provided for @rtkUnifiedInjectTitle.
  ///
  /// In en, this message translates to:
  /// **'RTK Full Injection'**
  String get rtkUnifiedInjectTitle;

  /// No description provided for @rtkSectionSourceInject.
  ///
  /// In en, this message translates to:
  /// **'Source & Injection'**
  String get rtkSectionSourceInject;

  /// No description provided for @rtkSectionAutoConfig.
  ///
  /// In en, this message translates to:
  /// **'Auto Configuration'**
  String get rtkSectionAutoConfig;

  /// No description provided for @rtkSectionStatusMonitor.
  ///
  /// In en, this message translates to:
  /// **'Status Monitor'**
  String get rtkSectionStatusMonitor;

  /// No description provided for @rtkSectionBaseManagement.
  ///
  /// In en, this message translates to:
  /// **'Base Management'**
  String get rtkSectionBaseManagement;

  /// No description provided for @rtkSectionExecutionFeedback.
  ///
  /// In en, this message translates to:
  /// **'Execution Feedback'**
  String get rtkSectionExecutionFeedback;

  /// No description provided for @rtkPlatformTarget.
  ///
  /// In en, this message translates to:
  /// **'Platform: {platform} · Target: {system}/{component}'**
  String rtkPlatformTarget(String platform, String system, String component);

  /// No description provided for @rtkCapabilitySummary.
  ///
  /// In en, this message translates to:
  /// **'Capability limits: Serial={serial} AutoConfig={autoConfig} NTRIP={ntrip}'**
  String rtkCapabilitySummary(String serial, String autoConfig, String ntrip);

  /// No description provided for @rtkCapabilityAvailable.
  ///
  /// In en, this message translates to:
  /// **'Available'**
  String get rtkCapabilityAvailable;

  /// No description provided for @rtkCapabilityUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Unavailable'**
  String get rtkCapabilityUnavailable;

  /// No description provided for @rtkFeedbackHasFailures.
  ///
  /// In en, this message translates to:
  /// **'Some commands failed'**
  String get rtkFeedbackHasFailures;

  /// No description provided for @rtkFeedbackAutoConfigSuccess.
  ///
  /// In en, this message translates to:
  /// **'Auto configuration completed successfully'**
  String get rtkFeedbackAutoConfigSuccess;

  /// No description provided for @rtkFeedbackSummary.
  ///
  /// In en, this message translates to:
  /// **'Summary: {summary}'**
  String rtkFeedbackSummary(String summary);

  /// No description provided for @rtkFailureCopied.
  ///
  /// In en, this message translates to:
  /// **'Failure details copied to clipboard'**
  String get rtkFailureCopied;

  /// No description provided for @rtkCopyFailureDetail.
  ///
  /// In en, this message translates to:
  /// **'Copy failure details'**
  String get rtkCopyFailureDetail;

  /// No description provided for @rtkFailureDetailTitle.
  ///
  /// In en, this message translates to:
  /// **'Failed commands ({count})'**
  String rtkFailureDetailTitle(String count);

  /// No description provided for @rtkLabelDataSource.
  ///
  /// In en, this message translates to:
  /// **'Data source'**
  String get rtkLabelDataSource;

  /// No description provided for @rtkLabelInjectMode.
  ///
  /// In en, this message translates to:
  /// **'Injection mode'**
  String get rtkLabelInjectMode;

  /// No description provided for @rtkInjectGpsRtcmData.
  ///
  /// In en, this message translates to:
  /// **'GPS_RTCM_DATA'**
  String get rtkInjectGpsRtcmData;

  /// No description provided for @rtkInjectGpsInjectData.
  ///
  /// In en, this message translates to:
  /// **'GPS_INJECT_DATA'**
  String get rtkInjectGpsInjectData;

  /// No description provided for @rtkSerialPortsAvailable.
  ///
  /// In en, this message translates to:
  /// **'Available: {ports}'**
  String rtkSerialPortsAvailable(String ports);

  /// No description provided for @rtkSerialPortsUnavailable.
  ///
  /// In en, this message translates to:
  /// **'No serial ports found'**
  String get rtkSerialPortsUnavailable;

  /// No description provided for @rtkEnableReceiverAutoConfig.
  ///
  /// In en, this message translates to:
  /// **'Enable receiver auto configuration'**
  String get rtkEnableReceiverAutoConfig;

  /// No description provided for @rtkSurveyDurationSec.
  ///
  /// In en, this message translates to:
  /// **'Survey duration'**
  String get rtkSurveyDurationSec;

  /// No description provided for @rtkSurveyAccuracyM.
  ///
  /// In en, this message translates to:
  /// **'Survey accuracy'**
  String get rtkSurveyAccuracyM;

  /// No description provided for @rtkAckRetry.
  ///
  /// In en, this message translates to:
  /// **'ACK retries'**
  String get rtkAckRetry;

  /// No description provided for @rtkAckTimeoutMs.
  ///
  /// In en, this message translates to:
  /// **'ACK timeout'**
  String get rtkAckTimeoutMs;

  /// No description provided for @rtkApplySurveyInMode.
  ///
  /// In en, this message translates to:
  /// **'Apply Survey-In mode'**
  String get rtkApplySurveyInMode;

  /// No description provided for @rtkApplyFixedBaseMode.
  ///
  /// In en, this message translates to:
  /// **'Apply fixed base mode'**
  String get rtkApplyFixedBaseMode;

  /// No description provided for @rtkMetricInput.
  ///
  /// In en, this message translates to:
  /// **'Input'**
  String get rtkMetricInput;

  /// No description provided for @rtkMetricOutput.
  ///
  /// In en, this message translates to:
  /// **'Output'**
  String get rtkMetricOutput;

  /// No description provided for @rtkMetricTotalIn.
  ///
  /// In en, this message translates to:
  /// **'Total in'**
  String get rtkMetricTotalIn;

  /// No description provided for @rtkMetricTotalOut.
  ///
  /// In en, this message translates to:
  /// **'Total out'**
  String get rtkMetricTotalOut;

  /// No description provided for @rtkRtcmTypes.
  ///
  /// In en, this message translates to:
  /// **'RTCM types: {types}'**
  String rtkRtcmTypes(String types);

  /// No description provided for @rtkFailureAckTimeout.
  ///
  /// In en, this message translates to:
  /// **'ACK timeout'**
  String get rtkFailureAckTimeout;

  /// No description provided for @rtkFailureAckNack.
  ///
  /// In en, this message translates to:
  /// **'Device returned NACK'**
  String get rtkFailureAckNack;

  /// No description provided for @rtkFailureWriteError.
  ///
  /// In en, this message translates to:
  /// **'Write failed'**
  String get rtkFailureWriteError;

  /// No description provided for @rtkCurrentBaseNotSet.
  ///
  /// In en, this message translates to:
  /// **'Current base: not set'**
  String get rtkCurrentBaseNotSet;

  /// No description provided for @rtkCurrentBaseValue.
  ///
  /// In en, this message translates to:
  /// **'Current base: {name} ({lat}, {lon}, {alt}m)'**
  String rtkCurrentBaseValue(String name, String lat, String lon, String alt);

  /// No description provided for @rtkSaveCurrentBase.
  ///
  /// In en, this message translates to:
  /// **'Save current base'**
  String get rtkSaveCurrentBase;

  /// No description provided for @rtkExportedCount.
  ///
  /// In en, this message translates to:
  /// **'Exported {count} entries to debug clipboard log'**
  String rtkExportedCount(String count);

  /// No description provided for @rtkExportListDebug.
  ///
  /// In en, this message translates to:
  /// **'Export list (debug log)'**
  String get rtkExportListDebug;

  /// No description provided for @rtkSearchBaseLabel.
  ///
  /// In en, this message translates to:
  /// **'Search bases (name/coordinates)'**
  String get rtkSearchBaseLabel;

  /// No description provided for @rtkActionUse.
  ///
  /// In en, this message translates to:
  /// **'Use'**
  String get rtkActionUse;

  /// No description provided for @unableToAccessFilePath.
  ///
  /// In en, this message translates to:
  /// **'Unable to access file path'**
  String get unableToAccessFilePath;

  /// No description provided for @pleaseSelectParamFormatFile.
  ///
  /// In en, this message translates to:
  /// **'Please select a .param format file'**
  String get pleaseSelectParamFormatFile;

  /// No description provided for @rcCalibrationNotConnectedStart.
  ///
  /// In en, this message translates to:
  /// **'Not connected, unable to start calibration'**
  String get rcCalibrationNotConnectedStart;

  /// No description provided for @rcCalibrationChannelInputAbnormalCancelled.
  ///
  /// In en, this message translates to:
  /// **'Channel 1 input abnormal, calibration cancelled'**
  String get rcCalibrationChannelInputAbnormalCancelled;

  /// No description provided for @rcCalibrationNotConnectedSave.
  ///
  /// In en, this message translates to:
  /// **'Not connected, cannot save calibration'**
  String get rcCalibrationNotConnectedSave;

  /// No description provided for @rcCalibrationSaveChannelFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to save channel {channelNum}'**
  String rcCalibrationSaveChannelFailed(String channelNum);

  /// No description provided for @rcCalibrationPartialSaveFailed.
  ///
  /// In en, this message translates to:
  /// **'Some channels failed to save (success: {successCount}, failed: {failCount})'**
  String rcCalibrationPartialSaveFailed(int successCount, int failCount);

  /// No description provided for @rcCalibrationSaveFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to save calibration: {error}'**
  String rcCalibrationSaveFailed(String error);

  /// No description provided for @rcCalibrationSaveReverseSettingFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to save reverse setting'**
  String get rcCalibrationSaveReverseSettingFailed;

  /// No description provided for @motorTestPercentBelowSpinArmWarning.
  ///
  /// In en, this message translates to:
  /// **'Percent ({percent}%) is below MOT_SPIN_ARM ({motSpinArmPercent}%), motor may not start. Increase to at least {motSpinArmPercent}%.'**
  String motorTestPercentBelowSpinArmWarning(
      int percent, int motSpinArmPercent);

  /// No description provided for @waypointInputError.
  ///
  /// In en, this message translates to:
  /// **'Input error: {error}'**
  String waypointInputError(String error);

  /// No description provided for @editWaypoint.
  ///
  /// In en, this message translates to:
  /// **'Edit Waypoint'**
  String get editWaypoint;

  /// No description provided for @commandType.
  ///
  /// In en, this message translates to:
  /// **'Command Type'**
  String get commandType;

  /// No description provided for @waypointEditNonNavHint.
  ///
  /// In en, this message translates to:
  /// **'Note: this type of command executes after the mission reaches the previous item and transitions into it. Trigger timing is determined by mission order, not by the latitude/longitude stored in this item (coordinates are often only for map visualization). If you need to trigger at a specific location, insert a waypoint before this command at that location.'**
  String get waypointEditNonNavHint;

  /// No description provided for @waypointCoordFallbackError.
  ///
  /// In en, this message translates to:
  /// **'Unable to determine a fallback coordinate: add a waypoint from map or ensure the mission already has a waypoint/home position with coordinates.'**
  String get waypointCoordFallbackError;

  /// No description provided for @statusTextPrefixPreArm.
  ///
  /// In en, this message translates to:
  /// **'Pre-arm:'**
  String get statusTextPrefixPreArm;

  /// No description provided for @statusTextPrefixArm.
  ///
  /// In en, this message translates to:
  /// **'Arm:'**
  String get statusTextPrefixArm;

  /// No description provided for @statusTextTrimOkRollPitchYaw.
  ///
  /// In en, this message translates to:
  /// **'Trim OK: roll {roll}, pitch {pitch}, yaw {yaw}'**
  String statusTextTrimOkRollPitchYaw(String roll, String pitch, String yaw);

  /// No description provided for @statusTextAccelerometerCalibrationCompleted.
  ///
  /// In en, this message translates to:
  /// **'Accelerometer calibration completed'**
  String get statusTextAccelerometerCalibrationCompleted;

  /// No description provided for @statusTextBeginningInsCalibrationDoNotMovePlane.
  ///
  /// In en, this message translates to:
  /// **'Starting INS calibration, please keep aircraft still'**
  String get statusTextBeginningInsCalibrationDoNotMovePlane;

  /// No description provided for @statusText3dAccelCalibrationNeeded.
  ///
  /// In en, this message translates to:
  /// **'3D Accel calibration needed'**
  String get statusText3dAccelCalibrationNeeded;

  /// No description provided for @statusTextAccelsCalibratedRequiresReboot.
  ///
  /// In en, this message translates to:
  /// **'Accels calibrated requires reboot'**
  String get statusTextAccelsCalibratedRequiresReboot;

  /// No description provided for @statusTextAccelsInconsistent.
  ///
  /// In en, this message translates to:
  /// **'Accels inconsistent'**
  String get statusTextAccelsInconsistent;

  /// No description provided for @statusTextAccelsNotHealthy.
  ///
  /// In en, this message translates to:
  /// **'Accels not healthy'**
  String get statusTextAccelsNotHealthy;

  /// No description provided for @statusTextAdsbThreatDetected.
  ///
  /// In en, this message translates to:
  /// **'ADSB threat detected'**
  String get statusTextAdsbThreatDetected;

  /// No description provided for @statusTextAhrsNotUsingConfiguredType.
  ///
  /// In en, this message translates to:
  /// **'AHRS: not using configured AHRS type'**
  String get statusTextAhrsNotUsingConfiguredType;

  /// No description provided for @statusTextAhrsWaitingForHome.
  ///
  /// In en, this message translates to:
  /// **'AHRS: waiting for home'**
  String get statusTextAhrsWaitingForHome;

  /// No description provided for @statusTextAhrsNotHealthy.
  ///
  /// In en, this message translates to:
  /// **'AHRS not healthy'**
  String get statusTextAhrsNotHealthy;

  /// No description provided for @statusTextAhrsDcmActive.
  ///
  /// In en, this message translates to:
  /// **'AHRS: DCM active'**
  String get statusTextAhrsDcmActive;

  /// No description provided for @statusTextAhrsEkf2Active.
  ///
  /// In en, this message translates to:
  /// **'AHRS: EKF2 active'**
  String get statusTextAhrsEkf2Active;

  /// No description provided for @statusTextAhrsEkf3Active.
  ///
  /// In en, this message translates to:
  /// **'AHRS: EKF3 active'**
  String get statusTextAhrsEkf3Active;

  /// No description provided for @statusTextMustBeDisarmedForMotorTest.
  ///
  /// In en, this message translates to:
  /// **'Must be disarmed for motor test'**
  String get statusTextMustBeDisarmedForMotorTest;

  /// No description provided for @statusTextEkf3ImuTiltAlignmentComplete.
  ///
  /// In en, this message translates to:
  /// **'EKF3 IMU{imu} tilt alignment complete'**
  String statusTextEkf3ImuTiltAlignmentComplete(String imu);

  /// No description provided for @statusTextEkf3ImuInitialised.
  ///
  /// In en, this message translates to:
  /// **'EKF3 IMU{imu} initialised'**
  String statusTextEkf3ImuInitialised(String imu);

  /// No description provided for @statusTextEkf3ImuInitialYawAlignmentComplete.
  ///
  /// In en, this message translates to:
  /// **'EKF3 IMU{imu} initial yaw alignment complete'**
  String statusTextEkf3ImuInitialYawAlignmentComplete(String imu);

  /// No description provided for @statusTextEkf3ImuOriginSet.
  ///
  /// In en, this message translates to:
  /// **'EKF3 IMU{imu} origin set'**
  String statusTextEkf3ImuOriginSet(String imu);

  /// No description provided for @statusTextEkf3ImuMagInitialYawAlignmentComplete.
  ///
  /// In en, this message translates to:
  /// **'EKF3 IMU{imu} MAG{mag} initial yaw alignment complete'**
  String statusTextEkf3ImuMagInitialYawAlignmentComplete(
      String imu, String mag);

  /// No description provided for @statusTextEkf3ImuMagInFlightYawAlignmentComplete.
  ///
  /// In en, this message translates to:
  /// **'EKF3 IMU{imu} MAG{mag} in-flight yaw alignment complete'**
  String statusTextEkf3ImuMagInFlightYawAlignmentComplete(
      String imu, String mag);

  /// No description provided for @statusTextEkf2ImuTiltAlignmentComplete.
  ///
  /// In en, this message translates to:
  /// **'EKF2 IMU{imu} tilt alignment complete'**
  String statusTextEkf2ImuTiltAlignmentComplete(String imu);

  /// No description provided for @statusTextEkf2ImuInitialised.
  ///
  /// In en, this message translates to:
  /// **'EKF2 IMU{imu} initialised'**
  String statusTextEkf2ImuInitialised(String imu);

  /// No description provided for @statusTextEkf2ImuInitialYawAlignmentComplete.
  ///
  /// In en, this message translates to:
  /// **'EKF2 IMU{imu} initial yaw alignment complete'**
  String statusTextEkf2ImuInitialYawAlignmentComplete(String imu);

  /// No description provided for @statusTextEkf2ImuOriginSet.
  ///
  /// In en, this message translates to:
  /// **'EKF2 IMU{imu} origin set'**
  String statusTextEkf2ImuOriginSet(String imu);

  /// No description provided for @statusTextSensorNotFound.
  ///
  /// In en, this message translates to:
  /// **'{sensor}[{index}]: no sensor found'**
  String statusTextSensorNotFound(String sensor, String index);

  /// No description provided for @statusTextEscBlheliInstalledOnPort.
  ///
  /// In en, this message translates to:
  /// **'ESC: BLHeli installed on port {port}'**
  String statusTextEscBlheliInstalledOnPort(String port);

  /// No description provided for @statusTextEscMotorsMask.
  ///
  /// In en, this message translates to:
  /// **'ESC: {count} motors mask={mask}'**
  String statusTextEscMotorsMask(String count, String mask);

  /// No description provided for @statusTextAirspeedInitFailed.
  ///
  /// In en, this message translates to:
  /// **'Airspeed {index} init failed'**
  String statusTextAirspeedInitFailed(String index);

  /// No description provided for @statusTextAirspeedNotInitializedCannotCal.
  ///
  /// In en, this message translates to:
  /// **'Airspeed {index} not initialized, cannot cal'**
  String statusTextAirspeedNotInitializedCannotCal(String index);

  /// No description provided for @statusTextRcoutOutputBanner.
  ///
  /// In en, this message translates to:
  /// **' PWM:{pwmRange} DS300:{dshotRange} NeoP:{neopRange}'**
  String statusTextRcoutOutputBanner(
      String pwmRange, String dshotRange, String neopRange);

  /// No description provided for @statusTextArdupilotReady.
  ///
  /// In en, this message translates to:
  /// **'ArduPilot Ready'**
  String get statusTextArdupilotReady;

  /// No description provided for @statusTextInitialisingArdupilot.
  ///
  /// In en, this message translates to:
  /// **'Initialising ArduPilot'**
  String get statusTextInitialisingArdupilot;

  /// No description provided for @statusTextCalibratingBarometer.
  ///
  /// In en, this message translates to:
  /// **'Calibrating barometer'**
  String get statusTextCalibratingBarometer;

  /// No description provided for @statusTextBaroNoSensorsSkippingCalibration.
  ///
  /// In en, this message translates to:
  /// **'Baro: no sensors found, skipping calibration'**
  String get statusTextBaroNoSensorsSkippingCalibration;

  /// No description provided for @statusTextBaroSkippingCalibrationAfterWdgReset.
  ///
  /// In en, this message translates to:
  /// **'Baro: skipping calibration after WDG reset'**
  String get statusTextBaroSkippingCalibrationAfterWdgReset;

  /// No description provided for @statusTextNoAirspeedSensor.
  ///
  /// In en, this message translates to:
  /// **'No airspeed sensor'**
  String get statusTextNoAirspeedSensor;

  /// No description provided for @statusTextAirspeedSkippingCal.
  ///
  /// In en, this message translates to:
  /// **'Airspeed: skipping cal'**
  String get statusTextAirspeedSkippingCal;

  /// No description provided for @statusTextWarningArmingChecksDisabled.
  ///
  /// In en, this message translates to:
  /// **'Warning: Arming Checks Disabled'**
  String get statusTextWarningArmingChecksDisabled;

  /// No description provided for @statusTextConfigErrorFixProblemThenReboot.
  ///
  /// In en, this message translates to:
  /// **'Config Error: fix problem then reboot'**
  String get statusTextConfigErrorFixProblemThenReboot;

  /// No description provided for @statusTextClearingMission.
  ///
  /// In en, this message translates to:
  /// **'Clearing Mission'**
  String get statusTextClearingMission;

  /// No description provided for @statusTextMissionContinue.
  ///
  /// In en, this message translates to:
  /// **'Mission continue'**
  String get statusTextMissionContinue;

  /// No description provided for @statusTextMissionReturnedToInterruptedWp.
  ///
  /// In en, this message translates to:
  /// **'Mission: Returned to interrupted WP'**
  String get statusTextMissionReturnedToInterruptedWp;

  /// No description provided for @statusTextFailedToAllocateWindowForIns.
  ///
  /// In en, this message translates to:
  /// **'Failed to allocate window for INS'**
  String get statusTextFailedToAllocateWindowForIns;

  /// No description provided for @statusTextInsUnableToInitialiseDriver.
  ///
  /// In en, this message translates to:
  /// **'INS: unable to initialise driver'**
  String get statusTextInsUnableToInitialiseDriver;

  /// No description provided for @statusTextSkippingInsCalibration.
  ///
  /// In en, this message translates to:
  /// **'Skipping INS calibration'**
  String get statusTextSkippingInsCalibration;

  /// No description provided for @statusTextTcalFinishedAllImus.
  ///
  /// In en, this message translates to:
  /// **'TCAL finished all IMUs'**
  String get statusTextTcalFinishedAllImus;

  /// No description provided for @statusTextBeginningInsCalibrationDoNotMoveVehicle.
  ///
  /// In en, this message translates to:
  /// **'Beginning INS calibration. Do not move vehicle'**
  String get statusTextBeginningInsCalibrationDoNotMoveVehicle;

  /// No description provided for @statusTextFlightModeChangeFailed.
  ///
  /// In en, this message translates to:
  /// **'Flight mode change failed'**
  String get statusTextFlightModeChangeFailed;

  /// No description provided for @statusTextMustBeArmedForTakeoff.
  ///
  /// In en, this message translates to:
  /// **'Must be armed for takeoff'**
  String get statusTextMustBeArmedForTakeoff;

  /// No description provided for @statusTextLandComplete.
  ///
  /// In en, this message translates to:
  /// **'Land complete'**
  String get statusTextLandComplete;

  /// No description provided for @statusTextParachuteReleased.
  ///
  /// In en, this message translates to:
  /// **'Parachute: Released'**
  String get statusTextParachuteReleased;

  /// No description provided for @statusTextOdidLostOperatorLocation.
  ///
  /// In en, this message translates to:
  /// **'ODID: lost operator location'**
  String get statusTextOdidLostOperatorLocation;

  /// No description provided for @statusTextOdidLostTransmitter.
  ///
  /// In en, this message translates to:
  /// **'ODID: lost transmitter'**
  String get statusTextOdidLostTransmitter;

  /// No description provided for @statusTextOdidTransmitterOk.
  ///
  /// In en, this message translates to:
  /// **'ODID: transmitter OK'**
  String get statusTextOdidTransmitterOk;

  /// No description provided for @statusTextLandingSequenceStart.
  ///
  /// In en, this message translates to:
  /// **'Landing sequence start'**
  String get statusTextLandingSequenceStart;

  /// No description provided for @statusTextLandingSequenceActive.
  ///
  /// In en, this message translates to:
  /// **'Landing sequence active'**
  String get statusTextLandingSequenceActive;

  /// No description provided for @statusTextTerrainAllocationFailed.
  ///
  /// In en, this message translates to:
  /// **'Terrain: Allocation failed'**
  String get statusTextTerrainAllocationFailed;

  /// No description provided for @statusTextStartingEscCalibration.
  ///
  /// In en, this message translates to:
  /// **'Starting ESC calibration'**
  String get statusTextStartingEscCalibration;

  /// No description provided for @statusTextTakeoffWaitingForRudderRelease.
  ///
  /// In en, this message translates to:
  /// **'Takeoff waiting for rudder release'**
  String get statusTextTakeoffWaitingForRudderRelease;

  /// No description provided for @statusTextDisarmRudderDisarmDisabled.
  ///
  /// In en, this message translates to:
  /// **'Disarm: rudder disarm disabled'**
  String get statusTextDisarmRudderDisarmDisabled;

  /// No description provided for @statusTextRudderDisarmDisabled.
  ///
  /// In en, this message translates to:
  /// **'Rudder disarm: disabled'**
  String get statusTextRudderDisarmDisabled;

  /// No description provided for @statusTextFailedToSetFieldElevationArmed.
  ///
  /// In en, this message translates to:
  /// **'Failed to Set Field Elevation: Armed'**
  String get statusTextFailedToSetFieldElevationArmed;

  /// No description provided for @statusTextCannotCalibrateWithQTrimPitchSet.
  ///
  /// In en, this message translates to:
  /// **'Cannot calibrate with Q_TRIM_PITCH set'**
  String get statusTextCannotCalibrateWithQTrimPitchSet;

  /// No description provided for @statusTextGroundStart.
  ///
  /// In en, this message translates to:
  /// **'Ground start'**
  String get statusTextGroundStart;

  /// No description provided for @statusTextGroundStartWithDelay.
  ///
  /// In en, this message translates to:
  /// **'Ground start with delay'**
  String get statusTextGroundStartWithDelay;

  /// No description provided for @statusTextAlreadyFlyingNoTakeoff.
  ///
  /// In en, this message translates to:
  /// **'Already flying - no takeoff'**
  String get statusTextAlreadyFlyingNoTakeoff;

  /// No description provided for @statusTextAhrsFilterActive.
  ///
  /// In en, this message translates to:
  /// **'AHRS: {filter} active'**
  String statusTextAhrsFilterActive(String filter);

  /// No description provided for @statusTextBarometerCalibrationComplete.
  ///
  /// In en, this message translates to:
  /// **'Barometer {index} calibration complete'**
  String statusTextBarometerCalibrationComplete(String index);

  /// No description provided for @statusTextAirspeedCalibrated.
  ///
  /// In en, this message translates to:
  /// **'Airspeed {index} calibrated'**
  String statusTextAirspeedCalibrated(String index);

  /// No description provided for @statusTextAirspeedCalibratedWithOffset.
  ///
  /// In en, this message translates to:
  /// **'Airspeed {index} calibrated, offset = {offset}'**
  String statusTextAirspeedCalibratedWithOffset(String index, String offset);

  /// No description provided for @statusTextAirspeedCalibrationStarted.
  ///
  /// In en, this message translates to:
  /// **'Airspeed {index} calibration started'**
  String statusTextAirspeedCalibrationStarted(String index);

  /// No description provided for @statusTextAirspeedUnhealthy.
  ///
  /// In en, this message translates to:
  /// **'Airspeed {index} unhealthy'**
  String statusTextAirspeedUnhealthy(String index);

  /// No description provided for @statusTextEkf3ImuForcedReset.
  ///
  /// In en, this message translates to:
  /// **'EKF3 IMU{imu} forced reset'**
  String statusTextEkf3ImuForcedReset(String imu);

  /// No description provided for @statusTextEkf3ImuYawAligned.
  ///
  /// In en, this message translates to:
  /// **'EKF3 IMU{imu} yaw aligned'**
  String statusTextEkf3ImuYawAligned(String imu);

  /// No description provided for @statusTextEkf3ImuStoppedAiding.
  ///
  /// In en, this message translates to:
  /// **'EKF3 IMU{imu} stopped aiding'**
  String statusTextEkf3ImuStoppedAiding(String imu);

  /// No description provided for @statusTextEkf3ImuStartedRelativeAiding.
  ///
  /// In en, this message translates to:
  /// **'EKF3 IMU{imu} started relative aiding'**
  String statusTextEkf3ImuStartedRelativeAiding(String imu);

  /// No description provided for @statusTextEkf3ImuIsUsingGps.
  ///
  /// In en, this message translates to:
  /// **'EKF3 IMU{imu} is using GPS'**
  String statusTextEkf3ImuIsUsingGps(String imu);

  /// No description provided for @statusTextGpsDetected.
  ///
  /// In en, this message translates to:
  /// **'GPS {index}: detected {type}'**
  String statusTextGpsDetected(String index, String type);

  /// No description provided for @statusTextEscBadChannel.
  ///
  /// In en, this message translates to:
  /// **'ESC: bad channel {channel}'**
  String statusTextEscBadChannel(String channel);

  /// No description provided for @statusTextEscRunningTestOnChannel.
  ///
  /// In en, this message translates to:
  /// **'ESC: Running test on channel {channel}'**
  String statusTextEscRunningTestOnChannel(String channel);

  /// No description provided for @statusTextEscTestResult.
  ///
  /// In en, this message translates to:
  /// **'ESC: Test {result}'**
  String statusTextEscTestResult(String result);

  /// No description provided for @statusTextFieldElevationSet.
  ///
  /// In en, this message translates to:
  /// **'Field Elevation Set: {meters}m'**
  String statusTextFieldElevationSet(String meters);

  /// No description provided for @statusTextEnteredVtolMode.
  ///
  /// In en, this message translates to:
  /// **'Entered VTOL mode'**
  String get statusTextEnteredVtolMode;

  /// No description provided for @statusTextExitedVtolMode.
  ///
  /// In en, this message translates to:
  /// **'Exited VTOL mode'**
  String get statusTextExitedVtolMode;

  /// No description provided for @statusTextInvalidVtolMode.
  ///
  /// In en, this message translates to:
  /// **'Invalid VTOL mode'**
  String get statusTextInvalidVtolMode;

  /// No description provided for @statusTextVtolNotAvailable.
  ///
  /// In en, this message translates to:
  /// **'VTOL not available'**
  String get statusTextVtolNotAvailable;

  /// No description provided for @statusTextVtolTransitionOnlyInAuto.
  ///
  /// In en, this message translates to:
  /// **'VTOL transition only in AUTO'**
  String get statusTextVtolTransitionOnlyInAuto;

  /// No description provided for @statusTextTransitionAirspeedWait.
  ///
  /// In en, this message translates to:
  /// **'Transition airspeed wait'**
  String get statusTextTransitionAirspeedWait;

  /// No description provided for @statusTextTransitionDone.
  ///
  /// In en, this message translates to:
  /// **'Transition done'**
  String get statusTextTransitionDone;

  /// No description provided for @statusTextTransitionFailedExceededTimeLimit.
  ///
  /// In en, this message translates to:
  /// **'Transition failed, exceeded time limit'**
  String get statusTextTransitionFailedExceededTimeLimit;

  /// No description provided for @statusTextTransitionFwDone.
  ///
  /// In en, this message translates to:
  /// **'Transition FW done'**
  String get statusTextTransitionFwDone;

  /// No description provided for @statusTextFailedCompleteTakeoffWithinTimeLimit.
  ///
  /// In en, this message translates to:
  /// **'Failed to complete takeoff within time limit'**
  String get statusTextFailedCompleteTakeoffWithinTimeLimit;

  /// No description provided for @statusTextFailedCompleteTakeoffExcessiveWind.
  ///
  /// In en, this message translates to:
  /// **'Failed to complete takeoff, excessive wind'**
  String get statusTextFailedCompleteTakeoffExcessiveWind;

  /// No description provided for @statusTextUserTakeoffOnlyInGuidedMode.
  ///
  /// In en, this message translates to:
  /// **'User Takeoff only in GUIDED mode'**
  String get statusTextUserTakeoffOnlyInGuidedMode;

  /// No description provided for @statusTextEngineRunning.
  ///
  /// In en, this message translates to:
  /// **'Engine running'**
  String get statusTextEngineRunning;

  /// No description provided for @statusTextStartingEngine.
  ///
  /// In en, this message translates to:
  /// **'Starting engine'**
  String get statusTextStartingEngine;

  /// No description provided for @statusTextStoppedEngine.
  ///
  /// In en, this message translates to:
  /// **'Stopped engine'**
  String get statusTextStoppedEngine;

  /// No description provided for @statusTextEngineAlreadyRunning.
  ///
  /// In en, this message translates to:
  /// **'Engine: already running'**
  String get statusTextEngineAlreadyRunning;

  /// No description provided for @statusTextEngineAboveRedlineRpm.
  ///
  /// In en, this message translates to:
  /// **'Engine: Above redline RPM'**
  String get statusTextEngineAboveRedlineRpm;

  /// No description provided for @statusTextEngineMaxCrankAttemptsReached.
  ///
  /// In en, this message translates to:
  /// **'Engine max crank attempts reached'**
  String get statusTextEngineMaxCrankAttemptsReached;

  /// No description provided for @statusTextEngineStartControlDisabledByAux.
  ///
  /// In en, this message translates to:
  /// **'Engine: start control disabled by aux function'**
  String get statusTextEngineStartControlDisabledByAux;

  /// No description provided for @statusTextUncommandedEngineStop.
  ///
  /// In en, this message translates to:
  /// **'Uncommanded engine stop'**
  String get statusTextUncommandedEngineStop;

  /// No description provided for @statusTextUnknownEfiType.
  ///
  /// In en, this message translates to:
  /// **'Unknown EFI type'**
  String get statusTextUnknownEfiType;

  /// No description provided for @statusTextSmartRtlDeactivatedInitFailed.
  ///
  /// In en, this message translates to:
  /// **'SmartRTL deactivated: init failed'**
  String get statusTextSmartRtlDeactivatedInitFailed;

  /// No description provided for @statusTextSmartRtlLowOnSpace.
  ///
  /// In en, this message translates to:
  /// **'SmartRTL Low on space!'**
  String get statusTextSmartRtlLowOnSpace;

  /// No description provided for @statusTextTerminatingDueToDualLoss.
  ///
  /// In en, this message translates to:
  /// **'Terminating due to dual loss'**
  String get statusTextTerminatingDueToDualLoss;

  /// No description provided for @statusTextTerminatingDueToFenceBreach.
  ///
  /// In en, this message translates to:
  /// **'Terminating due to fence breach'**
  String get statusTextTerminatingDueToFenceBreach;

  /// No description provided for @statusTextTerminatingDueToRcFailure.
  ///
  /// In en, this message translates to:
  /// **'Terminating due to RC failure'**
  String get statusTextTerminatingDueToRcFailure;

  /// No description provided for @statusTextUnableToTerminateNotConfigured.
  ///
  /// In en, this message translates to:
  /// **'Unable to terminate, termination is not configured'**
  String get statusTextUnableToTerminateNotConfigured;

  /// No description provided for @statusTextAfsNotEnabledCantTerminate.
  ///
  /// In en, this message translates to:
  /// **'AFS not enabled, can\'t terminate the vehicle'**
  String get statusTextAfsNotEnabledCantTerminate;

  /// No description provided for @statusTextAfsStateAfsAuto.
  ///
  /// In en, this message translates to:
  /// **'AFS State: AFS_AUTO'**
  String get statusTextAfsStateAfsAuto;

  /// No description provided for @statusTextAfsStateAfsAutoGcsOk.
  ///
  /// In en, this message translates to:
  /// **'AFS State: AFS_AUTO, GCS now OK'**
  String get statusTextAfsStateAfsAutoGcsOk;

  /// No description provided for @statusTextAfsStateAfsAutoGpsOk.
  ///
  /// In en, this message translates to:
  /// **'AFS State: AFS_AUTO, GPS now OK'**
  String get statusTextAfsStateAfsAutoGpsOk;

  /// No description provided for @statusTextAfsStateDataLinkLoss.
  ///
  /// In en, this message translates to:
  /// **'AFS State: DATA_LINK_LOSS'**
  String get statusTextAfsStateDataLinkLoss;

  /// No description provided for @statusTextAfsStateGpsLoss.
  ///
  /// In en, this message translates to:
  /// **'AFS State: GPS_LOSS'**
  String get statusTextAfsStateGpsLoss;

  /// No description provided for @statusTextAdsbIdent.
  ///
  /// In en, this message translates to:
  /// **'ADSB: IDENT!'**
  String get statusTextAdsbIdent;

  /// No description provided for @statusTextAdsbUnableInitializeDriver.
  ///
  /// In en, this message translates to:
  /// **'ADSB: Unable to initialize ADSB driver'**
  String get statusTextAdsbUnableInitializeDriver;

  /// No description provided for @statusTextAdsbUnableInitializeVehicleList.
  ///
  /// In en, this message translates to:
  /// **'ADSB: Unable to initialize ADSB vehicle list'**
  String get statusTextAdsbUnableInitializeVehicleList;

  /// No description provided for @statusTextLandingAbortSequenceStart.
  ///
  /// In en, this message translates to:
  /// **'Landing abort sequence start'**
  String get statusTextLandingAbortSequenceStart;

  /// No description provided for @statusTextLandDescendStarted.
  ///
  /// In en, this message translates to:
  /// **'Land descend started'**
  String get statusTextLandDescendStarted;

  /// No description provided for @statusTextLandFinalStarted.
  ///
  /// In en, this message translates to:
  /// **'Land final started'**
  String get statusTextLandFinalStarted;

  /// No description provided for @statusTextLandingConfigErrorInvalidLandType.
  ///
  /// In en, this message translates to:
  /// **'Landing configuration error, invalid LAND_TYPE'**
  String get statusTextLandingConfigErrorInvalidLandType;

  /// No description provided for @statusTextInLandingSequenceMissionReset.
  ///
  /// In en, this message translates to:
  /// **'In landing sequence: mission reset'**
  String get statusTextInLandingSequenceMissionReset;

  /// No description provided for @statusTextUnableRestartLandingSequence.
  ///
  /// In en, this message translates to:
  /// **'Unable to restart landing sequence'**
  String get statusTextUnableRestartLandingSequence;

  /// No description provided for @statusTextUnableStartLandingSequence.
  ///
  /// In en, this message translates to:
  /// **'Unable to start landing sequence'**
  String get statusTextUnableStartLandingSequence;

  /// No description provided for @statusTextLandingGearDeploy.
  ///
  /// In en, this message translates to:
  /// **'LandingGear: DEPLOY'**
  String get statusTextLandingGearDeploy;

  /// No description provided for @statusTextLandingGearRetract.
  ///
  /// In en, this message translates to:
  /// **'LandingGear: RETRACT'**
  String get statusTextLandingGearRetract;

  /// No description provided for @statusTextManualRecoveryStarted.
  ///
  /// In en, this message translates to:
  /// **'Manual recovery started'**
  String get statusTextManualRecoveryStarted;

  /// No description provided for @statusTextReturnPathActive.
  ///
  /// In en, this message translates to:
  /// **'Return path active'**
  String get statusTextReturnPathActive;

  /// No description provided for @statusTextReturnPathStarted.
  ///
  /// In en, this message translates to:
  /// **'Return path started'**
  String get statusTextReturnPathStarted;

  /// No description provided for @statusTextRejectingRtlCloserLand.
  ///
  /// In en, this message translates to:
  /// **'Rejecting RTL: closer land if mis continued'**
  String get statusTextRejectingRtlCloserLand;

  /// No description provided for @statusTextMinAltFenceEnabledAuto.
  ///
  /// In en, this message translates to:
  /// **'Min Alt fence enabled (auto enable)'**
  String get statusTextMinAltFenceEnabledAuto;

  /// No description provided for @statusTextPayloadPlaceAborted.
  ///
  /// In en, this message translates to:
  /// **'Payload place aborted'**
  String get statusTextPayloadPlaceAborted;

  /// No description provided for @statusTextOutOfMemoryForUpload.
  ///
  /// In en, this message translates to:
  /// **'Out of memory for upload'**
  String get statusTextOutOfMemoryForUpload;

  /// No description provided for @statusTextRestoredWatchdogHome.
  ///
  /// In en, this message translates to:
  /// **'Restored watchdog home'**
  String get statusTextRestoredWatchdogHome;

  /// No description provided for @statusTextSoaringDisabled.
  ///
  /// In en, this message translates to:
  /// **'Soaring: Disabled.'**
  String get statusTextSoaringDisabled;

  /// No description provided for @statusTextSoaringEnabledAutomaticModeChanges.
  ///
  /// In en, this message translates to:
  /// **'Soaring: Enabled, automatic mode changes.'**
  String get statusTextSoaringEnabledAutomaticModeChanges;

  /// No description provided for @statusTextSoaringEnabledManualModeChanges.
  ///
  /// In en, this message translates to:
  /// **'Soaring: Enabled, manual mode changes.'**
  String get statusTextSoaringEnabledManualModeChanges;

  /// No description provided for @statusTextNetInitialized.
  ///
  /// In en, this message translates to:
  /// **'NET: Initialized'**
  String get statusTextNetInitialized;

  /// No description provided for @statusTextNetBackendFailed.
  ///
  /// In en, this message translates to:
  /// **'NET: backend failed'**
  String get statusTextNetBackendFailed;

  /// No description provided for @statusTextNetBackendInitFailed.
  ///
  /// In en, this message translates to:
  /// **'NET: backend init failed'**
  String get statusTextNetBackendInitFailed;

  /// No description provided for @statusTextFlowCalFailedToStart.
  ///
  /// In en, this message translates to:
  /// **'FlowCal: failed to start'**
  String get statusTextFlowCalFailedToStart;

  /// No description provided for @statusTextFailedToInitializeMavftp.
  ///
  /// In en, this message translates to:
  /// **'failed to initialize MAVFTP'**
  String get statusTextFailedToInitializeMavftp;

  /// No description provided for @statusTextFtpDisabled.
  ///
  /// In en, this message translates to:
  /// **'FTP disabled'**
  String get statusTextFtpDisabled;

  /// No description provided for @statusTextUnsupportedFtpOpcode.
  ///
  /// In en, this message translates to:
  /// **'Unsupported FTP: {opcode}'**
  String statusTextUnsupportedFtpOpcode(String opcode);

  /// No description provided for @statusTextCompassCalRequiresRebootAfterPriorityChange.
  ///
  /// In en, this message translates to:
  /// **'Compass cal requires reboot after priority change'**
  String get statusTextCompassCalRequiresRebootAfterPriorityChange;

  /// No description provided for @statusTextCompassCalObjectNotInitialised.
  ///
  /// In en, this message translates to:
  /// **'Compass cal object not initialised'**
  String get statusTextCompassCalObjectNotInitialised;

  /// No description provided for @statusTextCompassCalRequiresGpsLock.
  ///
  /// In en, this message translates to:
  /// **'Compass cal requires GPS lock'**
  String get statusTextCompassCalRequiresGpsLock;

  /// No description provided for @statusTextCompassCalibratorCannotStartThread.
  ///
  /// In en, this message translates to:
  /// **'CompassCalibrator: Cannot start compass thread.'**
  String get statusTextCompassCalibratorCannotStartThread;

  /// No description provided for @statusTextCompassCalibrationFailedToStart.
  ///
  /// In en, this message translates to:
  /// **'Compass calibration failed to start'**
  String get statusTextCompassCalibrationFailedToStart;

  /// No description provided for @statusTextDisarmToAllowCompassCalibration.
  ///
  /// In en, this message translates to:
  /// **'Disarm to allow compass calibration'**
  String get statusTextDisarmToAllowCompassCalibration;

  /// No description provided for @statusTextMagNoPositionAvailable.
  ///
  /// In en, this message translates to:
  /// **'Mag: no position available'**
  String get statusTextMagNoPositionAvailable;

  /// No description provided for @statusTextMagWmmTableError.
  ///
  /// In en, this message translates to:
  /// **'Mag: WMM table error'**
  String get statusTextMagWmmTableError;

  /// No description provided for @statusTextAllocationErrorUnableToAllocate.
  ///
  /// In en, this message translates to:
  /// **'Unable to allocate {resource}'**
  String statusTextAllocationErrorUnableToAllocate(String resource);

  /// No description provided for @statusTextTrimOverMaximumTenDegrees.
  ///
  /// In en, this message translates to:
  /// **'trim over maximum of 10 degrees'**
  String get statusTextTrimOverMaximumTenDegrees;

  /// No description provided for @statusTextUnsupportedTrimRotation.
  ///
  /// In en, this message translates to:
  /// **'unsupported trim rotation'**
  String get statusTextUnsupportedTrimRotation;

  /// No description provided for @statusTextMissionTwoItems.
  ///
  /// In en, this message translates to:
  /// **'Mission: {index} {item}'**
  String statusTextMissionTwoItems(String index, String item);

  /// No description provided for @statusTextMissionThreeItems.
  ///
  /// In en, this message translates to:
  /// **'Mission: {index} {item} {value}'**
  String statusTextMissionThreeItems(String index, String item, String value);

  /// No description provided for @statusTextMissionJump.
  ///
  /// In en, this message translates to:
  /// **'Mission: {index} Jump {current}/{total}'**
  String statusTextMissionJump(String index, String current, String total);

  /// No description provided for @statusTextFlightPlanReceived.
  ///
  /// In en, this message translates to:
  /// **'Flight plan received'**
  String get statusTextFlightPlanReceived;

  /// No description provided for @statusTextFlightPlanUpdateRejected.
  ///
  /// In en, this message translates to:
  /// **'Flight plan update rejected'**
  String get statusTextFlightPlanUpdateRejected;

  /// No description provided for @statusTextMissionUploadTimeout.
  ///
  /// In en, this message translates to:
  /// **'Mission upload timeout'**
  String get statusTextMissionUploadTimeout;

  /// No description provided for @statusTextMissionCompleteChangingModeToRtl.
  ///
  /// In en, this message translates to:
  /// **'Mission complete, changing mode to RTL'**
  String get statusTextMissionCompleteChangingModeToRtl;

  /// No description provided for @statusTextAutoMissionChangedRestartedCommand.
  ///
  /// In en, this message translates to:
  /// **'Auto mission changed, restarted command'**
  String get statusTextAutoMissionChangedRestartedCommand;

  /// No description provided for @statusTextAutoMissionChangedFailedRestartCommand.
  ///
  /// In en, this message translates to:
  /// **'Auto mission changed but failed to restart command'**
  String get statusTextAutoMissionChangedFailedRestartCommand;

  /// No description provided for @statusTextAutoMissingTakeoffCmd.
  ///
  /// In en, this message translates to:
  /// **'Auto: Missing Takeoff Cmd'**
  String get statusTextAutoMissingTakeoffCmd;

  /// No description provided for @statusTextAircraftInAutoWithoutRunningMission.
  ///
  /// In en, this message translates to:
  /// **'Aircraft in auto without a running mission'**
  String get statusTextAircraftInAutoWithoutRunningMission;

  /// No description provided for @statusTextTakeoffWaypointRequired.
  ///
  /// In en, this message translates to:
  /// **'Takeoff waypoint required'**
  String get statusTextTakeoffWaypointRequired;

  /// No description provided for @statusTextModeChangeAutoRtlFailedNoLandingSequence.
  ///
  /// In en, this message translates to:
  /// **'Mode change to AUTO RTL failed: No landing sequence found'**
  String get statusTextModeChangeAutoRtlFailedNoLandingSequence;

  /// No description provided for @statusTextModeChangeAutoRtlFailedNoReturnPath.
  ///
  /// In en, this message translates to:
  /// **'Mode change to AUTO RTL failed: No return path found'**
  String get statusTextModeChangeAutoRtlFailedNoReturnPath;

  /// No description provided for @statusTextModeChangeAutoRtlFailedNoReturnPathOrLanding.
  ///
  /// In en, this message translates to:
  /// **'Mode change to AUTO RTL failed: No return path or landing sequence found'**
  String get statusTextModeChangeAutoRtlFailedNoReturnPathOrLanding;

  /// No description provided for @statusTextModeChangeDeniedInFenceRecovery.
  ///
  /// In en, this message translates to:
  /// **'Mode change to {mode} denied, in fence recovery'**
  String statusTextModeChangeDeniedInFenceRecovery(Object mode);

  /// No description provided for @statusTextModeChangeDeniedGcsEntryDisabled.
  ///
  /// In en, this message translates to:
  /// **'Mode change to {mode} denied, GCS entry disabled (FLTMODE_GCSBLOCK)'**
  String statusTextModeChangeDeniedGcsEntryDisabled(Object mode);

  /// No description provided for @statusTextModeChangeDeniedWhileInBreach.
  ///
  /// In en, this message translates to:
  /// **'Mode change to {mode} denied, while in breach'**
  String statusTextModeChangeDeniedWhileInBreach(Object mode);

  /// No description provided for @statusTextModeChangeDeniedWithReason.
  ///
  /// In en, this message translates to:
  /// **'Mode change to {mode} denied, {reason}'**
  String statusTextModeChangeDeniedWithReason(Object mode, Object reason);

  /// No description provided for @statusTextLoiterOrbitsComplete.
  ///
  /// In en, this message translates to:
  /// **'Loiter orbits complete'**
  String get statusTextLoiterOrbitsComplete;

  /// No description provided for @statusTextLoiterTimeComplete.
  ///
  /// In en, this message translates to:
  /// **'Loiter time complete'**
  String get statusTextLoiterTimeComplete;

  /// No description provided for @statusTextLoiterToAltComplete.
  ///
  /// In en, this message translates to:
  /// **'Loiter to alt complete'**
  String get statusTextLoiterToAltComplete;

  /// No description provided for @statusTextReachedAltitude.
  ///
  /// In en, this message translates to:
  /// **'Reached altitude'**
  String get statusTextReachedAltitude;

  /// No description provided for @statusTextNeedMavlink2ForItemTransfer.
  ///
  /// In en, this message translates to:
  /// **'Need mavlink2 for item transfer'**
  String get statusTextNeedMavlink2ForItemTransfer;

  /// No description provided for @statusTextGotMissionItemUseMissionItemInt.
  ///
  /// In en, this message translates to:
  /// **'got MISSION_ITEM; GCS should send MISSION_ITEM_INT'**
  String get statusTextGotMissionItemUseMissionItemInt;

  /// No description provided for @statusTextGotMissionRequestUseMissionRequestInt.
  ///
  /// In en, this message translates to:
  /// **'got MISSION_REQUEST; use MISSION_REQUEST_INT!'**
  String get statusTextGotMissionRequestUseMissionRequestInt;

  /// No description provided for @statusTextStartingVtolLandApproachPath.
  ///
  /// In en, this message translates to:
  /// **'Starting VTOL land approach path'**
  String get statusTextStartingVtolLandApproachPath;

  /// No description provided for @statusTextUnableToStartFindLandingAbortSequence.
  ///
  /// In en, this message translates to:
  /// **'Unable to start find a landing abort sequence'**
  String get statusTextUnableToStartFindLandingAbortSequence;

  /// No description provided for @statusTextNavScriptTimeOut.
  ///
  /// In en, this message translates to:
  /// **'NavScript time out'**
  String get statusTextNavScriptTimeOut;

  /// No description provided for @statusTextNavScriptTimeTimedOut.
  ///
  /// In en, this message translates to:
  /// **'NavScriptTime timed out'**
  String get statusTextNavScriptTimeTimedOut;

  /// No description provided for @statusTextReachedWaypoint.
  ///
  /// In en, this message translates to:
  /// **'Reached waypoint #{index} dist {distance}m'**
  String statusTextReachedWaypoint(String index, String distance);

  /// No description provided for @statusTextPassedWaypoint.
  ///
  /// In en, this message translates to:
  /// **'Passed waypoint #{index} dist {distance}m'**
  String statusTextPassedWaypoint(String index, String distance);

  /// No description provided for @statusTextReachedCommand.
  ///
  /// In en, this message translates to:
  /// **'Reached command #{index}'**
  String statusTextReachedCommand(String index);

  /// No description provided for @statusTextDelayingSeconds.
  ///
  /// In en, this message translates to:
  /// **'Delaying {seconds} sec'**
  String statusTextDelayingSeconds(String seconds);

  /// No description provided for @statusTextTakeoffCompleteAt.
  ///
  /// In en, this message translates to:
  /// **'Takeoff complete at {altitude}m'**
  String statusTextTakeoffCompleteAt(String altitude);

  /// No description provided for @statusTextTakeoffLevelOffStartingAt.
  ///
  /// In en, this message translates to:
  /// **'Takeoff level-off starting at {altitude}m'**
  String statusTextTakeoffLevelOffStartingAt(String altitude);

  /// No description provided for @statusTextClimbingToTkoffAltThenLoitering.
  ///
  /// In en, this message translates to:
  /// **'Climbing to TKOFF alt then loitering'**
  String get statusTextClimbingToTkoffAltThenLoitering;

  /// No description provided for @statusTextAboveTkoffAltLoitering.
  ///
  /// In en, this message translates to:
  /// **'Above TKOFF alt - loitering'**
  String get statusTextAboveTkoffAltLoitering;

  /// No description provided for @statusTextTakeoffToAltDistHeading.
  ///
  /// In en, this message translates to:
  /// **'Takeoff to {alt}m for {dist}m heading {heading} deg'**
  String statusTextTakeoffToAltDistHeading(
      String alt, String dist, String heading);

  /// No description provided for @statusTextThrottleArmed.
  ///
  /// In en, this message translates to:
  /// **'Throttle armed'**
  String get statusTextThrottleArmed;

  /// No description provided for @statusTextThrottleDisarmed.
  ///
  /// In en, this message translates to:
  /// **'Throttle disarmed'**
  String get statusTextThrottleDisarmed;

  /// No description provided for @statusTextAutolandDirection.
  ///
  /// In en, this message translates to:
  /// **'Autoland direction= {direction}'**
  String statusTextAutolandDirection(String direction);

  /// No description provided for @statusTextTriggeredAutoGpsSpeed.
  ///
  /// In en, this message translates to:
  /// **'Triggered AUTO. GPS speed = {speed}'**
  String statusTextTriggeredAutoGpsSpeed(String speed);

  /// No description provided for @statusTextArmedAutoXaccelWaiting.
  ///
  /// In en, this message translates to:
  /// **'Armed AUTO, xaccel = {accel} m/s/s, waiting {seconds} sec'**
  String statusTextArmedAutoXaccelWaiting(String accel, String seconds);

  /// No description provided for @statusTextTimeoutAuto.
  ///
  /// In en, this message translates to:
  /// **'Timeout AUTO'**
  String get statusTextTimeoutAuto;

  /// No description provided for @statusTextBadLaunchAuto.
  ///
  /// In en, this message translates to:
  /// **'Bad launch AUTO'**
  String get statusTextBadLaunchAuto;

  /// No description provided for @statusTextTakeoffTimeoutLowSpeed.
  ///
  /// In en, this message translates to:
  /// **'Takeoff timeout: {speed} m/s speed < 4m/s'**
  String statusTextTakeoffTimeoutLowSpeed(String speed);

  /// No description provided for @statusTextMissionStartingCircle.
  ///
  /// In en, this message translates to:
  /// **'Mission: starting circle {current}/{total}'**
  String statusTextMissionStartingCircle(String current, String total);

  /// No description provided for @statusTextWatchdogResumeWp.
  ///
  /// In en, this message translates to:
  /// **'Watchdog: resume WP {index}'**
  String statusTextWatchdogResumeWp(String index);

  /// No description provided for @statusTextLoiterToAltStuckAt.
  ///
  /// In en, this message translates to:
  /// **'Loiter to alt was stuck at {altitude}'**
  String statusTextLoiterToAltStuckAt(String altitude);

  /// No description provided for @statusTextSkippingInvalidCmd.
  ///
  /// In en, this message translates to:
  /// **'Skipping invalid cmd #{index}'**
  String statusTextSkippingInvalidCmd(String index);

  /// No description provided for @statusTextOnlyItemsSupported.
  ///
  /// In en, this message translates to:
  /// **'Only {count} items are supported'**
  String statusTextOnlyItemsSupported(String count);

  /// No description provided for @statusTextHoldingCourse.
  ///
  /// In en, this message translates to:
  /// **'Holding course {course} at {speed}m/s ({remaining})'**
  String statusTextHoldingCourse(String course, String speed, String remaining);

  /// No description provided for @statusTextReachedDescentRate.
  ///
  /// In en, this message translates to:
  /// **'Reached descent rate {rate} m/s'**
  String statusTextReachedDescentRate(String rate);

  /// No description provided for @statusTextSetAirspeed.
  ///
  /// In en, this message translates to:
  /// **'Set airspeed {speed} m/s'**
  String statusTextSetAirspeed(String speed);

  /// No description provided for @statusTextSetGroundspeed.
  ///
  /// In en, this message translates to:
  /// **'Set groundspeed {speed}'**
  String statusTextSetGroundspeed(String speed);

  /// No description provided for @statusTextSetInverted.
  ///
  /// In en, this message translates to:
  /// **'Set inverted {value}'**
  String statusTextSetInverted(String value);

  /// No description provided for @statusTextSetThrottle.
  ///
  /// In en, this message translates to:
  /// **'Set throttle {value}'**
  String statusTextSetThrottle(String value);

  /// No description provided for @statusTextSelectedApproachPath.
  ///
  /// In en, this message translates to:
  /// **'Selected an approach path of {distance}'**
  String statusTextSelectedApproachPath(String distance);

  /// No description provided for @statusTextEkf2ImuForcedReset.
  ///
  /// In en, this message translates to:
  /// **'EKF2 IMU{imu} forced reset'**
  String statusTextEkf2ImuForcedReset(String imu);

  /// No description provided for @statusTextEkf2ImuStoppedAiding.
  ///
  /// In en, this message translates to:
  /// **'EKF2 IMU{imu} has stopped aiding'**
  String statusTextEkf2ImuStoppedAiding(String imu);

  /// No description provided for @statusTextEkf2ImuIsUsingGps.
  ///
  /// In en, this message translates to:
  /// **'EKF2 IMU{imu} is using GPS'**
  String statusTextEkf2ImuIsUsingGps(String imu);

  /// No description provided for @statusTextEkf2ImuIsUsingExternalNav.
  ///
  /// In en, this message translates to:
  /// **'EKF2 IMU{imu} is using external nav data'**
  String statusTextEkf2ImuIsUsingExternalNav(String imu);

  /// No description provided for @statusTextEkf3ImuEmergencyYawReset.
  ///
  /// In en, this message translates to:
  /// **'EKF3 IMU{imu} emergency yaw reset'**
  String statusTextEkf3ImuEmergencyYawReset(String imu);

  /// No description provided for @statusTextEkf3ImuGsfNotEnoughMemory.
  ///
  /// In en, this message translates to:
  /// **'EKF3 IMU{imu} GSF: not enough memory'**
  String statusTextEkf3ImuGsfNotEnoughMemory(String imu);

  /// No description provided for @statusTextEkf3ImuIsUsingExternalNav.
  ///
  /// In en, this message translates to:
  /// **'EKF3 IMU{imu} is using external nav data'**
  String statusTextEkf3ImuIsUsingExternalNav(String imu);

  /// No description provided for @statusTextEkf3ImuIsUsingRangeBeacons.
  ///
  /// In en, this message translates to:
  /// **'EKF3 IMU{imu} is using range beacons'**
  String statusTextEkf3ImuIsUsingRangeBeacons(String imu);

  /// No description provided for @statusTextEkf3ImuMagGroundMagAnomaly.
  ///
  /// In en, this message translates to:
  /// **'EKF3 IMU{imu} MAG{mag} ground mag anomaly, yaw re-aligned'**
  String statusTextEkf3ImuMagGroundMagAnomaly(String imu, String mag);

  /// No description provided for @statusTextBatteryStatus.
  ///
  /// In en, this message translates to:
  /// **'Battery {index} is {state} {voltage}V used {mah} mAh'**
  String statusTextBatteryStatus(
      String index, String state, String voltage, String mah);

  /// No description provided for @statusTextAdsbFoundTransceiverOnChannel.
  ///
  /// In en, this message translates to:
  /// **'ADSB: Found transceiver on channel {channel}'**
  String statusTextAdsbFoundTransceiverOnChannel(String channel);

  /// No description provided for @statusTextAbortingTerminationDueTo.
  ///
  /// In en, this message translates to:
  /// **'Aborting termination due to {reason}'**
  String statusTextAbortingTerminationDueTo(String reason);

  /// No description provided for @statusTextMagCompassDevidRemoved.
  ///
  /// In en, this message translates to:
  /// **'Mag: Compass #{index} with DEVID {devid} removed'**
  String statusTextMagCompassDevidRemoved(String index, String devid);

  /// No description provided for @statusTextMagCompassDevidReplaced.
  ///
  /// In en, this message translates to:
  /// **'Mag: Compass #{index} with DEVID {devid} replaced'**
  String statusTextMagCompassDevidReplaced(String index, String devid);

  /// No description provided for @statusTextCanBusMessage.
  ///
  /// In en, this message translates to:
  /// **'CAN[{bus}] {message}'**
  String statusTextCanBusMessage(String bus, String message);

  /// No description provided for @statusTextAirspeed1NotHealthy.
  ///
  /// In en, this message translates to:
  /// **'Airspeed 1 not healthy'**
  String get statusTextAirspeed1NotHealthy;

  /// No description provided for @statusTextAltDisparity.
  ///
  /// In en, this message translates to:
  /// **'Alt disparity'**
  String get statusTextAltDisparity;

  /// No description provided for @statusTextAltitudeDisparity.
  ///
  /// In en, this message translates to:
  /// **'Altitude disparity'**
  String get statusTextAltitudeDisparity;

  /// No description provided for @statusTextAutoModeNotArmable.
  ///
  /// In en, this message translates to:
  /// **'AUTO mode not armable'**
  String get statusTextAutoModeNotArmable;

  /// No description provided for @statusTextBatteryBelowMinArmingCapacity.
  ///
  /// In en, this message translates to:
  /// **'Battery below minimum arming capacity'**
  String get statusTextBatteryBelowMinArmingCapacity;

  /// No description provided for @statusTextBatteryBelowMinArmingVoltage.
  ///
  /// In en, this message translates to:
  /// **'Battery below minimum arming voltage'**
  String get statusTextBatteryBelowMinArmingVoltage;

  /// No description provided for @statusTextBatteryUnhealthy.
  ///
  /// In en, this message translates to:
  /// **'Battery unhealthy'**
  String get statusTextBatteryUnhealthy;

  /// No description provided for @statusTextBatteryFailsafe.
  ///
  /// In en, this message translates to:
  /// **'Battery failsafe'**
  String get statusTextBatteryFailsafe;

  /// No description provided for @statusTextBatteryLowVoltageFailsafe.
  ///
  /// In en, this message translates to:
  /// **'Battery low voltage failsafe'**
  String get statusTextBatteryLowVoltageFailsafe;

  /// No description provided for @statusTextBatteryCriticalVoltageFailsafe.
  ///
  /// In en, this message translates to:
  /// **'Battery critical voltage failsafe'**
  String get statusTextBatteryCriticalVoltageFailsafe;

  /// No description provided for @statusTextBatteryLowCapacityFailsafe.
  ///
  /// In en, this message translates to:
  /// **'Battery low capacity failsafe'**
  String get statusTextBatteryLowCapacityFailsafe;

  /// No description provided for @statusTextBatteryCriticalCapacityFailsafe.
  ///
  /// In en, this message translates to:
  /// **'Battery critical capacity failsafe'**
  String get statusTextBatteryCriticalCapacityFailsafe;

  /// No description provided for @statusTextBatteryFailsafeMisconfiguration.
  ///
  /// In en, this message translates to:
  /// **'Battery failsafe misconfiguration'**
  String get statusTextBatteryFailsafeMisconfiguration;

  /// No description provided for @statusTextBatteryCapacityFailsafeCriticalGteLow.
  ///
  /// In en, this message translates to:
  /// **'Battery capacity failsafe critical >= low'**
  String get statusTextBatteryCapacityFailsafeCriticalGteLow;

  /// No description provided for @statusTextBatteryVoltageFailsafeCriticalGteLow.
  ///
  /// In en, this message translates to:
  /// **'Battery voltage failsafe critical >= low'**
  String get statusTextBatteryVoltageFailsafeCriticalGteLow;

  /// No description provided for @statusTextCompassNotCalibrated.
  ///
  /// In en, this message translates to:
  /// **'Compass not calibrated'**
  String get statusTextCompassNotCalibrated;

  /// No description provided for @statusTextCompassCalibratedRequiresReboot.
  ///
  /// In en, this message translates to:
  /// **'Compass calibrated requires reboot'**
  String get statusTextCompassCalibratedRequiresReboot;

  /// No description provided for @statusTextCompassCalibrationRunning.
  ///
  /// In en, this message translates to:
  /// **'Compass calibration running'**
  String get statusTextCompassCalibrationRunning;

  /// No description provided for @statusTextCompassOffsetsTooHigh.
  ///
  /// In en, this message translates to:
  /// **'Compass offsets too high'**
  String get statusTextCompassOffsetsTooHigh;

  /// No description provided for @statusTextCompassesInconsistent.
  ///
  /// In en, this message translates to:
  /// **'Compasses inconsistent'**
  String get statusTextCompassesInconsistent;

  /// No description provided for @statusTextCheckMagField.
  ///
  /// In en, this message translates to:
  /// **'Check mag field'**
  String get statusTextCheckMagField;

  /// No description provided for @statusTextEkfAttitudeBad.
  ///
  /// In en, this message translates to:
  /// **'EKF attitude is bad'**
  String get statusTextEkfAttitudeBad;

  /// No description provided for @statusTextEkfPositionVariance.
  ///
  /// In en, this message translates to:
  /// **'EKF position variance'**
  String get statusTextEkfPositionVariance;

  /// No description provided for @statusTextEkfVelocityVariance.
  ///
  /// In en, this message translates to:
  /// **'EKF velocity variance'**
  String get statusTextEkfVelocityVariance;

  /// No description provided for @statusTextEkfCompassVariance.
  ///
  /// In en, this message translates to:
  /// **'EKF compass variance'**
  String get statusTextEkfCompassVariance;

  /// No description provided for @statusTextEkfHeightVariance.
  ///
  /// In en, this message translates to:
  /// **'EKF height variance'**
  String get statusTextEkfHeightVariance;

  /// No description provided for @statusTextFenceRequiresPosition.
  ///
  /// In en, this message translates to:
  /// **'Fence requires position'**
  String get statusTextFenceRequiresPosition;

  /// No description provided for @statusTextFenceEnabledNeedPositionEstimate.
  ///
  /// In en, this message translates to:
  /// **'Fence enabled, need position estimate'**
  String get statusTextFenceEnabledNeedPositionEstimate;

  /// No description provided for @statusTextGpsGlitch.
  ///
  /// In en, this message translates to:
  /// **'GPS Glitch'**
  String get statusTextGpsGlitch;

  /// No description provided for @statusTextGpsBlendingUnhealthy.
  ///
  /// In en, this message translates to:
  /// **'GPS blending unhealthy'**
  String get statusTextGpsBlendingUnhealthy;

  /// No description provided for @statusTextGpsGlitching.
  ///
  /// In en, this message translates to:
  /// **'GPS glitching'**
  String get statusTextGpsGlitching;

  /// No description provided for @statusTextHighGpsHdop.
  ///
  /// In en, this message translates to:
  /// **'High GPS HDOP'**
  String get statusTextHighGpsHdop;

  /// No description provided for @statusTextHomeTooFarFromEkfOrigin.
  ///
  /// In en, this message translates to:
  /// **'Home too far from EKF origin'**
  String get statusTextHomeTooFarFromEkfOrigin;

  /// No description provided for @statusTextGyrosInconsistent.
  ///
  /// In en, this message translates to:
  /// **'Gyros inconsistent'**
  String get statusTextGyrosInconsistent;

  /// No description provided for @statusTextGyrosNotCalibrated.
  ///
  /// In en, this message translates to:
  /// **'Gyros not calibrated'**
  String get statusTextGyrosNotCalibrated;

  /// No description provided for @statusTextGyrosNotHealthy.
  ///
  /// In en, this message translates to:
  /// **'Gyros not healthy'**
  String get statusTextGyrosNotHealthy;

  /// No description provided for @statusTextNeedAltEstimate.
  ///
  /// In en, this message translates to:
  /// **'Need Alt Estimate'**
  String get statusTextNeedAltEstimate;

  /// No description provided for @statusTextNeedPositionEstimate.
  ///
  /// In en, this message translates to:
  /// **'Need Position Estimate'**
  String get statusTextNeedPositionEstimate;

  /// No description provided for @statusTextNeed3dFix.
  ///
  /// In en, this message translates to:
  /// **'Need 3D Fix'**
  String get statusTextNeed3dFix;

  /// No description provided for @statusTextRcNotCalibrated.
  ///
  /// In en, this message translates to:
  /// **'RC not calibrated'**
  String get statusTextRcNotCalibrated;

  /// No description provided for @statusTextRcNotFound.
  ///
  /// In en, this message translates to:
  /// **'RC not found'**
  String get statusTextRcNotFound;

  /// No description provided for @statusTextRcCalibrating.
  ///
  /// In en, this message translates to:
  /// **'RC calibrating'**
  String get statusTextRcCalibrating;

  /// No description provided for @statusTextRtlModeNotArmable.
  ///
  /// In en, this message translates to:
  /// **'RTL mode not armable'**
  String get statusTextRtlModeNotArmable;

  /// No description provided for @statusTextSafetySwitch.
  ///
  /// In en, this message translates to:
  /// **'Safety Switch'**
  String get statusTextSafetySwitch;

  /// No description provided for @statusTextWaitingForRc.
  ///
  /// In en, this message translates to:
  /// **'Waiting for RC'**
  String get statusTextWaitingForRc;

  /// No description provided for @statusTextThrottleFailsafe.
  ///
  /// In en, this message translates to:
  /// **'Throttle failsafe'**
  String get statusTextThrottleFailsafe;

  /// No description provided for @statusTextThrottleBelowFailsafe.
  ///
  /// In en, this message translates to:
  /// **'Throttle below failsafe'**
  String get statusTextThrottleBelowFailsafe;

  /// No description provided for @statusTextVehicleTooFarFromEkfOrigin.
  ///
  /// In en, this message translates to:
  /// **'Vehicle too far from EKF origin'**
  String get statusTextVehicleTooFarFromEkfOrigin;

  /// No description provided for @statusTextWinchUnhealthy.
  ///
  /// In en, this message translates to:
  /// **'winch unhealthy'**
  String get statusTextWinchUnhealthy;

  /// No description provided for @statusTextCheckBoardVoltage.
  ///
  /// In en, this message translates to:
  /// **'Check Board Voltage'**
  String get statusTextCheckBoardVoltage;

  /// No description provided for @statusTextModeNotArmable.
  ///
  /// In en, this message translates to:
  /// **'{mode} mode not armable'**
  String statusTextModeNotArmable(String mode);

  /// No description provided for @statusTextGpsBadFix.
  ///
  /// In en, this message translates to:
  /// **'GPS {index}: Bad fix'**
  String statusTextGpsBadFix(String index);

  /// No description provided for @statusTextGpsNoFix.
  ///
  /// In en, this message translates to:
  /// **'GPS {index}: No fix'**
  String statusTextGpsNoFix(String index);

  /// No description provided for @statusTextGpsNotHealthy.
  ///
  /// In en, this message translates to:
  /// **'GPS {index}: not healthy'**
  String statusTextGpsNotHealthy(String index);

  /// No description provided for @statusTextGpsNotFound.
  ///
  /// In en, this message translates to:
  /// **'GPS {index}: was not found'**
  String statusTextGpsNotFound(String index);

  /// No description provided for @statusTextCompassNotHealthy.
  ///
  /// In en, this message translates to:
  /// **'Compass {index} not healthy'**
  String statusTextCompassNotHealthy(String index);

  /// No description provided for @statusTextGpsAltError.
  ///
  /// In en, this message translates to:
  /// **'GPS alt error {meters}m'**
  String statusTextGpsAltError(String meters);

  /// No description provided for @statusTextGpsAhrsDifferBy.
  ///
  /// In en, this message translates to:
  /// **'GPS and AHRS differ by {meters}m'**
  String statusTextGpsAhrsDifferBy(String meters);

  /// No description provided for @statusTextGpsPositionsDifferBy.
  ///
  /// In en, this message translates to:
  /// **'GPS positions differ by {meters}m'**
  String statusTextGpsPositionsDifferBy(String meters);

  /// No description provided for @statusTextEkf3YawInconsistentBy.
  ///
  /// In en, this message translates to:
  /// **'EKF3 Yaw inconsistent by {deg} degs'**
  String statusTextEkf3YawInconsistentBy(String deg);

  /// No description provided for @statusTextEkf3RollPitchInconsistentBy.
  ///
  /// In en, this message translates to:
  /// **'EKF3 Roll/Pitch inconsistent by {deg} degs'**
  String statusTextEkf3RollPitchInconsistentBy(String deg);

  /// No description provided for @statusTextGyroRateBelowLoopRate.
  ///
  /// In en, this message translates to:
  /// **'Gyro {index} rate {rateHz}Hz < loop rate {loopRateHz}Hz'**
  String statusTextGyroRateBelowLoopRate(
      String index, String rateHz, String loopRateHz);

  /// No description provided for @statusTextRcChannelMaxBelow.
  ///
  /// In en, this message translates to:
  /// **'RC {axis} channel max below {value}'**
  String statusTextRcChannelMaxBelow(String axis, String value);

  /// No description provided for @statusTextRcChannelMinAbove.
  ///
  /// In en, this message translates to:
  /// **'RC {axis} channel min above {value}'**
  String statusTextRcChannelMinAbove(String axis, String value);

  /// No description provided for @statusTextRcStickNotNeutral.
  ///
  /// In en, this message translates to:
  /// **'{axis} (RCx) is not neutral'**
  String statusTextRcStickNotNeutral(String axis);

  /// No description provided for @statusTextRcxMaxLessThanTrim.
  ///
  /// In en, this message translates to:
  /// **'RCx_MAX is less than RCx_TRIM'**
  String get statusTextRcxMaxLessThanTrim;

  /// No description provided for @statusTextRcxMinGreaterThanTrim.
  ///
  /// In en, this message translates to:
  /// **'RCx_MIN is greater than RCx_TRIM'**
  String get statusTextRcxMinGreaterThanTrim;

  /// No description provided for @statusTextSameNodeIdForMultipleGps.
  ///
  /// In en, this message translates to:
  /// **'Same Node Id {nodeId} set for multiple GPS'**
  String statusTextSameNodeIdForMultipleGps(String nodeId);

  /// No description provided for @statusTextTokenFailsafe.
  ///
  /// In en, this message translates to:
  /// **'failsafe'**
  String get statusTextTokenFailsafe;

  /// No description provided for @statusTextTokenMisconfiguration.
  ///
  /// In en, this message translates to:
  /// **'misconfiguration'**
  String get statusTextTokenMisconfiguration;

  /// No description provided for @statusTextTokenNotHealthy.
  ///
  /// In en, this message translates to:
  /// **'not healthy'**
  String get statusTextTokenNotHealthy;

  /// No description provided for @statusTextTokenNotCalibrated.
  ///
  /// In en, this message translates to:
  /// **'not calibrated'**
  String get statusTextTokenNotCalibrated;

  /// No description provided for @statusTextTokenCalibrationRunning.
  ///
  /// In en, this message translates to:
  /// **'calibration running'**
  String get statusTextTokenCalibrationRunning;

  /// No description provided for @statusTextTokenRequiresReboot.
  ///
  /// In en, this message translates to:
  /// **'requires reboot'**
  String get statusTextTokenRequiresReboot;

  /// No description provided for @statusTextTokenInconsistent.
  ///
  /// In en, this message translates to:
  /// **'inconsistent'**
  String get statusTextTokenInconsistent;

  /// No description provided for @statusTextTokenCritical.
  ///
  /// In en, this message translates to:
  /// **'critical'**
  String get statusTextTokenCritical;

  /// No description provided for @statusTextTokenLow.
  ///
  /// In en, this message translates to:
  /// **'low'**
  String get statusTextTokenLow;

  /// No description provided for @statusTextTokenBattery.
  ///
  /// In en, this message translates to:
  /// **'battery'**
  String get statusTextTokenBattery;

  /// No description provided for @statusTextTokenCompass.
  ///
  /// In en, this message translates to:
  /// **'compass'**
  String get statusTextTokenCompass;

  /// No description provided for @statusTextTokenAirspeed.
  ///
  /// In en, this message translates to:
  /// **'airspeed'**
  String get statusTextTokenAirspeed;

  /// No description provided for @statusTextTokenBarometer.
  ///
  /// In en, this message translates to:
  /// **'barometer'**
  String get statusTextTokenBarometer;

  /// No description provided for @statusTextTokenGyro.
  ///
  /// In en, this message translates to:
  /// **'gyro'**
  String get statusTextTokenGyro;

  /// No description provided for @statusTextTokenAccel.
  ///
  /// In en, this message translates to:
  /// **'accel'**
  String get statusTextTokenAccel;

  /// No description provided for @statusTextTokenFence.
  ///
  /// In en, this message translates to:
  /// **'fence'**
  String get statusTextTokenFence;

  /// No description provided for @statusTextTokenPositionEstimate.
  ///
  /// In en, this message translates to:
  /// **'position estimate'**
  String get statusTextTokenPositionEstimate;

  /// No description provided for @statusTextTokenNotFound.
  ///
  /// In en, this message translates to:
  /// **'not found'**
  String get statusTextTokenNotFound;

  /// No description provided for @statusTextTokenWaitingForHome.
  ///
  /// In en, this message translates to:
  /// **'waiting for home'**
  String get statusTextTokenWaitingForHome;

  /// No description provided for @statusTextTokenNotUsingConfigured.
  ///
  /// In en, this message translates to:
  /// **'not using configured'**
  String get statusTextTokenNotUsingConfigured;

  /// No description provided for @statusTextImuPrefix.
  ///
  /// In en, this message translates to:
  /// **'IMU{index}:'**
  String statusTextImuPrefix(String index);

  /// No description provided for @statusTextNormalSampling.
  ///
  /// In en, this message translates to:
  /// **'normal sampling'**
  String get statusTextNormalSampling;

  /// No description provided for @statusTextFastSampling.
  ///
  /// In en, this message translates to:
  /// **'fast sampling'**
  String get statusTextFastSampling;

  /// No description provided for @statusTextRcoutPrefix.
  ///
  /// In en, this message translates to:
  /// **'RCOuT:'**
  String get statusTextRcoutPrefix;

  /// No description provided for @statusTextChibiosPrefix.
  ///
  /// In en, this message translates to:
  /// **'ChibiOS:'**
  String get statusTextChibiosPrefix;

  /// No description provided for @statusTextAxisRoll.
  ///
  /// In en, this message translates to:
  /// **'Roll'**
  String get statusTextAxisRoll;

  /// No description provided for @statusTextAxisPitch.
  ///
  /// In en, this message translates to:
  /// **'Pitch'**
  String get statusTextAxisPitch;

  /// No description provided for @statusTextAxisYaw.
  ///
  /// In en, this message translates to:
  /// **'Yaw'**
  String get statusTextAxisYaw;

  /// No description provided for @statusTextAxisThrottle.
  ///
  /// In en, this message translates to:
  /// **'Throttle'**
  String get statusTextAxisThrottle;

  /// No description provided for @statusTextHardwareSafetySwitch.
  ///
  /// In en, this message translates to:
  /// **'Hardware safety switch'**
  String get statusTextHardwareSafetySwitch;

  /// No description provided for @statusTextSystemNotInitialized.
  ///
  /// In en, this message translates to:
  /// **'System not Initialized'**
  String get statusTextSystemNotInitialized;

  /// No description provided for @statusTextNoSdCard.
  ///
  /// In en, this message translates to:
  /// **'No SD card'**
  String get statusTextNoSdCard;

  /// No description provided for @statusTextLoggingFailed.
  ///
  /// In en, this message translates to:
  /// **'Logging failed'**
  String get statusTextLoggingFailed;

  /// No description provided for @statusTextLoggingNotStarted.
  ///
  /// In en, this message translates to:
  /// **'Logging not started'**
  String get statusTextLoggingNotStarted;

  /// No description provided for @statusTextCheckFence.
  ///
  /// In en, this message translates to:
  /// **'Check fence'**
  String get statusTextCheckFence;

  /// No description provided for @statusTextFencesInvalid.
  ///
  /// In en, this message translates to:
  /// **'Fences invalid'**
  String get statusTextFencesInvalid;

  /// No description provided for @statusTextFencesEnabledButNoneSelected.
  ///
  /// In en, this message translates to:
  /// **'Fences enabled, but none selected'**
  String get statusTextFencesEnabledButNoneSelected;

  /// No description provided for @statusTextTerrainDisabled.
  ///
  /// In en, this message translates to:
  /// **'terrain disabled'**
  String get statusTextTerrainDisabled;

  /// No description provided for @statusTextTerrainRequiredButDisabled.
  ///
  /// In en, this message translates to:
  /// **'terrain required but disabled'**
  String get statusTextTerrainRequiredButDisabled;

  /// No description provided for @statusTextTerrainDataExpiredPossibleErrors.
  ///
  /// In en, this message translates to:
  /// **'terrain data expired, possible errors'**
  String get statusTextTerrainDataExpiredPossibleErrors;

  /// No description provided for @statusTextWaitingForTerrainData.
  ///
  /// In en, this message translates to:
  /// **'waiting for terrain data'**
  String get statusTextWaitingForTerrainData;

  /// No description provided for @statusTextModeRequiresMission.
  ///
  /// In en, this message translates to:
  /// **'Mode requires mission'**
  String get statusTextModeRequiresMission;

  /// No description provided for @statusTextModeNotQmode.
  ///
  /// In en, this message translates to:
  /// **'Mode not QMODE'**
  String get statusTextModeNotQmode;

  /// No description provided for @statusTextInLandingSequence.
  ///
  /// In en, this message translates to:
  /// **'In landing sequence'**
  String get statusTextInLandingSequence;

  /// No description provided for @statusTextQAssistSpeedNotSet.
  ///
  /// In en, this message translates to:
  /// **'Q_ASSIST_SPEED is not set'**
  String get statusTextQAssistSpeedNotSet;

  /// No description provided for @statusTextQuadplaneEnabledButNotRunning.
  ///
  /// In en, this message translates to:
  /// **'Quadplane enabled but not running'**
  String get statusTextQuadplaneEnabledButNotRunning;

  /// No description provided for @statusTextQuadplaneInitialisedFrame.
  ///
  /// In en, this message translates to:
  /// **'QuadPlane initialised, {frame}'**
  String statusTextQuadplaneInitialisedFrame(String frame);

  /// No description provided for @statusTextQEnableZero.
  ///
  /// In en, this message translates to:
  /// **'Q_ENABLE 0'**
  String get statusTextQEnableZero;

  /// No description provided for @statusTextHalQuadplaneEnabledZero.
  ///
  /// In en, this message translates to:
  /// **'HAL_QUADPLANE_ENABLED=0'**
  String get statusTextHalQuadplaneEnabledZero;

  /// No description provided for @statusTextNotEnoughMemoryForQuadplane.
  ///
  /// In en, this message translates to:
  /// **'Not enough memory for quadplane'**
  String get statusTextNotEnoughMemoryForQuadplane;

  /// No description provided for @statusTextUnsupportedQFrameClass.
  ///
  /// In en, this message translates to:
  /// **'Unsupported Q_FRAME_CLASS {classId}'**
  String statusTextUnsupportedQFrameClass(String classId);

  /// No description provided for @statusTextQuadplaneNeedsSchedLoopRate.
  ///
  /// In en, this message translates to:
  /// **'quadplane needs SCHED_LOOP_RATE >= 100'**
  String get statusTextQuadplaneNeedsSchedLoopRate;

  /// No description provided for @statusTextSetQFwdThrUseToZero.
  ///
  /// In en, this message translates to:
  /// **'set Q_FWD_THR_USE to 0'**
  String get statusTextSetQFwdThrUseToZero;

  /// No description provided for @statusTextSetTailsitOrTiltEnableZero.
  ///
  /// In en, this message translates to:
  /// **'set TAILSIT_ENABLE 0 or TILT_ENABLE 0'**
  String get statusTextSetTailsitOrTiltEnableZero;

  /// No description provided for @statusTextTailsitterSetupNotCompleteReboot.
  ///
  /// In en, this message translates to:
  /// **'tailsitter setup not complete, reboot'**
  String get statusTextTailsitterSetupNotCompleteReboot;

  /// No description provided for @statusTextTiltrotorSetupNotCompleteReboot.
  ///
  /// In en, this message translates to:
  /// **'tiltrotor setup not complete, reboot'**
  String get statusTextTiltrotorSetupNotCompleteReboot;

  /// No description provided for @statusTextUnsetRtlAutolandOrQRtlMode.
  ///
  /// In en, this message translates to:
  /// **'unset one of RTL_AUTOLAND or Q_RTL_MODE'**
  String get statusTextUnsetRtlAutolandOrQRtlMode;

  /// No description provided for @statusTextFsGcsEnableRemovedSeeFsOptions.
  ///
  /// In en, this message translates to:
  /// **'FS_GCS_ENABLE=2 removed, see FS_OPTIONS'**
  String get statusTextFsGcsEnableRemovedSeeFsOptions;

  /// No description provided for @statusTextGcsFailsafeOn.
  ///
  /// In en, this message translates to:
  /// **'GCS failsafe on'**
  String get statusTextGcsFailsafeOn;

  /// No description provided for @statusTextRadioFailsafeOn.
  ///
  /// In en, this message translates to:
  /// **'Radio failsafe on'**
  String get statusTextRadioFailsafeOn;

  /// No description provided for @statusTextMotorsEmergencyStopped.
  ///
  /// In en, this message translates to:
  /// **'Motors Emergency Stopped'**
  String get statusTextMotorsEmergencyStopped;

  /// No description provided for @statusTextMotorInterlockEnabled.
  ///
  /// In en, this message translates to:
  /// **'Motor Interlock Enabled'**
  String get statusTextMotorInterlockEnabled;

  /// No description provided for @statusTextMotorInterlockNotConfigured.
  ///
  /// In en, this message translates to:
  /// **'Motor Interlock not configured'**
  String get statusTextMotorInterlockNotConfigured;

  /// No description provided for @statusTextMotorsCheckFrameClassAndType.
  ///
  /// In en, this message translates to:
  /// **'Motors: Check frame class and type'**
  String get statusTextMotorsCheckFrameClassAndType;

  /// No description provided for @statusTextMotorsCheckMotPwmRange.
  ///
  /// In en, this message translates to:
  /// **'Motors: Check MOT_PWM_MIN and MOT_PWM_MAX'**
  String get statusTextMotorsCheckMotPwmRange;

  /// No description provided for @statusTextMotorsSpinArmGreaterThanSpinMin.
  ///
  /// In en, this message translates to:
  /// **'Motors: MOT_SPIN_ARM > MOT_SPIN_MIN'**
  String get statusTextMotorsSpinArmGreaterThanSpinMin;

  /// No description provided for @statusTextMotorsNoServoFunctionSetToMotor.
  ///
  /// In en, this message translates to:
  /// **'Motors: no SERVOx_FUNCTION set to MotorX'**
  String get statusTextMotorsNoServoFunctionSetToMotor;

  /// No description provided for @statusTextInvalidMulticopterFrameClass.
  ///
  /// In en, this message translates to:
  /// **'Invalid MultiCopter FRAME_CLASS'**
  String get statusTextInvalidMulticopterFrameClass;

  /// No description provided for @statusTextInvertedFlightOptionNotSupported.
  ///
  /// In en, this message translates to:
  /// **'Inverted flight option not supported'**
  String get statusTextInvertedFlightOptionNotSupported;

  /// No description provided for @statusTextLeaning.
  ///
  /// In en, this message translates to:
  /// **'Leaning'**
  String get statusTextLeaning;

  /// No description provided for @statusTextInterlockEstopConflictTradHeliOnly.
  ///
  /// In en, this message translates to:
  /// **'Interlock/E-Stop Conflict (TradHeli only)'**
  String get statusTextInterlockEstopConflictTradHeliOnly;

  /// No description provided for @statusTextCollectiveBelowFailsafeTradHeliOnly.
  ///
  /// In en, this message translates to:
  /// **'Collective below failsafe (TradHeli only)'**
  String get statusTextCollectiveBelowFailsafeTradHeliOnly;

  /// No description provided for @statusTextOpenDroneIdArmStatusNotAvailable.
  ///
  /// In en, this message translates to:
  /// **'OpenDroneID: ARM_STATUS not available'**
  String get statusTextOpenDroneIdArmStatusNotAvailable;

  /// No description provided for @statusTextOpenDroneIdSystemNotAvailable.
  ///
  /// In en, this message translates to:
  /// **'OpenDroneID: SYSTEM not available'**
  String get statusTextOpenDroneIdSystemNotAvailable;

  /// No description provided for @statusTextOpenDroneIdOperatorLocationMustBeSet.
  ///
  /// In en, this message translates to:
  /// **'OpenDroneID: operator location must be set'**
  String get statusTextOpenDroneIdOperatorLocationMustBeSet;

  /// No description provided for @statusTextOpenDroneIdUaTypeRequiredInBasicId.
  ///
  /// In en, this message translates to:
  /// **'OpenDroneID: UA_TYPE required in BasicID'**
  String get statusTextOpenDroneIdUaTypeRequiredInBasicId;

  /// No description provided for @statusTextRtlAltTypeAboveTerrainNoRangefinder.
  ///
  /// In en, this message translates to:
  /// **'RTL_ALT_TYPE is above-terrain but no rangefinder'**
  String get statusTextRtlAltTypeAboveTerrainNoRangefinder;

  /// No description provided for @statusTextRtlAltTypeAboveTerrainNoTerrainData.
  ///
  /// In en, this message translates to:
  /// **'RTL_ALT_TYPE is above-terrain but no terrain data'**
  String get statusTextRtlAltTypeAboveTerrainNoTerrainData;

  /// No description provided for @statusTextRtlAltTypeAboveTerrainAltExceedsRangefinder.
  ///
  /// In en, this message translates to:
  /// **'RTL_ALT_TYPE is above-terrain but RTL_ALT>RNGFND_MAX'**
  String get statusTextRtlAltTypeAboveTerrainAltExceedsRangefinder;

  /// No description provided for @statusTextCheckAcroBalRollPitch.
  ///
  /// In en, this message translates to:
  /// **'Check ACRO_BAL_ROLL/PITCH'**
  String get statusTextCheckAcroBalRollPitch;

  /// No description provided for @statusTextCheckAngleMax.
  ///
  /// In en, this message translates to:
  /// **'Check ANGLE_MAX'**
  String get statusTextCheckAngleMax;

  /// No description provided for @statusTextCheckFsThrValue.
  ///
  /// In en, this message translates to:
  /// **'Check FS_THR_VALUE'**
  String get statusTextCheckFsThrValue;

  /// No description provided for @statusTextCheckPilotSpeedUp.
  ///
  /// In en, this message translates to:
  /// **'Check PILOT_SPEED_UP'**
  String get statusTextCheckPilotSpeedUp;

  /// No description provided for @statusTextCheckQAngleMax.
  ///
  /// In en, this message translates to:
  /// **'Check Q_ANGLE_MAX'**
  String get statusTextCheckQAngleMax;

  /// No description provided for @statusTextModeNotArmableGeneric.
  ///
  /// In en, this message translates to:
  /// **'Mode not armable'**
  String get statusTextModeNotArmableGeneric;

  /// No description provided for @statusTextInvalidThrFsValueForReversedThrottle.
  ///
  /// In en, this message translates to:
  /// **'Invalid THR_FS_VALUE for reversed throttle input'**
  String get statusTextInvalidThrFsValueForReversedThrottle;

  /// No description provided for @statusTextVtolFwdThrottleIsNotZero.
  ///
  /// In en, this message translates to:
  /// **'VTOL Fwd Throttle iz not zero'**
  String get statusTextVtolFwdThrottleIsNotZero;

  /// No description provided for @statusTextOaRequiresReboot.
  ///
  /// In en, this message translates to:
  /// **'OA requires reboot'**
  String get statusTextOaRequiresReboot;

  /// No description provided for @statusTextApRelayNotAvailable.
  ///
  /// In en, this message translates to:
  /// **'AP_Relay not available'**
  String get statusTextApRelayNotAvailable;

  /// No description provided for @statusTextAuxiliaryAuthorisationRefused.
  ///
  /// In en, this message translates to:
  /// **'Auxiliary authorisation refused'**
  String get statusTextAuxiliaryAuthorisationRefused;

  /// No description provided for @statusTextTooManyAuxiliaryAuthorisers.
  ///
  /// In en, this message translates to:
  /// **'Too many auxiliary authorisers'**
  String get statusTextTooManyAuxiliaryAuthorisers;

  /// No description provided for @statusTextMemoryLowForAuxiliaryAuthorisation.
  ///
  /// In en, this message translates to:
  /// **'memory low for auxiliary authorisation'**
  String get statusTextMemoryLowForAuxiliaryAuthorisation;

  /// No description provided for @statusTextDisarmSwitchOn.
  ///
  /// In en, this message translates to:
  /// **'Disarm Switch on'**
  String get statusTextDisarmSwitchOn;

  /// No description provided for @statusTextDownloadingLogs.
  ///
  /// In en, this message translates to:
  /// **'Downloading logs'**
  String get statusTextDownloadingLogs;

  /// No description provided for @statusTextMountCheckType.
  ///
  /// In en, this message translates to:
  /// **'Mount: check TYPE'**
  String get statusTextMountCheckType;

  /// No description provided for @statusTextMountNotHealthy.
  ///
  /// In en, this message translates to:
  /// **'Mount: not healthy'**
  String get statusTextMountNotHealthy;

  /// No description provided for @statusTextParamStorageFailed.
  ///
  /// In en, this message translates to:
  /// **'Param storage failed'**
  String get statusTextParamStorageFailed;

  /// No description provided for @statusTextParameterStorageFull.
  ///
  /// In en, this message translates to:
  /// **'parameter storage full'**
  String get statusTextParameterStorageFull;

  /// No description provided for @statusTextTerrainOutOfMemory.
  ///
  /// In en, this message translates to:
  /// **'Terrain out of memory'**
  String get statusTextTerrainOutOfMemory;

  /// No description provided for @statusTextVehicleOutsideFence.
  ///
  /// In en, this message translates to:
  /// **'vehicle outside fence'**
  String get statusTextVehicleOutsideFence;

  /// No description provided for @statusTextFenceBreachCleared.
  ///
  /// In en, this message translates to:
  /// **'Fence breach cleared'**
  String get statusTextFenceBreachCleared;

  /// No description provided for @statusTextFenceTypeMaxAlt.
  ///
  /// In en, this message translates to:
  /// **'Max Alt'**
  String get statusTextFenceTypeMaxAlt;

  /// No description provided for @statusTextFenceTypeCircle.
  ///
  /// In en, this message translates to:
  /// **'Circle'**
  String get statusTextFenceTypeCircle;

  /// No description provided for @statusTextFenceTypePolygon.
  ///
  /// In en, this message translates to:
  /// **'Polygon'**
  String get statusTextFenceTypePolygon;

  /// No description provided for @statusTextFenceTypeMinAlt.
  ///
  /// In en, this message translates to:
  /// **'Min Alt'**
  String get statusTextFenceTypeMinAlt;

  /// No description provided for @statusTextFenceBreachedDynamic.
  ///
  /// In en, this message translates to:
  /// **'{types} {fenceWord} breached'**
  String statusTextFenceBreachedDynamic(Object types, Object fenceWord);

  /// No description provided for @statusTextFenceActiveDynamic.
  ///
  /// In en, this message translates to:
  /// **'{types} {fenceWord} active'**
  String statusTextFenceActiveDynamic(Object types, Object fenceWord);

  /// No description provided for @statusTextFenceAutoEnabledDynamic.
  ///
  /// In en, this message translates to:
  /// **'{types} {fenceWord} auto-enabled'**
  String statusTextFenceAutoEnabledDynamic(Object types, Object fenceWord);

  /// No description provided for @statusTextFenceAutoDisabledDynamic.
  ///
  /// In en, this message translates to:
  /// **'{types} {fenceWord} auto-disabled'**
  String statusTextFenceAutoDisabledDynamic(Object types, Object fenceWord);

  /// No description provided for @statusTextFenceClearedMarginBreachDynamic.
  ///
  /// In en, this message translates to:
  /// **'{types} {fenceWord} cleared margin breach'**
  String statusTextFenceClearedMarginBreachDynamic(
      Object types, Object fenceWord);

  /// No description provided for @statusTextFenceMarginNearDynamic.
  ///
  /// In en, this message translates to:
  /// **'{types} {fenceWord} in {distance}m'**
  String statusTextFenceMarginNearDynamic(
      Object types, Object fenceWord, Object distance);

  /// No description provided for @statusTextVisOdomNotHealthy.
  ///
  /// In en, this message translates to:
  /// **'VisOdom: not healthy'**
  String get statusTextVisOdomNotHealthy;

  /// No description provided for @statusTextVisOdomOutOfMemory.
  ///
  /// In en, this message translates to:
  /// **'VisOdom: out of memory'**
  String get statusTextVisOdomOutOfMemory;

  /// No description provided for @statusTextNoCloseRallyPointLocated.
  ///
  /// In en, this message translates to:
  /// **'No sufficiently close rally point located'**
  String get statusTextNoCloseRallyPointLocated;

  /// No description provided for @statusTextNoMissionLibraryPresent.
  ///
  /// In en, this message translates to:
  /// **'No mission library present'**
  String get statusTextNoMissionLibraryPresent;

  /// No description provided for @statusTextNoRallyLibraryPresent.
  ///
  /// In en, this message translates to:
  /// **'No rally library present'**
  String get statusTextNoRallyLibraryPresent;

  /// No description provided for @statusTextChuteHasNoChannel.
  ///
  /// In en, this message translates to:
  /// **'Chute has no channel'**
  String get statusTextChuteHasNoChannel;

  /// No description provided for @statusTextChuteHasNoRelay.
  ///
  /// In en, this message translates to:
  /// **'Chute has no relay'**
  String get statusTextChuteHasNoRelay;

  /// No description provided for @statusTextChuteIsReleased.
  ///
  /// In en, this message translates to:
  /// **'Chute is released'**
  String get statusTextChuteIsReleased;

  /// No description provided for @statusTextCannotCheckRallyWithoutPosition.
  ///
  /// In en, this message translates to:
  /// **'Can\'t check rally without position'**
  String get statusTextCannotCheckRallyWithoutPosition;

  /// No description provided for @statusTextAdsbOutOfMemory.
  ///
  /// In en, this message translates to:
  /// **'ADSB out of memory'**
  String get statusTextAdsbOutOfMemory;

  /// No description provided for @statusTextBatchSamplingRequiresReboot.
  ///
  /// In en, this message translates to:
  /// **'Batch sampling requires reboot'**
  String get statusTextBatchSamplingRequiresReboot;

  /// No description provided for @statusTextBendyRulerOaRequiresReboot.
  ///
  /// In en, this message translates to:
  /// **'BendyRuler OA requires reboot'**
  String get statusTextBendyRulerOaRequiresReboot;

  /// No description provided for @statusTextCrashDumpDataDetected.
  ///
  /// In en, this message translates to:
  /// **'CrashDump data detected'**
  String get statusTextCrashDumpDataDetected;

  /// No description provided for @statusTextDijkstraOaRequiresReboot.
  ///
  /// In en, this message translates to:
  /// **'Dijkstra OA requires reboot'**
  String get statusTextDijkstraOaRequiresReboot;

  /// No description provided for @statusTextDroneCanFailedAccessStorage.
  ///
  /// In en, this message translates to:
  /// **'DroneCAN: Failed to access storage!'**
  String get statusTextDroneCanFailedAccessStorage;

  /// No description provided for @statusTextDuplicateAuxSwitchOptions.
  ///
  /// In en, this message translates to:
  /// **'Duplicate Aux Switch Options'**
  String get statusTextDuplicateAuxSwitchOptions;

  /// No description provided for @statusTextEkf3WaitingForGpsConfigData.
  ///
  /// In en, this message translates to:
  /// **'EKF3 waiting for GPS config data'**
  String get statusTextEkf3WaitingForGpsConfigData;

  /// No description provided for @statusTextFailedToOpenMissionStg.
  ///
  /// In en, this message translates to:
  /// **'Failed to open mission.stg'**
  String get statusTextFailedToOpenMissionStg;

  /// No description provided for @statusTextFenceMarginLessThanFenceRadius.
  ///
  /// In en, this message translates to:
  /// **'FENCE_MARGIN is less than FENCE_RADIUS'**
  String get statusTextFenceMarginLessThanFenceRadius;

  /// No description provided for @statusTextFenceMarginTooBig.
  ///
  /// In en, this message translates to:
  /// **'FENCE_MARGIN too big'**
  String get statusTextFenceMarginTooBig;

  /// No description provided for @statusTextEscChangeToMspMode.
  ///
  /// In en, this message translates to:
  /// **'ESC: Change to MSP mode'**
  String get statusTextEscChangeToMspMode;

  /// No description provided for @statusTextEscChangeToBlheliMode.
  ///
  /// In en, this message translates to:
  /// **'ESC: Change to BLHeli mode'**
  String get statusTextEscChangeToBlheliMode;

  /// No description provided for @statusTextFettecInvalidMotorMask.
  ///
  /// In en, this message translates to:
  /// **'FETtec: Invalid motor mask'**
  String get statusTextFettecInvalidMotorMask;

  /// No description provided for @statusTextFettecNoUart.
  ///
  /// In en, this message translates to:
  /// **'FETtec: No uart'**
  String get statusTextFettecNoUart;

  /// No description provided for @statusTextFettecNotInitialised.
  ///
  /// In en, this message translates to:
  /// **'FETtec: Not initialised'**
  String get statusTextFettecNotInitialised;

  /// No description provided for @statusTextFftCalibratingNoise.
  ///
  /// In en, this message translates to:
  /// **'FFT calibrating noise'**
  String get statusTextFftCalibratingNoise;

  /// No description provided for @statusTextFftSelfTestFailedMaxErrorHz.
  ///
  /// In en, this message translates to:
  /// **'FFT self-test failed, max error Hz'**
  String get statusTextFftSelfTestFailedMaxErrorHz;

  /// No description provided for @statusTextFftStillAnalyzing.
  ///
  /// In en, this message translates to:
  /// **'FFT still analyzing'**
  String get statusTextFftStillAnalyzing;

  /// No description provided for @statusTextGeneratorNotHealthy.
  ///
  /// In en, this message translates to:
  /// **'Generator: Not healthy'**
  String get statusTextGeneratorNotHealthy;

  /// No description provided for @statusTextGeneratorNoBackendDriver.
  ///
  /// In en, this message translates to:
  /// **'Generator: No backend driver'**
  String get statusTextGeneratorNoBackendDriver;

  /// No description provided for @statusTextInOsdMenu.
  ///
  /// In en, this message translates to:
  /// **'In OSD menu'**
  String get statusTextInOsdMenu;

  /// No description provided for @statusTextMarginLessThanInclusionCircleRadius.
  ///
  /// In en, this message translates to:
  /// **'Margin is less than inclusion circle radius'**
  String get statusTextMarginLessThanInclusionCircleRadius;

  /// No description provided for @statusTextMultipleSerialPortsForRcInput.
  ///
  /// In en, this message translates to:
  /// **'Multiple SERIAL ports configured for RC input'**
  String get statusTextMultipleSerialPortsForRcInput;

  /// No description provided for @statusTextSameRangefinderOnDifferentCanPorts.
  ///
  /// In en, this message translates to:
  /// **'Same rfnd on different CAN ports'**
  String get statusTextSameRangefinderOnDifferentCanPorts;

  /// No description provided for @statusTextTemperatureCalRunning.
  ///
  /// In en, this message translates to:
  /// **'temperature cal running'**
  String get statusTextTemperatureCalRunning;

  /// No description provided for @statusTextFlightModeRestored.
  ///
  /// In en, this message translates to:
  /// **'Flight mode {mode} restored'**
  String statusTextFlightModeRestored(String mode);

  /// No description provided for @statusTextBoardVoltageOutOfRange.
  ///
  /// In en, this message translates to:
  /// **'Board ({voltageText}) out of range {minV}-{maxV}v'**
  String statusTextBoardVoltageOutOfRange(
      String voltageText, String minV, String maxV);

  /// No description provided for @statusTextServoVoltageTooLow.
  ///
  /// In en, this message translates to:
  /// **'Servo voltage too low ({voltageText} < {minV}v)'**
  String statusTextServoVoltageTooLow(String voltageText, String minV);

  /// No description provided for @statusTextScriptingFailedToStart.
  ///
  /// In en, this message translates to:
  /// **'Scripting: {name} failed to start'**
  String statusTextScriptingFailedToStart(String name);

  /// No description provided for @statusTextScriptingOutOfMemory.
  ///
  /// In en, this message translates to:
  /// **'Scripting: {name} out of memory'**
  String statusTextScriptingOutOfMemory(String name);

  /// No description provided for @statusTextFailedCreateLogDirectory.
  ///
  /// In en, this message translates to:
  /// **'Failed to create log directory {path}: {errorCode}'**
  String statusTextFailedCreateLogDirectory(String path, String errorCode);

  /// No description provided for @statusTextInvalidFenceValue.
  ///
  /// In en, this message translates to:
  /// **'Invalid {fenceParam} value'**
  String statusTextInvalidFenceValue(String fenceParam);

  /// No description provided for @statusTextFenceValueLessThan.
  ///
  /// In en, this message translates to:
  /// **'{left} < {right}'**
  String statusTextFenceValueLessThan(String left, String right);

  /// No description provided for @statusTextDronecanDuplicateNode.
  ///
  /// In en, this message translates to:
  /// **'DroneCAN: Duplicate Node {nodeA}/{nodeB}!'**
  String statusTextDronecanDuplicateNode(String nodeA, String nodeB);

  /// No description provided for @statusTextDronecanFailedAddNode.
  ///
  /// In en, this message translates to:
  /// **'DroneCAN: Failed to add Node {node}!'**
  String statusTextDronecanFailedAddNode(String node);

  /// No description provided for @statusTextDronecanNodeUnhealthy.
  ///
  /// In en, this message translates to:
  /// **'DroneCAN: Node {node} unhealthy!'**
  String statusTextDronecanNodeUnhealthy(String node);

  /// No description provided for @statusTextEkf3VelError.
  ///
  /// In en, this message translates to:
  /// **'EKF{ekfIndex} vel error {errorValue}'**
  String statusTextEkf3VelError(String ekfIndex, String errorValue);

  /// No description provided for @statusTextScriptingCrcIncorrect.
  ///
  /// In en, this message translates to:
  /// **'Scripting: {phase} CRC incorrect want: {crc}'**
  String statusTextScriptingCrcIncorrect(String phase, String crc);

  /// No description provided for @statusTextPinAssignmentInvalid.
  ///
  /// In en, this message translates to:
  /// **'{module}_PIN{pin}={value} invalid'**
  String statusTextPinAssignmentInvalid(
      String module, String pin, String value);

  /// No description provided for @statusTextPinConflictSetServoFunction.
  ///
  /// In en, this message translates to:
  /// **'{module}_PIN{pin}={value}, set SERVO{servo}_FUNCTION=-1'**
  String statusTextPinConflictSetServoFunction(
      String module, String pin, String value, String servo);

  /// No description provided for @statusTextRangefinderPinNotSet.
  ///
  /// In en, this message translates to:
  /// **'RNGFND{index}_PIN not set'**
  String statusTextRangefinderPinNotSet(String index);

  /// No description provided for @statusTextRpmPinNotSet.
  ///
  /// In en, this message translates to:
  /// **'RPM{index}_PIN not set'**
  String statusTextRpmPinNotSet(String index);

  /// No description provided for @statusTextGpsStillConfiguring.
  ///
  /// In en, this message translates to:
  /// **'GPS {index} still configuring this GPS'**
  String statusTextGpsStillConfiguring(String index);

  /// No description provided for @statusTextGpsPrimaryButTypeZero.
  ///
  /// In en, this message translates to:
  /// **'GPS {index}: primary but TYPE 0'**
  String statusTextGpsPrimaryButTypeZero(String index);

  /// No description provided for @statusTextGpsYawNotAvailable.
  ///
  /// In en, this message translates to:
  /// **'GPS{index} yaw not available'**
  String statusTextGpsYawNotAvailable(String index);

  /// No description provided for @statusTextGpsNodeNotSetAsInstance.
  ///
  /// In en, this message translates to:
  /// **'GPS Node {node} not set as instance {instance}'**
  String statusTextGpsNodeNotSetAsInstance(String node, String instance);

  /// No description provided for @statusTextGpsAltErrorSeeBaroAlterrMax.
  ///
  /// In en, this message translates to:
  /// **'GPS alt error {meters}m (see BARO_ALTERR_MAX)'**
  String statusTextGpsAltErrorSeeBaroAlterrMax(String meters);

  /// No description provided for @statusTextHeaterTempLow.
  ///
  /// In en, this message translates to:
  /// **'heater temp low ({temp} < {threshold})'**
  String statusTextHeaterTempLow(String temp, String threshold);

  /// No description provided for @statusTextInternalErrors.
  ///
  /// In en, this message translates to:
  /// **'Internal errors {code} l:{line} {extra}'**
  String statusTextInternalErrors(String code, String line, String extra);

  /// No description provided for @statusTextMainLoopSlow.
  ///
  /// In en, this message translates to:
  /// **'Main loop slow ({currentHz}Hz < {targetHz}Hz)'**
  String statusTextMainLoopSlow(String currentHz, String targetHz);

  /// No description provided for @statusTextRequestedRateForMessageTooFastIncreaseSchedLoopRate.
  ///
  /// In en, this message translates to:
  /// **'Requested rate for message ID {messageId} too fast. Increase SCHED_LOOP_RATE'**
  String statusTextRequestedRateForMessageTooFastIncreaseSchedLoopRate(
      String messageId);

  /// No description provided for @statusTextRequestedRateTooFastIncreaseSchedLoopRate.
  ///
  /// In en, this message translates to:
  /// **'Requested rate too fast. Increase SCHED_LOOP_RATE'**
  String get statusTextRequestedRateTooFastIncreaseSchedLoopRate;

  /// No description provided for @statusTextIncreaseSchedLoopRate.
  ///
  /// In en, this message translates to:
  /// **'Increase SCHED_LOOP_RATE'**
  String get statusTextIncreaseSchedLoopRate;

  /// No description provided for @statusTextNoApMessageForMavlinkId.
  ///
  /// In en, this message translates to:
  /// **'No ap_message for mavlink id {messageId}'**
  String statusTextNoApMessageForMavlinkId(String messageId);

  /// No description provided for @statusTextUnknownApMessageForMavlinkId.
  ///
  /// In en, this message translates to:
  /// **'Unknown ap_message for mavlink id {messageId}'**
  String statusTextUnknownApMessageForMavlinkId(String messageId);

  /// No description provided for @statusTextModeChannelAndRcxOptionConflict.
  ///
  /// In en, this message translates to:
  /// **'Mode channel and RCx_OPTION conflict'**
  String get statusTextModeChannelAndRcxOptionConflict;

  /// No description provided for @statusTextOsdType2NotCompatibleWithFirstOsd.
  ///
  /// In en, this message translates to:
  /// **'OSD_TYPE2 not compatible with first OSD'**
  String get statusTextOsdType2NotCompatibleWithFirstOsd;

  /// No description provided for @statusTextPiccoloCanServoNotDetected.
  ///
  /// In en, this message translates to:
  /// **'PiccoloCAN: Servo {servo} not detected'**
  String statusTextPiccoloCanServoNotDetected(String servo);

  /// No description provided for @statusTextPinDisabledIsrFlood.
  ///
  /// In en, this message translates to:
  /// **'Pin {pin} disabled (ISR flood)'**
  String statusTextPinDisabledIsrFlood(String pin);

  /// No description provided for @statusTextPrxNoData.
  ///
  /// In en, this message translates to:
  /// **'PRX{index}: No Data'**
  String statusTextPrxNoData(String index);

  /// No description provided for @statusTextPrxNotConnected.
  ///
  /// In en, this message translates to:
  /// **'PRX{index}: Not Connected'**
  String statusTextPrxNotConnected(String index);

  /// No description provided for @statusTextRangefinderNotConnected.
  ///
  /// In en, this message translates to:
  /// **'Rangefinder {index}: Not Connected'**
  String statusTextRangefinderNotConnected(String index);

  /// No description provided for @statusTextServoxFunctionOnDisabledChannel.
  ///
  /// In en, this message translates to:
  /// **'SERVOx_FUNCTION={value} on disabled channel'**
  String statusTextServoxFunctionOnDisabledChannel(String value);

  /// No description provided for @statusTextServoxMaxLessThanTrim.
  ///
  /// In en, this message translates to:
  /// **'SERVOx_MAX is less than SERVOx_TRIM'**
  String get statusTextServoxMaxLessThanTrim;

  /// No description provided for @statusTextServoxMinGreaterThanTrim.
  ///
  /// In en, this message translates to:
  /// **'SERVOx_MIN is greater than SERVOx_TRIM'**
  String get statusTextServoxMinGreaterThanTrim;

  /// No description provided for @statusTextAirspeedMinTooLow.
  ///
  /// In en, this message translates to:
  /// **'AIRSPEED_MIN too low {value} m/s'**
  String statusTextAirspeedMinTooLow(String value);

  /// No description provided for @statusTextRollLimitDegTooSmall.
  ///
  /// In en, this message translates to:
  /// **'ROLL_LIMIT_DEG too small {value}'**
  String statusTextRollLimitDegTooSmall(String value);

  /// No description provided for @statusTextPtchLimMaxDegTooSmall.
  ///
  /// In en, this message translates to:
  /// **'PTCH_LIM_MAX_DEG too small {value}'**
  String statusTextPtchLimMaxDegTooSmall(String value);

  /// No description provided for @statusTextPtchLimMinDegTooLarge.
  ///
  /// In en, this message translates to:
  /// **'PTCH_LIM_MIN_DEG too large {value}'**
  String statusTextPtchLimMinDegTooLarge(String value);

  /// No description provided for @statusTextThrottleTrimNotNearCenterStick.
  ///
  /// In en, this message translates to:
  /// **'Throttle trim not near center stick {value}'**
  String statusTextThrottleTrimNotNearCenterStick(String value);

  /// No description provided for @alertSeverityEmergency.
  ///
  /// In en, this message translates to:
  /// **'Emergency'**
  String get alertSeverityEmergency;

  /// No description provided for @alertSeverityAlert.
  ///
  /// In en, this message translates to:
  /// **'Alert'**
  String get alertSeverityAlert;

  /// No description provided for @alertSeverityCritical.
  ///
  /// In en, this message translates to:
  /// **'Critical'**
  String get alertSeverityCritical;

  /// No description provided for @alertSeverityError.
  ///
  /// In en, this message translates to:
  /// **'Error'**
  String get alertSeverityError;

  /// No description provided for @alertSeverityWarning.
  ///
  /// In en, this message translates to:
  /// **'Warning'**
  String get alertSeverityWarning;

  /// No description provided for @alertSeverityNotice.
  ///
  /// In en, this message translates to:
  /// **'Notice'**
  String get alertSeverityNotice;

  /// No description provided for @alertSeverityInfo.
  ///
  /// In en, this message translates to:
  /// **'Info'**
  String get alertSeverityInfo;

  /// No description provided for @alertHistoryTitle.
  ///
  /// In en, this message translates to:
  /// **'Alert History'**
  String get alertHistoryTitle;

  /// No description provided for @alertHistoryEmpty.
  ///
  /// In en, this message translates to:
  /// **'No alert history'**
  String get alertHistoryEmpty;

  /// No description provided for @alertHistoryClearTooltip.
  ///
  /// In en, this message translates to:
  /// **'Clear alert history'**
  String get alertHistoryClearTooltip;

  /// No description provided for @alertHistoryTooltip.
  ///
  /// In en, this message translates to:
  /// **'Alert history'**
  String get alertHistoryTooltip;

  /// No description provided for @telemetryHudMetricModeLabel.
  ///
  /// In en, this message translates to:
  /// **'MODE'**
  String get telemetryHudMetricModeLabel;

  /// No description provided for @telemetryHudMetricAutoMission.
  ///
  /// In en, this message translates to:
  /// **'AUTO'**
  String get telemetryHudMetricAutoMission;

  /// No description provided for @statusTextFettecInvalidPoleCount.
  ///
  /// In en, this message translates to:
  /// **'FETtec: Invalid pole count {value}'**
  String statusTextFettecInvalidPoleCount(String value);

  /// No description provided for @statusTextFettecEscNotRunning.
  ///
  /// In en, this message translates to:
  /// **'FETtec: {running} of {total} ESCs are not running'**
  String statusTextFettecEscNotRunning(String running, String total);

  /// No description provided for @statusTextFettecEscNotSendingTelem.
  ///
  /// In en, this message translates to:
  /// **'FETtec: {count} of {total} ESCs are not sending telem'**
  String statusTextFettecEscNotSendingTelem(String count, String total);

  /// No description provided for @statusTextFftConfigMaxHz.
  ///
  /// In en, this message translates to:
  /// **'FFT config MAXHZ {maxHz}Hz > {limitHz}Hz'**
  String statusTextFftConfigMaxHz(String maxHz, String limitHz);

  /// No description provided for @statusTextFftCalibratedTriple.
  ///
  /// In en, this message translates to:
  /// **'FFT: calibrated {hz1}Hz/{hz2}Hz/{hz3}Hz'**
  String statusTextFftCalibratedTriple(String hz1, String hz2, String hz3);

  /// No description provided for @statusTextFftResolutionIncreaseLength.
  ///
  /// In en, this message translates to:
  /// **'FFT: resolution is {hz}Hz, increase length'**
  String statusTextFftResolutionIncreaseLength(String hz);

  /// No description provided for @statusTextBadParameterMustBeGreaterThanZero.
  ///
  /// In en, this message translates to:
  /// **'Bad parameter: {param} must be > 0'**
  String statusTextBadParameterMustBeGreaterThanZero(String param);

  /// No description provided for @statusTextRadioMaxTooLow.
  ///
  /// In en, this message translates to:
  /// **'{axis} radio max too low'**
  String statusTextRadioMaxTooLow(String axis);

  /// No description provided for @statusTextRadioMinTooHigh.
  ///
  /// In en, this message translates to:
  /// **'{axis} radio min too high'**
  String statusTextRadioMinTooHigh(String axis);

  /// No description provided for @statusTextMissingMissionItem.
  ///
  /// In en, this message translates to:
  /// **'Missing mission item: {item}'**
  String statusTextMissingMissionItem(String item);

  /// No description provided for @statusTextMotorsSpinMinTooHigh.
  ///
  /// In en, this message translates to:
  /// **'Motors: MOT_SPIN_MIN too high'**
  String get statusTextMotorsSpinMinTooHigh;

  /// No description provided for @statusTextProximityTooClose.
  ///
  /// In en, this message translates to:
  /// **'Proximity {deg} deg, {meters}m (want > {wantMeters}m)'**
  String statusTextProximityTooClose(
      String deg, String meters, String wantMeters);

  /// No description provided for @statusTextL10nGenTestKey.
  ///
  /// In en, this message translates to:
  /// **'l10n gen test'**
  String get statusTextL10nGenTestKey;

  /// No description provided for @analyzeToolsTitle.
  ///
  /// In en, this message translates to:
  /// **'Analyze Tools'**
  String get analyzeToolsTitle;

  /// No description provided for @analyzeToolsDescription.
  ///
  /// In en, this message translates to:
  /// **'MAVLink message inspector and vibration monitoring.'**
  String get analyzeToolsDescription;

  /// No description provided for @analyzeToolsRequiresConnection.
  ///
  /// In en, this message translates to:
  /// **'Connect to a vehicle to use analyze tools.'**
  String get analyzeToolsRequiresConnection;

  /// No description provided for @mavlinkInspectorTitle.
  ///
  /// In en, this message translates to:
  /// **'MAVLink Inspector'**
  String get mavlinkInspectorTitle;

  /// No description provided for @vibrationAnalyzeTitle.
  ///
  /// In en, this message translates to:
  /// **'Vibration'**
  String get vibrationAnalyzeTitle;

  /// No description provided for @vibrationNoData.
  ///
  /// In en, this message translates to:
  /// **'No vibration data received yet.'**
  String get vibrationNoData;

  /// No description provided for @vibrationClipCount.
  ///
  /// In en, this message translates to:
  /// **'Clip count'**
  String get vibrationClipCount;

  /// No description provided for @vibrationAccel1.
  ///
  /// In en, this message translates to:
  /// **'Accel 1'**
  String get vibrationAccel1;

  /// No description provided for @vibrationAccel2.
  ///
  /// In en, this message translates to:
  /// **'Accel 2'**
  String get vibrationAccel2;

  /// No description provided for @vibrationAccel3.
  ///
  /// In en, this message translates to:
  /// **'Accel 3'**
  String get vibrationAccel3;

  /// No description provided for @mavlinkInspectorChart1.
  ///
  /// In en, this message translates to:
  /// **'Chart 1'**
  String get mavlinkInspectorChart1;

  /// No description provided for @mavlinkInspectorChart2.
  ///
  /// In en, this message translates to:
  /// **'Chart 2'**
  String get mavlinkInspectorChart2;

  /// No description provided for @mavlinkInspectorMessages.
  ///
  /// In en, this message translates to:
  /// **'Messages'**
  String get mavlinkInspectorMessages;

  /// No description provided for @mavlinkInspectorFields.
  ///
  /// In en, this message translates to:
  /// **'Fields'**
  String get mavlinkInspectorFields;

  /// No description provided for @mavlinkInspectorCharts.
  ///
  /// In en, this message translates to:
  /// **'Charts'**
  String get mavlinkInspectorCharts;

  /// No description provided for @mavlinkInspectorNoMessages.
  ///
  /// In en, this message translates to:
  /// **'No MAVLink messages received yet.'**
  String get mavlinkInspectorNoMessages;

  /// No description provided for @mavlinkInspectorSelectMessage.
  ///
  /// In en, this message translates to:
  /// **'Select a message from the list.'**
  String get mavlinkInspectorSelectMessage;

  /// No description provided for @mavlinkInspectorMessage.
  ///
  /// In en, this message translates to:
  /// **'Message'**
  String get mavlinkInspectorMessage;

  /// No description provided for @mavlinkInspectorCount.
  ///
  /// In en, this message translates to:
  /// **'Count'**
  String get mavlinkInspectorCount;

  /// No description provided for @mavlinkInspectorActualRate.
  ///
  /// In en, this message translates to:
  /// **'Actual rate'**
  String get mavlinkInspectorActualRate;

  /// No description provided for @mavlinkInspectorSetRate.
  ///
  /// In en, this message translates to:
  /// **'Set rate'**
  String get mavlinkInspectorSetRate;

  /// No description provided for @mavlinkInspectorRateDefault.
  ///
  /// In en, this message translates to:
  /// **'Default'**
  String get mavlinkInspectorRateDefault;

  /// No description provided for @mavlinkInspectorFieldName.
  ///
  /// In en, this message translates to:
  /// **'Name'**
  String get mavlinkInspectorFieldName;

  /// No description provided for @mavlinkInspectorFieldValue.
  ///
  /// In en, this message translates to:
  /// **'Value'**
  String get mavlinkInspectorFieldValue;

  /// No description provided for @mavlinkInspectorFieldType.
  ///
  /// In en, this message translates to:
  /// **'Type'**
  String get mavlinkInspectorFieldType;

  /// No description provided for @mavlinkInspectorPlot1.
  ///
  /// In en, this message translates to:
  /// **'Plot 1'**
  String get mavlinkInspectorPlot1;

  /// No description provided for @mavlinkInspectorPlot2.
  ///
  /// In en, this message translates to:
  /// **'Plot 2'**
  String get mavlinkInspectorPlot2;

  /// No description provided for @fcPx4ArmingSubtitle.
  ///
  /// In en, this message translates to:
  /// **'PX4 pre-flight checks and circuit breakers (not ArduPilot ARMING_CHECK bitmask).'**
  String get fcPx4ArmingSubtitle;

  /// No description provided for @fcPx4PreflightChecks.
  ///
  /// In en, this message translates to:
  /// **'Pre-flight checks'**
  String get fcPx4PreflightChecks;

  /// No description provided for @fcPx4CircuitBreakers.
  ///
  /// In en, this message translates to:
  /// **'Circuit breakers'**
  String get fcPx4CircuitBreakers;

  /// No description provided for @fcPx4ParamsNotLoaded.
  ///
  /// In en, this message translates to:
  /// **'Parameters not loaded. Refresh parameters from the toolbar.'**
  String get fcPx4ParamsNotLoaded;

  /// No description provided for @fcPx4FailsafeSubtitle.
  ///
  /// In en, this message translates to:
  /// **'PX4 failsafe, RTL, and geofence parameters.'**
  String get fcPx4FailsafeSubtitle;

  /// No description provided for @fcPx4FailsafeActions.
  ///
  /// In en, this message translates to:
  /// **'Failsafe actions'**
  String get fcPx4FailsafeActions;

  /// No description provided for @fcPx4RtlSettings.
  ///
  /// In en, this message translates to:
  /// **'Return to launch'**
  String get fcPx4RtlSettings;

  /// No description provided for @fcPx4Geofence.
  ///
  /// In en, this message translates to:
  /// **'Geofence'**
  String get fcPx4Geofence;

  /// No description provided for @fcPx4AirframeSelection.
  ///
  /// In en, this message translates to:
  /// **'Airframe (SYS_AUTOSTART)'**
  String get fcPx4AirframeSelection;

  /// No description provided for @fcPx4AutostartDescription.
  ///
  /// In en, this message translates to:
  /// **'Select the airframe autostart ID. Reboot may be required after change.'**
  String get fcPx4AutostartDescription;

  /// No description provided for @fcPx4Airframe4001.
  ///
  /// In en, this message translates to:
  /// **'Generic Quadrotor'**
  String get fcPx4Airframe4001;

  /// No description provided for @fcPx4Airframe4011.
  ///
  /// In en, this message translates to:
  /// **'Generic Hexarotor'**
  String get fcPx4Airframe4011;

  /// No description provided for @fcPx4Airframe4500.
  ///
  /// In en, this message translates to:
  /// **'Generic Plane'**
  String get fcPx4Airframe4500;

  /// No description provided for @fcPx4Airframe4600.
  ///
  /// In en, this message translates to:
  /// **'Generic VTOL Quad'**
  String get fcPx4Airframe4600;

  /// No description provided for @fcPx4Airframe4901.
  ///
  /// In en, this message translates to:
  /// **'Generic Rover'**
  String get fcPx4Airframe4901;

  /// No description provided for @fcPx4Airframe5001.
  ///
  /// In en, this message translates to:
  /// **'Generic Boat'**
  String get fcPx4Airframe5001;

  /// No description provided for @fcPx4Airframe6001.
  ///
  /// In en, this message translates to:
  /// **'Generic Underwater Rover'**
  String get fcPx4Airframe6001;

  /// No description provided for @fcPx4Airframe6002.
  ///
  /// In en, this message translates to:
  /// **'Generic Submarine'**
  String get fcPx4Airframe6002;

  /// No description provided for @fcPx4Airframe7001.
  ///
  /// In en, this message translates to:
  /// **'Generic Helicopter'**
  String get fcPx4Airframe7001;

  /// No description provided for @fcPx4Airframe8001.
  ///
  /// In en, this message translates to:
  /// **'Generic Airship'**
  String get fcPx4Airframe8001;

  /// No description provided for @fcPx4AirframeGeneric.
  ///
  /// In en, this message translates to:
  /// **'Airframe {id}'**
  String fcPx4AirframeGeneric(int id);

  /// No description provided for @fcPx4SafetyLowBattery.
  ///
  /// In en, this message translates to:
  /// **'Low battery'**
  String get fcPx4SafetyLowBattery;

  /// No description provided for @fcPx4SafetyRcLoss.
  ///
  /// In en, this message translates to:
  /// **'RC loss'**
  String get fcPx4SafetyRcLoss;

  /// No description provided for @fcPx4SafetyDataLink.
  ///
  /// In en, this message translates to:
  /// **'Data link loss'**
  String get fcPx4SafetyDataLink;

  /// No description provided for @fcPx4SerialSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Physical serial baud rates and MAVLink instance routing (MAV_0/1/2).'**
  String get fcPx4SerialSubtitle;

  /// No description provided for @fcPx4SerialPhysical.
  ///
  /// In en, this message translates to:
  /// **'Physical ports (SER_*)'**
  String get fcPx4SerialPhysical;

  /// No description provided for @fcPx4SerialMav0.
  ///
  /// In en, this message translates to:
  /// **'MAVLink instance 0'**
  String get fcPx4SerialMav0;

  /// No description provided for @fcPx4SerialMav1.
  ///
  /// In en, this message translates to:
  /// **'MAVLink instance 1'**
  String get fcPx4SerialMav1;

  /// No description provided for @fcPx4SerialMav2.
  ///
  /// In en, this message translates to:
  /// **'MAVLink instance 2'**
  String get fcPx4SerialMav2;

  /// No description provided for @fcPx4CbrkCheckEnabled.
  ///
  /// In en, this message translates to:
  /// **'Checks enabled'**
  String get fcPx4CbrkCheckEnabled;

  /// No description provided for @fcPx4CbrkCheckDisabled.
  ///
  /// In en, this message translates to:
  /// **'Breaker (disabled)'**
  String get fcPx4CbrkCheckDisabled;

  /// No description provided for @fcPx4CbrkCurrentValue.
  ///
  /// In en, this message translates to:
  /// **'Current value'**
  String get fcPx4CbrkCurrentValue;

  /// No description provided for @fcPx4RcMapTitle.
  ///
  /// In en, this message translates to:
  /// **'RC channel mapping'**
  String get fcPx4RcMapTitle;

  /// No description provided for @fcPx4ModeRcMapHint.
  ///
  /// In en, this message translates to:
  /// **'PX4 uses RC_MAP_* parameters instead of RCn_OPTION. Configure mapping in Radio setup or here read-only.'**
  String get fcPx4ModeRcMapHint;

  /// No description provided for @parameterNoLocalDocumentationPx4.
  ///
  /// In en, this message translates to:
  /// **'No description in the bundled PX4 metadata. See the PX4 user guide or QGroundControl parameter editor.'**
  String get parameterNoLocalDocumentationPx4;

  /// No description provided for @fcPx4CalibrationTitle.
  ///
  /// In en, this message translates to:
  /// **'PX4 sensor calibration'**
  String get fcPx4CalibrationTitle;

  /// No description provided for @fcPx4CalibrationHint.
  ///
  /// In en, this message translates to:
  /// **'Follow on-screen [cal] messages on the vehicle. Reboot if prompted.'**
  String get fcPx4CalibrationHint;

  /// No description provided for @fcPx4CalGyro.
  ///
  /// In en, this message translates to:
  /// **'Gyroscope'**
  String get fcPx4CalGyro;

  /// No description provided for @fcPx4CalAccel.
  ///
  /// In en, this message translates to:
  /// **'Accelerometer'**
  String get fcPx4CalAccel;

  /// No description provided for @fcPx4CalMag.
  ///
  /// In en, this message translates to:
  /// **'Magnetometer'**
  String get fcPx4CalMag;

  /// No description provided for @fcPx4CalLevel.
  ///
  /// In en, this message translates to:
  /// **'Level horizon'**
  String get fcPx4CalLevel;

  /// No description provided for @statusTextHighLatencyEnabled.
  ///
  /// In en, this message translates to:
  /// **'High latency enabled'**
  String get statusTextHighLatencyEnabled;

  /// No description provided for @statusTextHighLatencyDisabled.
  ///
  /// In en, this message translates to:
  /// **'High latency disabled'**
  String get statusTextHighLatencyDisabled;

  /// No description provided for @statusTextHlFailurePrefix.
  ///
  /// In en, this message translates to:
  /// **'High latency link failure: {flags}'**
  String statusTextHlFailurePrefix(String flags);

  /// No description provided for @hlFailureFlagGps.
  ///
  /// In en, this message translates to:
  /// **'GPS'**
  String get hlFailureFlagGps;

  /// No description provided for @hlFailureFlagDiffPress.
  ///
  /// In en, this message translates to:
  /// **'Differential pressure'**
  String get hlFailureFlagDiffPress;

  /// No description provided for @hlFailureFlagAbsPress.
  ///
  /// In en, this message translates to:
  /// **'Absolute pressure'**
  String get hlFailureFlagAbsPress;

  /// No description provided for @hlFailureFlag3dAccel.
  ///
  /// In en, this message translates to:
  /// **'3-axis accelerometer'**
  String get hlFailureFlag3dAccel;

  /// No description provided for @hlFailureFlag3dGyro.
  ///
  /// In en, this message translates to:
  /// **'3-axis gyro'**
  String get hlFailureFlag3dGyro;

  /// No description provided for @hlFailureFlag3dMag.
  ///
  /// In en, this message translates to:
  /// **'3-axis magnetometer'**
  String get hlFailureFlag3dMag;

  /// No description provided for @hlFailureFlagTerrain.
  ///
  /// In en, this message translates to:
  /// **'Terrain'**
  String get hlFailureFlagTerrain;

  /// No description provided for @hlFailureFlagBattery.
  ///
  /// In en, this message translates to:
  /// **'Battery'**
  String get hlFailureFlagBattery;

  /// No description provided for @hlFailureFlagRc.
  ///
  /// In en, this message translates to:
  /// **'RC receiver'**
  String get hlFailureFlagRc;

  /// No description provided for @hlFailureFlagOffboard.
  ///
  /// In en, this message translates to:
  /// **'Offboard link'**
  String get hlFailureFlagOffboard;

  /// No description provided for @hlFailureFlagEngine.
  ///
  /// In en, this message translates to:
  /// **'Engine'**
  String get hlFailureFlagEngine;

  /// No description provided for @hlFailureFlagGeofence.
  ///
  /// In en, this message translates to:
  /// **'Geofence'**
  String get hlFailureFlagGeofence;

  /// No description provided for @hlFailureFlagEstimator.
  ///
  /// In en, this message translates to:
  /// **'Estimator'**
  String get hlFailureFlagEstimator;

  /// No description provided for @hlFailureFlagMission.
  ///
  /// In en, this message translates to:
  /// **'Mission'**
  String get hlFailureFlagMission;

  /// No description provided for @navForum.
  ///
  /// In en, this message translates to:
  /// **'Forum'**
  String get navForum;

  /// No description provided for @forumSearch.
  ///
  /// In en, this message translates to:
  /// **'Search'**
  String get forumSearch;

  /// No description provided for @forumSearchHint.
  ///
  /// In en, this message translates to:
  /// **'Search posts…'**
  String get forumSearchHint;

  /// No description provided for @forumCreatePost.
  ///
  /// In en, this message translates to:
  /// **'New post'**
  String get forumCreatePost;

  /// No description provided for @forumPublish.
  ///
  /// In en, this message translates to:
  /// **'Publish'**
  String get forumPublish;

  /// No description provided for @forumCategory.
  ///
  /// In en, this message translates to:
  /// **'Category'**
  String get forumCategory;

  /// No description provided for @forumPostTitle.
  ///
  /// In en, this message translates to:
  /// **'Title'**
  String get forumPostTitle;

  /// No description provided for @forumPostBody.
  ///
  /// In en, this message translates to:
  /// **'Body'**
  String get forumPostBody;

  /// No description provided for @forumAddImages.
  ///
  /// In en, this message translates to:
  /// **'Add images'**
  String get forumAddImages;

  /// No description provided for @forumSelectCategory.
  ///
  /// In en, this message translates to:
  /// **'Please select a category'**
  String get forumSelectCategory;

  /// No description provided for @forumTitleBodyRequired.
  ///
  /// In en, this message translates to:
  /// **'Title and body are required'**
  String get forumTitleBodyRequired;

  /// No description provided for @forumPostCreated.
  ///
  /// In en, this message translates to:
  /// **'Post published'**
  String get forumPostCreated;

  /// No description provided for @forumPostFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to publish'**
  String get forumPostFailed;

  /// No description provided for @forumLoginToPost.
  ///
  /// In en, this message translates to:
  /// **'Sign in to create posts'**
  String get forumLoginToPost;

  /// No description provided for @forumLoginToReply.
  ///
  /// In en, this message translates to:
  /// **'Sign in to reply'**
  String get forumLoginToReply;

  /// No description provided for @forumLoginToLike.
  ///
  /// In en, this message translates to:
  /// **'Sign in to like'**
  String get forumLoginToLike;

  /// No description provided for @forumLoginToReport.
  ///
  /// In en, this message translates to:
  /// **'Sign in to report'**
  String get forumLoginToReport;

  /// No description provided for @forumLoadFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to load'**
  String get forumLoadFailed;

  /// No description provided for @forumEmpty.
  ///
  /// In en, this message translates to:
  /// **'No posts yet'**
  String get forumEmpty;

  /// No description provided for @forumEmptyHint.
  ///
  /// In en, this message translates to:
  /// **'Be the first to post'**
  String get forumEmptyHint;

  /// No description provided for @forumAllCategories.
  ///
  /// In en, this message translates to:
  /// **'All'**
  String get forumAllCategories;

  /// No description provided for @forumPostDetail.
  ///
  /// In en, this message translates to:
  /// **'Post'**
  String get forumPostDetail;

  /// No description provided for @forumNotFound.
  ///
  /// In en, this message translates to:
  /// **'Post not found'**
  String get forumNotFound;

  /// No description provided for @forumComments.
  ///
  /// In en, this message translates to:
  /// **'Comments'**
  String get forumComments;

  /// No description provided for @forumReplyHint.
  ///
  /// In en, this message translates to:
  /// **'Write a reply…'**
  String get forumReplyHint;

  /// No description provided for @forumReplyFailed.
  ///
  /// In en, this message translates to:
  /// **'Reply failed'**
  String get forumReplyFailed;

  /// No description provided for @forumReport.
  ///
  /// In en, this message translates to:
  /// **'Report'**
  String get forumReport;

  /// No description provided for @forumReportReason.
  ///
  /// In en, this message translates to:
  /// **'Reason (optional)'**
  String get forumReportReason;

  /// No description provided for @forumReportSubmitted.
  ///
  /// In en, this message translates to:
  /// **'Report submitted'**
  String get forumReportSubmitted;

  /// No description provided for @forumNoResults.
  ///
  /// In en, this message translates to:
  /// **'No matching posts'**
  String get forumNoResults;

  /// No description provided for @forumConfigShare.
  ///
  /// In en, this message translates to:
  /// **'Config share'**
  String get forumConfigShare;

  /// No description provided for @forumConfigImport.
  ///
  /// In en, this message translates to:
  /// **'Import config'**
  String get forumConfigImport;

  /// No description provided for @forumConfigEmpty.
  ///
  /// In en, this message translates to:
  /// **'No shared configs'**
  String get forumConfigEmpty;

  /// No description provided for @forumConfigLoadFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to load configs'**
  String get forumConfigLoadFailed;

  /// No description provided for @forumDelete.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get forumDelete;

  /// No description provided for @forumDeleteConfirm.
  ///
  /// In en, this message translates to:
  /// **'Delete this post? This cannot be undone.'**
  String get forumDeleteConfirm;

  /// No description provided for @forumDeleteSuccess.
  ///
  /// In en, this message translates to:
  /// **'Post deleted'**
  String get forumDeleteSuccess;

  /// No description provided for @forumDeleteFailed.
  ///
  /// In en, this message translates to:
  /// **'Delete failed'**
  String get forumDeleteFailed;

  /// No description provided for @hubCommonTools.
  ///
  /// In en, this message translates to:
  /// **'Common tools'**
  String get hubCommonTools;

  /// No description provided for @hubDevicesSection.
  ///
  /// In en, this message translates to:
  /// **'Devices & accessories'**
  String get hubDevicesSection;

  /// No description provided for @hubComplianceSection.
  ///
  /// In en, this message translates to:
  /// **'Compliance'**
  String get hubComplianceSection;

  /// No description provided for @hubMissionPrepSection.
  ///
  /// In en, this message translates to:
  /// **'Mission prep'**
  String get hubMissionPrepSection;

  /// No description provided for @hubSupportSection.
  ///
  /// In en, this message translates to:
  /// **'Support'**
  String get hubSupportSection;

  /// No description provided for @hubFindAircraft.
  ///
  /// In en, this message translates to:
  /// **'Find aircraft'**
  String get hubFindAircraft;

  /// No description provided for @hubFindAircraftSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Pick position source and navigate to aircraft'**
  String get hubFindAircraftSubtitle;

  /// No description provided for @hubAm32Configurator.
  ///
  /// In en, this message translates to:
  /// **'AM32 ESC tuning'**
  String get hubAm32Configurator;

  /// No description provided for @hubAm32ConfiguratorSubtitle.
  ///
  /// In en, this message translates to:
  /// **'USB direct, or via FC Bluetooth passthrough'**
  String get hubAm32ConfiguratorSubtitle;

  /// No description provided for @am32LogErrorPrefix.
  ///
  /// In en, this message translates to:
  /// **'ERR: '**
  String get am32LogErrorPrefix;

  /// No description provided for @am32ConnectionApPassthroughUsb.
  ///
  /// In en, this message translates to:
  /// **'USB · ArduPilot passthrough'**
  String get am32ConnectionApPassthroughUsb;

  /// No description provided for @am32ConnectionApPassthroughBluetooth.
  ///
  /// In en, this message translates to:
  /// **'Bluetooth · ArduPilot passthrough'**
  String get am32ConnectionApPassthroughBluetooth;

  /// No description provided for @am32ConnectionDirectUsb.
  ///
  /// In en, this message translates to:
  /// **'USB · direct ESC'**
  String get am32ConnectionDirectUsb;

  /// No description provided for @am32ConnectionModeLabel.
  ///
  /// In en, this message translates to:
  /// **'Connection'**
  String get am32ConnectionModeLabel;

  /// No description provided for @am32PreflightTitle.
  ///
  /// In en, this message translates to:
  /// **'Preflight'**
  String get am32PreflightTitle;

  /// No description provided for @am32PreflightAcknowledgeRisk.
  ///
  /// In en, this message translates to:
  /// **'I understand the risks, continue'**
  String get am32PreflightAcknowledgeRisk;

  /// No description provided for @am32ReadFromEsc.
  ///
  /// In en, this message translates to:
  /// **'Read from ESC'**
  String get am32ReadFromEsc;

  /// No description provided for @am32Reading.
  ///
  /// In en, this message translates to:
  /// **'Reading…'**
  String get am32Reading;

  /// No description provided for @am32WriteToEsc.
  ///
  /// In en, this message translates to:
  /// **'Write to ESC'**
  String get am32WriteToEsc;

  /// No description provided for @am32Saving.
  ///
  /// In en, this message translates to:
  /// **'Saving…'**
  String get am32Saving;

  /// No description provided for @am32EscSectionTitle.
  ///
  /// In en, this message translates to:
  /// **'ESC'**
  String get am32EscSectionTitle;

  /// No description provided for @am32TabBase.
  ///
  /// In en, this message translates to:
  /// **'Base'**
  String get am32TabBase;

  /// No description provided for @am32TabTune.
  ///
  /// In en, this message translates to:
  /// **'Tune'**
  String get am32TabTune;

  /// No description provided for @am32LogTitle.
  ///
  /// In en, this message translates to:
  /// **'Log'**
  String get am32LogTitle;

  /// No description provided for @am32EmptyTitle.
  ///
  /// In en, this message translates to:
  /// **'No ESC settings loaded'**
  String get am32EmptyTitle;

  /// No description provided for @am32EmptyMessageCanRead.
  ///
  /// In en, this message translates to:
  /// **'Tap Read from ESC to load EEPROM, then select an ESC to edit.'**
  String get am32EmptyMessageCanRead;

  /// No description provided for @am32EmptyMessageBlocked.
  ///
  /// In en, this message translates to:
  /// **'Resolve preflight items or acknowledge risks before reading.'**
  String get am32EmptyMessageBlocked;

  /// No description provided for @am32SyncSectionTitle.
  ///
  /// In en, this message translates to:
  /// **'Sync'**
  String get am32SyncSectionTitle;

  /// No description provided for @am32SyncAllEscsTitle.
  ///
  /// In en, this message translates to:
  /// **'Apply changes to all ESCs'**
  String get am32SyncAllEscsTitle;

  /// No description provided for @am32SyncAllEscsSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Align Tune parameters across multiple ESCs'**
  String get am32SyncAllEscsSubtitle;

  /// No description provided for @am32FirmwareSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Firmware {version}'**
  String am32FirmwareSubtitle(String version);

  /// No description provided for @am32ErrSerialWriteFailed.
  ///
  /// In en, this message translates to:
  /// **'Serial write failed'**
  String get am32ErrSerialWriteFailed;

  /// No description provided for @am32ErrSerialTimeout.
  ///
  /// In en, this message translates to:
  /// **'Timed out waiting for ESC response'**
  String get am32ErrSerialTimeout;

  /// No description provided for @am32ErrNotConnected.
  ///
  /// In en, this message translates to:
  /// **'Not connected'**
  String get am32ErrNotConnected;

  /// No description provided for @am32ErrNoDataStream.
  ///
  /// In en, this message translates to:
  /// **'No data stream'**
  String get am32ErrNoDataStream;

  /// No description provided for @am32ErrInitFlashFailed.
  ///
  /// In en, this message translates to:
  /// **'ESC #{esc}: InitFlash failed'**
  String am32ErrInitFlashFailed(int esc);

  /// No description provided for @am32ErrReadEepromFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to read EEPROM'**
  String get am32ErrReadEepromFailed;

  /// No description provided for @am32ErrSettingsLengthMismatch.
  ///
  /// In en, this message translates to:
  /// **'Settings length does not match EEPROM layout'**
  String get am32ErrSettingsLengthMismatch;

  /// No description provided for @am32ErrWriteFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to write ESC #{esc}'**
  String am32ErrWriteFailed(int esc);

  /// No description provided for @am32ErrFourWayAck.
  ///
  /// In en, this message translates to:
  /// **'Four-way protocol error (ack={ack}, cmd={cmd})'**
  String am32ErrFourWayAck(int ack, int cmd);

  /// No description provided for @am32ErrDirectInitWriteFailed.
  ///
  /// In en, this message translates to:
  /// **'Direct init write failed'**
  String get am32ErrDirectInitWriteFailed;

  /// No description provided for @am32ErrDirectInitNoResponse.
  ///
  /// In en, this message translates to:
  /// **'Direct init: no response'**
  String get am32ErrDirectInitNoResponse;

  /// No description provided for @am32ErrDirectInitShortResponse.
  ///
  /// In en, this message translates to:
  /// **'Direct init: response too short'**
  String get am32ErrDirectInitShortResponse;

  /// No description provided for @am32ErrDirectSetAddressFailed.
  ///
  /// In en, this message translates to:
  /// **'Direct read: set address failed'**
  String get am32ErrDirectSetAddressFailed;

  /// No description provided for @am32ErrDirectReadFailed.
  ///
  /// In en, this message translates to:
  /// **'Direct read failed'**
  String get am32ErrDirectReadFailed;

  /// No description provided for @am32ErrDirectSetAddressWriteFailed.
  ///
  /// In en, this message translates to:
  /// **'Direct write: set address failed'**
  String get am32ErrDirectSetAddressWriteFailed;

  /// No description provided for @am32ErrDirectSendBufferFailed.
  ///
  /// In en, this message translates to:
  /// **'Direct write: send buffer failed'**
  String get am32ErrDirectSendBufferFailed;

  /// No description provided for @am32ErrUnknownMcu.
  ///
  /// In en, this message translates to:
  /// **'Unknown MCU signature {signature}'**
  String am32ErrUnknownMcu(String signature);

  /// No description provided for @am32ErrEscSlot.
  ///
  /// In en, this message translates to:
  /// **'ESC #{esc}: {detail}'**
  String am32ErrEscSlot(int esc, String detail);

  /// No description provided for @am32ErrGeneric.
  ///
  /// In en, this message translates to:
  /// **'{detail}'**
  String am32ErrGeneric(String detail);

  /// No description provided for @am32LogExpectedEscCount.
  ///
  /// In en, this message translates to:
  /// **'Expected ESC count: {count}'**
  String am32LogExpectedEscCount(int count);

  /// No description provided for @am32LogMspPassthroughEscCount.
  ///
  /// In en, this message translates to:
  /// **'MSP passthrough: {count} ESC(s)'**
  String am32LogMspPassthroughEscCount(int count);

  /// No description provided for @am32LogNoChanges.
  ///
  /// In en, this message translates to:
  /// **'No changes for ESC #{esc}'**
  String am32LogNoChanges(int esc);

  /// No description provided for @am32LogWroteSettings.
  ///
  /// In en, this message translates to:
  /// **'Wrote settings to ESC #{esc}'**
  String am32LogWroteSettings(int esc);

  /// No description provided for @am32PreflightNotConnected.
  ///
  /// In en, this message translates to:
  /// **'Not connected'**
  String get am32PreflightNotConnected;

  /// No description provided for @am32PreflightDirectNeedsUsb.
  ///
  /// In en, this message translates to:
  /// **'Direct ESC requires a USB serial connection'**
  String get am32PreflightDirectNeedsUsb;

  /// No description provided for @am32PreflightDirectHint.
  ///
  /// In en, this message translates to:
  /// **'Direct mode: connect the ESC programming port, not the flight controller MAVLink port'**
  String get am32PreflightDirectHint;

  /// No description provided for @am32PreflightUsbPassthroughNeedsUsb.
  ///
  /// In en, this message translates to:
  /// **'USB passthrough requires a USB connection'**
  String get am32PreflightUsbPassthroughNeedsUsb;

  /// No description provided for @am32PreflightBtNeedsBluetooth.
  ///
  /// In en, this message translates to:
  /// **'Bluetooth passthrough requires a Bluetooth link to the flight controller'**
  String get am32PreflightBtNeedsBluetooth;

  /// No description provided for @am32PreflightBtUnstable.
  ///
  /// In en, this message translates to:
  /// **'Bluetooth passthrough may be unstable; use USB if it fails'**
  String get am32PreflightBtUnstable;

  /// No description provided for @am32PreflightNotArdupilot.
  ///
  /// In en, this message translates to:
  /// **'Firmware is not ArduPilot; passthrough may not work'**
  String get am32PreflightNotArdupilot;

  /// No description provided for @am32PreflightSuggestDshot.
  ///
  /// In en, this message translates to:
  /// **'Set motor/throttle outputs to DShot before passthrough (MOT_PWM_TYPE or SERVO_BLH_OTYPE)'**
  String get am32PreflightSuggestDshot;

  /// No description provided for @am32PreflightBlhOtype.
  ///
  /// In en, this message translates to:
  /// **'SERVO_BLH_OTYPE is not set for AM32/BLHeli'**
  String get am32PreflightBlhOtype;

  /// No description provided for @am32PreflightBlhMask.
  ///
  /// In en, this message translates to:
  /// **'For fixed-wing, set SERVO_BLH_MASK to include throttle channel(s) S{channels}'**
  String am32PreflightBlhMask(String channels);

  /// No description provided for @am32PreflightSafety.
  ///
  /// In en, this message translates to:
  /// **'Remove props, power ESCs, keep USB connected'**
  String get am32PreflightSafety;

  /// No description provided for @am32PreflightBlhAuto.
  ///
  /// In en, this message translates to:
  /// **'Enable SERVO_BLH_AUTO, or set SERVO_BLH_MASK for motor/throttle outputs'**
  String get am32PreflightBlhAuto;

  /// No description provided for @am32PrepTitle.
  ///
  /// In en, this message translates to:
  /// **'AM32 / BLHeli passthrough prep'**
  String get am32PrepTitle;

  /// No description provided for @am32PrepSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Set DShot and passthrough channels, reboot, then open Hub → AM32 tuning'**
  String get am32PrepSubtitle;

  /// No description provided for @am32PrepReady.
  ///
  /// In en, this message translates to:
  /// **'Ready'**
  String get am32PrepReady;

  /// No description provided for @am32PrepNotReady.
  ///
  /// In en, this message translates to:
  /// **'Not ready'**
  String get am32PrepNotReady;

  /// No description provided for @am32PrepCheckDshot.
  ///
  /// In en, this message translates to:
  /// **'Output protocol is DShot'**
  String get am32PrepCheckDshot;

  /// No description provided for @am32PrepCheckMask.
  ///
  /// In en, this message translates to:
  /// **'SERVO_BLH_MASK covers motor/throttle channels'**
  String get am32PrepCheckMask;

  /// No description provided for @am32PrepCheckAutoOn.
  ///
  /// In en, this message translates to:
  /// **'SERVO_BLH_AUTO is enabled'**
  String get am32PrepCheckAutoOn;

  /// No description provided for @am32PrepDetectedChannels.
  ///
  /// In en, this message translates to:
  /// **'Detected channels'**
  String get am32PrepDetectedChannels;

  /// No description provided for @am32PrepDshotTarget.
  ///
  /// In en, this message translates to:
  /// **'Target DShot'**
  String get am32PrepDshotTarget;

  /// No description provided for @am32PrepOneClick.
  ///
  /// In en, this message translates to:
  /// **'Apply & remind to reboot'**
  String get am32PrepOneClick;

  /// No description provided for @am32PrepBlhAuto.
  ///
  /// In en, this message translates to:
  /// **'SERVO_BLH_AUTO (auto passthrough motors)'**
  String get am32PrepBlhAuto;

  /// No description provided for @am32PrepBlhAutoHint.
  ///
  /// In en, this message translates to:
  /// **'Recommended for multicopter / rover; fixed-wing should use MASK chips below'**
  String get am32PrepBlhAutoHint;

  /// No description provided for @am32PrepMaskChannels.
  ///
  /// In en, this message translates to:
  /// **'SERVO_BLH_MASK channels'**
  String get am32PrepMaskChannels;

  /// No description provided for @am32PrepAppliedNeedReboot.
  ///
  /// In en, this message translates to:
  /// **'Parameters written — reboot the flight controller before AM32 tuning'**
  String get am32PrepAppliedNeedReboot;

  /// No description provided for @hubFlightSimulation.
  ///
  /// In en, this message translates to:
  /// **'Flight simulation'**
  String get hubFlightSimulation;

  /// No description provided for @hubFlightSimulationSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Waypoints & SITL simulation'**
  String get hubFlightSimulationSubtitle;

  /// No description provided for @hubTrackerFirmwareSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Tracker & firmware'**
  String get hubTrackerFirmwareSubtitle;

  /// No description provided for @hubDtu4gSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Cloud track & remote assist'**
  String get hubDtu4gSubtitle;

  /// No description provided for @hubRtkSubtitle.
  ///
  /// In en, this message translates to:
  /// **'RTK / NTRIP inject'**
  String get hubRtkSubtitle;

  /// No description provided for @hubRemoteIdSubtitle.
  ///
  /// In en, this message translates to:
  /// **'GCS Remote ID broadcast'**
  String get hubRemoteIdSubtitle;

  /// No description provided for @hubRidScannerSubtitle.
  ///
  /// In en, this message translates to:
  /// **'BLE / Wi‑Fi receive'**
  String get hubRidScannerSubtitle;

  /// No description provided for @hubUomSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Registration & reporting'**
  String get hubUomSubtitle;

  /// No description provided for @hubOfflineMapSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Prefetch mission area'**
  String get hubOfflineMapSubtitle;

  /// No description provided for @hubFcManualSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Manuals by model'**
  String get hubFcManualSubtitle;

  /// No description provided for @hubWiringDiagram.
  ///
  /// In en, this message translates to:
  /// **'Wiring diagram'**
  String get hubWiringDiagram;

  /// No description provided for @hubWiringDiagramSubtitle.
  ///
  /// In en, this message translates to:
  /// **'By flight controller'**
  String get hubWiringDiagramSubtitle;

  /// No description provided for @hubFeedback.
  ///
  /// In en, this message translates to:
  /// **'Feedback'**
  String get hubFeedback;

  /// No description provided for @hubFeedbackSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Bugs, products & service'**
  String get hubFeedbackSubtitle;

  /// No description provided for @hubAfterSalesSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Submit & track repairs'**
  String get hubAfterSalesSubtitle;

  /// No description provided for @hubSelectFcModel.
  ///
  /// In en, this message translates to:
  /// **'Flight controller model'**
  String get hubSelectFcModel;

  /// No description provided for @hubConnectQuick.
  ///
  /// In en, this message translates to:
  /// **'Connect'**
  String get hubConnectQuick;

  /// No description provided for @hubImportConfig.
  ///
  /// In en, this message translates to:
  /// **'Import Config'**
  String get hubImportConfig;

  /// No description provided for @hubAiLogAnalysis.
  ///
  /// In en, this message translates to:
  /// **'AI Log Analysis'**
  String get hubAiLogAnalysis;

  /// No description provided for @hubMissionControl.
  ///
  /// In en, this message translates to:
  /// **'Mission Control'**
  String get hubMissionControl;

  /// No description provided for @hubEnterMissionConsole.
  ///
  /// In en, this message translates to:
  /// **'Enter map mission console'**
  String get hubEnterMissionConsole;

  /// No description provided for @hubAgcGroundControl.
  ///
  /// In en, this message translates to:
  /// **'AGC GROUND CONTROL'**
  String get hubAgcGroundControl;

  /// No description provided for @hubMissionTagline.
  ///
  /// In en, this message translates to:
  /// **'Routes · Live video · One-tap takeoff'**
  String get hubMissionTagline;

  /// No description provided for @hubWelcomeTitle.
  ///
  /// In en, this message translates to:
  /// **'Welcome to AGC'**
  String get hubWelcomeTitle;

  /// No description provided for @hubWelcomeBody.
  ///
  /// In en, this message translates to:
  /// **'Connect a flight controller to start tuning or flying'**
  String get hubWelcomeBody;

  /// No description provided for @hubOpenMap.
  ///
  /// In en, this message translates to:
  /// **'Open map'**
  String get hubOpenMap;

  /// No description provided for @hubConnectFlightController.
  ///
  /// In en, this message translates to:
  /// **'Connect FC'**
  String get hubConnectFlightController;

  /// No description provided for @tutorialInAppSection.
  ///
  /// In en, this message translates to:
  /// **'In-app tutorials'**
  String get tutorialInAppSection;

  /// No description provided for @tutorialArdupilotWingTitle.
  ///
  /// In en, this message translates to:
  /// **'AGC + ArduPilot Fixed-wing Tutorial'**
  String get tutorialArdupilotWingTitle;

  /// No description provided for @tutorialArdupilotWingSubtitle.
  ///
  /// In en, this message translates to:
  /// **'In-app graphic tutorial'**
  String get tutorialArdupilotWingSubtitle;

  /// No description provided for @tutorialUomAuthTitle.
  ///
  /// In en, this message translates to:
  /// **'Real-name authentication tutorial'**
  String get tutorialUomAuthTitle;

  /// No description provided for @tutorialUomAuthSubtitle.
  ///
  /// In en, this message translates to:
  /// **'UOM drone registration'**
  String get tutorialUomAuthSubtitle;

  /// No description provided for @tutorialChapterCount.
  ///
  /// In en, this message translates to:
  /// **'{count} chapters'**
  String tutorialChapterCount(int count);

  /// No description provided for @tutorialOpenFullBook.
  ///
  /// In en, this message translates to:
  /// **'Open full book'**
  String get tutorialOpenFullBook;

  /// No description provided for @tutorialCategoryAgcFc.
  ///
  /// In en, this message translates to:
  /// **'AGC Flight Control Manuals'**
  String get tutorialCategoryAgcFc;

  /// No description provided for @tutorialCategoryFcHardware.
  ///
  /// In en, this message translates to:
  /// **'Flight Control Hardware Docs'**
  String get tutorialCategoryFcHardware;

  /// No description provided for @tutorialCategorySensorAccessory.
  ///
  /// In en, this message translates to:
  /// **'Sensors & Accessories'**
  String get tutorialCategorySensorAccessory;

  /// No description provided for @tutorialCategoryOther.
  ///
  /// In en, this message translates to:
  /// **'Other'**
  String get tutorialCategoryOther;

  /// No description provided for @broadcastLabelUrgent.
  ///
  /// In en, this message translates to:
  /// **'Urgent'**
  String get broadcastLabelUrgent;

  /// No description provided for @broadcastLabelWarning.
  ///
  /// In en, this message translates to:
  /// **'Notice'**
  String get broadcastLabelWarning;

  /// No description provided for @broadcastLabelInfo.
  ///
  /// In en, this message translates to:
  /// **'Announcement'**
  String get broadcastLabelInfo;

  /// No description provided for @wiringDiagramTitle.
  ///
  /// In en, this message translates to:
  /// **'Wiring diagram'**
  String get wiringDiagramTitle;

  /// No description provided for @wiringDiagramPx4Message.
  ///
  /// In en, this message translates to:
  /// **'For PX4 wiring diagrams, see firmware docs or QGC. This entry is for ArduPilot only.'**
  String get wiringDiagramPx4Message;

  /// No description provided for @fcManualSelectHint.
  ///
  /// In en, this message translates to:
  /// **'Select a flight controller model to view details'**
  String get fcManualSelectHint;

  /// No description provided for @fcManual405Description.
  ///
  /// In en, this message translates to:
  /// **'Entry-level fixed-wing FC'**
  String get fcManual405Description;

  /// No description provided for @fcManual743BasicDescription.
  ///
  /// In en, this message translates to:
  /// **'H7 high-performance FC (basic)'**
  String get fcManual743BasicDescription;

  /// No description provided for @fcManualU7Description.
  ///
  /// In en, this message translates to:
  /// **'Flagship U7 FC'**
  String get fcManualU7Description;

  /// No description provided for @fcManual743AirDescription.
  ///
  /// In en, this message translates to:
  /// **'H7 high-performance FC (aviation)'**
  String get fcManual743AirDescription;

  /// No description provided for @docTranslating.
  ///
  /// In en, this message translates to:
  /// **'Translating document…'**
  String get docTranslating;

  /// No description provided for @docTranslationFailed.
  ///
  /// In en, this message translates to:
  /// **'Translation unavailable. Showing original Chinese content.'**
  String get docTranslationFailed;

  /// No description provided for @telemetryHudRemainingDistance.
  ///
  /// In en, this message translates to:
  /// **'Remaining distance'**
  String get telemetryHudRemainingDistance;

  /// No description provided for @telemetryHudEstimatedTime.
  ///
  /// In en, this message translates to:
  /// **'ETA'**
  String get telemetryHudEstimatedTime;

  /// No description provided for @telemetryHudTotalDistance.
  ///
  /// In en, this message translates to:
  /// **'Total distance'**
  String get telemetryHudTotalDistance;

  /// No description provided for @telemetryHudMaxAltitude.
  ///
  /// In en, this message translates to:
  /// **'Max altitude'**
  String get telemetryHudMaxAltitude;

  /// No description provided for @telemetryHudMaxSpeed.
  ///
  /// In en, this message translates to:
  /// **'Max speed'**
  String get telemetryHudMaxSpeed;

  /// No description provided for @telemetryHudVideoSignal.
  ///
  /// In en, this message translates to:
  /// **'Video link'**
  String get telemetryHudVideoSignal;

  /// No description provided for @telemetryHudRcSignal.
  ///
  /// In en, this message translates to:
  /// **'RC link'**
  String get telemetryHudRcSignal;

  /// No description provided for @telemetryHudLinkQuality.
  ///
  /// In en, this message translates to:
  /// **'Link quality'**
  String get telemetryHudLinkQuality;

  /// No description provided for @telemetryHudGpsEph.
  ///
  /// In en, this message translates to:
  /// **'GPS EPH'**
  String get telemetryHudGpsEph;

  /// No description provided for @telemetryHudArmLabel.
  ///
  /// In en, this message translates to:
  /// **'ARM'**
  String get telemetryHudArmLabel;

  /// No description provided for @telemetryHudDisarmLabel.
  ///
  /// In en, this message translates to:
  /// **'DISARM'**
  String get telemetryHudDisarmLabel;

  /// No description provided for @telemetryHudDtuTrackingTab.
  ///
  /// In en, this message translates to:
  /// **'4G tracking'**
  String get telemetryHudDtuTrackingTab;

  /// No description provided for @telemetryHudCollapse.
  ///
  /// In en, this message translates to:
  /// **'Collapse'**
  String get telemetryHudCollapse;

  /// No description provided for @telemetryHudExpandFlightPanel.
  ///
  /// In en, this message translates to:
  /// **'Flight status panel'**
  String get telemetryHudExpandFlightPanel;

  /// No description provided for @telemetryHudMetricAirSpeed.
  ///
  /// In en, this message translates to:
  /// **'Air speed'**
  String get telemetryHudMetricAirSpeed;

  /// No description provided for @telemetryHudMetricHeading.
  ///
  /// In en, this message translates to:
  /// **'Heading'**
  String get telemetryHudMetricHeading;

  /// No description provided for @telemetryHudMetricGpsSatellite.
  ///
  /// In en, this message translates to:
  /// **'GPS'**
  String get telemetryHudMetricGpsSatellite;

  /// No description provided for @telemetryHudCurrent.
  ///
  /// In en, this message translates to:
  /// **'Current'**
  String get telemetryHudCurrent;

  /// No description provided for @findAircraftSignInFor4g.
  ///
  /// In en, this message translates to:
  /// **'Sign in to use 4G module positioning'**
  String get findAircraftSignInFor4g;

  /// No description provided for @findAircraftNoBinding.
  ///
  /// In en, this message translates to:
  /// **'No 4G module bound yet. Bind an IMEI first.'**
  String get findAircraftNoBinding;

  /// No description provided for @findAircraftBindSelectFirst.
  ///
  /// In en, this message translates to:
  /// **'Bind and select a 4G module first'**
  String get findAircraftBindSelectFirst;

  /// No description provided for @findAircraftFromSessionCache.
  ///
  /// In en, this message translates to:
  /// **'From active 4G session cache'**
  String get findAircraftFromSessionCache;

  /// No description provided for @findAircraftCloudPosition.
  ///
  /// In en, this message translates to:
  /// **'4G module cloud position'**
  String get findAircraftCloudPosition;

  /// No description provided for @findAircraftLbsPosition.
  ///
  /// In en, this message translates to:
  /// **'Cell tower (LBS) approximate position'**
  String get findAircraftLbsPosition;

  /// No description provided for @findAircraftConnectFirst.
  ///
  /// In en, this message translates to:
  /// **'Connect to the aircraft first'**
  String get findAircraftConnectFirst;

  /// No description provided for @findAircraftNoGpsData.
  ///
  /// In en, this message translates to:
  /// **'No valid in-flight GPS data'**
  String get findAircraftNoGpsData;

  /// No description provided for @findAircraftTelemetryPosition.
  ///
  /// In en, this message translates to:
  /// **'Current flight telemetry'**
  String get findAircraftTelemetryPosition;

  /// No description provided for @findAircraftWeakGpsPosition.
  ///
  /// In en, this message translates to:
  /// **'Flight position (weak GPS fix)'**
  String get findAircraftWeakGpsPosition;

  /// No description provided for @findAircraftInvalidCoords.
  ///
  /// In en, this message translates to:
  /// **'Enter valid latitude and longitude'**
  String get findAircraftInvalidCoords;

  /// No description provided for @findAircraftInvalidCoordsWgs84.
  ///
  /// In en, this message translates to:
  /// **'Enter valid latitude and longitude (WGS84)'**
  String get findAircraftInvalidCoordsWgs84;

  /// No description provided for @findAircraftNoCloudGps.
  ///
  /// In en, this message translates to:
  /// **'No valid GPS from cloud for this module'**
  String get findAircraftNoCloudGps;

  /// No description provided for @findAircraftOfflineStale.
  ///
  /// In en, this message translates to:
  /// **'4G position (device offline, data may be stale)'**
  String get findAircraftOfflineStale;

  /// No description provided for @findAircraftManualCoords.
  ///
  /// In en, this message translates to:
  /// **'Manually entered coordinates'**
  String get findAircraftManualCoords;

  /// No description provided for @findAircraftLocationLabel.
  ///
  /// In en, this message translates to:
  /// **'Aircraft location'**
  String get findAircraftLocationLabel;

  /// No description provided for @findAircraftRefreshFirst.
  ///
  /// In en, this message translates to:
  /// **'Refresh position first'**
  String get findAircraftRefreshFirst;

  /// No description provided for @findAircraftCoordsCopied.
  ///
  /// In en, this message translates to:
  /// **'Coordinates copied'**
  String get findAircraftCoordsCopied;

  /// No description provided for @findAircraftPositionSource.
  ///
  /// In en, this message translates to:
  /// **'Position source'**
  String get findAircraftPositionSource;

  /// No description provided for @findAircraft4gModule.
  ///
  /// In en, this message translates to:
  /// **'4G module'**
  String get findAircraft4gModule;

  /// No description provided for @findAircraft4gModuleSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Cloud GPS from bound 4G DTU/locator'**
  String get findAircraft4gModuleSubtitle;

  /// No description provided for @findAircraftCurrentFlight.
  ///
  /// In en, this message translates to:
  /// **'Current flight'**
  String get findAircraftCurrentFlight;

  /// No description provided for @findAircraftCurrentFlightSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Live telemetry GPS while connected'**
  String get findAircraftCurrentFlightSubtitle;

  /// No description provided for @findAircraftManualInput.
  ///
  /// In en, this message translates to:
  /// **'Manual input'**
  String get findAircraftManualInput;

  /// No description provided for @findAircraftManualInputSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Enter WGS84 latitude/longitude (degrees)'**
  String get findAircraftManualInputSubtitle;

  /// No description provided for @findAircraft4gModuleSection.
  ///
  /// In en, this message translates to:
  /// **'4G module'**
  String get findAircraft4gModuleSection;

  /// No description provided for @findAircraftBindImei.
  ///
  /// In en, this message translates to:
  /// **'Bind IMEI'**
  String get findAircraftBindImei;

  /// No description provided for @findAircraftBoundModule.
  ///
  /// In en, this message translates to:
  /// **'Bound module'**
  String get findAircraftBoundModule;

  /// No description provided for @findAircraftManageBindings.
  ///
  /// In en, this message translates to:
  /// **'Manage bindings'**
  String get findAircraftManageBindings;

  /// No description provided for @findAircraftCoordsSection.
  ///
  /// In en, this message translates to:
  /// **'Coordinates'**
  String get findAircraftCoordsSection;

  /// No description provided for @findAircraftLatitudeWgs84.
  ///
  /// In en, this message translates to:
  /// **'Latitude (WGS84)'**
  String get findAircraftLatitudeWgs84;

  /// No description provided for @findAircraftLongitudeWgs84.
  ///
  /// In en, this message translates to:
  /// **'Longitude (WGS84)'**
  String get findAircraftLongitudeWgs84;

  /// No description provided for @findAircraftResolvedPosition.
  ///
  /// In en, this message translates to:
  /// **'Resolved position'**
  String get findAircraftResolvedPosition;

  /// No description provided for @findAircraftRefreshPosition.
  ///
  /// In en, this message translates to:
  /// **'Refresh position'**
  String get findAircraftRefreshPosition;

  /// No description provided for @findAircraftRefreshPositionTooltip.
  ///
  /// In en, this message translates to:
  /// **'Fetch latest position from selected source'**
  String get findAircraftRefreshPositionTooltip;

  /// No description provided for @findAircraftNoCoordsYet.
  ///
  /// In en, this message translates to:
  /// **'No coordinates yet. Refresh above, or tap Navigate to resolve automatically.'**
  String get findAircraftNoCoordsYet;

  /// No description provided for @findAircraftCopyCoords.
  ///
  /// In en, this message translates to:
  /// **'Copy'**
  String get findAircraftCopyCoords;

  /// No description provided for @findAircraftNavigate.
  ///
  /// In en, this message translates to:
  /// **'Navigate'**
  String get findAircraftNavigate;

  /// No description provided for @findAircraftLatitudeShort.
  ///
  /// In en, this message translates to:
  /// **'Latitude'**
  String get findAircraftLatitudeShort;

  /// No description provided for @findAircraftLongitudeShort.
  ///
  /// In en, this message translates to:
  /// **'Longitude'**
  String get findAircraftLongitudeShort;

  /// No description provided for @findAircraftUpdatedAt.
  ///
  /// In en, this message translates to:
  /// **'Updated'**
  String get findAircraftUpdatedAt;

  /// No description provided for @feedbackTitle.
  ///
  /// In en, this message translates to:
  /// **'Feedback'**
  String get feedbackTitle;

  /// No description provided for @feedbackSubmitTab.
  ///
  /// In en, this message translates to:
  /// **'Submit'**
  String get feedbackSubmitTab;

  /// No description provided for @feedbackMyTab.
  ///
  /// In en, this message translates to:
  /// **'My feedback'**
  String get feedbackMyTab;

  /// No description provided for @feedbackSignInToSubmit.
  ///
  /// In en, this message translates to:
  /// **'Sign in to submit feedback'**
  String get feedbackSignInToSubmit;

  /// No description provided for @feedbackCategory.
  ///
  /// In en, this message translates to:
  /// **'Category'**
  String get feedbackCategory;

  /// No description provided for @feedbackDescription.
  ///
  /// In en, this message translates to:
  /// **'Description'**
  String get feedbackDescription;

  /// No description provided for @feedbackDescriptionHint.
  ///
  /// In en, this message translates to:
  /// **'Describe the issue, steps to reproduce, and expected behavior…'**
  String get feedbackDescriptionHint;

  /// No description provided for @feedbackScreenshotsOptional.
  ///
  /// In en, this message translates to:
  /// **'Screenshots (optional, max 4)'**
  String get feedbackScreenshotsOptional;

  /// No description provided for @feedbackAddScreenshot.
  ///
  /// In en, this message translates to:
  /// **'Add screenshot'**
  String get feedbackAddScreenshot;

  /// No description provided for @feedbackSubmit.
  ///
  /// In en, this message translates to:
  /// **'Submit'**
  String get feedbackSubmit;

  /// No description provided for @feedbackSignInToView.
  ///
  /// In en, this message translates to:
  /// **'Sign in to view your feedback'**
  String get feedbackSignInToView;

  /// No description provided for @feedbackEmpty.
  ///
  /// In en, this message translates to:
  /// **'No feedback yet'**
  String get feedbackEmpty;

  /// No description provided for @feedbackMaxImages.
  ///
  /// In en, this message translates to:
  /// **'Max 4 images'**
  String get feedbackMaxImages;

  /// No description provided for @feedbackDescribeRequired.
  ///
  /// In en, this message translates to:
  /// **'Please describe the issue'**
  String get feedbackDescribeRequired;

  /// No description provided for @feedbackSubmitSuccess.
  ///
  /// In en, this message translates to:
  /// **'Submitted'**
  String get feedbackSubmitSuccess;

  /// No description provided for @feedbackSubmitFailed.
  ///
  /// In en, this message translates to:
  /// **'Submit failed'**
  String get feedbackSubmitFailed;

  /// No description provided for @feedbackCategorySoftwareBug.
  ///
  /// In en, this message translates to:
  /// **'Software bug'**
  String get feedbackCategorySoftwareBug;

  /// No description provided for @feedbackCategoryProductIssue.
  ///
  /// In en, this message translates to:
  /// **'Product issue'**
  String get feedbackCategoryProductIssue;

  /// No description provided for @feedbackCategoryServiceAttitude.
  ///
  /// In en, this message translates to:
  /// **'Service attitude'**
  String get feedbackCategoryServiceAttitude;

  /// No description provided for @feedbackCategoryOther.
  ///
  /// In en, this message translates to:
  /// **'Other'**
  String get feedbackCategoryOther;

  /// No description provided for @feedbackStatusOpen.
  ///
  /// In en, this message translates to:
  /// **'Open'**
  String get feedbackStatusOpen;

  /// No description provided for @feedbackStatusReplied.
  ///
  /// In en, this message translates to:
  /// **'Replied'**
  String get feedbackStatusReplied;

  /// No description provided for @feedbackStatusClosed.
  ///
  /// In en, this message translates to:
  /// **'Closed'**
  String get feedbackStatusClosed;

  /// No description provided for @feedbackDetailTitle.
  ///
  /// In en, this message translates to:
  /// **'Feedback detail'**
  String get feedbackDetailTitle;

  /// No description provided for @feedbackStaffLabel.
  ///
  /// In en, this message translates to:
  /// **'Support'**
  String get feedbackStaffLabel;

  /// No description provided for @feedbackSendFailed.
  ///
  /// In en, this message translates to:
  /// **'Send failed'**
  String get feedbackSendFailed;

  /// No description provided for @feedbackAddDetailsHint.
  ///
  /// In en, this message translates to:
  /// **'Add details…'**
  String get feedbackAddDetailsHint;

  /// No description provided for @forumCategoryGeneral.
  ///
  /// In en, this message translates to:
  /// **'General discussion'**
  String get forumCategoryGeneral;

  /// No description provided for @forumCategoryHardware.
  ///
  /// In en, this message translates to:
  /// **'Hardware & builds'**
  String get forumCategoryHardware;

  /// No description provided for @forumCategoryFirmware.
  ///
  /// In en, this message translates to:
  /// **'Firmware & tuning'**
  String get forumCategoryFirmware;

  /// No description provided for @forumCategoryHelp.
  ///
  /// In en, this message translates to:
  /// **'Help & feedback'**
  String get forumCategoryHelp;

  /// No description provided for @forumDeleteComment.
  ///
  /// In en, this message translates to:
  /// **'Delete comment'**
  String get forumDeleteComment;

  /// No description provided for @forumReply.
  ///
  /// In en, this message translates to:
  /// **'Reply'**
  String get forumReply;

  /// No description provided for @forumDefaultUser.
  ///
  /// In en, this message translates to:
  /// **'User'**
  String get forumDefaultUser;

  /// No description provided for @videoThermalRtspUrlHint.
  ///
  /// In en, this message translates to:
  /// **'Thermal RTSP URL (optional)'**
  String get videoThermalRtspUrlHint;

  /// No description provided for @videoThermalPipEnable.
  ///
  /// In en, this message translates to:
  /// **'Enable thermal picture-in-picture (PIP)'**
  String get videoThermalPipEnable;

  /// No description provided for @videoRtspAutoTelemetry.
  ///
  /// In en, this message translates to:
  /// **'Auto-connect UDP telemetry (Aggregate V4)'**
  String get videoRtspAutoTelemetry;

  /// No description provided for @videoRtspAutoTelemetryOffHint.
  ///
  /// In en, this message translates to:
  /// **'When off, RTSP shows video only and will not auto-connect UDP 8888 telemetry.'**
  String get videoRtspAutoTelemetryOffHint;

  /// No description provided for @videoThermalPip.
  ///
  /// In en, this message translates to:
  /// **'Thermal PIP'**
  String get videoThermalPip;

  /// No description provided for @videoSwapMainThermal.
  ///
  /// In en, this message translates to:
  /// **'Swap main/thermal'**
  String get videoSwapMainThermal;

  /// No description provided for @paramConfigCategoryServo.
  ///
  /// In en, this message translates to:
  /// **'Servo parameters'**
  String get paramConfigCategoryServo;

  /// No description provided for @paramConfigCategorySerial.
  ///
  /// In en, this message translates to:
  /// **'Serial port configuration'**
  String get paramConfigCategorySerial;

  /// No description provided for @paramConfigCategoryNavigation.
  ///
  /// In en, this message translates to:
  /// **'Navigation parameters'**
  String get paramConfigCategoryNavigation;

  /// No description provided for @paramConfigCategoryBattery.
  ///
  /// In en, this message translates to:
  /// **'Battery management'**
  String get paramConfigCategoryBattery;

  /// No description provided for @paramConfigCategoryRc.
  ///
  /// In en, this message translates to:
  /// **'Remote control'**
  String get paramConfigCategoryRc;

  /// No description provided for @paramConfigCategoryOther.
  ///
  /// In en, this message translates to:
  /// **'Other parameters'**
  String get paramConfigCategoryOther;

  /// No description provided for @hubAetDatalinkSubtitle.
  ///
  /// In en, this message translates to:
  /// **'ground USB: status, pairing, LoRa & peers'**
  String get hubAetDatalinkSubtitle;

  /// No description provided for @aetDatalinkTabTitle.
  ///
  /// In en, this message translates to:
  /// **'Feidan Datalink'**
  String get aetDatalinkTabTitle;

  /// No description provided for @aetDatalinkRequiresConnection.
  ///
  /// In en, this message translates to:
  /// **'Connect the ground datalink over USB (or WiFi) first.'**
  String get aetDatalinkRequiresConnection;

  /// No description provided for @aetDatalinkFooterBrand.
  ///
  /// In en, this message translates to:
  /// **'AET-DL数传'**
  String get aetDatalinkFooterBrand;

  /// No description provided for @aetDatalinkConnection.
  ///
  /// In en, this message translates to:
  /// **'Connection'**
  String get aetDatalinkConnection;

  /// No description provided for @aetDatalinkConnected.
  ///
  /// In en, this message translates to:
  /// **'Connected'**
  String get aetDatalinkConnected;

  /// No description provided for @aetDatalinkNotConnected.
  ///
  /// In en, this message translates to:
  /// **'Not connected'**
  String get aetDatalinkNotConnected;

  /// No description provided for @aetDatalinkWifiSsid.
  ///
  /// In en, this message translates to:
  /// **'WiFi'**
  String get aetDatalinkWifiSsid;

  /// No description provided for @aetDatalinkStatus.
  ///
  /// In en, this message translates to:
  /// **'Local status'**
  String get aetDatalinkStatus;

  /// No description provided for @aetDatalinkNoStatus.
  ///
  /// In en, this message translates to:
  /// **'No status yet. Tap refresh or check the link.'**
  String get aetDatalinkNoStatus;

  /// No description provided for @aetDatalinkFieldVersion.
  ///
  /// In en, this message translates to:
  /// **'Version'**
  String get aetDatalinkFieldVersion;

  /// No description provided for @aetDatalinkFieldLora.
  ///
  /// In en, this message translates to:
  /// **'LoRa profile'**
  String get aetDatalinkFieldLora;

  /// No description provided for @aetDatalinkFieldMode.
  ///
  /// In en, this message translates to:
  /// **'Mode'**
  String get aetDatalinkFieldMode;

  /// No description provided for @aetDatalinkFieldNid.
  ///
  /// In en, this message translates to:
  /// **'Network ID'**
  String get aetDatalinkFieldNid;

  /// No description provided for @aetDatalinkFieldFreq.
  ///
  /// In en, this message translates to:
  /// **'Frequency'**
  String get aetDatalinkFieldFreq;

  /// No description provided for @aetDatalinkFieldSlot.
  ///
  /// In en, this message translates to:
  /// **'Slot'**
  String get aetDatalinkFieldSlot;

  /// No description provided for @aetDatalinkFieldFrames.
  ///
  /// In en, this message translates to:
  /// **'Frame counters'**
  String get aetDatalinkFieldFrames;

  /// No description provided for @aetDatalinkFieldUsb.
  ///
  /// In en, this message translates to:
  /// **'USB'**
  String get aetDatalinkFieldUsb;

  /// No description provided for @aetDatalinkUsbDisconnected.
  ///
  /// In en, this message translates to:
  /// **'USB not connected'**
  String get aetDatalinkUsbDisconnected;

  /// No description provided for @aetDatalinkSlotActive.
  ///
  /// In en, this message translates to:
  /// **'Slot active'**
  String get aetDatalinkSlotActive;

  /// No description provided for @aetDatalinkSlotIdle.
  ///
  /// In en, this message translates to:
  /// **'Slot inactive'**
  String get aetDatalinkSlotIdle;

  /// No description provided for @aetDatalinkRoleLabel.
  ///
  /// In en, this message translates to:
  /// **'Role'**
  String get aetDatalinkRoleLabel;

  /// No description provided for @aetDatalinkFramesTxRx.
  ///
  /// In en, this message translates to:
  /// **'TX {tx} · RX {rx}'**
  String aetDatalinkFramesTxRx(String tx, String rx);

  /// No description provided for @aetDatalinkUsbStats.
  ///
  /// In en, this message translates to:
  /// **'OK {ok} B · dropped {drop}'**
  String aetDatalinkUsbStats(String ok, String drop);

  /// No description provided for @aetDatalinkFreqMhz.
  ///
  /// In en, this message translates to:
  /// **'{freq} MHz'**
  String aetDatalinkFreqMhz(String freq);

  /// No description provided for @aetDatalinkPairing.
  ///
  /// In en, this message translates to:
  /// **'Pairing'**
  String get aetDatalinkPairing;

  /// No description provided for @aetDatalinkPairingHint.
  ///
  /// In en, this message translates to:
  /// **'See the dial/pairing doc; for P2M send WORK after host pairing completes.'**
  String get aetDatalinkPairingHint;

  /// No description provided for @aetDatalinkPairStart.
  ///
  /// In en, this message translates to:
  /// **'Start pairing'**
  String get aetDatalinkPairStart;

  /// No description provided for @aetDatalinkClearNet.
  ///
  /// In en, this message translates to:
  /// **'Clear network'**
  String get aetDatalinkClearNet;

  /// No description provided for @aetDatalinkWork.
  ///
  /// In en, this message translates to:
  /// **'Finish mesh'**
  String get aetDatalinkWork;

  /// No description provided for @aetDatalinkLoraTitle.
  ///
  /// In en, this message translates to:
  /// **'RF profile'**
  String get aetDatalinkLoraTitle;

  /// No description provided for @aetDatalinkLoraFast.
  ///
  /// In en, this message translates to:
  /// **'FAST'**
  String get aetDatalinkLoraFast;

  /// No description provided for @aetDatalinkLoraBalanced.
  ///
  /// In en, this message translates to:
  /// **'BALANCED'**
  String get aetDatalinkLoraBalanced;

  /// No description provided for @aetDatalinkLoraLong.
  ///
  /// In en, this message translates to:
  /// **'LONG'**
  String get aetDatalinkLoraLong;

  /// No description provided for @aetDatalinkLoraLongWarning.
  ///
  /// In en, this message translates to:
  /// **'LONG extends range but throughput drops sharply; both ends must negotiate.'**
  String get aetDatalinkLoraLongWarning;

  /// No description provided for @aetDatalinkPeers.
  ///
  /// In en, this message translates to:
  /// **'Mesh peers'**
  String get aetDatalinkPeers;

  /// No description provided for @aetDatalinkPeersEmpty.
  ///
  /// In en, this message translates to:
  /// **'Tap refresh to fetch PEERS.'**
  String get aetDatalinkPeersEmpty;

  /// No description provided for @aetDatalinkRefreshPeers.
  ///
  /// In en, this message translates to:
  /// **'Refresh peers'**
  String get aetDatalinkRefreshPeers;

  /// No description provided for @aetDatalinkAdvanced.
  ///
  /// In en, this message translates to:
  /// **'Advanced'**
  String get aetDatalinkAdvanced;

  /// No description provided for @aetDatalinkMute.
  ///
  /// In en, this message translates to:
  /// **'MUTE'**
  String get aetDatalinkMute;

  /// No description provided for @aetDatalinkUnmute.
  ///
  /// In en, this message translates to:
  /// **'UNMUTE'**
  String get aetDatalinkUnmute;

  /// No description provided for @aetDatalinkPing.
  ///
  /// In en, this message translates to:
  /// **'PING'**
  String get aetDatalinkPing;

  /// No description provided for @aetDatalinkRefreshStatus.
  ///
  /// In en, this message translates to:
  /// **'Refresh status'**
  String get aetDatalinkRefreshStatus;

  /// No description provided for @aetDatalinkErrorTimeout.
  ///
  /// In en, this message translates to:
  /// **'Command timed out or send failed. Retry.'**
  String get aetDatalinkErrorTimeout;

  /// No description provided for @aetDatalinkMsgPairStarted.
  ///
  /// In en, this message translates to:
  /// **'Pairing started'**
  String get aetDatalinkMsgPairStarted;

  /// No description provided for @aetDatalinkMsgClrOk.
  ///
  /// In en, this message translates to:
  /// **'Network cleared'**
  String get aetDatalinkMsgClrOk;

  /// No description provided for @aetDatalinkMsgMuteOk.
  ///
  /// In en, this message translates to:
  /// **'Telemetry passthrough muted'**
  String get aetDatalinkMsgMuteOk;

  /// No description provided for @aetDatalinkMsgUnmuteOk.
  ///
  /// In en, this message translates to:
  /// **'Telemetry passthrough restored'**
  String get aetDatalinkMsgUnmuteOk;

  /// No description provided for @aetDatalinkMsgWorkIgnored.
  ///
  /// In en, this message translates to:
  /// **'Finish mesh not applicable in current mode'**
  String get aetDatalinkMsgWorkIgnored;

  /// No description provided for @aetDatalinkPeersKindP2p.
  ///
  /// In en, this message translates to:
  /// **'Point-to-point'**
  String get aetDatalinkPeersKindP2p;

  /// No description provided for @aetDatalinkPeersKindP2m.
  ///
  /// In en, this message translates to:
  /// **'One-to-many'**
  String get aetDatalinkPeersKindP2m;

  /// No description provided for @aetDatalinkPeersKindNone.
  ///
  /// In en, this message translates to:
  /// **'Not meshed'**
  String get aetDatalinkPeersKindNone;

  /// No description provided for @aetDatalinkLoraSwitchFailed.
  ///
  /// In en, this message translates to:
  /// **'LoRa profile switch failed: {detail}'**
  String aetDatalinkLoraSwitchFailed(String detail);

  /// No description provided for @inavLoggingErrorWebUnsupported.
  ///
  /// In en, this message translates to:
  /// **'Saving a log file is not supported on the web build'**
  String get inavLoggingErrorWebUnsupported;

  /// No description provided for @inavLoggingErrorWriteFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to write the log file, check the path and permissions'**
  String get inavLoggingErrorWriteFailed;

  /// No description provided for @inavSearchPlaceholder.
  ///
  /// In en, this message translates to:
  /// **'Search settings...'**
  String get inavSearchPlaceholder;

  /// No description provided for @inavSearchTypeHint.
  ///
  /// In en, this message translates to:
  /// **'Type at least 3 characters to search pages and settings'**
  String get inavSearchTypeHint;

  /// No description provided for @inavSearchResultsEmpty.
  ///
  /// In en, this message translates to:
  /// **'No matching page or setting'**
  String get inavSearchResultsEmpty;

  /// No description provided for @inavTabLanding.
  ///
  /// In en, this message translates to:
  /// **'Welcome'**
  String get inavTabLanding;

  /// No description provided for @inavTabOptions.
  ///
  /// In en, this message translates to:
  /// **'Options'**
  String get inavTabOptions;

  /// No description provided for @inavTabSitl.
  ///
  /// In en, this message translates to:
  /// **'SITL'**
  String get inavTabSitl;

  /// No description provided for @inavTabJavaScriptProgramming.
  ///
  /// In en, this message translates to:
  /// **'JS Programming'**
  String get inavTabJavaScriptProgramming;

  /// No description provided for @inavTabFirmwareFlasher.
  ///
  /// In en, this message translates to:
  /// **'Firmware Flasher'**
  String get inavTabFirmwareFlasher;

  /// No description provided for @inavGpsMessageRate.
  ///
  /// In en, this message translates to:
  /// **'Update time'**
  String get inavGpsMessageRate;

  /// No description provided for @inavGpsTotalMessages.
  ///
  /// In en, this message translates to:
  /// **'Total messages'**
  String get inavGpsTotalMessages;

  /// No description provided for @inavGpsErrors.
  ///
  /// In en, this message translates to:
  /// **'Errors'**
  String get inavGpsErrors;

  /// No description provided for @inavGpsTimeouts.
  ///
  /// In en, this message translates to:
  /// **'Timeouts'**
  String get inavGpsTimeouts;

  /// No description provided for @inavRcSerialRxHelp.
  ///
  /// In en, this message translates to:
  /// **'Serial receiver: configure the corresponding port on the Ports tab before use.'**
  String get inavRcSerialRxHelp;

  /// No description provided for @inavSticksWarning1.
  ///
  /// In en, this message translates to:
  /// **'These sticks allow INAV to be armed and tested without a transmitter or receiver being present. However, this feature is not intended for flight and propellers must not be attached.'**
  String get inavSticksWarning1;

  /// No description provided for @inavSticksWarning2.
  ///
  /// In en, this message translates to:
  /// **'This feature does not guarantee reliable control of your craft. Serious injury is likely to result if propellers are left on.'**
  String get inavSticksWarning2;

  /// No description provided for @inavSticksEnable.
  ///
  /// In en, this message translates to:
  /// **'Enable controls'**
  String get inavSticksEnable;

  /// No description provided for @inavSticksActive.
  ///
  /// In en, this message translates to:
  /// **'Controls enabled — propellers must be off'**
  String get inavSticksActive;

  /// No description provided for @inavSticksLinkLost.
  ///
  /// In en, this message translates to:
  /// **'MSP link lost, controls disabled.'**
  String get inavSticksLinkLost;

  /// No description provided for @inavAlways.
  ///
  /// In en, this message translates to:
  /// **'Always'**
  String get inavAlways;

  /// No description provided for @inavNoServoConfigured.
  ///
  /// In en, this message translates to:
  /// **'No servo is configured by the mixer rules yet. Add a servo mix rule first, then its output can be tuned here.'**
  String get inavNoServoConfigured;

  /// No description provided for @inavLogicConditionLabel.
  ///
  /// In en, this message translates to:
  /// **'Logic Condition {n}'**
  String inavLogicConditionLabel(int n);

  /// No description provided for @inavRcSmoothingFactor.
  ///
  /// In en, this message translates to:
  /// **'Automatic smoothing factor'**
  String get inavRcSmoothingFactor;

  /// No description provided for @inavCfgVtxNoBand.
  ///
  /// In en, this message translates to:
  /// **'None'**
  String get inavCfgVtxNoBand;

  /// No description provided for @inavCfgVtxNoBandHelp.
  ///
  /// In en, this message translates to:
  /// **'The VTX frequency was set manually. Selecting a band will override the currently configured frequency.'**
  String get inavCfgVtxNoBandHelp;

  /// No description provided for @inavCfgVtxLowPower0.
  ///
  /// In en, this message translates to:
  /// **'Disabled'**
  String get inavCfgVtxLowPower0;

  /// No description provided for @inavCfgVtxLowPower1.
  ///
  /// In en, this message translates to:
  /// **'Always'**
  String get inavCfgVtxLowPower1;

  /// No description provided for @inavCfgVtxLowPower2.
  ///
  /// In en, this message translates to:
  /// **'Until first arm'**
  String get inavCfgVtxLowPower2;

  /// No description provided for @inavLogicOperandA.
  ///
  /// In en, this message translates to:
  /// **'Operand A'**
  String get inavLogicOperandA;

  /// No description provided for @inavLogicOperandB.
  ///
  /// In en, this message translates to:
  /// **'Operand B'**
  String get inavLogicOperandB;

  /// No description provided for @inavLogicStatus.
  ///
  /// In en, this message translates to:
  /// **'Status'**
  String get inavLogicStatus;

  /// No description provided for @inavProgPidEnabled.
  ///
  /// In en, this message translates to:
  /// **'Enabled'**
  String get inavProgPidEnabled;

  /// No description provided for @inavProgPidMeasurement.
  ///
  /// In en, this message translates to:
  /// **'Measurement'**
  String get inavProgPidMeasurement;

  /// No description provided for @inavProgGainP.
  ///
  /// In en, this message translates to:
  /// **'P-gain'**
  String get inavProgGainP;

  /// No description provided for @inavProgGainI.
  ///
  /// In en, this message translates to:
  /// **'I-gain'**
  String get inavProgGainI;

  /// No description provided for @inavProgGainD.
  ///
  /// In en, this message translates to:
  /// **'D-gain'**
  String get inavProgGainD;

  /// No description provided for @inavProgGainFF.
  ///
  /// In en, this message translates to:
  /// **'FF-gain'**
  String get inavProgGainFF;

  /// No description provided for @inavSetupPwmDisabled.
  ///
  /// In en, this message translates to:
  /// **'PWM output is disabled. Motors and servos cannot work; enable PWM output on the Outputs tab.'**
  String get inavSetupPwmDisabled;

  /// No description provided for @inavSetupMixerNotConfigured.
  ///
  /// In en, this message translates to:
  /// **'Mixer is not configured. Set it up on the Mixer tab.'**
  String get inavSetupMixerNotConfigured;

  /// No description provided for @inavSetupResetZaxis.
  ///
  /// In en, this message translates to:
  /// **'Reset Z axis, offset: {value} deg'**
  String inavSetupResetZaxis(String value);
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['en', 'zh'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when language+country codes are specified.
  switch (locale.languageCode) {
    case 'zh':
      {
        switch (locale.countryCode) {
          case 'TW':
            return AppLocalizationsZhTw();
        }
        break;
      }
  }

  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return AppLocalizationsEn();
    case 'zh':
      return AppLocalizationsZh();
  }

  throw FlutterError(
      'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
      'an issue with the localizations generation tool. Please file an issue '
      'on GitHub with a reproducible sample app and the gen-l10n configuration '
      'that was used.');
}
