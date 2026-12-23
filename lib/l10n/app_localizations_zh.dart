// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Chinese (`zh`).
class AppLocalizationsZh extends AppLocalizations {
  AppLocalizationsZh([String locale = 'zh']) : super(locale);

  @override
  String get appName => 'AGC GCS';

  @override
  String get navHome => '首页';

  @override
  String get navTelemetry => '遥测';

  @override
  String get navTutorial => '教程';

  @override
  String get navTools => '工具';

  @override
  String get startFlight => '开始飞行';

  @override
  String get startFlightSubtitle => '准备就绪，执行你的任务';

  @override
  String get goAction => 'GO';

  @override
  String get videoTransmission => '视频图传';

  @override
  String get dataAnalysis => '数据分析';

  @override
  String get connectDeviceFirst => '请先连接设备';

  @override
  String get returnToHub => '返回枢纽';

  @override
  String get points => '积分';

  @override
  String get login => '登录 / 账号';

  @override
  String get loginToUseCloudFeatures => '登录后可使用云端配置与积分';

  @override
  String get firmwareVersion => '固件版本';

  @override
  String get armStatus => '解锁状态';

  @override
  String get battery => '电池';

  @override
  String get hubConnectSubtitle => '连接飞控与设备';

  @override
  String get hubFlightControlSubtitle => '参数配置与调试';

  @override
  String get hubMissionSubtitle => '航点任务与航线';

  @override
  String get hubVideoSubtitle => '实时视频与图传';

  @override
  String get hubDataSubtitle => '日志分析与回放';

  @override
  String get hubSystemSubtitle => '通用设置与工具';

  @override
  String get settings => '设置';

  @override
  String get systemSettings => '系统设置';

  @override
  String get connectionSettings => '连接设置';

  @override
  String get flightControlSettings => '飞控设置';

  @override
  String get parameterSettings => '参数设置';

  @override
  String get language => '语言';

  @override
  String get languageSettings => '语言设置';

  @override
  String get darkMode => '深色模式';

  @override
  String get switchAppTheme => '切换应用主题';

  @override
  String get followSystem => '跟随系统';

  @override
  String get lightTheme => '白色主题';

  @override
  String get darkTheme => '黑色主题';

  @override
  String get glassStrength => '毛玻璃强度';

  @override
  String get glassStrengthDescription => '调整黑色主题下卡片/面板的透明度与磨砂程度，避免出现实心黑块。';

  @override
  String get lowPerformanceMode => '低性能模式';

  @override
  String get lowPerformanceModeDescription =>
      '降低 GPU 与内存占用：纯色面板（无磨砂）、减少地图瓦片缓存、关闭天地图注记层、简化航迹与任务航线绘制。';

  @override
  String get restoreDefault => '恢复默认';

  @override
  String get generalSettings => '通用设置';

  @override
  String get storageSettings => '存储设置';

  @override
  String get about => '关于';

  @override
  String get versionInfo => '版本信息';

  @override
  String get userAgreement => '用户协议';

  @override
  String get privacyPolicy => '隐私政策';

  @override
  String get notificationSettings => '通知设置';

  @override
  String get manageNotificationPermissions => '管理通知权限';

  @override
  String get mapCacheManagement => '地图缓存管理';

  @override
  String get viewAndClearMapCache => '查看和清理地图缓存';

  @override
  String get offlineMapDownload => '离线地图预下载';

  @override
  String get startOfflineMapDownload => '开始下载离线地图';

  @override
  String get zoomRange => '缩放范围';

  @override
  String get pleaseSelectDownloadArea => '请先选择要下载的区域';

  @override
  String get pleaseSelectDownloadAreaHint => '点击地图添加顶点（至少3个点），形成蓝色区域后再开始下载。';

  @override
  String get offlineMapCacheAutoEnabled => '已自动开启离线地图缓存（离线地图需要缓存读取）';

  @override
  String get offlineMapDownloading => '正在下载离线地图…';

  @override
  String offlineMapProgress(
      Object completed, Object total, Object skipped, Object failed) {
    return '进度：$completed/$total（跳过 $skipped，失败 $failed）';
  }

  @override
  String get offlineMapDownloadCompleted => '离线地图下载完成';

  @override
  String get offlineMapDownloadCancelled => '离线地图下载已取消';

  @override
  String get offlineMapDownloadFailed => '离线地图下载失败';

  @override
  String get offlineMapEstimateTitle => '预估信息';

  @override
  String offlineMapEstimateTiles(Object tiles) {
    return '瓦片数量（不含图层）：$tiles';
  }

  @override
  String offlineMapEstimateRequests(Object requests, Object layers) {
    return '总请求数：$requests（图层数：$layers）';
  }

  @override
  String offlineMapEstimateSize(Object size) {
    return '估算大小：$size';
  }

  @override
  String get offlineMapEstimateUnavailable => '无法估算（请先选择区域）';

  @override
  String offlineMapTooLarge(Object requests, Object size) {
    return '离线包过大：预计 $requests 个请求，约 $size。请缩小区域或缩放范围。';
  }

  @override
  String get offlineMapTooLargeHint => '估算结果过大，建议缩小区域或降低缩放范围。';

  @override
  String get offlineMapSelectArea => '绘制区域';

  @override
  String get offlineMapBrowseMode => '浏览地图';

  @override
  String get offlineMapUndoLastPoint => '撤销上一个点';

  @override
  String get offlineMapLocateCurrentPosition => '定位到当前位置';

  @override
  String get offlineMapLocationServiceDisabled => '定位服务未启用';

  @override
  String get offlineMapLocationPermissionDenied => '定位权限被拒绝';

  @override
  String get offlineMapLocationPermissionDeniedForever => '定位权限被永久拒绝，请到系统设置中开启';

  @override
  String get offlineMapLocationFailed => '定位失败';

  @override
  String get offlineMapLocationFallbackToDefault =>
      '没有定位权限（或定位不可用），已定位到默认位置（阳澄湖）';

  @override
  String get offlineMapDownloadedRegions => '已下载区域';

  @override
  String get offlineMapNoDownloadedRegions => '暂无已下载区域（下载完成后会自动保存记录）';

  @override
  String get offlineMapRegionTime => '时间';

  @override
  String get offlineMapRegionRequests => '请求数';

  @override
  String get offlineMapDeleteRegionRecordHint => '删除此区域记录（不删除瓦片）';

  @override
  String get offlineMapDeleteRegionRecordNote =>
      '提示：删除只移除记录，不会清除瓦片。如需清理瓦片请到“地图缓存管理”。';

  @override
  String get offlineMapImportPackage => '导入离线地图包';

  @override
  String get offlineMapExportPackage => '导出地图包';

  @override
  String get offlineMapImportFromFile => '从文件导入';

  @override
  String get offlineMapPackageImporting => '正在导入离线地图包…';

  @override
  String get offlineMapPackageExporting => '正在导出离线地图包…';

  @override
  String get offlineMapPackageImportCompleted => '离线地图包导入完成';

  @override
  String get offlineMapPackageExportCompleted => '离线地图包导出完成';

  @override
  String get offlineMapPackageImportFailed => '离线地图包导入失败';

  @override
  String get offlineMapPackageExportFailed => '离线地图包导出失败';

  @override
  String get offlineMapPackageInvalid => '无效的离线地图包（缺少或损坏 manifest.json）';

  @override
  String get offlineMapPackageNoTiles => '该区域没有可导出的离线瓦片';

  @override
  String get offlineMapPackageConfirmImport => '确认导入';

  @override
  String get offlineMapPackageInfo => '地图包信息';

  @override
  String offlineMapPackageSource(String source) {
    return '图源：$source';
  }

  @override
  String offlineMapPackageZoom(int min, int max) {
    return '缩放：z$min-$max';
  }

  @override
  String offlineMapPackageTiles(int count) {
    return '瓦片数：$count';
  }

  @override
  String offlineMapPackageSize(String size) {
    return '大小：$size';
  }

  @override
  String get offlineMapPackageSkipExisting => '跳过已存在的瓦片';

  @override
  String get offlineMapPackageOverwriteExisting => '覆盖已存在的瓦片';

  @override
  String get offlineMapPackageTileCountMismatch => '导入完成，但实际瓦片数与包内记录不一致';

  @override
  String get offlineMapPackageImportHint =>
      '支持 .agcmap.zip 或 .zip 格式，导入后可在离线模式下使用';

  @override
  String get offlineMapPackageSelectFile => '选择地图包文件';

  @override
  String get offlineMapPackageSaveFile => '保存地图包';

  @override
  String get offlineMapPackageExportContent => '导出内容';

  @override
  String get offlineMapPackageExportCombined => '预下载 + 缓存';

  @override
  String get offlineMapPackageExportCombinedHint =>
      '合并已预下载瓦片和有效浏览缓存，重复瓦片优先使用预下载。';

  @override
  String get offlineMapPackageExportPrefetch => '仅预下载';

  @override
  String get offlineMapPackageExportPrefetchHint => '只导出离线地图下载中预下载的瓦片。';

  @override
  String get offlineMapPackageExportCache => '仅浏览缓存';

  @override
  String get offlineMapPackageExportCacheHint => '只导出浏览地图时产生且仍有效的缓存瓦片。';

  @override
  String get redownload => '重新下载';

  @override
  String get downloadSettings => '下载设置';

  @override
  String get manageDownloadOptions => '管理下载选项';

  @override
  String get connection => '连接';

  @override
  String get notConnected => '未连接';

  @override
  String get connected => '已连接';

  @override
  String get connectedDevices => '已连接设备';

  @override
  String get noConnectedDevices => '暂无已连接设备';

  @override
  String get personalization => '个性化';

  @override
  String get mapSettings => '地图设置';

  @override
  String get vectorMap => '矢量图';

  @override
  String get telemetrySettings => '遥测设置';

  @override
  String get loadTelemetrySettingsFailed => '加载遥测设置失败';

  @override
  String get relativeToAir => '相对于空气的速度';

  @override
  String get interfaceSettings => '界面设置';

  @override
  String get interfaceMainPanelLayout => '主面板布局';

  @override
  String get interfaceMainPanelLayoutHint => '姿态仪与底部状态栏作为一个整体绑定，可在主面板内拖动调整位置。';

  @override
  String get interfaceBottomAreaSize => '底部区域大小';

  @override
  String get interfaceAttitudeIndicatorStyle => '姿态仪样式';

  @override
  String get interfaceAttitudeStyleDefault => '默认样式';

  @override
  String get interfaceAttitudeStyleMp => 'MP 样式';

  @override
  String get interfaceAttitudeStyleHud => 'HUD 样式';

  @override
  String get interfaceScreenOrientation => '屏幕方向';

  @override
  String get interfaceScreenOrientationHint => '设置全局方向策略：自动旋转 / 仅竖屏 / 仅横屏';

  @override
  String get orientationAutoRotate => '自动旋转';

  @override
  String get orientationPortraitOnly => '仅竖屏';

  @override
  String get orientationLandscapeOnly => '仅横屏';

  @override
  String get orientationSwitchedToAutoRotate => '已切换为自动旋转';

  @override
  String get orientationSwitchedToPortraitOnly => '已切换为仅竖屏';

  @override
  String get orientationSwitchedToLandscapeOnly => '已切换为仅横屏';

  @override
  String get voiceSettings => '语音播报设置';

  @override
  String get voiceControl => '语音控制';

  @override
  String get voiceControlShortSubtitle => '语音识别指令与状态；下发飞控指令需已连接。开启本功能无需先连接飞控。';

  @override
  String get voiceWakePrefixLabel => '唤醒前缀（可选）';

  @override
  String get voiceWakePrefixHint => '例如：飞蛋飞蛋';

  @override
  String get voiceAllowModeSwitch => '允许语音切换飞行模式';

  @override
  String get voiceGuidedRequiresArmed => '指点/高度/环绕需已解锁';

  @override
  String get voiceAllowArmTakeoffLand => '允许语音确认解锁/上锁/起飞/降落';

  @override
  String get voiceAllowArmTakeoffLandHint =>
      '默认关闭。开启后需说「确认解锁」「确认起飞」等句式；极易误触，请在开阔安全环境使用并自担风险。';

  @override
  String get voiceMaxGuidedDistance => '语音引导最大距离（米）';

  @override
  String get voiceControlEnabled => '启用语音控制';

  @override
  String get voiceMicPermissionRequired => '使用语音控制需要麦克风权限，请在系统设置中允许。';

  @override
  String get voiceOpenPermissionSettings => '打开应用设置';

  @override
  String get voiceSpeechRecognitionPermissionRequired =>
      '需要系统「语音识别」权限（与麦克风不同），请在设置中允许 AGC。';

  @override
  String get voiceSpeechUnavailableShort => '本机无法进行语音识别，请检查系统语音服务或相关组件。';

  @override
  String get voiceRecognizerUnavailableAutoDisabled => '本设备不支持语音识别，已自动关闭语音控制。';

  @override
  String get voiceAutoListeningStatus => '自动监听：可直接说出指令';

  @override
  String get voiceControlPhraseHints =>
      '可说：返航/回家/RTH、暂停或停止任务、恢复航线、环绕/转圈/绕飞；模式词含漂移、刹车、自动调参、无 GPS 引导、固定翼训练/热气流、Q 垂稳/悬停/盘旋等；相对高度增减、「飞到/保持在…米」定相对起飞点高度；方位加距离（如正东五十米、前方一百米）；机头朝向（如机头朝北、航向九十度）。可问航向、离家多远、电量、模式、高度、速度、GPS、解锁、链路与状态摘要。「确认解锁/上锁/起飞/降落」仅在上项开关开启后有效。若设置了唤醒前缀，可先只说唤醒语，出现聆听动画后再说指令（也可一句连说）。';

  @override
  String get voiceVoiceControlDisabledHint => '请先打开「启用语音控制」以开始监听。';

  @override
  String get voiceVoiceControlRecognitionStillBackground =>
      '已关闭语音执行，识别仍可能在后台继续。';

  @override
  String get voiceSettingsMenuSubtitle => '飞行状态与告警等的语音播报（TTS），不是对着麦克风下发声控指令。';

  @override
  String get voiceControlMenuSubtitle => '麦克风语音识别飞控指令与问答；与上一项「语音播报设置」里的播报不同。';

  @override
  String voiceWakePrefixMismatch(String prefix) {
    return '需先以唤醒前缀「$prefix」开头（可在语音控制中修改）。';
  }

  @override
  String get voiceWakeListeningHint => '已唤醒，请说出指令';

  @override
  String get voiceSttPreferOnDevice => '优先设备端语音识别';

  @override
  String get voiceSttPreferOnDeviceHint => '弱网时可尝试；本机不支持时会退回在线识别。';

  @override
  String get voiceSttDictationMode => '听写模式（长句）';

  @override
  String get voiceSttDictationModeHint => '适合较长口令；若识别变差可关闭改回搜索模式。';

  @override
  String get voiceUnknownCommandSnack => '未识别的语音指令';

  @override
  String get voiceQueryBatteryLabel => '电量';

  @override
  String get voiceQueryFlightModeLabel => '飞行模式';

  @override
  String get voiceQueryAltitudeLabel => '高度';

  @override
  String get voiceQuerySpeedLabel => '速度';

  @override
  String get voiceQueryGpsLabel => 'GPS';

  @override
  String get voiceQueryArmedLabel => '解锁状态';

  @override
  String get voiceQueryLinkLabel => '链路';

  @override
  String get voiceQuerySummaryLabel => '状态摘要';

  @override
  String get voiceQueryOrbitLabel => '环绕';

  @override
  String get voiceQueryPauseMissionLabel => '暂停任务';

  @override
  String get voiceQueryResumeMissionLabel => '继续任务';

  @override
  String get voiceQueryHomeRefreshLabel => '刷新返航点';

  @override
  String get voiceQueryHeadingLabel => '航向';

  @override
  String get voiceQueryDistanceHomeLabel => '离家距离';

  @override
  String get voiceParsedAbsoluteAlt => '相对起飞点高度';

  @override
  String get voiceParsedYawHeading => '机头朝向';

  @override
  String get voiceParsedArm => '确认解锁';

  @override
  String get voiceParsedDisarm => '确认上锁';

  @override
  String get voiceParsedTakeoff => '确认起飞';

  @override
  String get voiceParsedLand => '确认降落';

  @override
  String get voiceDirNorthShort => '北';

  @override
  String get voiceDirEastShort => '东';

  @override
  String get voiceDirSouthShort => '南';

  @override
  String get voiceDirWestShort => '西';

  @override
  String get logFile => '日志文件';

  @override
  String get notCreated => '未创建';

  @override
  String get mainMenu => '主菜单';

  @override
  String get missionPlanning => '任务规划';

  @override
  String get flightData => '飞行数据';

  @override
  String get moreData => '更多数据';

  @override
  String get moreDataSpeedMotion => '速度与运动';

  @override
  String get moreDataAttitude => '姿态';

  @override
  String get moreDataBatteryPower => '电池与电源';

  @override
  String get moreDataLinkRc => '链路/遥控';

  @override
  String get moreDataSystemInfo => '系统信息';

  @override
  String get moreDataMissionNav => '任务/导航';

  @override
  String get moreDataSensors => '传感器';

  @override
  String get moreDataCourseOverGround => '对地航向';

  @override
  String get moreDataLocalX => '本地X (NED)';

  @override
  String get moreDataLocalY => '本地Y (NED)';

  @override
  String get moreDataLocalZ => '本地Z (NED)';

  @override
  String get moreDataVerticalAccuracy => '垂直精度';

  @override
  String get moreDataGps2Fix => 'GPS2定位';

  @override
  String get moreDataGps2Satellites => 'GPS2卫星';

  @override
  String get moreDataRtkGps1 => 'RTK GPS1';

  @override
  String get moreDataRtkGps2 => 'RTK GPS2';

  @override
  String get moreDataRtkSatellites => 'RTK卫星';

  @override
  String get moreDataRtkHealth => 'RTK健康';

  @override
  String get moreDataRtkAccuracy => 'RTK精度';

  @override
  String get moreDataAirSpeed => '空速';

  @override
  String get moreDataVx => 'Vx';

  @override
  String get moreDataVy => 'Vy';

  @override
  String get moreDataVz => 'Vz';

  @override
  String get moreDataLocalVx => '本地Vx';

  @override
  String get moreDataLocalVy => '本地Vy';

  @override
  String get moreDataLocalVz => '本地Vz';

  @override
  String get moreDataRollSpeed => '横滚角速度';

  @override
  String get moreDataPitchSpeed => '俯仰角速度';

  @override
  String get moreDataYawSpeed => '偏航角速度';

  @override
  String get moreDataCurrent => '电流';

  @override
  String get moreDataBatteryRemaining => '剩余电量';

  @override
  String get moreDataCpuLoad => 'CPU负载';

  @override
  String get moreDataVcc => 'Vcc电压';

  @override
  String get moreDataServoVoltage => '舵机电压';

  @override
  String get moreDataLinkQualityGcs => 'GCS链路质量';

  @override
  String get moreDataRcChannels => 'RC通道数';

  @override
  String get moreDataCrsfUplinkRssi => '上行RSSI';

  @override
  String get moreDataCrsfDownlinkRssi => '下行RSSI';

  @override
  String get moreDataCrsfUplinkSnr => '上行SNR';

  @override
  String get moreDataCrsfDownlinkSnr => '下行SNR';

  @override
  String get moreDataCrsfRfMode => 'RF模式';

  @override
  String get moreDataCrsfTxPower => '发射功率';

  @override
  String get moreDataPrearm => '预检';

  @override
  String get moreDataPrearmOk => '通过';

  @override
  String get moreDataPrearmFail => '未通过';

  @override
  String get moreDataCustomMode => '自定义模式';

  @override
  String get moreDataSystemId => '系统ID';

  @override
  String get moreDataComponentId => '组件ID';

  @override
  String get moreDataMavType => '机型类型';

  @override
  String get moreDataAutopilot => '自动驾驶仪';

  @override
  String get moreDataFcModel => '飞控型号';

  @override
  String get moreDataBootTime => '启动时长';

  @override
  String get moreDataLastUpdate => '最后更新';

  @override
  String get moreDataMissionCount => '任务总数';

  @override
  String get moreDataMissionCurrent => '当前序号';

  @override
  String get moreDataNavWpDist => '航点距离';

  @override
  String get moreDataNavAltError => '高度误差';

  @override
  String get moreDataNavAspdError => '空速误差';

  @override
  String get moreDataNavXtrackError => '横向误差';

  @override
  String get moreDataNavBearing => '导航方位';

  @override
  String get moreDataImuAccel => '加速度';

  @override
  String get moreDataImuGyro => '陀螺仪';

  @override
  String get moreDataImuMag => '磁力计';

  @override
  String get moreDataDistanceSensor => '测距';

  @override
  String get moreDataDistanceSensorType => '测距类型';

  @override
  String get moreDataNotAvailable => '--';

  @override
  String moreDataSecondsAgo(int seconds) {
    return '$seconds秒前';
  }

  @override
  String moreDataMinutesAgo(int minutes) {
    return '$minutes分钟前';
  }

  @override
  String moreDataBootDuration(int hours, int minutes, int seconds) {
    return '$hours时$minutes分$seconds秒';
  }

  @override
  String get locate => '定位';

  @override
  String get useManualCoordinates => '使用手动坐标';

  @override
  String get noValidCoordinates => '暂无有效坐标数据';

  @override
  String get invalidCoordinates => '坐标无效';

  @override
  String get openMapFailed => '打开地图失败';

  @override
  String get waypointList => '航点列表';

  @override
  String get flightControllerManual => '飞控说明书';

  @override
  String get viewDetailedDocumentation => '查看详细文档';

  @override
  String get videoSettings => '视频设置';

  @override
  String get simplifiedChinese => '简体中文';

  @override
  String get english => '英文';

  @override
  String get traditionalChinese => '繁体中文';

  @override
  String get selectLanguage => '选择语言';

  @override
  String get currentLanguage => '当前语言';

  @override
  String get cancel => '取消';

  @override
  String get confirm => '确定';

  @override
  String get friendlyReminderTitle => '温馨提示';

  @override
  String get flightComplianceReminderMessage =>
      '请遵守飞行相关法规，合法合规开展飞行活动；飞行前务必向 UOM 及相关部门完成报备，严禁超高飞行，切实保障自身及他人人身安全。\n\n安全责任声明：\n1. 本 App 是飞行辅助工具，不能替代飞手的判断与操作，飞行的全部安全责任由飞手承担。\n2. 起飞前请确认飞行器状态、电量、桨叶、GPS 与返航点设置正常，并确认所在空域允许飞行。\n3. 参数写入、固件升级与舵机投放存在风险，可能导致飞行器失控或坠毁，请在空旷安全环境下谨慎操作。\n4. 请勿在人群上方、机场净空区、禁飞区或视距外飞行。\n\n点击“确认”表示您已理解并接受上述风险。';

  @override
  String get flightComplianceConfirm => '确认';

  @override
  String get ok => '确定';

  @override
  String get save => '保存';

  @override
  String get load => '加载';

  @override
  String get reset => '重置';

  @override
  String get enable => '启用';

  @override
  String get enabled => '已启用';

  @override
  String get disable => '禁用';

  @override
  String get disabled => 'Disabled';

  @override
  String get aiLocked => '未解锁';

  @override
  String get normal => '正常';

  @override
  String get reversed => '反向';

  @override
  String get connect => '连接';

  @override
  String get disconnect => '断开';

  @override
  String get add => '添加';

  @override
  String get edit => '编辑';

  @override
  String get delete => '删除';

  @override
  String get clear => '清除';

  @override
  String get upload => '上传';

  @override
  String get download => '下载';

  @override
  String get calibration => '校准';

  @override
  String get parameters => '参数';

  @override
  String get mode => '模式';

  @override
  String get firmware => '固件';

  @override
  String get update => '更新';

  @override
  String get firmwareUpdate => '固件升级';

  @override
  String get flightMode => '飞行模式';

  @override
  String get flightStatus => '飞行状态';

  @override
  String get armedStatus => '解锁/锁定状态';

  @override
  String get flightModeSettings => '飞行模式设置';

  @override
  String get waypoint => '航点';

  @override
  String get takeoff => '起飞';

  @override
  String get land => '降落';

  @override
  String get returnToLaunch => '返航';

  @override
  String get loiter => '盘旋';

  @override
  String get infiniteLoiter => '无限盘旋';

  @override
  String get unknown => '未知';

  @override
  String get complete => '完成';

  @override
  String get draw => '绘制';

  @override
  String get area => '区域';

  @override
  String get uploading => '上传中...';

  @override
  String get downloading => '下载';

  @override
  String get home => 'HOME';

  @override
  String get altitude => '海拔高度';

  @override
  String get coordinates => '坐标';

  @override
  String get finish => '完成';

  @override
  String get setAndReboot => '设置并重启';

  @override
  String get confirmSetting => '确认设置';

  @override
  String get retry => '重试';

  @override
  String get appInitializationFailed => '应用初始化失败';

  @override
  String get errorMessage => '错误信息';

  @override
  String get enableVoiceBroadcast => '启动语音播报';

  @override
  String get alarmSettings => '报警设置';

  @override
  String get broadcastSettings => '播报设置';

  @override
  String get speedAlarm => '速度报警';

  @override
  String get voltageAlarm => '电压报警';

  @override
  String get altitudeAlarm => '高度报警';

  @override
  String get flightModeBroadcast => '飞行模式播报';

  @override
  String get unlockStatusBroadcast => '解锁状态播报';

  @override
  String get testVoiceBroadcast => '测试语音播报';

  @override
  String get telemetryBroadcastInterval => '遥测播报间隔';

  @override
  String get telemetryBroadcastIntervalDescription => '设置遥测状态播报的时间间隔（秒）';

  @override
  String get kmh => 'km/h';

  @override
  String get voltage => '电压';

  @override
  String get selectFlightMode => '选择飞行模式';

  @override
  String get refreshParameters => '刷新参数';

  @override
  String get dtuFcAllParamsHint =>
      '4G 数传：建议在各设置子页查看/修改参数；仅在必要时使用下方「刷新参数」进行全量下载。';

  @override
  String get noParametersAvailableClickRefresh => '暂无参数数据\n请点击“刷新参数”按钮加载';

  @override
  String get importParameters => '导入参数';

  @override
  String get exportParameters => '导出参数';

  @override
  String get uploadParamConfig => '分享配置';

  @override
  String get downloadParamConfig => '下载网络配置';

  @override
  String get paramConfigUploader => '上传者';

  @override
  String get paramConfigAircraftModel => '机型/机架';

  @override
  String get paramConfigCategory => '分类';

  @override
  String get paramConfigWingspan => '翼展';

  @override
  String get paramConfigSize => '尺寸大小';

  @override
  String get paramConfigDescription => '说明';

  @override
  String get paramConfigSelectImage => '选择预览图';

  @override
  String get paramConfigFromGallery => '从相册选择';

  @override
  String get paramConfigTakePhoto => '相机拍照';

  @override
  String get paramConfigUploadSuccess => '配置上传成功';

  @override
  String get paramConfigUploadFailed => '配置上传失败';

  @override
  String get paramConfigUploadRateLimited => '上传过于频繁，请稍后再试（60 秒内最多 3 次）';

  @override
  String get paramConfigDownloadSuccess => '配置下载成功，已导入参数';

  @override
  String get paramConfigDownloadFailed => '配置下载失败';

  @override
  String get paramConfigLoginFailed => '登录失败，请检查网络';

  @override
  String get paramConfigNoParams => '请先连接飞控并加载参数';

  @override
  String get paramConfigUnknownVehicle => '无法识别机型，暂不支持上传';

  @override
  String get paramConfigNoConfigs => '该分类下暂无配置';

  @override
  String get paramConfigDetail => '配置详情';

  @override
  String get paramConfigLoadingParams => '正在加载参数…';

  @override
  String get paramConfigConfirmImport => '确认导入';

  @override
  String get paramConfigFrameSubtype => '机架子类';

  @override
  String get paramConfigUploadTime => '上传时间';

  @override
  String get paramConfigFlightControllerModel => '飞控型号';

  @override
  String get paramConfigUnknownFcModel => '未知飞控型号';

  @override
  String get paramConfigParamCount => '参数';

  @override
  String get paramConfigParamCategory => '参数分类';

  @override
  String get paramConfigAllParams => '全部参数';

  @override
  String get paramConfigViewAllParams => '≡ 查看所有参数 →';

  @override
  String get paramConfigVersion => '版本';

  @override
  String get paramConfigValidationFillAll => '请填写上传者、翼展和说明';

  @override
  String get paramConfigValidationFillAllRover => '请填写上传者、尺寸大小和说明';

  @override
  String get paramConfigValidationDescMin => '说明至少需要20个字';

  @override
  String get paramConfigValidationImageRequired => '上传配置必须选择预览图';

  @override
  String get paramConfigRequireConnection => '请先建立通信连接';

  @override
  String get paramConfigRequireMavlink => '分享配置需要 MAVLink 固件';

  @override
  String get paramConfigImportingProgress => '正在导入参数…';

  @override
  String get paramConfigImportDoneRestart => '导入完成，请重启飞控使参数生效';

  @override
  String get paramConfigVtolMismatchMessage =>
      '当前机架与所选配置类型不一致（垂起/非垂起），参数可能不兼容，是否仍要导入？';

  @override
  String get paramApplyHardwareWiringHint =>
      '请确认实机硬件配置与接线（电调协议、电机/舵机通道等）与即将写入的参数一致，再继续。';

  @override
  String get paramConfigImportAnyway => '仍要导入';

  @override
  String get paramConfigDownloadsSuffix => '次下载';

  @override
  String get qEnableSwitchLabel => '垂起 (Q_ENABLE)';

  @override
  String get qEnableRestartPrompt => '垂起开关已设置，需重启飞控后生效。是否现在重启？';

  @override
  String get rebootFlightController => '重启飞控';

  @override
  String get startCalibration => '开始校准';

  @override
  String get continueCalibration => '继续校准';

  @override
  String get saveCalibration => '保存校准';

  @override
  String get cancelCalibration => '取消校准';

  @override
  String get startTest => '开始测试';

  @override
  String get continueUpload => '继续上传';

  @override
  String get startFirmwareFlash => '开始刷写';

  @override
  String get calculateAndSet => '计算并设置';

  @override
  String get applyParameters => '应用参数';

  @override
  String get confirmAndSetRootParameter => '确定并设置根参数';

  @override
  String get rebootLater => '稍后重启';

  @override
  String get rebootNow => '立即重启';

  @override
  String get stillSave => '仍要保存';

  @override
  String get confirmCancel => '确定取消';

  @override
  String get close => '关闭';

  @override
  String get preset => '预设';

  @override
  String get clearAll => '清除全部';

  @override
  String get write => '写入';

  @override
  String get local => '本地';

  @override
  String get network => '网络';

  @override
  String get reinitializeUsbNetworkCard => '重新初始化 USB 网卡';

  @override
  String get trackLineColor => '轨迹线颜色';

  @override
  String get trackLineWidth => '轨迹线宽度';

  @override
  String get thick => '粗';

  @override
  String get medium => '中';

  @override
  String get thin => '细';

  @override
  String get aircraftIcon => '飞机图标';

  @override
  String get virtualJoystick => '虚拟摇杆';

  @override
  String get elrsTransmitterSettings => 'ELRS 高频头';

  @override
  String get elrsAndroidOnlyMessage => 'ELRS USB 高频头当前仅支持 Android。';

  @override
  String get elrsTransmitterSettingsSubtitle => 'USB 连接，CRSF 参数与链路';

  @override
  String get elrsUsbDevices => 'USB 设备';

  @override
  String get elrsRefreshDeviceList => '刷新列表';

  @override
  String get elrsConnect => '连接';

  @override
  String get elrsDisconnect => '断开';

  @override
  String get elrsNoUsbDevices => '无 USB 设备';

  @override
  String get elrsFieldDeviceName => '设备名';

  @override
  String get elrsFieldSerial => '串口号';

  @override
  String get elrsFieldHwVer => '硬件版本';

  @override
  String get elrsFieldFwVer => '固件版本';

  @override
  String get elrsFieldFieldCount => '字段数量';

  @override
  String get elrsFieldParamVer => '参数版本';

  @override
  String get elrsLinkPower => 'Power↑';

  @override
  String get elrsLinkRate => 'Rate';

  @override
  String get elrsLinkLqUp => 'LQ↑';

  @override
  String get elrsLinkLqDown => 'LQ↓';

  @override
  String get elrsAuthorized => '已授权连接硬件';

  @override
  String get rcInputMode => '遥控输出';

  @override
  String get rcInputModeMavlink => '飞控 (MAVLink)';

  @override
  String get rcInputModeElrs => '高频头 (CRSF USB)';

  @override
  String get rcInputModeHint => '同屏只启用一种虚拟遥控层。高频头模式需 Android USB 接模块。';

  @override
  String get elrsTransmitterControl => 'ELRS 遥控层';

  @override
  String get elrsTransmitterControlEnable => '显示 ELRS 遥控层';

  @override
  String get elrsNavConnect => 'USB 连接';

  @override
  String get elrsNavMainOutput => '主界面与输出';

  @override
  String get elrsNavModel => '模型与通道';

  @override
  String get elrsNavModule => '模块参数';

  @override
  String get elrsModelSettingsTitle => '模型设置';

  @override
  String get elrsChannelInputTitle => '通道输入';

  @override
  String get elrsChannelMixTitle => '通道混合';

  @override
  String get elrsChannelOutputTitle => '通道输出';

  @override
  String get elrsStickTrimTitle => '摇杆微调';

  @override
  String get elrsOverlayAuxChannelsTitle => '辅助通道 CH5–9';

  @override
  String get elrsJoystickType => '虚拟摇杆类型';

  @override
  String get elrsJoystickPro => '专业';

  @override
  String get elrsJoystickSimple => '简单';

  @override
  String get elrsVoltageTelemetry => '回传电压';

  @override
  String get elrsCellCount => '电芯数 (S)';

  @override
  String get elrsVoltCalibration => '校准 (V)';

  @override
  String get elrsChannel => '通道';

  @override
  String get elrsMinMax => '极值 (µs)';

  @override
  String get elrsDirection => '方向';

  @override
  String get elrsForward => '正向';

  @override
  String get elrsReverse => '反向';

  @override
  String get elrsInputSource => '输入源';

  @override
  String get elrsRatio => '比例';

  @override
  String get elrsExpo => '指数';

  @override
  String get elrsDeadzone => '死区';

  @override
  String get elrsAddMix => '+ 添加混合';

  @override
  String get elrsReset => '重置';

  @override
  String get elrsTrimThrottle => '油门';

  @override
  String get elrsTrimYaw => '偏航';

  @override
  String get elrsTrimPitch => '俯仰';

  @override
  String get elrsTrimRoll => '横滚';

  @override
  String get elrsModuleReadField => '读取 CRSF 参数字段';

  @override
  String get elrsModuleFieldIndex => '字段索引';

  @override
  String get elrsModuleRead => '读取';

  @override
  String get elrsModuleRawJson => '原始 JSON';

  @override
  String get elrsModuleAutoScan => '正在从高频头读取模块参数…';

  @override
  String get elrsModuleRescan => '重新读取';

  @override
  String get elrsModuleNeedUsb => '请先连接高频头 USB';

  @override
  String get elrsModuleNoFieldCount =>
      '尚未收到模块参数字段数量（设备信息帧）。请先点「重新扫描」，或重新插拔 USB；连接后应用会自动请求一次参数目录。';

  @override
  String get elrsModuleNoRows => '未获取到可显示的参数项';

  @override
  String get elrsModuleFolder => '文件夹';

  @override
  String get elrsModuleChunksIncomplete => '分片未完，仅显示摘要';

  @override
  String elrsModuleShownOfTotal(int shown, int total) {
    return '已展示 $shown / $total 个字段（其余多为隐藏项或读取超时）';
  }

  @override
  String get virtualJoystickDescription => '无遥控器时，通过 MAVLink 在主界面显示虚拟摇杆控制飞机。';

  @override
  String get virtualJoystickHandMode => '摇杆手型';

  @override
  String get americanHand => '美国手（Mode 2）';

  @override
  String get japaneseHand => '日本手（Mode 1）';

  @override
  String get virtualJoystickThrottleCenter => '油门摇杆自动回中';

  @override
  String get virtualJoystickRequiresMavlink => '虚拟摇杆仅在 MAVLink 连接时可用。';

  @override
  String get virtualJoystickSettings => '配置虚拟摇杆手型和油门回中行为';

  @override
  String get virtualJoystickThrottleCenterHint =>
      '开启后油门摇杆会自动回到中心位置，关闭后油门摇杆会保持在当前位置';

  @override
  String get virtualJoystickDirectControl => '无接收机直接控制';

  @override
  String get virtualJoystickDirectControlHint =>
      '开启后持续发送 RC 通道覆盖（RC_CHANNELS_OVERRIDE），适用于多旋翼、固定翼、车、船等所有机型，可纯虚拟摇杆控制，无需物理接收机；与 Mission Planner 摇杆一致。若仍无效请检查飞控 RC_OPTIONS 等参数。同时连接遥控器时虚拟摇杆会覆盖物理遥控。';

  @override
  String get currentColor => '当前颜色';

  @override
  String get clickToChange => '点击更改';

  @override
  String get selectColor => '选择颜色';

  @override
  String get positionInformation => '位置信息';

  @override
  String get longitude => '经度';

  @override
  String get latitude => '纬度';

  @override
  String get longitudeCopiedToClipboard => '经度已复制到剪贴板';

  @override
  String get latitudeCopiedToClipboard => '纬度已复制到剪贴板';

  @override
  String get relativeAltitude => '相对高度';

  @override
  String get fixType => '定位类型';

  @override
  String get satelliteCount => '卫星数量';

  @override
  String get horizontalAccuracy => '水平精度';

  @override
  String get altitudeSettings => '高度设置';

  @override
  String get relativeAltitudeDescription => '相对于起飞点的高度';

  @override
  String get absoluteAltitude => '绝对高度';

  @override
  String get absoluteAltitudeDescription => '相对于海平面的高度';

  @override
  String get relativeAltitudeM => '相对高度 (m)';

  @override
  String get absoluteAltitudeM => '海拔高度 (m)';

  @override
  String get missionAltitudeConfirmHint => '以下为相对 HOME 的高度，非海平面海拔。';

  @override
  String get terrainAltitudeM => '地形高度 (m)';

  @override
  String get missionAltModeTitle => '高度模式';

  @override
  String get missionAltModeRelative => '相对 HOME';

  @override
  String get missionAltModeAbsolute => '绝对海拔';

  @override
  String get missionAltModeTerrain => '相对地形';

  @override
  String get missionDefaultAltTitle => '默认高度 (m)';

  @override
  String get missionVerifyHeight => '验证高度';

  @override
  String get guidedAltRelativeHomeM => '相对 HOME 高度 (m)';

  @override
  String get guidedAltFrameTitle => '高度参考';

  @override
  String get guidedAltFrameAbsolute => '绝对海拔';

  @override
  String get guidedAltFrameRelative => '相对 HOME';

  @override
  String get guidedAltFrameTerrain => '相对地形';

  @override
  String get guidedCopterRelativeOnlyHint => '多旋翼实际按相对 HOME 高度飞行。';

  @override
  String get missionHomePlanningHint =>
      '规划 HOME（海拔）与机载 RTL HOME 不同；上传后可同步 DO_SET_HOME。';

  @override
  String get speedSettings => '速度设置';

  @override
  String get groundSpeed => '地速';

  @override
  String get groundSpeedDescription => '相对于地面的速度';

  @override
  String get airspeed => '空速计';

  @override
  String get welcomeToApp =>
      '欢迎使用 AGC GCS 应用。本隐私政策旨在帮助您了解我们如何收集、使用和保护您的个人信息。请仔细阅读以下内容:';

  @override
  String get weCollectInformation => '我们收集以下必要信息以提供无人机控制和监控服务:';

  @override
  String get locationInformation => '位置信息';

  @override
  String get weUseInformation => '我们使用收集的信息用于:';

  @override
  String get weProtectInformation => '我们采取严格的安全措施保护您的个人信息,不会向第三方泄露您的数据。';

  @override
  String get yourRights => '您有权访问、修改或删除您的个人信息。如需帮助,请联系我们。';

  @override
  String get policyUpdates => '我们可能会不定期更新本隐私政策。更新后的政策将在应用内公布。';

  @override
  String get disagree => '不同意';

  @override
  String get agreeAndContinue => '同意并继续';

  @override
  String get userCenter => '用户中心';

  @override
  String get username => '用户名';

  @override
  String get editProfile => '编辑资料';

  @override
  String get history => '历史记录';

  @override
  String get myFavorites => '我的收藏';

  @override
  String get downloadManagement => '下载管理';

  @override
  String get helpCenter => '帮助中心';

  @override
  String get aboutUs => '关于我们';

  @override
  String get logout => '退出登录';

  @override
  String get parameterValidation => '参数验证';

  @override
  String get error => '错误';

  @override
  String get warning => 'Warning';

  @override
  String get information => '信息';

  @override
  String get info => '信息';

  @override
  String get allParametersValidated => '所有参数验证通过！';

  @override
  String get optimizationSuggestions => '优化建议';

  @override
  String get downloadDemData => '下载DEM数据';

  @override
  String get region => '区域';

  @override
  String get estimatedSize => '估算大小';

  @override
  String get confirmDownloadDemData => '确定要下载该区域的DEM数据吗？';

  @override
  String get requestingServer => '正在请求服务器...';

  @override
  String downloadingProgress(String progress) {
    return '下载中: $progress%';
  }

  @override
  String get downloadFailed => '下载失败';

  @override
  String get logTimeUnknown => '时间未知';

  @override
  String get areaAlreadyDownloaded => '该区域已下载';

  @override
  String get loadKnowledgeBaseFailed => '加载知识库失败';

  @override
  String get pleaseEnterUrl => '请输入URL';

  @override
  String get loadingContentFromUrl => '正在从URL加载内容...';

  @override
  String get successfullyAddedFromUrl => '已成功从URL添加知识库条目';

  @override
  String get loadFromUrlFailed => '从URL加载失败';

  @override
  String get pleaseEnterWebsiteUrl => '请输入网站URL';

  @override
  String get confirmBatchImport => '确认批量导入';

  @override
  String get batchImportDescription => '批量导入网站内容可能需要较长时间（几分钟到几十分钟），并且会消耗网络流量。';

  @override
  String get suggestions => '建议：';

  @override
  String get continueText => '是否继续？';

  @override
  String get clearExpiredCache => '已清理过期缓存';

  @override
  String get clearExpiredCacheFailed => '清理过期缓存失败';

  @override
  String get clearFailed => '清理失败';

  @override
  String get clearAllCache => '清理所有缓存';

  @override
  String get confirmClearAllCache => '确定要清理所有地图缓存吗？此操作不可恢复。';

  @override
  String get allCacheCleared => '已清理所有缓存';

  @override
  String get clearAllCacheFailed => '清理所有缓存失败';

  @override
  String get sequenceNumber => '序号';

  @override
  String get altitudeM => '高度(m)';

  @override
  String get command => '命令';

  @override
  String get noWaypointData => '暂无航点数据';

  @override
  String get openFolder => '打开文件夹';

  @override
  String get confirmClear => '确认清除';

  @override
  String get confirmClearAllWaypoints => '确定要清除所有航点吗？';

  @override
  String get confirmImport => '确认导入';

  @override
  String get confirmReboot => '确认重启';

  @override
  String get calibrationIncomplete => '校准未完成';

  @override
  String get confirmSave => '确认保存';

  @override
  String get confirmCancelCalibration => '确定要取消遥控校准吗？所有未保存的校准数据将丢失。';

  @override
  String get startRcCalibration => '开始遥控校准';

  @override
  String get cannotCalibrate => '无法校准';

  @override
  String get fcUnlockedCalibrateWarning =>
      '飞控已解锁，请先锁定飞控后再进行校准。\n校准需要在未解锁状态下进行。';

  @override
  String get fcNotConnectedCalibrateWarning => '未连接到飞控，请先连接后再进行校准。';

  @override
  String importComplete(int count) {
    return '导入完成：$count 条';
  }

  @override
  String get cannotGetParameterConfig => '无法获取参数配置';

  @override
  String get detectedQuadplaneMode => '检测到垂起模式';

  @override
  String get confirmSetSingleEngineTailParameters => '确认设置单发平尾参数';

  @override
  String get confirmSetSingleEngineVTailParameters => '确认设置单发V尾参数';

  @override
  String get confirmSetSingleEngineFlyingWingParameters => '确认设置单发飞翼参数';

  @override
  String get confirmSetDualEngineTailParameters => '确认设置双发平尾参数';

  @override
  String get confirmSetDualEngineVTailParameters => '确认设置双发V尾参数';

  @override
  String get confirmSetY3QuadplaneTailParameters => '确认设置Y3垂起(平尾)参数';

  @override
  String get confirmSetY3QuadplaneVTailParameters => '确认设置Y3垂起(V尾)参数';

  @override
  String get confirmSet4Plus1QuadplaneParameters => '确认设置4+1垂起（平尾）参数';

  @override
  String get confirmSet4Plus2TiltParameters => '确认设置4+2倾转参数';

  @override
  String get confirmSetTwoAxisTiltParameters => '确认设置两轴倾转参数';

  @override
  String get newVersionFound => '发现新版本';

  @override
  String get updateContent => '更新内容';

  @override
  String get updateLater => '稍后更新';

  @override
  String get updateNow => '立即更新';

  @override
  String get noUpdateNotes => '暂无更新说明';

  @override
  String get searchParameterName => '搜索参数名称...';

  @override
  String get requestingParameterList => '正在请求参数列表...';

  @override
  String get refreshingParameters => '正在刷新参数...';

  @override
  String get pidNamedRefreshSubtitle => '正在从飞控按名请求参数，条目较多时可能需要数十秒，请稍候';

  @override
  String pidNamedRefreshProgress(int received, int total) {
    return '已收到 $received / $total';
  }

  @override
  String get parameterName => '参数名称';

  @override
  String get parameterValue => '参数值';

  @override
  String get parameterDescription => '参数说明';

  @override
  String get parameterNoLocalDocumentation =>
      '本地参数库未收录该参数说明（常见于新固件新增参数）。请到 ArduPilot 官方文档或对应机型的参数列表查询。';

  @override
  String get fixedWingPidSettings => '固定翼PID设置';

  @override
  String get basicTuning => '基本调参';

  @override
  String get debugSettingsDescription => '调试设置,用于调整飞机的飞行特性。';

  @override
  String get frameSettings => '机架设置';

  @override
  String get videoTransmissionSettings => '图传设置';

  @override
  String get receiverSettings => '接收机设置';

  @override
  String get gpsSettings => 'GPS设置';

  @override
  String get gpsModeLabel => 'GPS 模式';

  @override
  String get gpsModeSerial => '串口 GPS';

  @override
  String get gpsModeCan => 'CAN GPS';

  @override
  String get gpsSerialPort => 'GPS 端口';

  @override
  String get gpsCanBus => 'CAN 总线';

  @override
  String get gpsCanBus1 => 'CAN1';

  @override
  String get gpsCanBus2 => 'CAN2';

  @override
  String get confirmSetGpsParameters => '确认设置 GPS 参数';

  @override
  String gpsConfirmSerial(int port) {
    return '模式: 串口 GPS, 端口$port';
  }

  @override
  String gpsConfirmCan(String canBus) {
    return '模式: CAN GPS, $canBus';
  }

  @override
  String gpsParametersSetSerial(int port, String rebootHint) {
    return 'GPS 参数已设置: 串口 GPS, 端口$port\n$rebootHint';
  }

  @override
  String gpsParametersSetCan(String canBus, String rebootHint) {
    return 'GPS 参数已设置: CAN GPS, $canBus\n$rebootHint';
  }

  @override
  String get gpsRebootHint => '请断电重启飞控以使 GPS/CAN 配置生效';

  @override
  String get notConnectedCannotSetGpsParameters => '未连接到飞控，无法设置 GPS 参数';

  @override
  String gpsPortConflictWarning(int port, int protocol) {
    return '警告: 端口$port当前协议为$protocol，应用后将覆盖现有配置';
  }

  @override
  String gpsClearSerialGpsPortsHint(String ports) {
    return '将清除以下串口 GPS 配置: $ports';
  }

  @override
  String get gpsRevertCanGpsModeHint =>
      '将退出 CAN GPS 模式（GPS 改回串口 AUTO）；CAN 总线参数保持不变，电调等设备不受影响';

  @override
  String get launchSettings => '固定翼设置';

  @override
  String get quadplaneSettings => '垂起设置';

  @override
  String get copterSettings => '多轴设置';

  @override
  String port(int port) {
    return '端口';
  }

  @override
  String get none => 'None';

  @override
  String get channel => '通道';

  @override
  String get navigationControl => '导航控制';

  @override
  String get angleLimits => '角度限制';

  @override
  String get servoControl => '舵机控制（舵机到控制面映射）';

  @override
  String get needEnableQuadplaneMode => '需要启用垂起模式';

  @override
  String get needDisableQuadplaneMode => '需要禁用垂起模式';

  @override
  String get launchAndRtlParameters => '抛飞和返航参数';

  @override
  String get wingspanSelection => '翼展选择';

  @override
  String get servoChannelConfiguration => '舵机通道配置';

  @override
  String parameterSetSuccessfully(String paramName, String paramValue) {
    return '参数 $paramName 设置成功: $paramValue';
  }

  @override
  String parameterSetCommandSent(
      String paramName, String paramValue, String currentValue) {
    return '参数 $paramName 设置命令已发送\n期望: $paramValue, 当前: $currentValue\n请检查飞控是否支持此参数';
  }

  @override
  String parameterSetFailed(String paramName) {
    return '参数 $paramName 设置失败\n请检查连接状态';
  }

  @override
  String batchParametersSaveSuccess(int count) {
    return '已保存 $count 项参数';
  }

  @override
  String parameterSetException(String error) {
    return '参数设置异常: $error';
  }

  @override
  String parameterExportedTo(String filename) {
    return '参数已导出到: $filename';
  }

  @override
  String get confirmRebootFc => '确定要重启飞控吗？\n';

  @override
  String parameterImportComplete(int successCount, int errorCount) {
    return '参数导入完成: 成功 $successCount 个, 失败 $errorCount 个\n\n';
  }

  @override
  String get saveParameterFile => '保存参数文件';

  @override
  String get parameterCategoryCanSettings => 'CAN 设置';

  @override
  String get parameterCategoryGpsSettings => 'GPS 设置';

  @override
  String get parameterCategoryImuSettings => 'IMU 设置';

  @override
  String get parameterCategorySerialSettings => '串口设置';

  @override
  String get parameterCategoryRcSettings => '遥控设置';

  @override
  String get parameterCategoryBatterySettings => '电池设置';

  @override
  String get parameterCategoryFlightModes => '飞行模式';

  @override
  String get parameterCategoryWaypointNavigation => '航点导航';

  @override
  String get parameterCategoryArmingSettings => '解锁设置';

  @override
  String get parameterCategoryMagnetometer => '磁力计';

  @override
  String get parameterCategoryAttitude => '姿态';

  @override
  String get parameterCategoryServo => '舵机';

  @override
  String get parameterCategoryMotor => '电机';

  @override
  String get parameterCategoryCompass => '罗盘';

  @override
  String get parameterCategoryEsc => '电调';

  @override
  String get parameterCategoryFailsafe => '失控保护';

  @override
  String get parameterCategorySafetySettings => '安全设置';

  @override
  String get parameterCategoryBoardSettings => '板载设置';

  @override
  String get parameterCategoryObstacleAvoidance => '避障';

  @override
  String get parameterCategoryNavigation => '导航';

  @override
  String get parameterCategoryEkfFilter => 'EKF 滤波';

  @override
  String get parameterCategoryEkf2Filter => 'EKF2 滤波';

  @override
  String get parameterCategoryEkf3Filter => 'EKF3 滤波';

  @override
  String parameterLoadingProgress(String percent) {
    return '正在加载参数… $percent%';
  }

  @override
  String parameterReceivedCount(int count) {
    return '已接收：$count';
  }

  @override
  String get noMatchingParametersFound => '未找到匹配的参数';

  @override
  String get noParametersInCategory => '该分类下暂无参数';

  @override
  String get parameterSettingNotSupportedInCrsf => 'CRSF 协议不支持参数设置';

  @override
  String get parameterCannotSetNotConnected => '未连接，无法设置参数';

  @override
  String get parameterSelectFileTitle => '选择参数文件';

  @override
  String get parameterFileSelectionTimedOut => '文件选择超时，请重试';

  @override
  String get parameterSelectParamFileTitle => '选择参数文件（.param）';

  @override
  String get parameterNoValidParamsInFile => '文件中未找到有效参数';

  @override
  String get parameterCannotImportNotConnected => '未连接，无法导入参数';

  @override
  String parameterImportCompletedNoReboot(int successCount, int errorCount) {
    return '导入完成：成功 $successCount 个，失败 $errorCount 个\n没有参数写入成功，未执行重启';
  }

  @override
  String parameterImportFailed(String error) {
    return '参数导入失败：$error';
  }

  @override
  String get parameterNoParamsToExport => '没有可导出的参数';

  @override
  String parameterExportFailed(String error) {
    return '参数导出失败：$error';
  }

  @override
  String get parameterCannotResetNotConnected => '未连接，无法重置参数';

  @override
  String get parameterConfirmResetAllTitle => '确认重置全部参数';

  @override
  String get parameterConfirmResetAllContent =>
      '该操作会将所有参数恢复为默认值。\n\n警告：\n1. 所有自定义参数将被清除\n2. 飞控将自动重启\n3. 重启后连接会暂时断开\n\n确定要继续吗？';

  @override
  String get parameterResetCompletedAllRestored => '参数重置完成\n全部参数已恢复默认值';

  @override
  String get parameterResetCompletedPartialStillLoading =>
      '参数已重置\n部分参数可能仍在加载中，请稍后点击“刷新参数”进行确认。';

  @override
  String get parameterResetFailedCannotSendReboot => '参数重置失败：无法发送重启命令，请检查连接状态';

  @override
  String parameterResetFailed(String error) {
    return '参数重置失败：$error';
  }

  @override
  String get parameterCannotRebootNotConnected => '未连接，无法重启飞控';

  @override
  String parameterRebootConfirmDisconnectHint(String confirmText) {
    return '$confirmText 重启后连接会断开，需要重新连接。';
  }

  @override
  String get parameterFcRebootingPleaseWait => '飞控正在重启，请稍候...';

  @override
  String get parameterRebootCommandSentAutoLoad => '重启命令已发送，重连后将自动加载参数...';

  @override
  String get parameterAutoReconnectFailedManualReconnect =>
      '自动重连失败，请在连接设置中手动重连，并在连接成功后刷新参数。';

  @override
  String get parameterReconnectedAutoLoading => '已重连，正在自动加载参数...';

  @override
  String get parameterFailedToSendReboot => '发送重启命令失败';

  @override
  String get quickSettingsOpenIpcVideoTransmitter => 'OpenIPC 图传';

  @override
  String get quickSettingsSbusReceiver => 'SBUS（接收机）';

  @override
  String get quickSettingsElrsReceiver => 'ELRS（接收机）';

  @override
  String get quickSettingsMlrsReceiver => 'MLRS（接收机）';

  @override
  String quickSettingsVideoTransmissionParamsSet(String type) {
    return '图传参数已设置：$type';
  }

  @override
  String get quickSettingsSignInRequiredNetworkConfig => '请先登录后再使用上传/下载网络配置';

  @override
  String get quickSettingsLoadingCategories => '正在加载分类...';

  @override
  String get quickSettingsNoSubcategoriesInCategory => '该分类下暂无子分类';

  @override
  String get quickSettingsLoadingConfigurations => '正在加载配置...';

  @override
  String get quickSettingsDailyDownloadLimitReached =>
      '该配置今日已下载 3 次，已达每日上限，请明日再试。';

  @override
  String get quickSettingsDownloadPermissionCheckFailed => '下载权限检查失败';

  @override
  String get quickSettingsNameRefreshUnsupportedInProtocol => '当前协议不支持按名称刷新参数';

  @override
  String get quickSettingsCurrentFrameConfiguration => '当前机架配置';

  @override
  String get quickSettingsFrameParamsApplied => '机架参数已应用';

  @override
  String get quickSettingsConfigureVehicleParams => '配置机型参数';

  @override
  String get quickSettingsVehicleConfigHint =>
      '点击上方按钮进入机型配置页面，选择车/船类型和尺寸后一键应用优化参数。';

  @override
  String get quickSettingsDownloadCountRecordFailed => '下载完成，但记录下载次数失败';

  @override
  String get quickSettingsMultirotorPresetHint => '多旋翼机架预设，应用后将重启飞控并写入剩余参数。';

  @override
  String quickSettingsFcModelNotSupportFrameProfile(String modelName) {
    return '$modelName 暂不支持该机型参数配置';
  }

  @override
  String get quickSettingsFrameQuadPlus => '四轴+';

  @override
  String get quickSettingsFrameQuadX => '四轴X';

  @override
  String get quickSettingsFrameQuadWide => '四轴宽体';

  @override
  String get quickSettingsFrameQuadHTail => '四轴H尾';

  @override
  String get quickSettingsFrameQuadVTail => '四轴V尾';

  @override
  String get quickSettingsFrameQuadATail => '四轴A尾';

  @override
  String get quickSettingsFrameHexPlus => '六轴+';

  @override
  String get quickSettingsFrameHexX => '六轴X';

  @override
  String get quickSettingsFrameY6 => 'Y6';

  @override
  String get quickSettingsFrameY6B => 'Y6B';

  @override
  String get quickSettingsFrameY6F => 'Y6F';

  @override
  String get quickSettingsFrameOcta => '八轴';

  @override
  String get quickSettingsFrameOctaX => '八轴X';

  @override
  String get quickSettingsFrameOctaQuad => '八轴四旋翼';

  @override
  String get quickSettingsFrameOctaQuadX => '八轴四旋翼X';

  @override
  String get quickSettingsFrameTri => '三轴';

  @override
  String get quickSettingsServoMapSingleEngineTail =>
      'S1: 油门\nS2: 无\nS3: 副翼\nS4: 副翼\nS5: 升降舵\nS6: 方向舵\nS7-S12: 无';

  @override
  String get quickSettingsServoMapSingleEngineVTail =>
      'S1: 油门\nS2: 无\nS3: 副翼\nS4: 副翼\nS5: V尾左\nS6: V尾右';

  @override
  String get quickSettingsServoMapSingleEngineFlyingWing =>
      'S1: 油门\nS2: 无\nS3: 升降副翼左\nS4: 升降副翼右';

  @override
  String get quickSettingsServoMapTwinEngineTail =>
      'S1: 油门1\nS2: 油门2\nS3: 副翼\nS4: 副翼\nS5: 升降舵\nS6: 方向舵';

  @override
  String get quickSettingsServoMapTwinEngineVTail =>
      'S1: 油门1\nS2: 油门2\nS3: 副翼\nS4: 副翼\nS5: V尾左\nS6: V尾右';

  @override
  String get quickSettingsServoMapY3VtolTail =>
      'S1: 电机2（Y3前右）\nS2: 电机1（Y3前左）\nS3: 倾转电机左\nS4: 倾转电机右\nS5: 副翼左\nS6: 副翼右\nS7: 升降舵\nS8: 方向舵\nS11: 电机4（Y3后推）';

  @override
  String get quickSettingsServoMapY3VtolVTail =>
      'S1: 电机2（Y3前右）\nS2: 电机1（Y3前左）\nS3: 倾转电机左\nS4: 倾转电机右\nS5: 副翼左\nS6: 副翼右\nS7: V尾左\nS8: V尾右\nS11: 电机4（Y3后推）';

  @override
  String get quickSettingsServoMap4Plus1Vtol =>
      'S1: 电机1（垂起前左）\nS2: 电机2（垂起前右）\nS3: 升降舵\nS4: 方向舵\nS5: 副翼左\nS6: 副翼右\nS7: 电机3（垂起后左）\nS8: 电机4（垂起后右）\nS11: 油门（前推电机）';

  @override
  String get quickSettingsServoMap4Plus2Tilt =>
      'S1: 电机1（右前，倾转）\nS2: 电机2（左后，固定）\nS3: 倾转舵机左\nS4: 倾转舵机右\nS5: 副翼左\nS6: 副翼右\nS7: 电机3（左前，倾转）\nS8: 电机4（右后，固定）\nS9: 升降舵\nS10: 方向舵';

  @override
  String get quickSettingsServoMapTwoAxisTilt =>
      'S1: 电机1（前左垂起）\nS2: 电机2（前右垂起）\nS3: 副翼左\nS4: 副翼右\nS5: 倾转电机左\nS6: 倾转电机右\nS7-S12: 保持默认\n\n适用于双倾转电机布局（如 V-22）';

  @override
  String get quickSettingsServoFunctionNone => '无';

  @override
  String get quickSettingsServoFunctionThrottle => '油门';

  @override
  String get quickSettingsServoFunctionMotor1 => '电机1';

  @override
  String get quickSettingsServoFunctionMotor2 => '电机2';

  @override
  String get quickSettingsServoFunctionMotor3 => '电机3';

  @override
  String get quickSettingsServoFunctionMotor4 => '电机4';

  @override
  String get quickSettingsServoFunctionTiltMotorLeft => '倾转电机左';

  @override
  String get quickSettingsServoFunctionTiltMotorRight => '倾转电机右';

  @override
  String get quickSettingsServoFunctionAileron => '副翼';

  @override
  String get quickSettingsServoFunctionElevator => '升降舵';

  @override
  String get quickSettingsServoFunctionRudder => '方向舵';

  @override
  String get quickSettingsServoFunctionVTailLeft => 'V尾左';

  @override
  String get quickSettingsServoFunctionVTailRight => 'V尾右';

  @override
  String get quickSettingsServoFunctionElevonLeft => '升降副翼左';

  @override
  String get quickSettingsServoFunctionElevonRight => '升降副翼右';

  @override
  String quickSettingsServoFunctionGeneric(int function) {
    return '功能$function';
  }

  @override
  String get videoRecording => '视频录制';

  @override
  String get startRecording => '开始录制';

  @override
  String get recordingInProgress => '正在录制';

  @override
  String recordingStartFailed(String error) {
    return '录制启动失败: $error';
  }

  @override
  String get recordingStartFailedGeneral => '录制启动失败';

  @override
  String get recordingStartFailedVideoNotEnabled => '录制启动失败，请确保视频已启用';

  @override
  String get recordingStartFailedVideoSourceNotSupported => '录制启动失败，当前视频源不支持录制';

  @override
  String get recordingStartFailedVideoNotConnected => '录制启动失败，请确保视频已连接';

  @override
  String get savePath => '保存路径';

  @override
  String get cannotOpenFileManager => '无法打开文件管理器';

  @override
  String get reinitializeException => '重新初始化异常';

  @override
  String recordingStoppedFileSaved(String filename) {
    return '录制已停止\n文件已保存: $filename';
  }

  @override
  String get basicPid => '基础PID';

  @override
  String get quadplanePid => '垂起PID';

  @override
  String get extendedTuning => '扩展调参';

  @override
  String get hoverRate => '悬停速率';

  @override
  String get period => '周期';

  @override
  String get damping => '阻尼';

  @override
  String get timeConstant => '时间常数';

  @override
  String get otherMix => '其它混合';

  @override
  String get rudderMix => '舵混合';

  @override
  String get cruise => '巡航';

  @override
  String get min => '最小:';

  @override
  String get max => '最大:';

  @override
  String get rotationRate => '旋转速率';

  @override
  String get navigationAngle => '导航角度';

  @override
  String get turnMax => '转向最大';

  @override
  String get basicAdjustment => '基本调整';

  @override
  String get climbSensitivity => '爬升灵敏度';

  @override
  String get spinWhenArmed => '解锁时旋转';

  @override
  String get spinWhenArmedDescription => '调整电机旋转的量使其能够标识已解锁。应小于\"最小推力\"。';

  @override
  String get minThrust => '最小推力';

  @override
  String get minThrustDescription => '调整载具移动所需的最小推力值。应大于\"解锁时旋转\"。';

  @override
  String get autoTuning => '自动调参';

  @override
  String get inFlightTuning => '飞行中调参';

  @override
  String get throttleAcceleration => '油门加速度';

  @override
  String get throttleRate => '油门速率';

  @override
  String get altitudeHold => '高度保持';

  @override
  String get speed => '速度';

  @override
  String get radius => '半径 (米)';

  @override
  String get climbSpeed => '上升速度';

  @override
  String get descentSpeed => '下降速度';

  @override
  String get loiterSpeed => '悬停速度';

  @override
  String get noConnectionCannotLoadParameters => '未连接飞控，无法加载参数';

  @override
  String get selectFirmwareFile => '选择固件文件';

  @override
  String get firmwareDirectoryNotFound => '未找到可用的固件目录';

  @override
  String get firmwareDownloadComplete => '固件下载完成';

  @override
  String get operationFailed => '操作失败';

  @override
  String get networkError => '网络错误';

  @override
  String get parseError => '解析错误';

  @override
  String get noFirmwareFilesInDirectory => '该目录下没有可用的固件文件或子目录';

  @override
  String get downloadCenter => '下载中心';

  @override
  String get feidanTechnology => '飞蛋科技';

  @override
  String get fileName => '文件名';

  @override
  String get fileSize => '大小';

  @override
  String get fileDate => '日期';

  @override
  String get selectFlightControllerModel => '选择飞控型号';

  @override
  String get editorOptions => '编辑器选项';

  @override
  String get displayName => '显示名称';

  @override
  String get hdLayout => '高清布局';

  @override
  String get showGrid => '显示网格';

  @override
  String get unsavedChanges => '有未保存的变更';

  @override
  String get confirmWrite => '确认写入';

  @override
  String get saveCurrentLayout => '保存当前布局';

  @override
  String get systemPreset => '系统预设';

  @override
  String get notStarted => '未开始';

  @override
  String get sixPointCalibration => '6面校准';

  @override
  String get levelCalibration => '水平校准';

  @override
  String get calibrationSuccess => '校准成功';

  @override
  String get accelerometerCalibration => '加速度计校准';

  @override
  String get compassCalibration => '罗盘校准';

  @override
  String get airspeedCalibration => '空速计校准';

  @override
  String get rcSettings => '遥控设置';

  @override
  String get other => '其他';

  @override
  String get batteryMonitoring => '电池监控';

  @override
  String get batteryCapacity => '电池容量';

  @override
  String get minArmVoltage => '最小解锁电压';

  @override
  String get basicSettings => '基本设置';

  @override
  String get sensorSettings => '传感器设置';

  @override
  String get hideAdvanced => '隐藏高级';

  @override
  String get showAdvanced => '显示高级';

  @override
  String get voltageMeasurementPort => '电压测量端口';

  @override
  String get currentMeasurementPort => '电流测量端口';

  @override
  String get voltageMultiplier => '电压倍数';

  @override
  String get ampPerVolt => '安培/伏特';

  @override
  String get currentCompensation => '电流补偿';

  @override
  String get currentOffset => '电流补偿';

  @override
  String get battery2 => '电池2';

  @override
  String get testDuration => '测试时长';

  @override
  String get test => '测试';

  @override
  String get testInSequence => '按顺序测试';

  @override
  String get motorTestEnabled => '电机已启用';

  @override
  String get enableMotorTest => '启用电机测试';

  @override
  String get currentCompensationDescription => '用于校准电流检测的零点偏移';

  @override
  String get sensorPreset => '传感器预设';

  @override
  String get selectSensorPresetDescription =>
      '选择常用电池传感器预设，自动配置电压倍数、安培/伏特等参数。选择\"其他\"可手动配置。';

  @override
  String get calculate => '计算';

  @override
  String get enterValue => '输入值';

  @override
  String get selectedMonitorSum => '所选监控器总和';

  @override
  String get noAction => '无动作';

  @override
  String get returnToHome => '返航';

  @override
  String get terminate => '终止';

  @override
  String get generalFailsafeTrigger => '通用故障保护触发器';

  @override
  String get groundStationFailsafe => '地面站故障保护';

  @override
  String get shortLossOfControlSettings => '短失控设置';

  @override
  String get shortLossOfControlAction => '短失控动作';

  @override
  String get shortLossOfControlTimeout => '短失控超时';

  @override
  String get seconds => '秒';

  @override
  String get longLossOfControlSettings => '长失控设置';

  @override
  String get longLossOfControlAction => '长失控动作';

  @override
  String get longLossOfControlTimeout => '长失控超时';

  @override
  String get rcFailsafe => '遥控器故障保护';

  @override
  String get groundStationTimeout => '地面站超时';

  @override
  String get lowVoltageAction => '低位动作:';

  @override
  String get cannotIdentifyFirmwareType => '无法识别固件类型';

  @override
  String get channelOutputSettings => '通道输出设置';

  @override
  String get motorTest => '电机测试';

  @override
  String get escCalibration => '电调校准';

  @override
  String get escCalRemovePropsWarning => '电调校准前必须卸下所有螺旋桨！';

  @override
  String get escCalAllMotorsNote => '将全部电机/电调一次性同步校准（非逐个单独校准）。如有需要先完成遥控器校准。';

  @override
  String get escCalNotConnected => '请先连接飞控。';

  @override
  String get escCalStartAll => '开始全部电调校准';

  @override
  String get escCalStartVtolAll => '开始全部 VTOL 电调校准';

  @override
  String get escCalSetParamFailed => '设置参数失败，请确认固件为 ArduCopter 3.3+ 或兼容版本。';

  @override
  String get escCalCommandFailed => '发送校准命令失败。';

  @override
  String get escCalCopterStarted => '已设置 ESC_CALIBRATION=3，请按下方步骤断电/上电。';

  @override
  String get escCalQuadPlaneStarted =>
      '已自动设置 Q_ESC_CAL=1，无需在参数表手动修改。请切换到 QSTABILIZE 并按下方步骤操作。';

  @override
  String get escCalCopterTitle => 'ArduCopter — 全部 ESC（MOT_PWM）';

  @override
  String get escCalCopterStepsTitle => '后续步骤（需手动断电/上电）：';

  @override
  String get escCalCopterSteps =>
      '断开 USB 和电池，让飞控完全断电\n仅连接电池上电\n如有安全开关，按下直至校准完成\n等待 ESC 提示音表示校准完成\n正常断电并重新上电\n切换到「电机测试」Tab 逐路验证';

  @override
  String get escCalQuadPlaneTitle => '垂起固定翼 — 全部 VTOL 电机 ESC（Q_M_PWM）';

  @override
  String get escCalQuadPlaneModeLabel => '校准模式：';

  @override
  String get escCalQuadPlaneMode1 => '模式 1 — 解锁后油门杆控制全部 VTOL 电机';

  @override
  String get escCalQuadPlaneMode1Hint => '推荐；油门杆推最大再最低';

  @override
  String get escCalQuadPlaneMode2 => '模式 2 — 解锁后全部 VTOL 电机满油门';

  @override
  String get escCalQuadPlaneMode2Hint => '解锁后所有 VTOL 电机输出最大 PWM';

  @override
  String get escCalQuadPlaneActiveHint =>
      '校准进行中 — 完成后飞控会自动将 Q_ESC_CAL 归零；中途退出请点「关闭电调校准」，或重启飞控。';

  @override
  String get escCalQuadPlaneStepsMode1Title => 'VTOL 电调校准步骤：';

  @override
  String get escCalQuadPlaneStepsMode1 =>
      '拆桨；仅飞控上电（USB），ESC 先不接电池\n切 QSTABILIZE；解除安全开关（如有）（Q_ESC_CAL=1 已由「开始」按钮自动设置，无需手动改参数）\n解锁；油门杆推到最大（Q_ESC_CAL=1 下未解锁时输出为 0，必须先解锁才能校准）\n给 ESC 接电池；等待 beep\n油门最低并上锁\n确认界面显示 Q_ESC_CAL=0（飞控自动归零）；若仍为 1 则重启飞控，或点「关闭电调校准」';

  @override
  String get escCalQuadPlaneStepsMode2Title => 'VTOL 电调校准步骤（模式 2）：';

  @override
  String get escCalQuadPlaneStepsMode2 =>
      '拆桨；仅飞控上电（USB），ESC 先不接电池\n切 QSTABILIZE；解除安全开关（如有）（Q_ESC_CAL=2 需手动设置或选用模式 2 开始）\n解锁（全部 VTOL 电机满油门；未解锁时输出为 0，必须先解锁）\n给 ESC 接电池；等待 beep\n上锁\n确认界面显示 Q_ESC_CAL=0（飞控自动归零）；若仍为 1 则重启飞控，或点「关闭电调校准」';

  @override
  String get escCalPx4Title => 'PX4 — 全部 ESC PWM 最小/最大';

  @override
  String get escCalPx4UsbNote => '需 USB 连接；仅无线数传可能无法完成校准。';

  @override
  String get escCalPx4Started => '已发送 ESC 校准命令。';

  @override
  String get escCalPx4Idle => '点击开始后按屏幕提示操作。';

  @override
  String get escCalPx4ConnectBattery => '请在安全条件下连接电池。';

  @override
  String get escCalPx4Calibrating => '正在校准 ESC…';

  @override
  String get escCalPx4Success => 'ESC 校准完成，可断开电池。';

  @override
  String get escCalPx4Failed => 'ESC 校准失败';

  @override
  String get escCalPx4Steps =>
      '卸下所有螺旋桨\n使用 USB 连接\n点击开始全部电调校准\n按提示连接电池\n等待完成消息\n切换到「电机测试」Tab 验证';

  @override
  String get escCalDshotSkipMessage => '检测到 DShot/数字电调协议 — 通常无需 PWM 端点校准。';

  @override
  String get escCalUnsupported => '当前机型不支持自动 ESC 校准。';

  @override
  String get escCalCruiseOnlyIntro =>
      '本机使用油门通道电调，请按下方巡航/前拉油门指引操作（无一键 MAVLink 命令）。';

  @override
  String get escCalCruiseThrottleTitle => '巡航/前拉油门 ESC';

  @override
  String get escCalCruiseThrottleSubtitle =>
      '适用于功能为「油门」(function 70) 的通道，如 4+1 尾推。电调自学习流程，不使用 Q_ESC_CAL。若电调接在飞控 Throttle 输出上，未解锁时油门通常锁在最低，需拆桨后解锁（或切 MANUAL 并解除安全开关）再操作；直连接收机则无需解锁。';

  @override
  String get escCalCruiseMethod1Title => '方法 A — 遥控器 + 电调学习';

  @override
  String get escCalCruiseMethod1Steps =>
      '拆下螺旋桨\n若电调经飞控 Throttle 输出：拆桨后解锁飞控（确保安全开关已解除）；直连接收机可跳过\n遥控器油门推到最大\n给 ESC 上电\n等待 ESC 提示音（最大行程已记录）\n油门推到最低\n等待确认音\n完成后上锁';

  @override
  String get escCalGoToMotorTest => '前往电机测试验证';

  @override
  String get escCalCancel => '关闭电调校准';

  @override
  String get escCalCancelHint =>
      '未完成校准时可点此手动退出（将 Q_ESC_CAL / ESC_CALIBRATION 归零）。';

  @override
  String escCalQEscCalStillActive(int value) {
    return 'Q_ESC_CAL 仍为 $value，校准完成后飞控会自动归零；若未归零请重启飞控或点「关闭电调校准」';
  }

  @override
  String get escCalCancelDone => '已关闭电调校准。';

  @override
  String get escCalCancelFailed => '关闭电调校准失败。';

  @override
  String get escProtocolTitle => '电调输出协议';

  @override
  String get escProtocolRebootHint => '参数已写入，请重启飞控后生效。';

  @override
  String get escProtocolDshotNoCalHint => '无需 PWM 行程校准';

  @override
  String get escProtocolGroupTitle => '定时器分组';

  @override
  String get escProtocolGroupHwdef => '硬件分组（板型库）';

  @override
  String get escProtocolGroupRcOut => '飞控当前输出（RCOut）';

  @override
  String get escProtocolGroupRcOutPrimaryHint => '以下为飞控运行时实际上报的分组，以此为准。';

  @override
  String get escProtocolGroupHwdefFallbackHint => 'RCOut 尚未收到，以下为板型库参考（可能不准确）。';

  @override
  String get escProtocolServoOverrideTitle => '巡航/尾推通道协议覆盖';

  @override
  String get escProtocolGlobalHint => '同一定时器组内只能使用一种协议；此处为全局或通道覆盖设置。';

  @override
  String get escProtocolPwmMin => 'PWM 最小值';

  @override
  String get escProtocolPwmMax => 'PWM 最大值';

  @override
  String get escProtocolPwmUnit => '微秒';

  @override
  String get escProtocolPx4NoEditable => '该参数为只读展示，请在参数表中修改。';

  @override
  String get escProtocolPx4Fallback =>
      '未探测到可编辑的 PX4 协议参数。请在参数表中搜索 PWM、DSHOT 或 UAVCAN。';

  @override
  String get escProtocolBoardLabel => '识别板型';

  @override
  String get escProtocolGroupUnknownBoard => '未知板型，仅展示 RCOut 实际协议。';

  @override
  String escProtocolGroupId(int id) {
    return '组 $id';
  }

  @override
  String get escProtocolRcOutInit => 'RCOut 初始化中…';

  @override
  String get escProtocolRcOutPending => '等待飞控发送 RCOut 消息（连接后数秒内出现）。';

  @override
  String get escProtocolChannelMapping => '通道功能映射';

  @override
  String get all => '全部';

  @override
  String get powerSettingsDescription => '电源设置, 用于配置电池监控和电源管理参数。';

  @override
  String get battery1 => '电池1';

  @override
  String get minArmingVoltage => '最小解锁电压';

  @override
  String get parametersSavedRestartRequired => '参数已保存。如需生效，请手动重启飞控。';

  @override
  String get portName => '端口名称';

  @override
  String get baudRate => '波特率';

  @override
  String get protocol => '协议';

  @override
  String get options => '选项';

  @override
  String selectSerialPortBaudRate(int portNum) {
    return '选择串口$portNum的波特率';
  }

  @override
  String serialPortBaudRateSet(int portNum, int baudRate) {
    return '串口$portNum波特率已设置为$baudRate';
  }

  @override
  String selectSerialPortProtocol(int portNum) {
    return '选择串口$portNum的协议';
  }

  @override
  String get pleaseConnectFlightController => '请先连接飞控';

  @override
  String get rotorSpeedControl => '旋翼转速控制';

  @override
  String get rotorStartTime => '旋翼启动时间';

  @override
  String get rotorStartTimeDescription => '旋翼从怠速到设定转速的启动时间';

  @override
  String get idleCollective => '怠速总距';

  @override
  String get idleCollectiveDescription => '旋翼怠速时的总距百分比';

  @override
  String get rotorSpeedSetpoint => '旋翼转速设定值';

  @override
  String get rotorSpeedSetpointDescription => '目标旋翼转速';

  @override
  String get minCollective => '最小总距';

  @override
  String get minCollectiveDescription => '斜盘总距在最低桨距位对应的舵机 PWM（微秒），对应 H_COL_MIN';

  @override
  String get maxCollective => '最大总距';

  @override
  String get maxCollectiveDescription => '斜盘总距在最高桨距位对应的舵机 PWM（微秒），对应 H_COL_MAX';

  @override
  String get helicopterType => '旋翼头类型';

  @override
  String get heliFrameType => '机架类型';

  @override
  String get heliFrameTypeDescription => '选择直升机机架类型';

  @override
  String get helicopterTypeTraditional => '传统单旋翼';

  @override
  String get helicopterTypeCoaxial => '共轴双旋翼';

  @override
  String get rscMode => '转速控制模式';

  @override
  String get rscModeNone => '无 (固定油门)';

  @override
  String get rscModeThrottleCurve => '油门曲线';

  @override
  String get rscModeExternalGov => '外部调速器';

  @override
  String get rscModeEscGov => '电调调速器';

  @override
  String get rscModeArotor => 'A转子';

  @override
  String get rscModeARotorBailout => 'A转子救援';

  @override
  String get rscModeDescription => '旋翼转速控制模式';

  @override
  String get midCollective => '中位总距';

  @override
  String get midCollectiveDescription =>
      '零升力（或零桨距）时斜盘总距舵机 PWM（微秒），对应 H_COL_MID';

  @override
  String get colAngMin => '最小桨距角';

  @override
  String get colAngMinDescription => '对应最小总距的桨距角';

  @override
  String get colAngMax => '最大桨距角';

  @override
  String get colAngMaxDescription => '对应最大总距的桨距角';

  @override
  String get helicopterSwashplateSettings => '斜盘舵机';

  @override
  String get svManual => '舵机手动测试';

  @override
  String get svManualDescription => '启用后可在地面测试舵机';

  @override
  String get cycMax => '最大周期变距';

  @override
  String get cycMaxDescription => '最大俯仰/横滚周期变距角度';

  @override
  String get swLin => '线性补偿';

  @override
  String get swLinDescription => 'CCPM线性混合补偿';

  @override
  String get swRot => '旋转补偿';

  @override
  String get swRotDescription => 'CCPM旋转混合补偿';

  @override
  String get helicopterTailSettings => '尾桨控制';

  @override
  String get tailType => '尾桨类型';

  @override
  String get tailTypeDescription => '尾桨控制方式';

  @override
  String get tailTypeNone => '无尾桨';

  @override
  String get tailTypeServo => '伺服尾桨';

  @override
  String get tailTypeExternalGyro => '外部陀螺';

  @override
  String get tailTypeDDVP => '直驱变距';

  @override
  String get tailTypeDDFP => '直驱定距';

  @override
  String get tailSpeed => '尾桨转速';

  @override
  String get tailSpeedDescription => '尾桨目标转速';

  @override
  String get gyroGain => '陀螺增益';

  @override
  String get gyroGainDescription => '尾桨陀螺仪增益';

  @override
  String get tailDeadzone => '尾桨死区';

  @override
  String get tailDeadzoneDescription => '尾桨输出死区';

  @override
  String get helicopterVibrationSettings => '振动抑制';

  @override
  String get vibeFreq => '旋翼频率';

  @override
  String get vibeFreqDescription => '主旋翼振动频率';

  @override
  String get notchEnable => '陷波滤波器';

  @override
  String get notchEnableDescription => '旋翼频率陷波滤波器';

  @override
  String get notchFreq => '陷波频率';

  @override
  String get notchFreqDescription => '陷波器中心频率';

  @override
  String get notchBandwidth => '陷波带宽';

  @override
  String get notchBandwidthDescription => '陷波器带宽';

  @override
  String get pitchIGain => '俯仰I增益';

  @override
  String get pitchIGainDescription => '俯仰轴积分增益';

  @override
  String get pitchDGain => '俯仰D增益';

  @override
  String get pitchDGainDescription => '俯仰轴微分增益';

  @override
  String get rollIGain => '横滚I增益';

  @override
  String get rollIGainDescription => '横滚轴积分增益';

  @override
  String get rollDGain => '横滚D增益';

  @override
  String get rollDGainDescription => '横滚轴微分增益';

  @override
  String get yawIGain => '偏航I增益';

  @override
  String get yawIGainDescription => '偏航轴积分增益';

  @override
  String get yawDGain => '偏航D增益';

  @override
  String get yawDGainDescription => '偏航轴微分增益';

  @override
  String get pidGain => 'PID增益';

  @override
  String get pitchPGain => '俯仰P增益';

  @override
  String get pitchPGainDescription => '俯仰姿态控制的比例增益';

  @override
  String get rollPGain => '横滚P增益';

  @override
  String get rollPGainDescription => '横滚姿态控制的比例增益';

  @override
  String get yawPGain => '偏航P增益';

  @override
  String get yawPGainDescription => '偏航姿态控制的比例增益';

  @override
  String get collectiveSettings => '总距设置';

  @override
  String get throttleRampTime => '油门斜坡时间';

  @override
  String get throttleRampTimeDescription => '从怠速到飞行怠速的油门斜坡时间';

  @override
  String get governorSettings => '调速器设置';

  @override
  String get governorRpmSetting => '旋翼转速设置';

  @override
  String get governorRpmSettingDescription => '调速器维持的主旋翼转速';

  @override
  String get governorRange => '调速器工作范围';

  @override
  String get governorRangeDescription => '调速器介入的RPM范围';

  @override
  String get governorTorqueLimiter => '扭矩限制器';

  @override
  String get governorTorqueLimiterDescription => '自动油门扭矩上升百分比';

  @override
  String get governorCompensation => '扭矩补偿器';

  @override
  String get governorCompensationDescription => '补偿密度高度变化';

  @override
  String get governorDroop => '下垂补偿器';

  @override
  String get governorDroopDescription => '负载下的转速降响应';

  @override
  String get governorFeedForward => '前馈';

  @override
  String get governorFeedForwardDescription => '突然加载时的油门响应';

  @override
  String get swashplateSettings => '斜盘设置';

  @override
  String get swashplateType => '斜盘类型';

  @override
  String get swashplateTypeDescription => '斜盘机械结构类型';

  @override
  String get swashplateColDir => '总距方向';

  @override
  String get swashplateColDirDescription => '总距正向移动对应俯仰正向';

  @override
  String get swashplateLinServo => '线性化斜盘舵机';

  @override
  String get swashplateLinServoDescription => '补偿舵机摇臂旋转导致的非线性输出';

  @override
  String get swashplateCycMax => '最大循环变距';

  @override
  String get swashplateCycMaxDescription => '斜盘最大倾斜角度对应的PWM值';

  @override
  String get vibrationSettings => '振动抑制';

  @override
  String get harmonicNotchEnable => '谐波陷波滤波器';

  @override
  String get harmonicNotchEnableDescription => '启用谐波陷波滤波器';

  @override
  String get harmonicNotchFreq => '中心频率';

  @override
  String get harmonicNotchFreqDescription => '陷波滤波器中心频率';

  @override
  String get harmonicNotchBw => '带宽';

  @override
  String get harmonicNotchBwDescription => '陷波滤波器带宽';

  @override
  String get harmonicNotchAtt => '衰减';

  @override
  String get harmonicNotchAttDescription => '陷波滤波器衰减幅度';

  @override
  String get steeringSettings => '转向设置';

  @override
  String get steeringPGain => '转向P增益';

  @override
  String get steeringPGainDescription => '转向伺服的比例增益，控制转向响应速度';

  @override
  String get steeringIGain => '转向I增益';

  @override
  String get steeringIGainDescription => '转向伺服的积分增益，用于消除稳态误差';

  @override
  String get steeringDGain => '转向D增益';

  @override
  String get steeringDGainDescription => '转向伺服的微分增益，用于减少超调';

  @override
  String get throttleTrim => '油门微调';

  @override
  String get throttleTrimDescription => '油门中位微调值，用于补偿车辆直线行驶';

  @override
  String get brakeSettings => '刹车设置';

  @override
  String get brakeRate => '刹车速率';

  @override
  String get brakeRateDescription => '刹车的减速度速率';

  @override
  String get waypointSpeed => '航点速度';

  @override
  String get turnOff => '关闭';

  @override
  String get turnOn => '启用';

  @override
  String get motorTestDisabled => '电机测试已关闭';

  @override
  String position(String lat, String lon) {
    return '位置';
  }

  @override
  String get reverse => '反向';

  @override
  String get function => '功能';

  @override
  String get center => '中位';

  @override
  String get option => '选项';

  @override
  String get frame => '机架';

  @override
  String get rc => '遥控器';

  @override
  String get sensor => '传感器';

  @override
  String get power => '电源';

  @override
  String get safety => '安全';

  @override
  String get notSet => '未设置';

  @override
  String get frameType => '机架类型';

  @override
  String get frameTypeSelection => '机架类型选择';

  @override
  String get frameModel => '机架类型';

  @override
  String get firmwareType => '固件类型';

  @override
  String get roll => '横滚';

  @override
  String get pitch => '俯仰';

  @override
  String get yaw => '偏航';

  @override
  String get throttle => '油门';

  @override
  String get aileron => '副翼';

  @override
  String get elevator => '升降舵';

  @override
  String get rudder => '方向舵';

  @override
  String get notDetected => '未检测到';

  @override
  String get notEnabled => '未启用';

  @override
  String get unhealthy => '不健康';

  @override
  String get notReady => '未准备好';

  @override
  String get ready => '已准备好';

  @override
  String get flightModeChannel => '飞行模式通道';

  @override
  String get otherChannelSwitchOptions => '其他通道开关选项';

  @override
  String get trajectoryLineColor => '轨迹线颜色';

  @override
  String get trajectoryLineWidth => '轨迹线宽度';

  @override
  String get l1ControlTurnControl => 'L1 控制 - 转向控制';

  @override
  String get maxClimb => '最大爬升(m/s)';

  @override
  String get minDescent => '最小下降(m/s)';

  @override
  String get maxDescent => '最大下降(m/s)';

  @override
  String get pitchSuppression => 'Pitch抑制';

  @override
  String get pTo => 'P 至';

  @override
  String get rollPitchSensitivity => '横滚/俯仰灵敏度';

  @override
  String get rollPitchSensitivityDescription => '如果飞行器反应较慢则向右滑动，反应太快则向左滑动。';

  @override
  String get climbSensitivityDescription => '向右滑动让爬升更激进，向左让爬升更温柔。';

  @override
  String get throttle0To100 => '油门 0-100%';

  @override
  String get unknownDevice => '未知设备';

  @override
  String get standardSerial => '标准串行';

  @override
  String get standardSerialPort => '通信端口';

  @override
  String get mayBeOccupied => '可能被占用';

  @override
  String get noUsbDevicesFound => '未找到USB设备';

  @override
  String get cannotAccessPort => '无法访问串口';

  @override
  String get refreshDeviceListFailed => '刷新串口设备列表失败';

  @override
  String get pleaseSelectUsbDevice => '请先选择USB设备';

  @override
  String get usbSerialConnectionSuccess => 'USB串口连接成功';

  @override
  String get usbSerialConnectionFailed => 'USB串口连接失败';

  @override
  String get selectFirmwareDirectory => '选择固件目录';

  @override
  String get firmwareFileNotFound => '未找到固件文件';

  @override
  String get firmwareFileOrSubdirectoryNotFound => '该目录下没有可用的固件文件或子目录';

  @override
  String get fileNameColumn => '文件名';

  @override
  String get sizeColumn => '大小';

  @override
  String get dateColumn => '日期';

  @override
  String get missionUploadSuccess => '任务上传成功';

  @override
  String missionDownloadComplete(int count) {
    return '加载完成 $count 个航点';
  }

  @override
  String get syncHomeToFcAfterUpload => '上传同步 HOME';

  @override
  String get syncHomeToFcAfterUploadTooltip =>
      '上传成功后发送 MAV_CMD_DO_SET_HOME，使飞控 RTL 参考点与任务 seq=0 一致。无 GPS 或未定位时部分固件可能拒收。';

  @override
  String get getLocationTimeout => '获取位置超时';

  @override
  String get editHomePoint => '编辑HOME点';

  @override
  String get centerDisplay => '居中显示';

  @override
  String get setHomeToMyLocation => '设为我的位置';

  @override
  String get relativeWaypointTitle => '相对航点';

  @override
  String get relativeWaypointReferenceLabel => '参考点';

  @override
  String get relativeWaypointRefHome => 'HOME';

  @override
  String get relativeWaypointRefSelected => '当前选中航点';

  @override
  String get relativeWaypointRefLast => '最后一个航点';

  @override
  String get relativeWaypointBearingLabel => '方位角（真北，°）';

  @override
  String get relativeWaypointDistanceLabel => '距离（米）';

  @override
  String get relativeWaypointTrueNorthHint => '0°=正北，90°=正东；为真北，非磁北。';

  @override
  String get relativeWaypointInvalidDistance => '请输入大于 0 的距离';

  @override
  String get relativeWaypointInvalidBearing => '请输入有效方位角（度）';

  @override
  String get relativeWaypointAddTooltip => '按方位角与距离添加航点';

  @override
  String get waypointInsertAbove => '在上方插入航点';

  @override
  String get waypointInsertBelow => '在下方插入航点';

  @override
  String get missionSelectAll => '全选航点';

  @override
  String get missionClearSelection => '取消选择';

  @override
  String get missionRotateAroundWaypoint => '绕点旋转';

  @override
  String get missionPivotWaypoint => '旋转中心航点';

  @override
  String get missionRotationAngle => '角度（°，顺时针）';

  @override
  String get missionRotationTrueNorthHint => '在地图平面内绕垂直轴旋转（俯视顺时针）。';

  @override
  String get missionNoWaypointsSelected => '请先选择航点';

  @override
  String get missionInvalidRotationAngle => '请输入有效角度（度）';

  @override
  String get missionRotateBaselineTitle => '航线旋转';

  @override
  String get missionRotatePoint1Label => '1号点';

  @override
  String get missionRotatePoint2Label => '2号点';

  @override
  String get missionRotateNorthAngleLabel => '沿北角度（°）';

  @override
  String get missionRotateNorthAngleHint => '0°=正北，90°=正东；真北顺时针。';

  @override
  String get missionRotateAction => '旋转';

  @override
  String get missionRotateBaselineTooFewPoints => '至少需要两个基准点（HOME 或航点）。';

  @override
  String get missionRotateSamePoints => '1号点与2号点不能为同一位置。';

  @override
  String get missionRotatePivotNotSelected =>
      '请先选中包含1号点的航点（若1号为 HOME 则只需选中要旋转的航点）。';

  @override
  String get missionTranslateTitle => '航线平移';

  @override
  String get missionTranslateReferenceLabel => '参考点';

  @override
  String get missionTranslateModeLabel => '平移方式';

  @override
  String get missionTranslateModePrecise => '精准移动';

  @override
  String get missionTranslateAngleLabel => '角度数值（°）';

  @override
  String get missionTranslateDistanceLabel => '相对距离（m）';

  @override
  String get missionTranslateHint => '以参考点为基准，按真北方位角与距离计算位移，再平移到已选航点。';

  @override
  String get missionTranslateAction => '平移';

  @override
  String get missionTranslateInvalidAngle => '请输入有效角度（度）';

  @override
  String get missionTranslateInvalidDistance => '请输入大于 0 的距离（米）';

  @override
  String get missionTranslateModeCoordinate => '指定经纬度';

  @override
  String get missionTranslateCoordFormatToggleTooltip => '在十进制度与度分秒之间切换';

  @override
  String get missionTranslateInvalidLon => '请输入有效经度（-180 到 180）';

  @override
  String get missionTranslateInvalidLat => '请输入有效纬度（-90 到 90）';

  @override
  String get missionTranslateInvalidDms => '请输入有效的度、分、秒';

  @override
  String get missionAdvancedSettings => '高级设置';

  @override
  String get missionAdvancedSettingsTitle => '高级设置';

  @override
  String get missionAdvancedTurnMode => '转弯方式';

  @override
  String get missionAdvancedClimbMode => '爬升方式';

  @override
  String get missionAdvancedClosedRoute => '闭合航线';

  @override
  String get missionAdvancedLoopBehavior => '循环行为';

  @override
  String get missionAdvancedLoopRepeatCount => '循环次数';

  @override
  String get missionAdvancedFinishAction => '结束行为';

  @override
  String get missionAdvancedReturnPoint => '返航点';

  @override
  String get missionAdvancedStartPoint => '起始点';

  @override
  String get missionAdvancedUploadNotAppliedHint =>
      '设置会随任务保存；闭合航线、循环与结束动作会在上传时写入任务序列；转弯/爬升效果仍因固件而异。';

  @override
  String get missionAdvancedInfiniteLoopRtlWarning =>
      '「无限循环」与结束行为「返航」组合可能不符合预期，是否继续？';

  @override
  String get missionAdvancedClosedRouteFewPointsHint => '当前航点较少，闭合航线效果可能有限。';

  @override
  String get missionTurnModeStopTurning => '停止转弯';

  @override
  String get missionTurnModeFixedPointTurn => '定点转弯';

  @override
  String get missionTurnModeCoordinated => '协调转弯';

  @override
  String get missionTurnModeAdaptiveCoordinated => '自适应协调转弯';

  @override
  String get missionTurnModeNoTurn => '不转弯';

  @override
  String get missionClimbModeCoordinated => '协调爬升';

  @override
  String get missionClimbModeSegmented => '定点爬升';

  @override
  String get missionLoopNone => '不循环';

  @override
  String get missionLoopFinite => '循环 N 次';

  @override
  String get missionLoopInfinite => '无限循环';

  @override
  String get missionFinishNone => '无';

  @override
  String get missionFinishRtl => '返航';

  @override
  String get missionFinishLoiter => '悬停';

  @override
  String get missionFinishLand => '降落';

  @override
  String get missionRefTakeoff => '起飞点';

  @override
  String get missionRefHome => 'HOME';

  @override
  String get missionRefCustom => '自定义';

  @override
  String get missionStartTakeoff => '起飞点';

  @override
  String get missionStartNearest => '距首航点最近';

  @override
  String get missionStartCustom => '指定点';

  @override
  String get missionClosedYes => '是';

  @override
  String get missionClosedNo => '否';

  @override
  String get altitudeMeters => '高度 (米)';

  @override
  String get noWaypoints => '暂无航点\n点击地图或\"添加航点\"按钮添加';

  @override
  String get loiterTurns => '盘旋圈数';

  @override
  String get loiterTime => '定时盘旋';

  @override
  String get loiterToAlt => '盘旋至高度';

  @override
  String get splineWaypoint => '样条航点';

  @override
  String get vtolTakeoff => '垂起起飞';

  @override
  String get vtolLand => '垂起降落';

  @override
  String get jump => '跳转';

  @override
  String get changeSpeed => '改变速度';

  @override
  String get missionDoChangeSpeedNoGeoSubtitle => '无经纬度（仅速度指令，非航点）';

  @override
  String get setServo => '设置舵机';

  @override
  String get digicamControl => '相机控制';

  @override
  String get imageStartCapture => '开始拍照';

  @override
  String get imageStopCapture => '停止拍照';

  @override
  String get videoStartCapture => '开始录像';

  @override
  String get videoStopCapture => '停止录像';

  @override
  String get testUpload => '测试上传';

  @override
  String get testUploadDescription =>
      '将测试上传1个航点（包含HOME点，共2个任务项）。\n\n测试位置：阳澄湖（31.4°N, 120.7°E）\n测试模式特点：\n• 无超时限制，将一直等待飞控响应\n• 用于调试MISSION_COUNT响应问题\n\n是否继续？';

  @override
  String get missionEmptyCannotUpload => '任务为空，无法上传';

  @override
  String get missionValidationFailed => '任务验证失败';

  @override
  String get showDialogError => '显示确认对话框时发生错误，请重试';

  @override
  String get fcUninitialized => '飞控未初始化';

  @override
  String get fcUninitializedDescription =>
      '飞控当前处于未初始化状态（MAV_STATE_UNINIT），这通常是由于PreArm检查失败导致。\n\n飞控可能会拒绝任务上传（返回MISSION_ACK type=15）。\n\n建议：\n• 检查并完成加速度计校准\n• 检查并完成罗盘校准（确保罗盘健康）\n• 等待GPS定位\n• 检查其他PreArm检查项\n\n是否仍然尝试上传？';

  @override
  String uploadMissionError(String error) {
    return '上传任务时发生错误: $error';
  }

  @override
  String get needAtLeast3Points => '至少需要3个点才能形成区域';

  @override
  String areaDrawingComplete(int count) {
    return '区域绘制完成，共$count个点';
  }

  @override
  String get clickMapToDrawArea => '请在地图上点击添加区域顶点（至少3个），完成后点击底部「区域」按钮生成航线';

  @override
  String get pleaseDrawAreaFirst => '请先绘制区域';

  @override
  String generatedWaypoints(int count) {
    return '已生成 $count 个航点';
  }

  @override
  String get missionEmptyCannotSave => '任务为空，无法保存';

  @override
  String get missionSaveSuccess => '任务保存成功';

  @override
  String get missionSaveFailed => '任务保存失败';

  @override
  String get missionLoadSuccess => '任务加载成功';

  @override
  String get missionLoadFailed => '任务加载失败或已取消';

  @override
  String get enterValidLatLon => '请输入有效的经纬度';

  @override
  String get latitudeRangeError => '纬度必须在-90到90之间';

  @override
  String get longitudeRangeError => '经度必须在-180到180之间';

  @override
  String parametersLoaded(int count) {
    return '已加载 $count 个参数';
  }

  @override
  String get notConnectedCannotRefresh => '未连接飞控，无法刷新参数';

  @override
  String get exitApp => '退出应用';

  @override
  String get exitConfirmDialogTitle => '退出确认';

  @override
  String get confirmExitApp => '确定要退出应用吗？';

  @override
  String get exit => '退出';

  @override
  String get armed => '已解锁';

  @override
  String get disarmed => '已锁定';

  @override
  String get readyToArm => '准备解锁';

  @override
  String get notReadyToArm => '未准备解锁';

  @override
  String get mapFollowModeEnabled => '已开启地图跟随模式';

  @override
  String get mapFollowModeDisabled => '已关闭地图跟随模式';

  @override
  String get locatedToAircraft => '已定位到飞机位置';

  @override
  String get locatedToPhone => '已定位到手机位置';

  @override
  String get locatedToDefault => '已定位到默认位置（阳澄湖）';

  @override
  String get locationPermissionDenied => '定位权限被拒绝';

  @override
  String get satelliteMap => '影像图';

  @override
  String get tianditu => '天地图';

  @override
  String get googleMap => '谷歌地图';

  @override
  String get gaodeMap => '高德地图';

  @override
  String switchedTo(String layerName) {
    return '已切换到：$layerName';
  }

  @override
  String get communicationNotConnected => '通信未连接';

  @override
  String get lockCommandSent => '已发送锁定指令\n等待飞控确认...';

  @override
  String get lockCommandFailed => '发送锁定指令失败：连接未建立或发送错误';

  @override
  String get forceLockCommandSent => '已发送强制上锁指令\n等待飞控确认...';

  @override
  String get unlockCommandSent => '已发送解锁指令\n等待飞控确认...';

  @override
  String get unlockCommandFailed => '发送解锁指令失败：连接未建立或发送错误';

  @override
  String get forceUnlockCommandSent => '已发送强制解锁指令\n等待飞控确认...';

  @override
  String get notConnectedCannotMove => '未连接飞控，无法移动';

  @override
  String get protocolNotSupportedMove => '当前协议不支持移动功能（仅支持MAVLink）';

  @override
  String get guidedModeOptions => '引导模式选项';

  @override
  String get selectAction => '选择操作：';

  @override
  String get moveToHere => '移动到此处';

  @override
  String get pauseResume => '暂停/继续';

  @override
  String get orbitFlight => '环绕飞行';

  @override
  String get aircraftNotArmed => '飞机未解锁，请先解锁';

  @override
  String get cannotGetAircraftPosition => '无法获取飞机当前位置';

  @override
  String targetTooFar(String distance) {
    return '目标位置距离飞机${distance}km，超出5km限制\n请选择距离飞机5km以内的位置';
  }

  @override
  String targetPosition(String lat, String lon) {
    return '目标位置: $lat, $lon';
  }

  @override
  String distance(String distanceM, String distanceKm) {
    return '距离: ${distanceM}m (${distanceKm}km)';
  }

  @override
  String get enterTargetAltitude => '请输入目标高度（米，相对起飞点）：';

  @override
  String get altitudeExample => '例如: 50';

  @override
  String get altitudeMustBePositive => '高度必须大于0';

  @override
  String get setGuidedModeFailed => '设置GUIDED模式失败';

  @override
  String moveCommandSent(String lat, String lon, String alt, String dist) {
    return '移动指令已发送\n位置: $lat, $lon\n高度: ${alt}m\n距离: ${dist}m';
  }

  @override
  String get moveCommandFailed => '发送移动指令失败';

  @override
  String moveFailed(String error) {
    return '移动失败: $error';
  }

  @override
  String get rtlCommandSent => '返航命令已发送';

  @override
  String get rtlCommandFailed => '返航命令发送失败';

  @override
  String rtlFailed(String error) {
    return '返航失败: $error';
  }

  @override
  String get landCommandSent => '降落命令已发送';

  @override
  String get landCommandFailed => '降落命令发送失败';

  @override
  String landFailed(String error) {
    return '降落失败: $error';
  }

  @override
  String get enterTakeoffAltitude => '请输入目标高度（米，相对起飞点）：';

  @override
  String takeoffCommandSent(String alt) {
    return '起飞命令已发送\n目标高度: ${alt}m';
  }

  @override
  String get takeoffCommandFailed => '起飞命令发送失败';

  @override
  String takeoffFailed(String error) {
    return '起飞失败: $error';
  }

  @override
  String get pause => '暂停';

  @override
  String get resume => '继续';

  @override
  String pauseCommandSent(String action) {
    return '$action命令已发送';
  }

  @override
  String pauseCommandFailed(String action) {
    return '$action命令发送失败';
  }

  @override
  String pauseFailed(String action, String error) {
    return '$action失败: $error';
  }

  @override
  String centerPosition(String lat, String lon) {
    return '中心位置: $lat, $lon';
  }

  @override
  String get enterOrbitRadius => '请输入环绕半径（米）：';

  @override
  String get radiusExample => '例如: 50';

  @override
  String get radiusMustBePositive => '半径必须大于0';

  @override
  String orbitCommandSent(String lat, String lon, String radius) {
    return '环绕命令已发送\n中心: $lat, $lon\n半径: ${radius}m';
  }

  @override
  String get orbitCommandFailed => '环绕命令发送失败';

  @override
  String orbitFailed(String error) {
    return '环绕失败: $error';
  }

  @override
  String flightModeSwitchCommandSent(String mode) {
    return '已发送飞行模式切换指令: $mode\n等待飞控确认...';
  }

  @override
  String get flightModeSwitchCommandFailed => '发送飞行模式切换指令失败：连接未建立或发送错误';

  @override
  String get djiO3O4 => '大疆O3\\O4';

  @override
  String get snailVideoTransmitter => '蜗牛图传';

  @override
  String get analogVideoTransmitter => '模拟图传';

  @override
  String get analogVtxControlTitle => '模拟图传 VTX 控制';

  @override
  String get analogVtxControlPort => 'VTX 控制串口';

  @override
  String get analogVtxNotSupported => '当前固件不支持 VTX 参数';

  @override
  String get analogVtxFrequency => '频率 (MHz)';

  @override
  String analogVtxSerialConflict(int port, String protocol) {
    return '串口 $port 已被占用（协议 $protocol），请更换 VTX 串口';
  }

  @override
  String get siyiReceiver => '思翼';

  @override
  String get confirmSetVideoTransmissionParameters => '确认设置图传参数';

  @override
  String videoTransmissionType(String type) {
    return '图传类型: $type';
  }

  @override
  String get confirmApplySettings => '确定要应用这些设置吗？';

  @override
  String get notConnectedCannotSetVideoTransmission => '未连接到飞控，无法设置图传参数';

  @override
  String videoTransmissionParametersSet(String type, int port) {
    return '图传参数已设置: $type, 端口$port';
  }

  @override
  String get notConnectedCannotSetTelemetryPort => '未连接到飞控，无法设置数传端口参数';

  @override
  String telemetryPortParametersSet(int port) {
    return '数传端口参数已设置: 端口$port';
  }

  @override
  String setRssiParametersFailed(String error) {
    return '设置RSSI参数失败: $error';
  }

  @override
  String get notConnectedCannotSetReceiverParameters => '未连接到飞控，无法设置接收机参数';

  @override
  String receiverParametersSet(String type, int port, String telemetryPort) {
    return '接收机参数已设置: $type, 端口$port$telemetryPort\n请断开USB连接，断电重启飞控以使RSSI配置生效';
  }

  @override
  String get loadingParameters => '正在加载参数...';

  @override
  String get noParameterData => '暂无参数数据\n请先加载参数';

  @override
  String serialPortProtocolSet(int portNum, String protocol) {
    return '串口$portNum协议已设置为$protocol';
  }

  @override
  String serialPortOptions(int portNum) {
    return '串口$portNum选项';
  }

  @override
  String serialPortOptionsUpdated(int portNum) {
    return '串口$portNum选项已更新';
  }

  @override
  String get helicopterSettings => '直升机设置';

  @override
  String get roverSettings => '车船设置';

  @override
  String get roverSettingsInMainMenu => '车船相关调参请打开：飞控设置 → 快速设置 →「车船设置」标签页。';

  @override
  String get roverSteeringGuideFooter =>
      '与 ArduPilot `AP_MotorsUGV::frame_type` 一致：`FRAME_TYPE` 仅 0=默认/未定义、1=Omni3、2=OmniX、3=OmniPlus、4=Omni3Mecanum。前桥阿克曼、差速履带等不属于 4/5，请保持 0 并在「输出」中配置 SERVOn_FUNCTION（如 GroundSteering、Throttle）。';

  @override
  String get roverSteeringHint0 =>
      '默认/未定义 (0)：非全向 Omni 布局（含常见阿克曼前轮转向、差速履带等）；保持此项并在输出页配置舵机/电机功能。';

  @override
  String get roverSteeringHint1 => 'Omni3 (1)：三轮全向布局，转弯半径小，可原地掉头。';

  @override
  String get roverSteeringHint2 => 'OmniX (2)：四轮麦克纳姆 X 型布置，可横移、斜行并旋转。';

  @override
  String get roverSteeringHint3 => 'OmniPlus (3)：四轮麦克纳姆 Plus 型，与 X 型辊子方向组合不同。';

  @override
  String get roverSteeringHint4 =>
      'Omni3Mecanum (4)：三轮麦克纳姆/全向组合；按 ArduPilot Rover 文档接电机与 SERVO 功能。';

  @override
  String get roverFrameTypeList0 => '默认/未定义 (0)';

  @override
  String get roverFrameTypeList1 => 'Omni3 三轮全向 (1)';

  @override
  String get roverFrameTypeList2 => 'OmniX 四轮全向 X (2)';

  @override
  String get roverFrameTypeList3 => 'OmniPlus 四轮全向 Plus (3)';

  @override
  String get roverFrameTypeList4 => 'Omni3Mecanum 三轮麦克纳姆 (4)';

  @override
  String get osdNoteRoverFirmware =>
      '车船（ArduRover）与其它 ArduPilot 车辆共用同一套 OSD 参数命名，Mission Planner 也无单独「仅 Rover」的 OSD 资源包；具体条目是否可用取决于板载 OSD 与固件编译选项。';

  @override
  String get helicopterSettingsInMainMenu => '直升机专用设置可在主设置界面的\"直升机设置\"菜单中找到';

  @override
  String get hdVideoTransmissionType => '高清图传类型';

  @override
  String get videoTransmissionPortSettings => '图传端口设置';

  @override
  String portNumber(int port) {
    return '端口$port';
  }

  @override
  String get receiverType => '接收机类型';

  @override
  String get receiverPort => '接收机端口';

  @override
  String get telemetryPort => '数传端口';

  @override
  String get noneOption => '无';

  @override
  String get takeoffAltitude => '抛飞高度';

  @override
  String get takeoffDistance => '抛飞距离';

  @override
  String get takeoffLevelAltitude => '抛飞平飞高度';

  @override
  String get takeoffLevelPitch => '抛飞平飞俯仰角';

  @override
  String get meters => '米';

  @override
  String get degrees => '度';

  @override
  String get takeoffAltitudeDescription => '自动抛飞时达到的目标高度';

  @override
  String get takeoffDistanceDescription => '固定翼模式下抛飞滑跑的目标距离';

  @override
  String get takeoffLevelAltitudeDescription => '固定翼模式下抛飞后平飞的目标高度';

  @override
  String get takeoffLevelPitchDescription => '固定翼模式下抛飞后平飞的俯仰角度';

  @override
  String get confirmSetReceiverParameters => '确认设置接收机参数';

  @override
  String receiverClearOtherRcinPortsHint(String ports) {
    return '将清除以下串口 RCIN 配置: $ports';
  }

  @override
  String receiverTypeLabel(String type) {
    return '接收机类型: $type';
  }

  @override
  String receiverPortLabel(int port) {
    return '接收机端口: $port';
  }

  @override
  String telemetryPortLabel(int port) {
    return '数传端口: $port';
  }

  @override
  String get vistaSkyEnd => 'Vista天空端';

  @override
  String get takeoffMinAcceleration => '抛飞最小加速度';

  @override
  String get rtlAltitude => '返航高度';

  @override
  String get rtlAltitudeReference => '返航高度参考系';

  @override
  String get finalLoiterAltitude => '最终盘旋高度:';

  @override
  String get takeoffMinAccelerationDescription => '固定翼模式下抛飞所需的最小加速度';

  @override
  String get rtlAltitudeDescription => '返航模式下的目标高度（固定翼：0-1000米，默认100米）';

  @override
  String get rtlAltitudeReferenceDescription =>
      '返航高度参考系：0=相对HOME，1=相对地形（固定翼专用）';

  @override
  String get finalLoiterAltitudeDescription =>
      '最终盘旋高度（固定翼：0-1000米，0表示直接降落，默认0）';

  @override
  String get cmPerS2 => '厘米/秒²';

  @override
  String get takeoffMaxThrottle => '抛飞最大油门';

  @override
  String get takeoffMaxThrottleDescription => '自动抛飞时允许的最大油门百分比';

  @override
  String get rtlLoiterTime => '返航盘旋时间';

  @override
  String get rtlLoiterTimeDescription => '返航后在HOME上空盘旋时间（固定翼：0-3600秒，默认0）';

  @override
  String get autoLand => '自动降落';

  @override
  String get autoLandDescription =>
      '自动开始降落序列（固定翼：0=禁用，1=启用，2=仅在有DO_LAND_START任务项时启用）';

  @override
  String get descentSpeedDescription => '最终下降速度（固定翼：0.5-5米/秒，默认2米/秒）';

  @override
  String get rtlLoiterRadius => '返航盘旋半径';

  @override
  String get rtlLoiterRadiusDescription => '返航到达返航点后的盘旋半径（多旋翼）';

  @override
  String get loiterRadius => '盘旋半径';

  @override
  String get loiterRadiusDescription => '盘旋半径（固定翼单位为米，多旋翼单位为厘米）';

  @override
  String get navL1Period => '导航L1周期';

  @override
  String get navL1PeriodDescription => '固定翼模式下L1导航控制器的周期';

  @override
  String get centimeters => '厘米';

  @override
  String get metersPerSecond => '米/秒';

  @override
  String get metersOrCentimeters => '米/厘米';

  @override
  String get degreesPerSecond => '度/秒';

  @override
  String get percent => '%';

  @override
  String get secondsUnit => '秒';

  @override
  String get milliseconds => '毫秒';

  @override
  String get inputValue => '输入值';

  @override
  String get maxTiltAngle => '最大倾转角度';

  @override
  String get maxTiltAngleDescription => '倾转旋翼机电机的最大倾斜角度，确保在转换过程中不会超过安全角度';

  @override
  String get tiltRateUp => '倾转速率向上';

  @override
  String get tiltRateUpDescription => '倾转旋翼机电机的向上倾斜速率';

  @override
  String get tiltRateDown => '倾转速率向下';

  @override
  String get tiltRateDownDescription => '倾转旋翼机电机的向下倾斜速率';

  @override
  String get tiltMask => '倾转电机掩码';

  @override
  String get tiltMaskDescription =>
      '用于倾转旋翼机，指定哪些电机具有倾斜功能。位掩码：1=电机1, 2=电机2, 4=电机3, 8=电机4等';

  @override
  String get tiltType => '倾转旋翼类型';

  @override
  String get tiltTypeDescription =>
      '倾转旋翼类型（Q_TILT_MASK 非零时生效）：0=连续倾转, 1=二态倾转, 2=偏航矢量倾转, 3=双旋翼倾转';

  @override
  String get tiltYawAngle => '倾转偏航角度';

  @override
  String get tiltYawAngleDescription =>
      '垂直起降模式下倾转舵机最小输出对应的倾斜角度。需配合Q_TILT_TYPE=2使用，以启用倾转机（如倾转四旋/三旋等）的偏航矢量控制；同时用于限制双旋翼倾转（Q_TILT_TYPE=3）在垂直起降模式下的前向运动范围。';

  @override
  String get transitionTime => '转换时间';

  @override
  String get transitionTimeDescription => '从固定翼模式转换到旋翼模式（或反之）所需的时间';

  @override
  String get backTransitionTime => '反向转换时间';

  @override
  String get backTransitionTimeDescription => '从旋翼模式转换回固定翼模式所需的时间';

  @override
  String get transitionMaxPitch => '转换最大俯仰角';

  @override
  String get transitionMaxPitchDescription => '转换过程中的最大俯仰角度限制';

  @override
  String get transitionDeceleration => '转换减速度';

  @override
  String get transitionDecelerationDescription => '转换过程中的减速度';

  @override
  String get multirotorModeSpeed => '多旋翼模式速度';

  @override
  String get multirotorModeSpeedDescription => '从固定翼模式转换到多旋翼模式的最大空速';

  @override
  String get fixedWingModeSpeed => '固定翼模式速度';

  @override
  String get fixedWingModeSpeedDescription => '从多旋翼模式转换到固定翼模式的最小空速';

  @override
  String get fixedWingModeMinAltitude => '固定翼模式最小高度';

  @override
  String get fixedWingModeMinAltitudeDescription => '从多旋翼模式转换到固定翼模式的最小高度';

  @override
  String get verticalForwardAltitude => '垂直前飞高度';

  @override
  String get verticalForwardAltitudeDescription => '垂直前飞模式的高度';

  @override
  String get verticalForwardGain => '垂直前飞增益';

  @override
  String get verticalForwardGainDescription => '垂直前飞模式的增益系数';

  @override
  String get assistAngle => '辅助角度';

  @override
  String get assistAngleDescription => '固定翼模式下启用多旋翼辅助的最大俯仰角，超过此角度时启用多旋翼辅助';

  @override
  String get assistSpeed => '辅助速度';

  @override
  String get assistSpeedDescription => '固定翼模式下启用VTOL电机辅助的最小空速阈值';

  @override
  String get assistAltitude => '辅助高度';

  @override
  String get assistAltitudeDescription => '启用多旋翼辅助的高度阈值';

  @override
  String get assistDelay => '辅助延迟';

  @override
  String get assistDelayDescription => '启用多旋翼辅助的延迟时间';

  @override
  String get landSpeed => '降落速度';

  @override
  String get landSpeedDescription => 'VTOL模式下垂直降落时的下降速度';

  @override
  String get finalLandSpeed => '最终降落速度';

  @override
  String get finalLandSpeedDescription => 'VTOL模式下接近地面时的最终下降速度';

  @override
  String get finalLandAltitude => '最终降落高度';

  @override
  String get finalLandAltitudeDescription => '开始最终降落阶段的高度';

  @override
  String get landAngle => '降落角度';

  @override
  String get landAngleDescription => 'VTOL模式下降落时的最大俯仰角度';

  @override
  String get landAltitudeChangeRate => '降落高度变化率';

  @override
  String get landAltitudeChangeRateDescription => '降落过程中的高度变化率';

  @override
  String get landIceCut => '降落ICE切断';

  @override
  String get landIceCutDescription => '降落时是否切断ICE（内燃机）';

  @override
  String get idleAfterArm => '解锁后怠速';

  @override
  String get idleAfterArmDescription =>
      'MOT_SPIN_ARM / Q_M_SPIN_ARM 与 Mission Planner 一致为油门行程归一化 0～1：例如 10%请输入 0.1，勿输入整十。机上若误存为约 10/15 等量级的错误值请到参数页÷100或在本页改回小数后再保存。';

  @override
  String get motorMinSpeed => '电机最小转速';

  @override
  String get motorMinSpeedDescription =>
      'MOT_SPIN_MIN / Q_M_SPIN_MIN（0～1）；例如 15%请输入 0.15。勿误填整数百分数以防油门过大。';

  @override
  String get motorMaxSpeed => '电机最大转速';

  @override
  String get motorMaxSpeedDescription =>
      'MOT_SPIN_MAX / Q_M_SPIN_MAX（0～1）；例如 95%请输入 0.95。勿误填整数以防映射错误。';

  @override
  String get hoverThrottle => '悬停油门值';

  @override
  String get hoverThrottleDescription =>
      'MOT_THST_HOVER / Q_M_THST_HOVER（0～1）；';

  @override
  String get hoverLearnTime => '悬停油门学习';

  @override
  String get hoverLearnTimeDescription =>
      '0=禁用，1=飞行中仅学习（不写入参数），2=学习并保存到 Q_M_THST_HOVER';

  @override
  String get motorMinPwm => '电机最小PWM';

  @override
  String get motorMinPwmDescription => '电机的最小PWM值（通常1000）';

  @override
  String get motorMaxPwm => '电机最大PWM';

  @override
  String get motorMaxPwmDescription => '电机的最大PWM值（通常2000）';

  @override
  String get throttleCurveExpo => '油门曲线';

  @override
  String get throttleCurveExpoDescription => '油门曲线指数（0-1），影响中段油门灵敏度';

  @override
  String get yawHeadroom => '偏航余量';

  @override
  String get yawHeadroomDescription => '偏航控制余量（度/秒），保证偏航有足够调节空间';

  @override
  String get rollRateMax => '横滚最大速率';

  @override
  String get rollRateMaxDescription => '横滚轴最大角速率（度/秒）';

  @override
  String get pitchRateMax => '俯仰最大速率';

  @override
  String get pitchRateMaxDescription => '俯仰轴最大角速率（度/秒）';

  @override
  String get yawRateMax => '偏航最大速率';

  @override
  String get yawRateMaxDescription => '偏航轴最大角速率（度/秒）';

  @override
  String get motorPwmType => '电机PWM类型';

  @override
  String get motorPwmTypeDescription => '电机PWM信号类型（如DSHOT、PWM等）';

  @override
  String get multirotorModeMaxAngle => '多旋翼模式最大角度';

  @override
  String get multirotorModeMaxAngleDescription => '多旋翼模式下的最大倾斜角度（值×100=实际角度）';

  @override
  String get multirotorModeMaxPitch => '多旋翼模式最大俯仰角';

  @override
  String get multirotorModeMaxPitchDescription => '多旋翼模式下的最大俯仰角度';

  @override
  String get multirotorModeAngle => '多旋翼模式角度';

  @override
  String get multirotorModeAngleDescription => '从固定翼模式转换到多旋翼模式的最大俯仰角';

  @override
  String get loiterSpeedDescription => 'VTOL模式下悬停时的水平移动速度';

  @override
  String get loiterRadiusVtol => '悬停半径';

  @override
  String get loiterRadiusVtolDescription =>
      'VTOL模式下悬停时，飞机围绕目标点保持位置的最大允许半径（单位：厘米）。飞机会在以目标点为圆心、此半径为半径的圆形区域内调整位置。';

  @override
  String get loiterMaxAcceleration => '悬停最大加速度';

  @override
  String get loiterMaxAccelerationDescription => '悬停模式下的最大加速度';

  @override
  String get loiterMaxAngle => '悬停最大角度';

  @override
  String get loiterMaxAngleDescription => '悬停模式下的最大倾斜角度';

  @override
  String get loiterBrakeAcceleration => '悬停制动加速度';

  @override
  String get loiterBrakeAccelerationDescription => '悬停制动时的加速度';

  @override
  String get loiterBrakeDelay => '悬停制动延迟';

  @override
  String get loiterBrakeDelayDescription => '悬停制动前的延迟时间';

  @override
  String get loiterBrakeJerk => '悬停制动急动度';

  @override
  String get loiterBrakeJerkDescription => '悬停制动时的急动度';

  @override
  String get loiterMinAltitude => '悬停最小高度';

  @override
  String get loiterMinAltitudeDescription => '悬停模式下的最小高度';

  @override
  String get loiterMaxAltitude => '悬停最大高度';

  @override
  String get loiterMaxAltitudeDescription => 'VTOL模式下允许的最大悬停高度';

  @override
  String get rtlAltitudeVtol => '返航高度';

  @override
  String get rtlAltitudeVtolDescription => 'VTOL模式下返航时上升到的安全高度';

  @override
  String get rtlMinAltitude => '返航最小高度';

  @override
  String get rtlMinAltitudeDescription => '返航模式下的最小高度限制';

  @override
  String get rtlSpeed => '返航速度';

  @override
  String get rtlSpeedDescription => '返航模式下的目标空速';

  @override
  String get rtlMode => '返航模式';

  @override
  String get rtlModeDescription =>
      'Q_RTL_MODE（与固件一致）：0=禁用；1=启用（进入 RTL 点半径内切换 QRTL）；2=VTOL 进近；3=始终 QRTL';

  @override
  String get maxVerticalVelocity => '最大垂直速度';

  @override
  String get maxVerticalVelocityDescription => 'VTOL模式下允许的最大上升/下降速度';

  @override
  String get maxZAxisAcceleration => '最大Z轴加速度';

  @override
  String get maxZAxisAccelerationDescription => 'VTOL模式下允许的最大垂直加速度';

  @override
  String get waypointSpeedDescription => '航点导航模式下的水平移动速度';

  @override
  String get waypointSpeedUp => '航点上升速度';

  @override
  String get waypointSpeedUpDescription => '航点导航模式下的上升速度';

  @override
  String get waypointSpeedDown => '航点下降速度';

  @override
  String get waypointSpeedDownDescription => '航点导航模式下的下降速度';

  @override
  String get waypointRadius => '航点半径';

  @override
  String get waypointRadiusDescription => '航点导航时到达航点的半径（区别于盘旋半径）';

  @override
  String get waypointAcceleration => '航点加速度';

  @override
  String get waypointAccelerationDescription => '航点导航时的水平加速度';

  @override
  String get waypointZAxisAcceleration => '航点Z轴加速度';

  @override
  String get waypointZAxisAccelerationDescription => '航点导航时的垂直加速度';

  @override
  String get waypointJerk => '航点急动度';

  @override
  String get waypointJerkDescription => '航点导航时的急动度';

  @override
  String get waypointTerrainMargin => '航点地形边距';

  @override
  String get waypointTerrainMarginDescription => '航点导航时与地形的安全边距';

  @override
  String get degreesTimes100 => '度×100';

  @override
  String get cmPerS => '厘米/秒';

  @override
  String currentWingspan(String wingspan) {
    return '当前翼展: $wingspan';
  }

  @override
  String get tecsControl => 'TECS控制（能量管理系统）';

  @override
  String get tecsTimeConstant => 'TECS时间常数';

  @override
  String get tecsTimeConstantDescription => '总能量控制系统的时间常数';

  @override
  String get speedWeight => '速度权重';

  @override
  String get speedWeightDescription => 'TECS控制器中速度与高度的权重比例';

  @override
  String get maxPitchAngle => '最大俯仰角';

  @override
  String get maxPitchAngleDescription => '飞机允许的最大俯仰角度';

  @override
  String get minPitchAngle => '最小俯仰角';

  @override
  String get minPitchAngleDescription => '飞机允许的最小俯仰角度';

  @override
  String get maxClimbRate => '最大爬升率';

  @override
  String get maxClimbRateDescription => 'TECS允许的最大爬升速度';

  @override
  String get maxDescentRate => '最大下降率';

  @override
  String get maxDescentRateDescription => 'TECS允许的最大下降速度';

  @override
  String get altitudeControlFrequency => '高度控制频率';

  @override
  String get altitudeControlFrequencyDescription => 'TECS高度控制器的频率';

  @override
  String get navL1Damping => 'L1阻尼系数';

  @override
  String get navL1DampingDescription => 'L1导航控制器的阻尼系数';

  @override
  String get crossTrackIntegral => '交叉跟踪积分';

  @override
  String get crossTrackIntegralDescription => 'L1导航交叉跟踪的积分增益';

  @override
  String get maxRollAngle => '最大横滚角';

  @override
  String get maxRollAngleDescription => '飞机允许的最大横滚角度';

  @override
  String get angleMax => '自稳模式最大角度';

  @override
  String get angleMaxDescription => '自稳模式下允许的最大倾斜角度';

  @override
  String get pitchRateP => '俯仰速率P';

  @override
  String get pitchRatePDescription => '俯仰角速率控制的P增益';

  @override
  String get pitchRateI => '俯仰速率I';

  @override
  String get pitchRateIDescription => '俯仰角速率控制的I增益';

  @override
  String get pitchRateD => '俯仰速率D';

  @override
  String get pitchRateDDescription => '俯仰角速率控制的D增益';

  @override
  String get pitchRateFF => '俯仰速率前馈';

  @override
  String get pitchRateFFDescription => '俯仰角速率控制的前馈增益';

  @override
  String get pitchRateIMax => '俯仰速率I限制';

  @override
  String get pitchRateIMaxDescription => '俯仰角速率控制的积分限制';

  @override
  String get rollRateP => '横滚速率P';

  @override
  String get rollRatePDescription => '横滚角速率控制的P增益';

  @override
  String get rollRateI => '横滚速率I';

  @override
  String get rollRateIDescription => '横滚角速率控制的I增益';

  @override
  String get rollRateD => '横滚速率D';

  @override
  String get rollRateDDescription => '横滚角速率控制的D增益';

  @override
  String get rollRateFF => '横滚速率前馈';

  @override
  String get rollRateFFDescription => '横滚角速率控制的前馈增益';

  @override
  String get rollRateIMax => '横滚速率I限制';

  @override
  String get rollRateIMaxDescription => '横滚角速率控制的积分限制';

  @override
  String get pitchToServoP => '俯仰到舵机P';

  @override
  String get pitchToServoPDescription => '俯仰角到舵机输出的P增益';

  @override
  String get pitchTimeConstant => '俯仰时间常数';

  @override
  String get pitchTimeConstantDescription => '俯仰角到舵机输出的时间常数';

  @override
  String get pitchMaxRiseRate => '俯仰最大上升速率';

  @override
  String get pitchMaxRiseRateDescription => '俯仰舵机的最大上升速率';

  @override
  String get pitchMaxDescentRate => '俯仰最大下降速率';

  @override
  String get pitchMaxDescentRateDescription => '俯仰舵机的最大下降速率';

  @override
  String get rollToServoP => '横滚到舵机P';

  @override
  String get rollToServoPDescription => '横滚角到舵机输出的P增益';

  @override
  String get rollTimeConstant => '横滚时间常数';

  @override
  String get rollTimeConstantDescription => '横滚角到舵机输出的时间常数';

  @override
  String get rollMaxRate => '横滚最大速率';

  @override
  String get rollMaxRateDescription => '横滚舵机的最大速率';

  @override
  String get yawRollCoordination => '偏航横滚协调';

  @override
  String get yawRollCoordinationDescription => '偏航控制中横滚协调的比例';

  @override
  String get yawIntegral => '偏航积分';

  @override
  String get yawIntegralDescription => '偏航控制的积分增益';

  @override
  String get yawDamping => '偏航阻尼';

  @override
  String get yawDampingDescription => '偏航控制的阻尼系数';

  @override
  String get yawIMax => '偏航I限制';

  @override
  String get yawIMaxDescription => '偏航控制的积分限制';

  @override
  String get pidRateControl => 'PID速率控制（俯仰和横滚速率PID）';

  @override
  String currentFrameType(String type) {
    return '当前机架类型: $type';
  }

  @override
  String get frameTypeNotSet => '机架类型未设置';

  @override
  String unknownFrameType(int value) {
    return '未知 ($value)';
  }

  @override
  String inferredSize(String label, String range) {
    return '推断尺寸: $label ($range)';
  }

  @override
  String get sizeCategory => '尺寸分类';

  @override
  String get configurePresetParameters => '配置预设参数';

  @override
  String recommended(String value) {
    return '推荐: $value';
  }

  @override
  String get autoDetecting => '自动检测中...';

  @override
  String get pleaseSelectFlightControllerModel => '请先选择飞控型号';

  @override
  String get flightControllerManualNotAvailable => '该飞控暂未提供飞控说明书';

  @override
  String get redetect => '重新检测';

  @override
  String get missionSimHudTitle => '任务模拟';

  @override
  String get missionSimStatePaused => '暂停';

  @override
  String get missionSimStateRunning => '运行中';

  @override
  String get missionSimHudWp => '航点';

  @override
  String get missionSimHudGs => '地速';

  @override
  String get missionSimHudAlt => '高度';

  @override
  String get missionSimHudTime => '时间';

  @override
  String get missionSimHudProgress => '进度';

  @override
  String get missionSimPreviewNote => '预览提示';

  @override
  String get missionSimCompletedHint => '模拟完成';

  @override
  String get missionSimNoPath => '无路径';

  @override
  String get missionSimFlightTitle => '飞行模拟';

  @override
  String get missionSimVehicle => '载具类型';

  @override
  String get missionSimVehicleMultirotor => '多旋翼';

  @override
  String get missionSimVehicleFixedWing => '固定翼';

  @override
  String get missionSimVehicleVtol => '垂起';

  @override
  String missionSimSpeedMultiplier(Object multiplier) {
    return '${multiplier}x 速度';
  }

  @override
  String get missionSimResume => '继续';

  @override
  String get missionSimPause => '暂停';

  @override
  String get missionSimFollowMap => '跟随地图';

  @override
  String get missionSimStart => '开始模拟';

  @override
  String get missionSimStop => '停止';

  @override
  String get missionSimReset => '重置';

  @override
  String get missionInsertTakeoffLoiter => '插入起飞盘旋';

  @override
  String get missionInsertLandingLoiter => '插入降落盘旋';

  @override
  String get missionInsertFixedWingLandingPattern => '插入固定翼着陆航线';

  @override
  String get missionSimToolbar => '模拟工具栏';

  @override
  String missionLoiterTemplateInserted(Object template) {
    return '已插入 $template';
  }

  @override
  String get missionFixedWingLandingDistanceTooSmall => '着陆距离过小';

  @override
  String get missionFixedWingLandingInvalidOptionalAlt => '可选高度输入无效';

  @override
  String get missionFixedWingLandingPatternSubtitle => '配置固定翼着陆航线';

  @override
  String get missionLatitudeShort => '纬度';

  @override
  String get missionLongitudeShort => '经度';

  @override
  String get missionFixedWingLandingFinalApproachBearing => '最后进近航向（度）';

  @override
  String get missionFixedWingLandingDistLandToApproach => '着陆点到进近点距离（米）';

  @override
  String get missionFixedWingLandingDistApproachToPreApproach =>
      '进近点到预进近点距离（米）';

  @override
  String get missionFixedWingLandingCollinearHint => '着陆点/进近点/预进近点建议尽量共线';

  @override
  String get missionLandingLoiterAltLabel => '降落盘旋高度（米）';

  @override
  String get missionLoiterRadiusLabel => '盘旋半径（米）';

  @override
  String get missionLoiterClockwise => '顺时针';

  @override
  String get missionFixedWingLandingHeadingToNext => '飞向下一点航向（度）';

  @override
  String get missionFixedWingLandingXtrackLabel => '横向偏差限制（米）';

  @override
  String get missionFixedWingLandingPreLoiterTitle => '预着陆盘旋';

  @override
  String get missionFixedWingLandingPreLoiterSubtitle => '在最后进近前可选盘旋';

  @override
  String get missionFixedWingLandingPreLoiterDistance => '预盘旋偏移距离（米）';

  @override
  String get missionFixedWingLandingPreLoiterTurns => '预盘旋圈数';

  @override
  String get missionFixedWingLandingPreLoiterAltOptional => '预盘旋高度（可选，米）';

  @override
  String get missionLandAbortAltLabel => '复飞高度（米）';

  @override
  String get missionTakeoffLoiterSheetTitle => '起飞盘旋设置';

  @override
  String get missionLandingLoiterSheetTitle => '降落盘旋设置';

  @override
  String get missionTakeoffLoiterSheetSubtitle => '配置起飞后可选盘旋参数';

  @override
  String get missionLandingLoiterSheetSubtitle => '配置降落前盘旋与复飞参数';

  @override
  String get missionTakeoffClimbAltLabel => '起飞爬升高度（米）';

  @override
  String get missionTakeoffLoiterAltLabel => '起飞盘旋高度（米）';

  @override
  String get missionTakeoffLoiterNorthOffsetLabel => '起飞盘旋北向偏移（米）';

  @override
  String get missionOptionalWgs84Title => '可选 WGS84 坐标';

  @override
  String get missionLandingLoiterSouthOffsetLabel => '降落盘旋南向偏移（米）';

  @override
  String get frameClass => '机架类别';

  @override
  String currentValueInvalid(String value) {
    return '当前值: $value (无效)';
  }

  @override
  String get pleaseSelect => '请选择';

  @override
  String get descriptionLabel => '说明';

  @override
  String get pendingSupport => '待支持';

  @override
  String get frameTypeSettingDescription =>
      '机架类型设置会影响飞控的控制参数和飞行特性。请根据实际使用的机架类型进行选择。';

  @override
  String get singleEngineTail => '单发平尾';

  @override
  String get singleEngineVTail => '单发V尾';

  @override
  String get singleEngineFlyingWing => '单发飞翼';

  @override
  String get dualEngineTail => '双发平尾';

  @override
  String get dualEngineVTail => '双发V尾';

  @override
  String get twoAxisTilt => '两轴倾转';

  @override
  String get singleEngineFixedWing => '单发固定翼';

  @override
  String get dualEngineFixedWing => '双发固定翼';

  @override
  String get vtolFixedWing => '垂起固定翼';

  @override
  String get singleEngineTailDescription =>
      '单发平尾固定翼：\n\n接口说明：\n- 主翼：2个舵机（副翼控制）\n- 尾翼：2个舵机（升降舵和方向舵）\n- 发动机：1个电机/引擎\n- 适用场景：标准固定翼飞机，适合初学者';

  @override
  String get singleEngineVTailDescription =>
      '单发V尾固定翼：\n\n接口说明：\n- 主翼：2个舵机（副翼控制）\n- V尾：2个舵机（混合控制升降和方向）\n- 发动机：1个电机/引擎\n- 适用场景：V型尾翼设计，结构简洁';

  @override
  String get singleEngineFlyingWingDescription =>
      '单发飞翼固定翼：\n\n接口说明：\n- 飞翼：2-4个舵机（升降副翼混合控制）\n- 发动机：1个电机/引擎\n- 适用场景：无尾翼设计，低阻力，适合高速飞行';

  @override
  String get dualEngineTailDescription =>
      '双发平尾固定翼：\n\n接口说明：\n- 主翼：2个舵机（副翼控制）\n- 尾翼：2个舵机（升降舵和方向舵）\n- 发动机：2个电机/引擎（左右各一）\n- 适用场景：双发设计，推力更大，适合大型固定翼';

  @override
  String get dualEngineVTailDescription =>
      '双发V尾固定翼：\n\n接口说明：\n- 主翼：2个舵机（副翼控制）\n- V尾：2个舵机（混合控制升降和方向）\n- 发动机：2个电机/引擎（左右各一）\n- 适用场景：双发V尾设计，结合双发推力和V尾优势';

  @override
  String get twoAxisTiltDescription =>
      '两轴倾转固定翼：\n\n接口说明：\n- 倾转旋翼：2个可倾转电机（机翼两侧）\n- 主翼：2个舵机（副翼控制）\n- 适用场景：简化倾转设计，垂直起降+固定翼飞行';

  @override
  String get detectedVtolMode => '检测到垂起模式';

  @override
  String fcInVtolMode(String frameType) {
    return '当前飞控处于垂起模式（Q_ENABLE = 1）。\n\n要设置$frameType固定翼参数，请按以下步骤操作：\n';
  }

  @override
  String get step1DisableQEnable => '1. 点击下方按钮设置 Q_ENABLE = 0';

  @override
  String get step2WaitReboot => '2. 等待飞控重启（约10-30秒）';

  @override
  String step3ClickAgain(String frameType) {
    return '3. 重启完成后，请再次点击\"$frameType\"进行参数写入\n\n';
  }

  @override
  String get setQEnableToZero => '是否现在设置 Q_ENABLE = 0？';

  @override
  String settingQEnableFailed(String error) {
    return '设置Q_ENABLE失败: $error';
  }

  @override
  String willSetServoFunctions(String functions) {
    return '将设置以下舵机功能：\n\n$functions';
  }

  @override
  String get cannotGetConfiguration => '无法获取配置';

  @override
  String parametersSetSuccessfully(String frameType, String summary) {
    return '$frameType参数设置成功！\n\n$summary';
  }

  @override
  String parameterSettingFailed(String error) {
    return '参数设置失败: $error';
  }

  @override
  String get notConnectedCannotSetParameters => '未连接，无法设置参数';

  @override
  String get fcRebootComplete => '飞控重启完成，正在自动加载最新参数...';

  @override
  String get rebootTimeout => '等待重启超时，请手动检查连接状态并刷新参数';

  @override
  String servoChannelsSet(int success, int total) {
    return '舵机通道已设置（$success/$total）';
  }

  @override
  String flightModePresetSet(int count) {
    return '飞行模式预设已设置（$count个）';
  }

  @override
  String powerPresetSet(int count) {
    return '电源设置预设已设置（$count个）';
  }

  @override
  String failsafePresetSet(int count) {
    return '失控保护预设已设置（$count个）';
  }

  @override
  String servoChannelsSetCount(int count) {
    return '舵机通道已设置（$count）';
  }

  @override
  String preArmParametersSet(int count) {
    return 'PreArm必需参数已设置（$count/3）';
  }

  @override
  String pidPresetSet(int count) {
    return 'PID参数预设已设置（$count个）';
  }

  @override
  String armingPresetSet(int count) {
    return '解锁安全预设已设置（$count个）';
  }

  @override
  String navigationPresetSet(int count) {
    return '导航参数预设已设置（$count个）';
  }

  @override
  String get needToEnableVtol => '需要先启用垂起功能';

  @override
  String get qEnableNotSetToOne => '检测到Q_ENABLE参数未设置为1。\n\n';

  @override
  String get pleaseFollowSteps => '请按以下步骤操作：\n';

  @override
  String get step1SetQEnableToOne => '1. 将 Q_ENABLE 设置为 1';

  @override
  String step3ClickAgainVtol(String frameType) {
    return '3. 重启完成后，请再次点击\"$frameType\"进行参数写入\n\n';
  }

  @override
  String get setQEnableToOne => '是否现在设置Q_ENABLE = 1？';

  @override
  String get y3VtolTail => 'Y3垂起(平尾)';

  @override
  String get y3VtolVTail => 'Y3垂起(V尾)';

  @override
  String get fourPlusOneVtol => '4+1垂起（平尾）';

  @override
  String get fourPlusTwoTilt => '4+2倾转';

  @override
  String get y3VtolTailDescription =>
      'Y3垂起(平尾)固定翼：\n\n接口说明：\n- 垂直起降：3个电机（Y型布局）\n- 主翼：2个舵机（副翼控制）\n- 尾翼：2个舵机（升降舵和方向舵）\n- 推进：1个电机/引擎（尾部）\n- 倾转：2个倾转舵机\n- 适用场景：垂直起降，无需跑道，适合复杂地形';

  @override
  String get y3VtolVTailDescription =>
      'Y3垂起(V尾)固定翼：\n\n接口说明：\n- 垂直起降：3个电机（Y型布局）\n- 主翼：2个舵机（副翼控制）\n- V尾：2个舵机（混合控制升降和方向）\n- 适用场景：Y3型垂直起降+V尾固定翼巡航';

  @override
  String get fourPlusOneVtolDescription =>
      '4+1垂起（平尾）固定翼：\n\n接口说明：\n- 垂直起降：4个电机（四旋翼布局）\n- 主翼：2个舵机（副翼控制）\n- 尾翼：2个舵机（升降舵+方向舵）\n- 推进：1个电机/引擎（尾部推进）\n- 适用场景：四旋翼垂直起降+固定翼巡航，兼顾两种模式优势';

  @override
  String get fourPlusTwoTiltDescription =>
      '4+2倾转（平尾）固定翼：\n\n接口说明：\n- 垂直起降：4个电机（前两个倾转，后两个固定）\n- 主翼：2个舵机（副翼控制）\n- 尾翼：2个舵机（升降舵和方向舵）\n- 适用场景：倾转旋翼设计，垂直起降+固定翼巡航';

  @override
  String get cannotSendRebootCommand => '无法发送重启命令，请检查连接状态';

  @override
  String frameParameterConfigNotImplemented(String frameType) {
    return '$frameType 参数设置功能待实现';
  }

  @override
  String get notConnectedCannotReboot => '未连接，无法重启飞控';

  @override
  String get cannotRebootDuringCalibration => '校准进行中，请先取消或完成校准后再重启飞控。';

  @override
  String get rebootCommandFailed => '重启命令发送失败';

  @override
  String fcRebootCompleteReloadParams(String frameType) {
    return '飞控重启完成，正在自动加载参数...\n\n请再次点击\"$frameType\"进行参数写入';
  }

  @override
  String get rebootTimeoutCheckConnection => '等待重启超时，请手动检查连接状态';

  @override
  String get cannotGetPresetConfig => '无法获取该机架类型的预设配置';

  @override
  String get willApplyPresetParameters => '将应用以下预设参数：';

  @override
  String get apply => '应用';

  @override
  String get baseParameters => '基础参数';

  @override
  String get motorParameters => '电机参数';

  @override
  String get filterParameters => '滤波器参数';

  @override
  String get safetyParameters => '安全参数';

  @override
  String get pidParameters => 'PID参数';

  @override
  String get pidNoSuggestedParametersForExport => '没有可导出的建议参数';

  @override
  String get pidTemporaryFileCreatedAndOpenAttempted => '已生成临时文件并尝试打开';

  @override
  String pidExportFailed(String error) {
    return '导出失败: $error';
  }

  @override
  String get pidNoWritableFinalSuggestions => '没有可写入的最终建议参数，或当前正在写入中';

  @override
  String get pidCrsfNotSupportParameterWrite => 'CRSF 协议不支持参数写入';

  @override
  String get pidFcNotConnectedConnectMavlinkFirst =>
      '飞控未连接，请先通过 MAVLink 连接后再写入';

  @override
  String pidTotalItems(int count) {
    return '\n... 共 $count 项';
  }

  @override
  String get pidConfirmWriteToFlightController => '确认写入飞控';

  @override
  String pidWriteToFcRiskPrompt(int count, String preview) {
    return '将通过 MAVLink 向当前连接的飞控写入 $count 项最终建议参数（RAM 立即生效）。\n\n请再次确认机型、连接状态和参数值，错误写入可能带来飞行风险。\n\n预览：\n$preview';
  }

  @override
  String get pidConfirmWrite => '确认写入';

  @override
  String get pidFcNotConnectedCannotWrite => '飞控未连接，无法写入';

  @override
  String get navigationParameters => '导航参数';

  @override
  String get armingParameters => '解锁参数';

  @override
  String get multirotorLabel => '多旋翼 (Multirotor)';

  @override
  String get fixedWingLabel => '固定翼 (Fixed Wing)';

  @override
  String get helicopterLabel => '直升机 (Helicopter)';

  @override
  String get roverLabel => '无人车 (Rover)';

  @override
  String get boatLabel => '无人船 (Boat)';

  @override
  String get submarineLabel => '潜艇 (Submarine)';

  @override
  String presetParametersAppliedSuccessfully(int count) {
    return '预设参数应用成功（共$count个参数）';
  }

  @override
  String presetParametersPartiallyApplied(int success, int fail) {
    return '预设参数部分应用成功（成功：$success，失败：$fail）';
  }

  @override
  String get mapSource => '地图源';

  @override
  String get tiandituMap => '天地图';

  @override
  String get tiandituMapDescription => '使用天地图作为地图源';

  @override
  String get googleMapDescription => '使用谷歌地图作为地图源';

  @override
  String get gaodeMapDescription => '使用高德地图作为地图源';

  @override
  String get layerType => '图层类型';

  @override
  String get satelliteImage => '影像图（卫星图）';

  @override
  String get satelliteImageDescription => '显示卫星影像';

  @override
  String get vectorMapDescription => '显示矢量地图';

  @override
  String get cacheSettings => '缓存设置';

  @override
  String get enableOfflineMapCache => '启用离线地图缓存';

  @override
  String get offlineMapCacheEnabled => '已启用：浏览过的地图区域会自动缓存，无网络时可用';

  @override
  String get offlineMapCacheDisabled => '已禁用：地图将直接从网络加载，不保存缓存';

  @override
  String get offlineMapCacheEnabledMessage => '已启用离线地图缓存';

  @override
  String get offlineMapCacheDisabledMessage => '已禁用离线地图缓存';

  @override
  String get feidanGroundStation => 'AGC GCS';

  @override
  String get version => '版本';

  @override
  String get buildNumber => '构建版本';

  @override
  String get loading => '加载中…';

  @override
  String get copyright => '版权所有';

  @override
  String get feidanTechnologyCompany => '苏州飞蛋科技有限公司';

  @override
  String get contactUs => '联系我们';

  @override
  String get officialWebsite => '官方网站';

  @override
  String get view => '查看';

  @override
  String get bluetoothConnection => '蓝牙连接';

  @override
  String get linkProtocol => '链路协议';

  @override
  String get autoDetect => '自动检测';

  @override
  String get forceCrsfElrs => '强制 CRSF (ELRS)';

  @override
  String get forceMavlink2 => '强制 MAVLink2';

  @override
  String get searching => '搜索中...';

  @override
  String get search => '搜索';

  @override
  String get rename => '重命名';

  @override
  String get noDevicesFound => '未找到设备';

  @override
  String get pleaseEnableBluetooth => '请打开蓝牙';

  @override
  String get selectConnectionMethod => '选择连接方式';

  @override
  String get connectionStatus => '连接状态';

  @override
  String get disconnecting => '断开中...';

  @override
  String get connecting => '连接中...';

  @override
  String get deviceNotPaired => '设备未配对，正在自动配对...';

  @override
  String get classicBluetoothConnectionSuccess => '经典蓝牙连接成功';

  @override
  String get classicBluetoothConnectionFailed => '经典蓝牙连接失败';

  @override
  String get bluetoothConnectionSuccess => '蓝牙连接成功';

  @override
  String get bluetoothConnectionFailed => '蓝牙连接失败';

  @override
  String get classicBluetoothShort => '经典蓝牙';

  @override
  String get bluetoothPermissionRequiredReadPaired =>
      '读取已配对设备需要蓝牙权限。\n\n请在系统设置中授予蓝牙权限后重试。';

  @override
  String get bluetoothPermissionRequiredScanDevices =>
      '扫描设备需要蓝牙权限（Android 12+ 需要蓝牙扫描/连接权限）。\n\n请在系统设置中授予蓝牙权限后重试。';

  @override
  String get sppBluetoothConnectionFailedDetailed =>
      'SPP 蓝牙连接失败。\n\n可能原因：\n1. 设备不支持 SPP 服务或端口不正确\n2. 设备距离过远或存在干扰\n3. 设备需要特定初始化流程\n4. Windows 蓝牙驱动异常\n5. 设备被其他应用占用';

  @override
  String sppBluetoothConnectionException(String error) {
    return 'SPP 蓝牙连接异常：$error\n\n可能原因：\n1. 设备已被系统占用\n2. 设备不支持 SPP 服务';
  }

  @override
  String get devicePairingFailedRetry => '设备配对失败，请检查设备是否可配对后重试。';

  @override
  String deviceLabel(String id) {
    return '设备: $id';
  }

  @override
  String get deviceAliasHint => '备注名（留空则使用设备名称）';

  @override
  String get devicePairingFailed => '设备配对失败，请检查设备是否可配对或重新尝试';

  @override
  String currentFlightControllerSerialConfig(String port) {
    return '当前飞控串口配置 ($port)';
  }

  @override
  String get mismatch => '不匹配';

  @override
  String get shouldBeMavlink2 => '应设为MAVLink2';

  @override
  String get refreshDevices => '刷新设备';

  @override
  String get bluetooth => '蓝牙';

  @override
  String get usbConnectionShort => 'USB 连接';

  @override
  String get usbSerialConnection => 'USB 串口连接';

  @override
  String get noSerialDevicesFound => '未找到串口设备。请确保设备已连接并安装了正确的驱动程序。';

  @override
  String get refreshSerialDeviceListFailed => '刷新串口设备列表失败';

  @override
  String get hostAddress => '主机地址';

  @override
  String get tcpConnectionTitle => 'TCP 连接';

  @override
  String get udpConnectionTitle => 'UDP 连接';

  @override
  String get udpMode => 'UDP 模式';

  @override
  String get multiDeviceAdditionalTcpConnection => '多设备：附加 TCP/UDP 连接';

  @override
  String get addAsMultiDeviceConnection => '添加为多设备连接';

  @override
  String get multiDeviceAdditionalSerialConnection => '多设备：附加串口连接';

  @override
  String get addAsMultiDeviceSerialConnection => '添加为多设备串口';

  @override
  String get pleaseEnterValidHostAndPort => '请输入有效的主机地址和端口';

  @override
  String addedHostPort(String hostPort) {
    return '已添加 $hostPort';
  }

  @override
  String get addFailed => '添加失败';

  @override
  String get tcpConnectionSuccess => 'TCP 连接成功';

  @override
  String get tcpConnectionFailed => 'TCP 连接失败';

  @override
  String get dtuCloudConnectionTitle => '4G 数传';

  @override
  String get dtuCloudLoginRequired => '请先登录 AGC 账号后再使用 4G 数传';

  @override
  String get dtuCloudManageImei => '管理 IMEI 绑定';

  @override
  String get dtuCloudSelectImei => '选择 IMEI';

  @override
  String get dtuCloudNoBinding => '尚未绑定 IMEI，请先添加';

  @override
  String get dtuCloudConnectionSuccess => '4G 数传连接成功';

  @override
  String get dtuCloudConnectionFailed => '4G 数传连接失败';

  @override
  String get dtuCloudDtuOnline => 'DTU 在线';

  @override
  String get dtuCloudDtuOffline => 'DTU 离线';

  @override
  String get dtu4gSettingsTitle => '4G 数传 / 定位器';

  @override
  String get dtu4gSettingsSubtitle => '管理 IMEI 与 4G 模块';

  @override
  String get dtu4gConnectionSection => '连接';

  @override
  String get dtu4gConnectMode => '连接模式';

  @override
  String get dtu4gModeTelemetry => '数传 + 定位';

  @override
  String get dtu4gModeLocatorOnly => '仅定位';

  @override
  String get dtu4gSwitchConnectionTitle => '切换为 4G 连接？';

  @override
  String dtu4gSwitchConnectionMessage(String linkType) {
    return '当前已通过 $linkType 连接飞控，连接 4G 数传/定位器将断开该连接。是否继续？';
  }

  @override
  String get dtu4gAgcSessionInUse => '已有其他客户端占用 4G 数传，请先断开或使用「仅定位」';

  @override
  String get dtu4gAgcSessionInUseTitle => '4G 数传正在使用中';

  @override
  String get dtu4gAgcSessionInUseMessage =>
      '已有其他客户端正在使用此设备的 4G 数传。是否断开对方连接，并在本设备上连接？';

  @override
  String get dtu4gAgcSessionReplace => '断开并连接';

  @override
  String get dtu4gSerialBridgeTitle => '串口桥接（Windows）';

  @override
  String get dtu4gSerialBridgeEnable => '启用虚拟串口透传';

  @override
  String get dtu4gSerialBridgeInternalPort => 'AGC 占用端口（com0com 配对之一）';

  @override
  String get dtu4gSerialBridgeExternalPort => '第三方软件连接端口（配对另一端）';

  @override
  String get dtu4gSerialBridgePassthroughHint =>
      '开启后 AGC 暂停飞控数传解析，请将 Mission Planner / INAV Configurator 连接到上方「第三方端口」。4G 延迟高于 USB。';

  @override
  String get dtu4gSerialBridgeNeedTelemetry => '请先以「数传 + 定位」模式连接 4G';

  @override
  String get dtu4gSerialBridgeAssistConflict => '远程协助占用中，无法开启串口桥接';

  @override
  String get dtu4gSerialBridgeActive => '串口桥接已开启';

  @override
  String get dtu4gSerialBridgeProbeOk => '端口可用';

  @override
  String get dtu4gSerialBridgeProbeFail => '无法打开端口，请安装 com0com 并配置配对 COM';

  @override
  String get dtu4gSerialBridgeStartFailed => '串口桥接启动失败';

  @override
  String get dtu4gSerialBridgeTestPort => '检测端口';

  @override
  String dtu4gSerialBridgePortNotFound(String port) {
    return '无法打开 $port：系统中不存在该 COM 口。请安装 com0com 并配置 COM10/COM11 配对。';
  }

  @override
  String get dtu4gSerialBridgeCom0comMissing =>
      '未检测到 com0com 驱动。请重新运行 AGC 安装程序并勾选「4G 串口桥接」，或手动安装 com0com。';

  @override
  String dtu4gSerialBridgePortBusy(String port) {
    return '无法打开 $port：端口被其他程序占用。';
  }

  @override
  String get dtu4gSerialBridgeCom0comInstallHint =>
      '安装时勾选「4G 串口桥接」，或以管理员运行 scripts\\install_com0com_pair.ps1 配置 COM 配对。';

  @override
  String get dtuRemoteAssistTitle => '远程协助';

  @override
  String get dtuRemoteAssistHostTab => '被远程协助';

  @override
  String get dtuRemoteAssistRemoteTab => '远程协助他人';

  @override
  String get dtuRemoteAssistVerifyCode => '验证码';

  @override
  String get dtuRemoteAssistVerifyPolicy => '验证码有效期';

  @override
  String get dtuRemoteAssistPolicyOnce => '单次';

  @override
  String get dtuRemoteAssistPolicyToday => '今日';

  @override
  String get dtuRemoteAssistPolicyPermanent => '永久';

  @override
  String get dtuRemoteAssistPolicyPermanentWarning => '永久验证码泄露风险较高，建议优先使用「单次」。';

  @override
  String get dtuRemoteAssistEnable => '开启远程协助';

  @override
  String get dtuRemoteAssistRevoke => '撤销远程协助';

  @override
  String get dtuRemoteAssistShareHint => '请将 IMEI 与验证码告知对方';

  @override
  String get dtuRemoteAssistActive => '远程协助已开启';

  @override
  String get dtuRemoteAssistInactive => '未开启远程协助';

  @override
  String get dtuRemoteAssistRemoteConnected => '已有远程方连接';

  @override
  String get dtuRemoteAssistConnectRemote => '连接远程设备';

  @override
  String get dtuRemoteAssistDisconnectAllTitle => '断开当前连接？';

  @override
  String get dtuRemoteAssistDisconnectAllMessage =>
      '远程协助前须断开本机全部飞控/数传连接（含蓝牙、USB、TCP、UDP、4G）。是否继续？';

  @override
  String get dtuRemoteAssistDisconnectAndConnect => '断开全部并连接';

  @override
  String get dtuRemoteAssistConnectionSuccess => '远程协助连接成功';

  @override
  String get dtuRemoteAssistConnectionFailed => '远程协助连接失败';

  @override
  String get dtuRemoteAssistInvalidVerifyCode => '验证码错误或已失效';

  @override
  String get dtuRemoteAssistNotEnabled => '对方未开启远程协助';

  @override
  String get dtuRemoteAssistKickedLocal => '远程方已连接，本机 4G 数传已断开';

  @override
  String get dtuRemoteAssistInProgress => '远程协助中';

  @override
  String get remoteAssistGuestConnected => '远程已连接';

  @override
  String get remoteConnectionTitle => '远程连接';

  @override
  String get dtuRemoteAssistDisconnectRemote => '断开远程';

  @override
  String get dtuRemoteAssistDisconnected => '已断开远程协助';

  @override
  String get dtuRemoteAssistOpenFrom4g => '远程协助调参';

  @override
  String get remoteAssistModeMavlink => '通用 MAVLink';

  @override
  String get remoteAssistModeDtu4g => '4G 模块';

  @override
  String get remoteAssistConnectFcFirst => '请先连接飞控（USB/蓝牙/TCP/UDP）后再开启远程协助';

  @override
  String get remoteAssistSessionIdLabel => 'Session ID';

  @override
  String get remoteAssistSessionIdInvalid => 'Session ID 无效';

  @override
  String get remoteAssistSessionIdCopied => 'Session ID 已复制';

  @override
  String get remoteAssistShareSessionHint => '请将 Session ID 与验证码告知对方';

  @override
  String get remoteAssistWaitingGuest => '远程协助已开启，等待协助方连接…';

  @override
  String get remoteAssistStreaming => '协助方已连接，数据传输中';

  @override
  String get remoteAssistMenuSubtitle => '通用 MAVLink / 4G 模块远程协助';

  @override
  String remoteAssistSessionPrefix(String sessionId) {
    return 'Session: $sessionId';
  }

  @override
  String get dtuRemoteOnline => '远程在线';

  @override
  String dtuRemoteIdLabel(String id) {
    return '远程ID $id';
  }

  @override
  String get dtuRemoteAssistHostWarningTitle => '设备正在被远程协助';

  @override
  String dtuRemoteAssistHostWarningMessage(String guestId) {
    return '您的飞控正由远程用户（ID: $guestId）连接调参。若非您本人操作，请立即断开远程连接或撤销协助验证码。';
  }

  @override
  String dtuRemoteAssistHostWarningBanner(String guestId) {
    return '远程协助中 · 远程ID $guestId。若非本人操作请立即断开。';
  }

  @override
  String get dtuRemoteAssistRevokeRemoteSession => '断开远程连接';

  @override
  String dtu4gConnectedSummary(String mode) {
    return '已连接 · $mode';
  }

  @override
  String get dtu4gGpsInterval => 'GPS 定位间隔';

  @override
  String dtu4gGpsIntervalCurrent(int seconds) {
    return '当前模块设置：$seconds 秒';
  }

  @override
  String get dtu4gGpsIntervalApply => '应用 GPS 间隔';

  @override
  String get dtu4gGpsIntervalRangeError => 'GPS 间隔须在 1–60 秒之间';

  @override
  String get dtu4gLbsLocate => '基站定位 LBS';

  @override
  String dtu4gLastRefresh(String time) {
    return '上次刷新：$time';
  }

  @override
  String get dtu4gMgmtRequiredForWrite => '管理通道离线，无法写参';

  @override
  String get dtu4gRebootConfirm => '确定重启 4G 模块？连接将短暂中断。';

  @override
  String get dtu4gTrackHistory => '历史轨迹';

  @override
  String get dtu4gTrackFrom => '起始时间';

  @override
  String get dtu4gTrackTo => '结束时间';

  @override
  String get dtu4gTrackQuery => '查询轨迹';

  @override
  String dtu4gTrackPointCount(int count) {
    return '共 $count 个点';
  }

  @override
  String get dtu4gTrackShowOnMap => '在主地图显示';

  @override
  String get dtu4gTrackShownOnMap => '轨迹已叠加到主地图';

  @override
  String get dtu4gTrackEmpty => '暂无轨迹数据';

  @override
  String get dtu4gTrackHideOnMap => '清除地图轨迹';

  @override
  String get dtu4gNavigate => '导航';

  @override
  String get dtu4gCopyCoordinates => '复制坐标';

  @override
  String get dtu4gCoordinatesCopied => '坐标已复制到剪贴板';

  @override
  String get dtu4gNavigateTarget => '4G 定位器';

  @override
  String get dtu4gNavigateFallbackCopied => '未找到地图 App，坐标已复制到剪贴板';

  @override
  String get dtu4gStatusNoResponse => '在线·无响应';

  @override
  String get dtu4gStatusGpsStale => '在线·GPS 过期';

  @override
  String get dtu4gStatusNoResponseHint => 'TCP 仍连接，但超过 3 分钟未收到模块数据，可能已死机';

  @override
  String dtu4gLastSeen(String time) {
    return '最近活动：$time';
  }

  @override
  String get dtuModuleStatusTitle => '模块状态';

  @override
  String get dtuModuleRefresh => '刷新';

  @override
  String get dtuModuleMgmtOnline => '管理通道在线';

  @override
  String get dtuModuleMgmtOffline => '管理通道离线';

  @override
  String get dtuModuleCsq => '信号 CSQ';

  @override
  String get dtuModuleVbat => '电池电量';

  @override
  String get dtuModuleIccid => 'ICCID';

  @override
  String get dtuModuleFirmware => '固件版本';

  @override
  String get dtuModuleRefreshFailed => '模块状态刷新失败';

  @override
  String get dtuModuleSelectImeiFirst => '请先选择 IMEI';

  @override
  String get dtuModuleAdvancedTitle => '高级参数';

  @override
  String get dtuModuleGetCmd => '查询命令 (config,get,...)';

  @override
  String get dtuModuleSetCmd => '设置命令 (config,set,...)';

  @override
  String get dtuModuleSendQuery => '查询';

  @override
  String get dtuModuleSendSet => '设置';

  @override
  String get dtuModuleSetConfirm =>
      '确定向模块下发此设置命令？可能导致网络短暂断开，MAVLink 需 10–30 秒恢复。';

  @override
  String get dtuModuleSetSuccess => '设置命令已发送';

  @override
  String get dtuModuleSetFailed => '设置失败';

  @override
  String get dtuModuleCmdResult => '响应';

  @override
  String get dtuModuleNoData => '暂无数据';

  @override
  String dtuModuleVbatValue(String value) {
    return '$value%';
  }

  @override
  String dtuModuleVbatMv(String value) {
    return '$value mV';
  }

  @override
  String get dtuModuleConnectionTitle => '连接状态';

  @override
  String get dtuModuleDtuChannel => '数传 DTU';

  @override
  String get dtuModuleAgcChannel => 'AGC 客户端';

  @override
  String get dtuModuleMgmtChannel => '管理通道';

  @override
  String get dtuModuleAgcOnline => 'AGC 在线';

  @override
  String get dtuModuleAgcOffline => 'AGC 离线';

  @override
  String get dtuModuleGps => 'GPS 位置';

  @override
  String dtuModuleGpsFormat(String lat, String lon) {
    return '$lat, $lon';
  }

  @override
  String get dtuModuleQuickRead => '快捷读取';

  @override
  String get dtuModuleQuickSet => '快捷设置（点选填入后可编辑）';

  @override
  String get dtuModuleCustomQuery => '自定义查询';

  @override
  String get dtuModuleCustomSet => '自定义设置';

  @override
  String get dtuModuleReboot => '重启';

  @override
  String get dtuModuleRebootViaDtuPair => '管理通道无上行时，数传在线也可尝试远程重启';

  @override
  String get dtuModuleInvalidToken => '登录已失效，请退出并重新登录后再试';

  @override
  String get dtuModuleUpdatedAt => '更新时间';

  @override
  String get dtuModuleTapToExpand => '展开模块配置';

  @override
  String get dtuImeiBindingTitle => 'IMEI 绑定管理';

  @override
  String get dtuImeiAdd => '添加 IMEI';

  @override
  String get dtuImeiAlias => '备注名（可选）';

  @override
  String get dtuImeiInputHint => '15 位 IMEI';

  @override
  String get dtuImeiBindSuccess => 'IMEI 绑定成功';

  @override
  String get dtuImeiBindFailed => 'IMEI 绑定失败';

  @override
  String get dtuImeiUnbindConfirm => '确定解绑此 IMEI？';

  @override
  String get dtuImeiUnbindSuccess => '已解绑';

  @override
  String get dtuImeiAlreadyBound => '该 IMEI 已被其他账号绑定';

  @override
  String get dtuImeiMustBe15Digits => 'IMEI 必须为 15 位数字';

  @override
  String get dtuImeiInvalid => 'IMEI 无效';

  @override
  String get dtuImeiBindingNotFound => '未找到该 IMEI 绑定';

  @override
  String get dtuImeiNotBoundToUser => '该 IMEI 未绑定到当前账号';

  @override
  String get dtuCloudRequestFailed => '请求失败';

  @override
  String get dtuModuleCmdTimeout => '模块命令超时，请稍后重试';

  @override
  String get dtuModuleRebootUnverified =>
      '重启指令已下发，但模块未断开连接。请确认 Web「基本参数→远程控制命令=开启」，且通道2 已连接 :5002';

  @override
  String get dtuCloudApiOutdated => '4G 数传服务版本过旧，缺少模块管理 API，请联系管理员更新云服';

  @override
  String get dtuModuleMgmtOfflineHint =>
      '管理通道离线，请确认 DTU 通道2 已配置 :5002 且远程控制命令已开启';

  @override
  String dtuCloudServiceUnavailable(int status) {
    return '4G 数传服务暂时不可用（$status），请稍后重试';
  }

  @override
  String get dtuModuleStatusResponseError => '查询状态响应异常';

  @override
  String get dtuModuleCmdEmpty => '命令不能为空';

  @override
  String get dtuModuleCmdNotAllowed => '不允许执行该命令';

  @override
  String get dtuModuleCmdResponseError => '命令响应异常';

  @override
  String get dtuModuleTelemetryResponseError => '遥测响应异常';

  @override
  String get dtuCloudTrackStorageNotConfigured => '云服未配置轨迹存储';

  @override
  String get dtuCloudRankingsNotConfigured => '云服未配置极速排行榜';

  @override
  String get dtuSpeedTestUploadTitle => '测速完成';

  @override
  String dtuSpeedTestUploadMessage(String speed, String duration) {
    return '本次极速 $speed km/h$duration，是否上传到 RC 极速榜？';
  }

  @override
  String get dtuSpeedTestUploadConfirm => '上传排行';

  @override
  String get dtuSpeedTestSkipUpload => '暂不上传';

  @override
  String get dtuSpeedMyRecords => '我的测速记录';

  @override
  String get dtuSpeedRecordUploaded => '已上传';

  @override
  String get dtuSpeedRecordPending => '未上传';

  @override
  String get dtuSpeedRecordUpload => '上传';

  @override
  String get dtuSpeedRecordDelete => '删除';

  @override
  String get dtuSpeedRecordDeleteConfirm => '确定删除该条已上传记录？将从极速榜移除。';

  @override
  String get dtuSpeedRecordDeleteLocalConfirm => '确定删除该条本地记录？';

  @override
  String get dtuSpeedUploadSuccess => '已上传至极速榜';

  @override
  String get dtuSpeedUploadFailed => '上传失败，请稍后重试';

  @override
  String get dtuSpeedNoRecords => '暂无测速记录，完成一次测速后将显示在此';

  @override
  String get pleaseEnterValidPort => '请输入有效端口';

  @override
  String get pleaseEnterHostAddress => '请输入主机地址';

  @override
  String get udpConnectionSuccess => 'UDP 连接成功';

  @override
  String get udpConnectionFailed => 'UDP 连接失败';

  @override
  String get disconnected => '已断开连接';

  @override
  String get disconnectErrorRetry => '断开连接时发生错误，请重试。';

  @override
  String get usbResetWithDtrRtsOnConnect => '连接时使用 DTR/RTS 复位飞控（默认：关闭）';

  @override
  String get usbAutoConnectFlightController =>
      'USB 自动连接飞控（插入或启动时识别 Pixhawk/ArduPilot）';

  @override
  String get usbAutoConnectSikRadio => 'USB 自动连接 SiK 数传';

  @override
  String get usbLatencyDebugHint => '调试提示：请先断开当前非USB链路，再进行 USB 延迟测试。';

  @override
  String get serverMode => '服务器模式';

  @override
  String get clientMode => '客户端模式';

  @override
  String get serverModeDescription => '服务器模式: 绑定到指定端口接收数据';

  @override
  String get clientModeDescription => '客户端模式: 发送数据到指定地址';

  @override
  String get flightLogReplay => '飞行日志回放';

  @override
  String get back => '返回';

  @override
  String get map => '地图';

  @override
  String get goToStart => '回到开头';

  @override
  String get play => '播放';

  @override
  String get stop => '停止';

  @override
  String get followAircraft => '跟随飞机';

  @override
  String get closeFollow => '关闭跟随';

  @override
  String get fitPath => '适应路径';

  @override
  String get parameterSelection => '参数选择';

  @override
  String get viewChart => '查看图表';

  @override
  String get pleaseSelectParameterToDisplay => '请先选择要显示的参数';

  @override
  String get noGps => '未连接';

  @override
  String get noLock => '无锁定';

  @override
  String get parseTimeout => '解析超时，请检查文件是否损坏或过大';

  @override
  String get loadLogFileFailed => '加载日志文件失败';

  @override
  String get unableToOpenUrl => '无法打开URL\n\n请检查网络连接或URL是否有效。';

  @override
  String get openSystemBrowserFailed => '打开系统浏览器失败';

  @override
  String get loadFailed => '加载失败';

  @override
  String get unknownError => '未知错误';

  @override
  String get downloadWebview2Runtime => '下载 WebView2 运行时';

  @override
  String get solution => '解决方案';

  @override
  String get checkWebviewPlugin =>
      '如果问题持续，请检查 webview_flutter_windows 插件是否正确安装。';

  @override
  String get lock2d => '2D锁定';

  @override
  String get lock3d => '3D锁定';

  @override
  String get dgps => 'DGPS';

  @override
  String get rtkFloat => 'RTK浮点';

  @override
  String get rtkFixed => 'RTK固定';

  @override
  String get calibrationProgress => '校准进度';

  @override
  String get calibrationFailed => '校准失败';

  @override
  String get commandDenied => '命令被拒绝（可能原因：飞控已解锁、飞行模式不允许、正在执行其他校准）';

  @override
  String get levelCalibrationNotSupported =>
      '水平校准不支持\n此固件版本可能不支持水平校准（param5=2）\n建议：尝试使用\"6面校准\"功能，或更新飞控固件到最新版本';

  @override
  String get sixPointCalibrationNotSupported =>
      '6面校准不支持\n此固件版本可能不支持6面校准（param5=1）\n\n建议：\n1. 尝试使用\"水平校准\"功能\n2. 检查飞控固件版本是否为ArduPilot\n3. 更新飞控固件到最新版本\n4. 确认飞控硬件支持加速度计校准';

  @override
  String get commandNotSupported => '命令不支持（可能原因：固件版本不支持、硬件不支持）';

  @override
  String get commandExecutionFailed => '命令执行失败（可能原因：传感器故障、校准参数错误）';

  @override
  String get commandExecutionFailedGeneral => '命令执行失败';

  @override
  String get placeAircraftLevel => '请将飞行器水平放置（正面朝上），保持静止，准备好后点击\"下一步\"';

  @override
  String get levelCalibrationSuccess => '水平校准成功';

  @override
  String get nextStep => '下一步';

  @override
  String get currentStep => '当前步骤';

  @override
  String get calibrationInstructions => '校准说明';

  @override
  String get calibrating => '正在校准...';

  @override
  String get calibrationStatus => '状态';

  @override
  String get calibrationInProgress => '校准中...';

  @override
  String get pleasePlaceAircraft => '稳定保持当前方向，准备好后点击左侧\"下一步\"按钮';

  @override
  String get fcPromptClickNext => '飞控提示：点击左侧\"下一步\"按钮继续';

  @override
  String get accelCalStatusSucceededSuffix => '已成功';

  @override
  String get accelCalStatusFailedSuffix => '失败';

  @override
  String get accelCalPlaceLevelPressKey => '请将飞行器水平放置，然后按任意键确认。';

  @override
  String get accelCalPlaceLeftPressKey => '请将飞行器左侧朝下放置，然后按任意键确认。';

  @override
  String get accelCalPlaceRightPressKey => '请将飞行器右侧朝下放置，然后按任意键确认。';

  @override
  String get accelCalPlaceNoseDownPressKey => '请将飞行器机头朝下放置，然后按任意键确认。';

  @override
  String get accelCalPlaceNoseUpPressKey => '请将飞行器机头朝上放置，然后按任意键确认。';

  @override
  String get accelCalPlaceOnBackPressKey => '请将飞行器背面朝下（倒置）放置，然后按任意键确认。';

  @override
  String get calibrationInstructions6Point => '6面校准说明：';

  @override
  String get calibrationInstructions6PointContent =>
      '1. 将飞行器放置在6个不同方向\n2. 点击右侧\"开始校准\"按钮\n3. 按照飞控提示，依次将飞行器放置在6个位置\n4. 每个位置保持稳定，准备好后点击\"下一步\"按钮';

  @override
  String get levelCalibrationInstructions => '水平校准说明：';

  @override
  String get levelCalibrationInstructionsContent =>
      '1. 将飞行器水平放置（正面朝上）\n2. 点击右侧\"开始校准\"按钮\n3. 保持静止，准备好后点击\"下一步\"按钮';

  @override
  String get compassCalibrationProgress => '校准进度';

  @override
  String get compassCalibrationStep => '步骤';

  @override
  String get compassCalibrationPreparing => '准备中...';

  @override
  String get compassCalibrationInstructions => '校准说明：';

  @override
  String get compassCalibrationInstructionsContent =>
      '1. 将飞行器放置在水平面上\n2. 按照飞控提示旋转飞行器\n3. 点击\"开始校准\"按钮';

  @override
  String get compassCalibrationFailedCommand => '校准失败：命令发送失败';

  @override
  String get compassCalibrationFallback => '已回退到标准校准方式（424）...';

  @override
  String get compassCalibrationFallbackFailed => '校准失败：回退命令失败';

  @override
  String get compassCalibrationAllFailed => '校准失败：所有命令都失败';

  @override
  String get compassCalibrationFallback241 => '已回退到基础校准方式（241）...';

  @override
  String get compassCalibrationNotSupported =>
      '校准失败：飞控不支持罗盘校准命令\n\n已尝试所有回退方式（42424 -> 424 -> 241），但都失败';

  @override
  String get compassCalFailureHeadlineGeneric => '罗盘校准未能启动。';

  @override
  String get compassCalFailureHeadlineDenied =>
      '飞控拒绝了罗盘校准请求（常见：需保持已上锁、安全开关或预检未通过）。';

  @override
  String get compassCalFailureHeadlineUnsupported =>
      '飞控报告不支持该种启动校准命令（固件或机型可能不实现）。';

  @override
  String get compassCalFailureHeadlineFailed => '飞控返回执行失败，未能进入罗盘校准流程。';

  @override
  String compassCalFailureCommandsLine(String commands) {
    return '本次已实际发送的启动命令：$commands';
  }

  @override
  String get compassCalFailureCommandsUnknown =>
      '未能记录已发送的命令序列（调试日志标签：COMPASS_CAL_DIAG）。';

  @override
  String compassCalFailureLastAckLine(
      int commandId, int resultCode, String resultMeaning) {
    return '最后一次飞控回应（COMMAND_ACK）：命令 $commandId，结果码 $resultCode（$resultMeaning）';
  }

  @override
  String get compassCalMavlinkResultAccepted => '已接受';

  @override
  String get compassCalMavlinkResultTempRejected => '暂时拒绝（可稍后重试）';

  @override
  String get compassCalMavlinkResultDenied => '已拒绝';

  @override
  String get compassCalMavlinkResultUnsupported => '不支持';

  @override
  String get compassCalMavlinkResultFailed => '失败';

  @override
  String get compassCalMavlinkResultInProgress => '进行中';

  @override
  String get compassCalMavlinkResultCancelled => '已取消';

  @override
  String compassCalMavlinkResultUnknown(int code) {
    return '未列出的结果码（$code）';
  }

  @override
  String get compassCalibrationAllCommandsFailed => '校准失败：所有校准命令都失败';

  @override
  String get compassCalibrationSuccess => '校准成功';

  @override
  String get compassCalibrationFailedStatus => '校准失败';

  @override
  String get cancelCompassCalibration => '取消校准';

  @override
  String get airspeedCalibrationAccepted => '校准已接受';

  @override
  String get airspeedCalibrationTemporarilyRejected => '校准暂时被拒绝';

  @override
  String get airspeedCalibrationInProgress => '校准进行中';

  @override
  String get airspeedCalibrationDenied => '校准被拒绝';

  @override
  String get airspeedCalibrationUnsupported => '校准不支持';

  @override
  String get airspeedCalibrationFailed => '校准失败';

  @override
  String get airspeedCalibrationFallbackFailed => '校准失败：命令发送失败（回退方式）';

  @override
  String get airspeedCalibrationNotSupported =>
      '校准失败：飞控不支持空速计校准命令\n\n已尝试：\n1. param6=2.0（空速计校准）\n2. param3=1.0（气压计和空速计校准）\n\n建议：\n1. 检查飞控固件版本\n2. 确认空速计已正确连接\n3. 检查ARSPD_ENABLE参数是否已启用';

  @override
  String get airspeedCalibrationDeniedMessage => '校准失败：飞控拒绝了空速计校准命令';

  @override
  String get airspeedCalibrationSuccessBoth => '校准成功（空速计和气压计）';

  @override
  String get airspeedCalibrationSuccess => '校准成功';

  @override
  String get flightRecord => '飞行记录';

  @override
  String get recordingStopped => '已停止记录';

  @override
  String get recordingStarted => '已开始记录';

  @override
  String get flightLogAutoRecordByArm => '解锁开始、上锁停止记录';

  @override
  String get flightLogAutoRecordByArmSubtitle => '关闭后仅可手动点「开始/停止」';

  @override
  String get flightLogDisarmStopDelayLabel => '上锁后延迟停止';

  @override
  String get flightLogSecondUnit => '秒';

  @override
  String get confirmDelete => '确认删除';

  @override
  String get confirmDeleteFlightRecord => '确定要删除这条飞行记录吗？';

  @override
  String get deleted => '已删除';

  @override
  String get recording => '正在记录...';

  @override
  String get notRecording => '未在记录';

  @override
  String get recordedEntries => '已记录';

  @override
  String get entries => '条';

  @override
  String get start => '开始';

  @override
  String get loadBinFile => '加载BIN文件';

  @override
  String get noFlightRecords => '暂无飞行记录';

  @override
  String get clickStartToRecord => '点击\"开始\"按钮开始记录飞行数据';

  @override
  String get selectMpFormatBinFile => '选择MP格式BIN文件';

  @override
  String get fileNotFound => '文件不存在';

  @override
  String get fileTooLarge => '文件过大（超过100MB），请选择较小的文件';

  @override
  String get cannotParseBinFile => '无法解析BIN文件，请确认文件格式是否正确';

  @override
  String get loadBinFileFailed => '加载BIN文件失败';

  @override
  String get external => '外部';

  @override
  String get duration => '时长';

  @override
  String get record => '记录';

  @override
  String get replay => '回放';

  @override
  String get removed => '已移除';

  @override
  String get localRecord => '本地记录';

  @override
  String get flightControllerLog => '飞控日志';

  @override
  String get refreshList => '刷新列表';

  @override
  String get noFlightControllerLogs => '暂无飞控日志';

  @override
  String get downloadComplete => '下载完成，已切换到本地记录';

  @override
  String get parametersCount => '个参数';

  @override
  String get servoRollPid => '舵机Roll Pid';

  @override
  String get servoPitchPid => '舵机Pitch Pid';

  @override
  String get servoYaw => '舵机 Yaw';

  @override
  String get stabilizeRoll => '自稳Roll';

  @override
  String get stabilizePitch => '自稳Pitch';

  @override
  String get stabilizeYaw => '自稳Yaw';

  @override
  String get hoverPid => '悬停PID';

  @override
  String get lockPitchAndRoll => '锁定Pitch和Roll的值';

  @override
  String get maxClimbMs => '最大爬升(m/s)';

  @override
  String get maxPitch => '最大Pitch';

  @override
  String get minPitch => '最小Pitch';

  @override
  String get airspeedMs => '空速 m/s';

  @override
  String get ratio => '比例';

  @override
  String get rcRollPitchSensitivity => '遥控横滚/俯仰感度';

  @override
  String get rcRollPitchSensitivityDescription => '向左滑动获得更柔和的控制感，向右则产生更利落的控制感。';

  @override
  String get autoTuningAxis => '需要自动调参的轴:';

  @override
  String get autoTuningSwitchChannel => '自动调参开关通道:';

  @override
  String get channelOption6Tuning => '通道选项6 (调参):';

  @override
  String get waypointNavigationCms => '航点导航(cm/s)';

  @override
  String get parameterSaveFailed => '参数保存失败，请检查连接';

  @override
  String get parameterSaveException => '参数保存异常';

  @override
  String foundRelatedParameters(String params, String mavType) {
    return '找到相关参数: $params\n但无法读取FRAME_CLASS值\nmavType: $mavType\n请确保已连接飞控并加载参数';
  }

  @override
  String get safetySettingsDescription =>
      '安全设置, 用于设置返航和着陆功能的触发器, 同时也用于设置返航和着陆功能本身。';

  @override
  String get battery1FailsafeTrigger => '电池1故障保护触发器';

  @override
  String get battery2FailsafeTrigger => '电池2故障保护触发器';

  @override
  String get criticalVoltageAction => '临界电压动作';

  @override
  String get lowVoltageThreshold => '低电压阈值';

  @override
  String get criticalVoltageThreshold => '临界电压阈值';

  @override
  String get lowMahThreshold => '低电量阈值';

  @override
  String get criticalMahThreshold => '临界电量阈值';

  @override
  String get throttlePwmThreshold => '油门PWM阈值';

  @override
  String get enableThrottlePwmFailsafe => '启用油门PWM阈值故障保护（固定翼：0=禁用, 1=启用）';

  @override
  String get throttlePwmThresholdDescription => '当油门PWM值低于此阈值时触发故障保护';

  @override
  String get enableGroundStationFailsafe =>
      '启用地面站连接超时故障保护（固定翼：0=禁用, 1=启用）。启用后，当GCS心跳丢失时会触发短失控和长失控';

  @override
  String get shortLossOfControlActionDescription =>
      '短失控触发时执行的动作：0=无变化/CIRCLE, 1=盘旋(CIRCLE), 2=前飞自稳(FBWA，零油门), 3=禁用, 4=飞控辅助B(FBWB)';

  @override
  String get longLossOfControlActionDescription =>
      '长失控触发时执行的动作：0=继续, 1=返航(RTL), 2=滑翔(FBWA), 3=打开降落伞';

  @override
  String get returnToLaunchRtl => '返航(RTL)';

  @override
  String get rtlSettings => '返航设置';

  @override
  String get maintainCurrentAltitudeRtl => '维持当前高度返航';

  @override
  String get climbToSpecificAltitudeRtl => '爬升到特定高度返航';

  @override
  String get rtlOptionsDescription => '设置返航模式：维持当前高度或爬升到特定高度';

  @override
  String get loiterAtRtlPoint => '在返航点上方盘旋:';

  @override
  String get descendAtSpeed => '以下降速度降落:';

  @override
  String get armingCheck => '解锁检查';

  @override
  String get armingCheckDescription => '配置飞行前安全检查项目';

  @override
  String get armingCheckWarning => '警告: 关闭解锁检查有可能导致飞机失控';

  @override
  String get warningDisableArmingCheck => '警告: 关闭解锁检查有可能导致飞机失控';

  @override
  String get selectParameter => '选择参数';

  @override
  String get onlyAlarm => '仅报警';

  @override
  String get enableRtl => '启用返航';

  @override
  String get alwaysRtl => '总是RTL';

  @override
  String get continueMissionInAutoMode => '自动模式下继续任务';

  @override
  String get alwaysLand => '总是降落';

  @override
  String get batteryFailsafe => '电池故障保护';

  @override
  String get platformNotSupportDfu => '当前平台不支持DFU功能';

  @override
  String get pleaseSelectDfuDevice => '请先选择DFU设备';

  @override
  String get noDfuDeviceDetected => '未检测到DFU设备';

  @override
  String get firmwareUpgradeDescription => '通过USB数据线为飞控刷写固件';

  @override
  String get size => '大小';

  @override
  String get date => '日期';

  @override
  String get throttleFailsafe => '油门故障保护';

  @override
  String get throttleFailsafeActionLabel => '油门失控动作';

  @override
  String get disabledAlarmOnly => '禁用（仅告警）';

  @override
  String get throttlePwmThresholdEnable => '油门PWM阈值启用';

  @override
  String get enableThrottlePwmFailsafeFixedWing =>
      '启用油门PWM阈值故障保护（固定翼：0=禁用, 1=启用）';

  @override
  String get enableThrottlePwmFailsafeMultirotor =>
      '启用油门PWM阈值故障保护（多旋翼：0=禁用, 1=仅报警, 2=启用返航）';

  @override
  String get enableGroundStationFailsafeFixedWing =>
      '启用地面站连接超时故障保护（固定翼：0=禁用, 1=启用）';

  @override
  String get enableGroundStationFailsafeMultirotor =>
      '启用地面站连接超时故障保护（多旋翼：0=禁用, 1=仅报警, 2=启用返航）';

  @override
  String get groundStationConnectionTimeoutDescription =>
      '地面站连接超时时间，超过此时间未收到地面站数据时触发故障保护';

  @override
  String get rtlClimbAltitude => '返航时爬升到的目标高度';

  @override
  String get currentPlatformNotSupportDfu => '当前平台不支持DFU功能';

  @override
  String get scanningDfuDevices => '正在扫描DFU设备...';

  @override
  String get noDfuDevicesDetected => '未检测到DFU设备';

  @override
  String get dfuDevicesDetected => '检测到';

  @override
  String get dfuDevices => '个DFU设备';

  @override
  String get scanDevicesFailed => '扫描设备失败';

  @override
  String get selectFileFailed => '选择文件失败';

  @override
  String get gettingFirmwareList => '正在获取固件列表...';

  @override
  String get getFirmwareDirectoryFailed => '获取固件目录失败';

  @override
  String get checkNetworkConnection => '请检查网络连接';

  @override
  String get noFirmwareDirectoryFound => '未找到可用的固件目录';

  @override
  String get downloadingFirmware => '正在下载固件...';

  @override
  String get fileNotFound404 => '文件未找到（404）\n请检查网络连接或固件文件是否存在';

  @override
  String get noPermissionAccess => '无权限访问';

  @override
  String get networkTimeout => '网络超时\n请检查网络连接后重试';

  @override
  String get networkConnectionFailed => '网络连接失败\n请检查网络设置';

  @override
  String get parseWebpageFailed => '解析网页失败\n请稍后重试';

  @override
  String get gettingDirectoryContent => '正在获取目录内容...';

  @override
  String get getDirectoryContentFailed => '获取目录内容失败';

  @override
  String get upgradeFirmware => '升级固件';

  @override
  String get flashFirmwareViaUsb => '通过USB刷写固件';

  @override
  String get refreshDeviceList => '刷新设备列表';

  @override
  String get selectDevice => '选择设备';

  @override
  String get startFlash => '开始刷写';

  @override
  String get clearAllData => '清空所有资料';

  @override
  String get eraseEntireFlash => '勾选后将擦除整个Flash存储器，清除所有配置和数据';

  @override
  String get firmwareFile => '固件文件';

  @override
  String get fileNotSelected => '未选择文件';

  @override
  String get supportedFormats => '支持格式: .bin, .hex';

  @override
  String get status => '状态';

  @override
  String get pleaseEnsure => '请确保:';

  @override
  String get selectChannelSwitchOption => '选择通道的开关选项';

  @override
  String get setChannelPositionsFlightModes => '设置通道的6个位置对应的飞行模式';

  @override
  String get setChannelSwitchOptions =>
      '设置通道5~16的开关选项（解锁、返航等功能，通道1~4为摇杆通道，不提供选择）';

  @override
  String get rcAuxSwitchHighlightHint =>
      '蓝色高亮：该通道已配置 RC 选项且当前遥测 PWM 明显高于中位 TRIM（不代表功能一定在执行）。「无动作」行不会高亮。';

  @override
  String get noParametersData => '暂无参数数据\n请先加载参数';

  @override
  String get connectingDevice => '正在连接设备...';

  @override
  String get connectDeviceFailed => '连接设备失败，请确保已授予USB权限';

  @override
  String get clickAllowInPermissionDialog => '请在弹出的权限对话框中点击\"允许\"，然后重试';

  @override
  String get startUploadingFirmware => '开始上传固件...';

  @override
  String get firmwareUploadCompleteRestart => '固件上传完成，请重启飞控';

  @override
  String get erasing => '擦除中...';

  @override
  String get flashing => '刷写中...';

  @override
  String get verifying => '验证中...';

  @override
  String get completing => '完成中...';

  @override
  String get uploadError => '上传过程中发生错误';

  @override
  String get uploadFailed => '上传失败';

  @override
  String get firmwareUploadSuccess => '固件更新成功\n\n请断开USB连接，然后重新连接飞控以完成更新。';

  @override
  String get uploadFailedError => '上传失败';

  @override
  String get pleaseSelectFirmwareFileFirst => '请先选择固件文件';

  @override
  String get connectingDeviceFailed => '连接设备失败，请确保已授予USB权限';

  @override
  String get uploadFirmwareFailed => '上传失败';

  @override
  String get uploadingFirmware => '正在升级固件';

  @override
  String get doNotDisconnect => '请勿断开连接！';

  @override
  String get connectTo => '是否连接';

  @override
  String get channelSet => '已设置频道';

  @override
  String get getLocationFailed => '获取位置失败';

  @override
  String get overviewDescription => '一眼查看各子系统健康状态；下方可展开查看设备与配置详情。';

  @override
  String get overviewSystemStatus => '系统状态';

  @override
  String get overviewHealthOk => '正常';

  @override
  String get overviewHealthFault => '故障';

  @override
  String get overviewHealthDisabled => '未启用';

  @override
  String get overviewPrearmBannerOk => '准备解锁';

  @override
  String get overviewPrearmBannerFail => '未准备解锁';

  @override
  String get overviewDeviceDetails => '设备与配置详情';

  @override
  String get overviewHealthGoToSettings => '前往设置';

  @override
  String overviewHealthAndMore(int count) {
    return '等 $count 项';
  }

  @override
  String get overviewHealthMotor => '电机';

  @override
  String get overviewHealthPrearm => '预解锁';

  @override
  String get overviewHealthLogging => '日志';

  @override
  String get overviewHealthAhrs => 'AHRS';

  @override
  String get overviewHealthGeofence => '电子围栏';

  @override
  String get overviewHealthObstacle => '避障';

  @override
  String get overviewHealthRcNotConnected => '遥控未连接';

  @override
  String get overviewHealthBatteryLow => '电池电压或电量偏低';

  @override
  String get overviewHealthLoggingNotReady => '日志系统未就绪';

  @override
  String get overviewHealthNotConfigured => '未配置';

  @override
  String get overviewHealthReferenceOnly => '仅供参考';

  @override
  String get overviewHealthCalibrateCompass => '请完成罗盘校准';

  @override
  String get overviewHealthCalibrateAccel => '请完成加速度计校准';

  @override
  String get overviewHealthWaitGps => '请等待 GPS 定位';

  @override
  String get overviewHealthCheckRc => '请检查遥控接收机连接';

  @override
  String get overviewHealthCheckPower => '请检查电池与电源监测设置';

  @override
  String get receiver => '遥控器';

  @override
  String get noChangeCircle => '无变化/盘旋';

  @override
  String get circle => '盘旋(CIRCLE)';

  @override
  String get forwardFlightStabilize => '前飞自稳(FBWA，零油门)';

  @override
  String get backwardFlightStabilize => '飞控辅助B(FBWB)';

  @override
  String get continueAction => '继续';

  @override
  String get glide => '滑翔(FBWA)';

  @override
  String get openParachute => '打开降落伞';

  @override
  String get allDisabled => '全部禁用';

  @override
  String get allEnabled => '全部启用';

  @override
  String itemsEnabled(int count) {
    return '$count项已启用';
  }

  @override
  String get loadCacheInformationFailed => '加载缓存信息失败';

  @override
  String get clearFailedError => '清理失败';

  @override
  String get cacheInfoDescription =>
      '• 地图缓存会自动保存您浏览过的地图区域\n• 缓存文件会在30天后自动过期\n• 缓存大小限制为500MB，超出会自动清理最旧的缓存\n• 清理缓存后，已缓存区域的地图需要重新下载';

  @override
  String confirmDeleteDemDataFull(
      String minLat, String maxLat, String minLon, String maxLon, String size) {
    return '确定要删除该区域的DEM数据吗？\n\n区域: $minLat, $maxLat\n      $minLon, $maxLon\n\n大小: $size MB';
  }

  @override
  String get confirmClearUnusedDemCacheFull =>
      '确定要清理所有未使用的DEM缓存吗？\n\n（超过90天未使用的数据将被删除）';

  @override
  String get regionBounds => '区域';

  @override
  String longitudeRangeFull(String minLon, String maxLon) {
    return '经度: $minLon ~ $maxLon';
  }

  @override
  String sizeMB(String size) {
    return '大小: $size MB';
  }

  @override
  String downloadTimeFull(String date) {
    return '下载时间: $date';
  }

  @override
  String cacheUsageFull(String used) {
    return '缓存使用: $used MB / 1000 MB';
  }

  @override
  String get setParameterFailed => '设置参数失败';

  @override
  String get detailPage => '详情页';

  @override
  String get projectTitle => '项目标题';

  @override
  String get projectDescription => '这是项目的详细描述信息。这里可以展示更多的内容，包括项目的各种属性和说明。';

  @override
  String get detailInformation => '详细信息';

  @override
  String get createTime => '创建时间';

  @override
  String get inProgress => '进行中';

  @override
  String get manager => '负责人';

  @override
  String get exampleName => '张三';

  @override
  String get operationSuccess => '操作成功';

  @override
  String get executeOperation => '执行操作';

  @override
  String get homePage => '首页';

  @override
  String get welcomeToAgcFlutter => '欢迎使用 AGC GCS';

  @override
  String get crossPlatformFramework => '跨平台应用框架';

  @override
  String get functionModule => '功能模块';

  @override
  String get dataManagement => '数据管理';

  @override
  String get recentActivity => '最近活动';

  @override
  String get activityItem => '活动项目';

  @override
  String get activityDescription => '这是活动描述信息';

  @override
  String get clearAllOsdItems => '确定要清除所有OSD项吗？此操作将禁用所有OSD显示项。';

  @override
  String get allOsdItemsCleared => '已清除所有OSD项并保存到EEPROM';

  @override
  String get selectOsdPreset => '选择OSD预设';

  @override
  String get customPreset => '自定义预设';

  @override
  String get deletePreset => '删除预设';

  @override
  String confirmDeletePreset(String presetName) {
    return '确定要删除预设\"$presetName\"吗？';
  }

  @override
  String get standardLayout => '标准布局 (30x16)';

  @override
  String get shortLossOfControlTimeoutDescription =>
      '短失控超时时间，超过此时间未收到信号时触发短失控（通常1.5-2.5秒）';

  @override
  String get longLossOfControlTimeoutDescription =>
      '长失控超时时间，超过此时间未收到信号时触发长失控（通常5-20秒）';

  @override
  String get refreshDevice => '刷新设备';

  @override
  String get resetParameter => '重置参数';

  @override
  String get confirmReset => '确认重置';

  @override
  String get manageKnowledgeBase => '管理知识库';

  @override
  String get visitDeepSeekPlatform => '访问 DeepSeek 平台';

  @override
  String get testConnection => '测试连接';

  @override
  String get clearApiKey => '清除 API Key';

  @override
  String get flightControlArmedCannotCalibrate =>
      '飞控已解锁，请先锁定飞控后再进行校准。\n校准需要在未解锁状态下进行。';

  @override
  String get notConnectedCannotCalibrate => '未连接到飞控，请先连接后再进行校准。';

  @override
  String confirmAccelerometerCalibration(String calibrationMode) {
    return '确认$calibrationMode';
  }

  @override
  String startAccelerometerCalibration(
      String calibrationMode, String modeText) {
    return '确定要开始加速度计$calibrationMode吗？\n\n校准模式：$modeText\n\n请确保：\n1. 飞行器水平放置（正面朝上）\n2. 飞行器完全静止\n3. 远离电磁干扰源';
  }

  @override
  String get suggestCalibrateAccelerometerFirst => '建议先校准加速度计';

  @override
  String get accelerometerNotCalibratedSuggestion =>
      '检测到加速度计可能未校准。\n\n建议：\n1. 先进行加速度计校准\n2. 然后再进行罗盘校准\n\n这是QGC推荐的标准校准流程。\n\n是否继续罗盘校准？';

  @override
  String get confirmCompassCalibration => '确认校准';

  @override
  String get startCompassCalibration =>
      '确定要开始罗盘校准吗？\n\n请确保：\n1. 已先完成加速度计校准（建议）\n2. 飞行器远离金属物体';

  @override
  String get airspeedSensorNotDetected => '未检测到空速计';

  @override
  String get airspeedSensorNotDetectedMessage =>
      '未检测到空速计设备（ARSPD_DEVID=0）。\n\n可能原因：\n1. 空速计未连接\n2. 空速计未正确初始化\n3. 飞控固件未检测到空速计\n\n建议：\n1. 检查空速计连接\n2. 重启飞控\n3. 检查飞控固件版本';

  @override
  String get airspeedSensorNotEnabled => '空速计未启用';

  @override
  String get airspeedSensorNotEnabledMessage =>
      '空速计当前未启用（ARSPD_USE=0）。\n\n是否要启用空速计并继续校准？';

  @override
  String get startAirspeedCalibration =>
      '确定要开始空速计校准吗？\n\n请确保：\n1. 空速计已正确连接\n2. 空速计已启用（ARSPD_USE=1）\n3. 飞行器处于静止状态';

  @override
  String get emergencyControlLog => '紧急控制日志';

  @override
  String get flightSafetyMonitoringSettings => '飞行安全监测设置';

  @override
  String get iUnderstandTheRisk => '我已了解风险';

  @override
  String get overview => '概况';

  @override
  String get flightControlSettingsOverview => '飞控设置概览';

  @override
  String get flightControlCalibration => '飞控校准';

  @override
  String get accelerometerCompassRcCalibration => '加速度计、罗盘和遥控校准';

  @override
  String get quickSettings => '快速设置';

  @override
  String get frameVideoTransmitterReceiverSettings => '机架、图传和接收机设置';

  @override
  String get portDescription => '这里有一段文字';

  @override
  String get output => '输出';

  @override
  String get channelOutputAndMotorTest => '通道输出和电机测试';

  @override
  String get modeDescription => '这里有一段文字';

  @override
  String get failsafeSettings => '失控设置';

  @override
  String get failsafeSettingsDescription => '这里有一段文字';

  @override
  String get powerSettings => '电源设置';

  @override
  String get batteryMonitoringAndPowerConfiguration => '电池监控和电源配置';

  @override
  String get pidSettings => 'PID设置';

  @override
  String get basicPidAndVtolPidSettings => '基础PID和垂起PID设置';

  @override
  String get steeringSpeedBrakeSettings => '转向、速度、刹车等设置';

  @override
  String get rotorCollectiveSettings => '旋翼、总距等设置';

  @override
  String get allParameters => '全部参数';

  @override
  String get flightControlParameterConfiguration => '飞控参数配置';

  @override
  String get hwidTitle => 'HW ID';

  @override
  String get hwidDescription => '查看飞控传感器硬件设备 ID 与总线信息';

  @override
  String get hwidNotConnected => '未连接飞控，无法读取硬件信息';

  @override
  String get hwidLoading => '正在加载参数，请稍候…';

  @override
  String get hwidNoData =>
      '当前参数表中未找到 *_ID / *_DEVID 硬件参数。请确认已连接 ArduPilot 飞控并完成参数同步。';

  @override
  String get hwidColumnParam => '参数名';

  @override
  String get hwidColumnDevId => 'DevID';

  @override
  String get hwidColumnBusType => '总线类型';

  @override
  String get hwidColumnBus => '总线';

  @override
  String get hwidColumnAddress => '地址';

  @override
  String get hwidColumnDevType => '设备类型';

  @override
  String get droneId => '无人机识别码';

  @override
  String get droneIdDescription => 'OpenDroneID 远程识别配置';

  @override
  String get droneCan => 'DroneCAN';

  @override
  String get droneCanDescription => 'CAN 总线与 DroneCAN 节点配置（需 MAVLink 连接）';

  @override
  String get droneCanConnectionMethod => '连接方式';

  @override
  String get droneCanNodeList => '节点列表';

  @override
  String get droneCanNoNodes => '暂无节点，请选择 CAN 总线并等待节点广播';

  @override
  String get droneCanNodeId => '节点 ID';

  @override
  String get droneCanNodeName => '名称';

  @override
  String get droneCanHealth => '健康';

  @override
  String get droneCanMode => '模式';

  @override
  String get droneCanUptime => '运行时间';

  @override
  String get droneCanDetail => '详情';

  @override
  String get droneCanRequestNodeInfo => '请求节点信息';

  @override
  String get droneCanHealthOk => '正常';

  @override
  String get droneCanHealthWarning => '警告';

  @override
  String get droneCanHealthError => '错误';

  @override
  String get droneCanHealthCritical => '严重';

  @override
  String get droneCanModeOperational => '运行';

  @override
  String get droneCanModeInit => '初始化';

  @override
  String get droneCanModeMaintenance => '维护';

  @override
  String get droneCanModeSoftwareUpdate => '软件更新';

  @override
  String get droneCanModeOffline => '离线';

  @override
  String get droneCanHardwareVersion => '硬件版本';

  @override
  String get droneCanSoftwareVersion => '软件版本';

  @override
  String get droneCanSoftwareCrc => 'SW CRC';

  @override
  String get droneCanQuickParamsTitle => '总线常用参数';

  @override
  String get droneCanQuickParamsDescription =>
      '物理层、协议与比特率、DroneCAN 节点/选项/池、电调与舵机位图、速率、KDE/PiccoloCAN、测试项，以及 CAN 全局（日志、SLCAN）等；仅显示当前飞控已上报的参数名。';

  @override
  String get droneCanGlobalSection => 'CAN 全局';

  @override
  String droneCanBusSection(int busNumber) {
    return 'CAN$busNumber 总线';
  }

  @override
  String get droneCanQuickParamsEmpty =>
      '当前参数列表中暂无 CAN 总线常用项。请确认已连接飞控并完成参数同步，或到「全部参数」搜索 CAN_。';

  @override
  String get droneCanPhysicalDriverRebootHint =>
      '已更新物理 CAN 驱动（CAN_Px_DRIVER）。通常需要重启飞控后，相关子参数才会完整生效。';

  @override
  String get droneCanConnectSlcan => 'SLCAN 直连（USB-CAN）';

  @override
  String get droneCanConnectMulticast => '组播（UDP）';

  @override
  String get droneCanSlcanNotSupported =>
      '当前平台不支持 SLCAN 串口（需 Windows / Linux / macOS 桌面版）。';

  @override
  String get droneCanMulticastNotSupported => '当前平台不支持 UDP 组播。';

  @override
  String get droneCanSlcanSerialPort => '串口';

  @override
  String get droneCanSlcanBaudRate => '波特率';

  @override
  String get droneCanSlcanRefreshPorts => '刷新串口';

  @override
  String get droneCanSlcanStart => '开始监听';

  @override
  String get droneCanSlcanStop => '停止监听';

  @override
  String get droneCanMulticastAddress => '组播地址';

  @override
  String get droneCanMulticastPort => '端口';

  @override
  String get droneCanMulticastStart => '开始接收';

  @override
  String get droneCanMulticastStop => '停止接收';

  @override
  String get droneCanSlcanSerialConflictHint => '请勿与主连接使用同一串口，否则会导致冲突。';

  @override
  String get droneCanTapStartFirst => '请先点击开始接收/监听，再请求节点信息。';

  @override
  String get emergencyControlAuthorization => '紧急控制授权';

  @override
  String get anomalyDetectionThreshold => '异常检测阈值';

  @override
  String get altitudeDescentRateThreshold => '高度下降率阈值';

  @override
  String get attitudeAngleThreshold => '姿态角阈值';

  @override
  String get angularVelocityThreshold => '角速度阈值';

  @override
  String get helloAiAssistant => '您好！我是AI助手，可以帮您解答关于参数设置、飞控状态等问题。';

  @override
  String sorryErrorOccurred(String error) {
    return '抱歉，处理您的问题时出现错误: $error';
  }

  @override
  String get positionedToPhoneLocation => '已定位到手机位置';

  @override
  String get positionedToDefaultLocation => '已定位到默认位置（阳澄湖）';

  @override
  String get enterValidMeasuredVoltage => '请输入有效的测量电压值';

  @override
  String get flightControlVoltageInvalid => '飞控电压无效，无法计算';

  @override
  String get calculatedVoltageMultiplierOutOfRange =>
      '计算的电压倍数超出有效范围 (0.001-100)';

  @override
  String voltageMultiplierUpdated(String value) {
    return '电压倍数已更新为: $value';
  }

  @override
  String get osdLayoutDjiV1V2 => '适用于DJI V1/V2眼镜的标准OSD布局（高清60x22）';

  @override
  String get osdLayoutDjiV1RootWtfos => '适用于DJI V1 root WTFOS的OSD布局（高清60x22）';

  @override
  String get osdLayoutCaddxAvatar => '适用于Caddx阿凡达数字图传的OSD布局（高清60x22）';

  @override
  String get osdLayoutDjiG2 => '适用于DJI G2眼镜的OSD布局（高清60x22）';

  @override
  String get osdLayoutAnalog => '适用于模拟图传的经典OSD布局（标准30x16）';

  @override
  String get logCleared => '日志已清除';

  @override
  String get startRcCalibrationMessage =>
      '确保你的发射机已开启，接收机已通电并连接\n\n确保电机没有电源/没有螺旋桨！！！\n\n点击确定后，移动所有摇杆和开关到极限位置，使红色条到达边界。';

  @override
  String get recordTrimValues => '记录中位值';

  @override
  String get recordTrimValuesMessage => '确保所有摇杆居中，油门最低，点击确定继续';

  @override
  String get rcCalibrationNote => '注意：未连接的通道显示为 1500 ±2\n正常值约为 1100 | 1900';

  @override
  String get enterValidMeasuredCurrent => '请输入有效的测量电流值';

  @override
  String get flightControlCurrentInvalid => '飞控电流无效，无法计算';

  @override
  String get calculatedAmpPerVoltOutOfRange => '计算的安培/伏特超出有效范围 (0.001-100)';

  @override
  String ampPerVoltUpdated(String value) {
    return '安培/伏特已更新为: $value A/V';
  }

  @override
  String get addFromFile => '从文件添加';

  @override
  String get addFromUrl => '从URL添加';

  @override
  String get addKnowledgeBaseContent => '添加知识库内容';

  @override
  String get alignToAircraft => '对准飞机';

  @override
  String get alignToNorth => '对准北方';

  @override
  String get alignedToAircraft => '已设置对飞机';

  @override
  String get alignedToNorth => '已设置对正北';

  @override
  String get alreadyLatestVersion => '当前已是最新版本';

  @override
  String get checkUpdateFailed => '检查更新失败';

  @override
  String get angleFineTune => '角度微调';

  @override
  String get autoReceiveMavlinkData => '自动接收IPC设备的MAVLink数据（端口14550）';

  @override
  String get mavlinkAutostreamWriteUrl =>
      'MAVLink 自动视频流（VIDEO_STREAM_INFORMATION 写入上方地址）';

  @override
  String get mavlinkAutostreamAutoEnableVideo => '收到相机 URL 后自动开启视频';

  @override
  String get videoUdpRequiresGstreamer =>
      'UDP/MPEG-TS/TCP 视频需 GStreamer 后端（ExoPlayer 仅支持 RTSP）';

  @override
  String get videoUdpListenNoTcpTest =>
      'UDP 监听模式无需 TCP 连接测试；开启视频后 GStreamer 将在本地端口等待 RTP 数据';

  @override
  String videoRtspConnectSuccess(String hostPort) {
    return '连接成功 ($hostPort)，RTSP 服务可达';
  }

  @override
  String videoRtspUnableToConnect(String error) {
    return '无法连接: $error';
  }

  @override
  String videoRtspTestFailed(String error) {
    return '测试失败: $error';
  }

  @override
  String get videoQgcVendorQuickPresets => 'QGroundControl 厂商快捷地址';

  @override
  String get videoUvcUsbPreferenceHint =>
      'USB 视频采集卡 / UVC 摄像头。选择设备后点击「连接 USB 视频」，返回主界面即可预览。';

  @override
  String get videoUsbNicReinitSuccess => 'USB 网卡重新初始化成功';

  @override
  String get videoUsbNicReinitFailed => 'USB 网卡重新初始化失败';

  @override
  String get openIpcVideoSource => 'OpenIPC 视频源';

  @override
  String get videoBackendLabel => '视频后端';

  @override
  String get videoBackendAutoRecommended => '自动（推荐）';

  @override
  String get videoBackendVlcCompatible => 'VLC（兼容）';

  @override
  String get videoBackendExoPlayer => 'ExoPlayer';

  @override
  String get videoBackendGstreamerNative => 'GStreamer 原生';

  @override
  String get videoBackendVlcLatencyHint =>
      '提示：VLC 延迟较高（约 2-3 秒）。同设备下 QGC 几乎无延迟因其使用 GStreamer。Android 建议选“自动”或“ExoPlayer”以获得与 QGC 相近的低延迟。';

  @override
  String get videoLowLatencyModeHint => '低延迟模式（减少约200ms，参考 QGC）';

  @override
  String get videoForceRtspOverTcpHint => '强制 RTSP over TCP（若连接被断开可尝试开启）';

  @override
  String get backgroundImportStarted => '已开始后台导入，可在AI设置界面查看进度';

  @override
  String get bandwidthSettings => '频宽设置';

  @override
  String get batchImportFailed => '批量导入失败';

  @override
  String get batchImportFullDescription =>
      '批量导入网站内容可能需要较长时间（几分钟到几十分钟），并且会消耗网络流量。\n\n建议：\n• 确保网络连接稳定\n• 在WiFi环境下进行\n• 可以随时取消操作\n\n是否继续？';

  @override
  String get batchImportInProgress => '正在批量导入网站内容，请稍候...';

  @override
  String get batchImportSuggestions =>
      '建议：\n- 选择较小的网站进行测试\n- 在WiFi环境下进行批量导入\n- 确保设备有足够的存储空间';

  @override
  String get batchImportTip =>
      '提示：批量导入会自动抓取网站的所有子链接内容，可能需要较长时间。建议在WiFi环境下进行。\n最大页面数范围：1-10000（默认500）';

  @override
  String get batchImportWebsite => '批量导入网站';

  @override
  String get cacheCleared => '缓存清理完成';

  @override
  String cacheFileCount(int count) {
    return '$count 个';
  }

  @override
  String get cacheInformation => '缓存信息';

  @override
  String get cacheOperations => '缓存操作';

  @override
  String get cachePath => '缓存路径';

  @override
  String get cacheSize => '缓存大小';

  @override
  String get cacheUsage => '缓存使用';

  @override
  String get channelSelection => '信道选择';

  @override
  String get characters => '字符';

  @override
  String get clearCache => '清理缓存';

  @override
  String get clearExpiredCache30Days => '清理过期缓存（30天以上）';

  @override
  String get codec => '编解码器';

  @override
  String get confirmClearApiKey => '确认清除';

  @override
  String get confirmClearUnusedDemCache =>
      '确定要清理所有未使用的DEM缓存吗？\n\n此操作将删除所有未关联到已下载区域的DEM缓存文件。';

  @override
  String get confirmDeleteDemData => '确定要删除该区域的DEM数据吗？';

  @override
  String get confirmDeleteKnowledgeBaseEntry => '确定要删除这个知识库条目吗？';

  @override
  String get confirmSetHomeLocation => '是否设置家位置？';

  @override
  String get confirmUpgrade => '确认升级';

  @override
  String confirmUpgradeFirmware(String type) {
    return '确认升级$type固件';
  }

  @override
  String confirmWriteOsdPositions(int count) {
    return '确定要将$count个OSD项的位置变更写入飞控并保存到EEPROM吗？';
  }

  @override
  String get contentLength => '内容长度';

  @override
  String get custom => '自定义';

  @override
  String get deleteDemData => '删除DEM数据';

  @override
  String get deleteFailed => '删除失败';

  @override
  String get description => '说明';

  @override
  String get document => '文档';

  @override
  String get downloadTime => '下载时间';

  @override
  String get enableVideoDisplay => '启用视频显示';

  @override
  String get enterRtspStreamUrl =>
      '请输入RTSP推流地址（如：rtsp://192.168.1.1:8554/stream）';

  @override
  String get rtspUrlEmptyHint => '请填写 RTSP 推流地址';

  @override
  String get rtspUsageHint => '使用前请先开启「启用视频显示」并填写正确的 RTSP 地址';

  @override
  String get rtspTimeoutSeconds => 'RTSP 连接超时（秒）';

  @override
  String get videoStatusStarting => '启动中...';

  @override
  String get videoStreamConnectFailed => '视频流连接失败';

  @override
  String get videoRtspTimeoutCheckAddress => '连接超时，请检查 RTSP 地址和网络';

  @override
  String get videoRtspCannotPlayCheckAddress => '无法播放，请检查 RTSP 地址是否正确';

  @override
  String get videoRtspNetworkConnectFailed =>
      '网络连接失败，请检查地址/端口或尝试 RTSP over TCP';

  @override
  String get videoRtspNetworkUnreachable => '网络不可达，请检查设备网络连接';

  @override
  String get videoRtspAddressInvalid => 'RTSP 地址格式错误，请检查地址格式';

  @override
  String get videoRtspConnectionResetHint =>
      'RTSP 连接被服务器断开。建议：1) 尝试 H.264 编码 2) 在设置中开启「强制 RTSP over TCP」3) 确认与推流设备在同一网络';

  @override
  String get videoRtspConnectionFailedQgcHint =>
      'RTSP 连接失败。若 QGC 能播放而本应用不能，可尝试 H.264 或开启「强制 RTSP over TCP」';

  @override
  String get videoStreamInitTimeout => '视频流初始化超时，请检查 RTSP 地址/网络';

  @override
  String videoPlaybackError(Object error) {
    return '视频播放错误: $error';
  }

  @override
  String get enterStandbyMode => '是否进入待机模式？';

  @override
  String get fileNotExists => '文件不存在';

  @override
  String get homeCommandSent => '已发送设置家命令';

  @override
  String get horizontalMotorUnlocked => '水平电机已解锁,请选择锁定方式';

  @override
  String get knowledgeBaseEntries => '知识库条目';

  @override
  String get knowledgeBaseEntryDeleted => '已删除知识库条目';

  @override
  String get knowledgeBaseManagement => '知识库管理';

  @override
  String get knowledgeBaseTip =>
      '提示：\n• 支持从网页URL自动抓取内容\n• 支持从本地Markdown/Text文件添加\n• 知识库内容会用于AI问答，无需API Key也能回答常见问题\n• 建议先使用快速导入按钮导入常用文档';

  @override
  String get leftLarge => '左大';

  @override
  String get leftSmall => '左小';

  @override
  String get loadFromFileFailed => '从文件加载失败';

  @override
  String get loadingContentFromFile => '正在从文件加载内容...';

  @override
  String get longitudeRange => '经度';

  @override
  String get maxPages => '最大页面数：';

  @override
  String get motorTestInstructions =>
      '设置测试时长和油门百分比后，点击\"测试\"按钮开始电机测试。请先确保你已经卸下所有的螺旋桨。';

  @override
  String motorsDetected(int count, String channels) {
    return '检测到 $count 个电机：$channels';
  }

  @override
  String get noAvailableFrequencyScanned => '未扫描到可用频率';

  @override
  String get noAvailableOsdItems => '没有可用的OSD项';

  @override
  String get noDownloadedDemData => '暂无已下载的DEM数据\n点击「下载全部」开始下载';

  @override
  String get noKnowledgeBaseEntries => '暂无知识库条目\n点击上方\"从URL添加\"或\"从文件添加\"来添加内容';

  @override
  String get noMotorConfigurationDetected =>
      '未检测到可测试的电机配置。请将 SERVO*_FUNCTION 设置为 Motor1–8（33–40）。本功能仅支持多旋翼或垂起机型的垂起电机测试，不支持固定翼平飞油门（Throttle）电机。';

  @override
  String get motorTestScopeNote =>
      '电机测试仅支持多旋翼或垂起（QuadPlane）的垂起电机（SERVO*_FUNCTION=Motor1–8），不支持固定翼平飞油门输出测试。';

  @override
  String get notConnectedCannotUpgrade => '未连接设备，无法升级固件';

  @override
  String get osdLayoutChangesCancelled => '已取消OSD布局变更';

  @override
  String get parameter => '参数';

  @override
  String get pleaseEnterApiKey => '请输入 API Key';

  @override
  String get preparingUpgrade => '准备升级...';

  @override
  String get privacyPolicyText =>
      '欢迎使用 AGC 地面站（以下简称“本 App”）。本政策说明我们如何收集、使用、存储和保护您的个人信息，以及您享有的权利。开始使用本 App 即表示您已阅读并同意本政策。\n\n一、我们收集的信息\n1. 账号信息：注册时提供的邮箱、手机号、昵称与密码（密码加密存储，我们无法查看明文）；您可自愿上传头像。\n2. 位置信息：经您授权后，在本 App 使用期间获取设备精确位置，用于地图定位、航点规划与附近设备扫描。本 App 不会在后台持续获取您的位置。\n3. 飞行与设备数据：您主动导入或上传的飞行日志、参数配置文件、固件文件，以及连接无人机时产生的设备标识与遥测数据。\n4. 社区内容：您在社区发布的文字、图片、配置分享与评论。\n5. 售后信息：提交售后工单时填写的订单号、联系人、电话、收货地址与照片。\n6. 诊断信息：App 崩溃时在本地生成的崩溃日志，仅在您主动导出或反馈时上传。\n\n二、我们如何使用这些信息\n- 提供账号登录、设备连接、飞行控制、参数调试、固件升级等核心功能；\n- 在社区展示您发布的内容，并提供举报与屏蔽机制；\n- 处理售后工单、积分兑换与订单查询；\n- 排查崩溃与故障，改进产品稳定性。\n\n三、第三方服务与数据共享\n为实现功能，以下情形会向第三方发送必要数据。我们不会出售您的个人信息：\n- 腾讯元启（AI 助手）：您发送的提问文本及相关上下文，用于生成回答；请勿在对话中填写敏感个人信息。\n- 天地图 / Google 地图：地图瓦片请求会携带当前地图视野范围。\n- 中国民航局 UOM 系统：仅在您主动启用“UOM 报送”并填写自有资质信息后，按您配置的频率上报飞行识别与位置数据；报送主体与合规责任为您本人或本单位。\n- 地形高程服务（open-elevation / SRTM）：在航点规划与地形分析时发送坐标点以查询海拔，请求可能传输至境外服务器；本机已有离线 DEM 数据时不会发起请求。\n- 我们的自有服务器：用于登录、社区、售后与配置分享。\n- 系统服务：当您使用系统分享、地图导航等能力时。\n\n四、存储与保留期限\n- 账号信息保留至您注销账号，注销后 30 天内删除或匿名化；\n- 社区内容保留至您删除内容或注销账号；\n- 售后工单、订单与兑换记录按法律法规要求的期限保留；\n- 崩溃日志默认仅保存在您的设备本地。\n\n五、您的权利\n- 访问与更正：账号设置中可查看和修改昵称、头像、手机号、密码。\n- 删除：账号设置 → 删除账号，可永久删除账号及关联个人数据（法律法规要求保留的交易记录除外）。\n- 撤回授权：可在系统设置中关闭位置、相册、麦克风、蓝牙等权限；关闭后对应功能不可用，但不影响其他功能。\n- 社区内容管理：可删除自己发布的帖子与评论，可屏蔽其他用户。\n\n六、未成年人\n本 App 面向具备无人机操控能力的成年用户。未满 18 周岁的用户应在监护人指导下使用，并遵守当地关于未成年人操控无人机的规定。\n\n七、数据安全\n我们采取访问控制、密码加密存储等措施保护您的信息。请注意，无人机图传与局域网设备通信可能依赖设备自身的安全机制。\n\n八、联系我们\n如对本政策有疑问、需要行使上述权利，或想了解数据删除进度，请联系 contact@example.com，我们将在 15 个工作日内答复。\n\n九、政策更新\n本政策更新后会在 App 内公布，重大变更会以弹窗提示。继续使用即表示接受更新后的政策。';

  @override
  String get prompt => '提示';

  @override
  String get quickImportArduPilot => '快速导入：ArduPilot';

  @override
  String get quickImportFeidan => '快速导入：飞蛋科技';

  @override
  String get recommendedVersion => '推荐版本';

  @override
  String get refresh => '刷新';

  @override
  String get refreshCacheInformation => '刷新缓存信息';

  @override
  String get relayBoard => '转发板';

  @override
  String get returnToZero => '归0';

  @override
  String get rightLarge => '右大';

  @override
  String get rightSmall => '右小';

  @override
  String get saveFailedPleaseRetry => '保存失败，请重试';

  @override
  String get scan => '扫描';

  @override
  String get scanTimeoutPleaseRetry => '扫描超时，请重试';

  @override
  String get scanning => '扫描中....';

  @override
  String get scanningPleaseWait => '正在扫描中，请稍候...';

  @override
  String get screenUi => '屏幕UI';

  @override
  String get selectDemDownloadRegion => '选择DEM下载区域';

  @override
  String selectFirmwareFileFor(String type) {
    return '选择$type固件文件';
  }

  @override
  String get selectFrequency => '选择频率';

  @override
  String get selectRegionToDownload => '选择区域下载';

  @override
  String get downloadAllDemData => '下载全部';

  @override
  String confirmDownloadAllDemData(String size) {
    return '将下载全国范围DEM地形数据（约 $size MB），用于 3D 飞行日志地形显示。\n\n是否继续？';
  }

  @override
  String get sendFailedPleaseCheckConnection => '发送失败，请检查连接';

  @override
  String get setHome => '设置家';

  @override
  String get setHomeLocation => '设置家';

  @override
  String get signal => '信号';

  @override
  String get standby => '待机';

  @override
  String get standbyCommandSent => '已发送待机命令';

  @override
  String get standbyMode => '待机模式';

  @override
  String get startBatchImport => '开始批量导入';

  @override
  String get successfullyAddedFromFile => '已成功从文件添加知识库条目';

  @override
  String get systemStatus => '系统状态';

  @override
  String get tagsHint => '参数,设置,校准';

  @override
  String get tagsOptional => '标签（可选，用逗号分隔）';

  @override
  String get titleOptional => '标题（可选，自动从网页提取）';

  @override
  String get unableToOpenWebPage => '无法打开网页';

  @override
  String get unlockFailed => '解锁失败，请检查连接';

  @override
  String get upgradeComplete => '升级完成';

  @override
  String get upgradeFailed => '升级失败';

  @override
  String get upgradeInProgressDoNotRepeat => '升级正在进行中，请勿重复操作';

  @override
  String upgrading(int progress) {
    return '升级中: $progress%';
  }

  @override
  String upgradingFirmware(String type) {
    return '正在升级$type固件';
  }

  @override
  String get verificationError => '验证过程出错';

  @override
  String get videoSourceType => '视频源类型';

  @override
  String get warningDoNotDisconnectDuringUpgrade => '警告: 升级过程中请勿断开连接！';

  @override
  String get webUrl => '网页URL';

  @override
  String get webpage => '网页';

  @override
  String get websiteUrl => '网站URL（将自动抓取所有子链接）';

  @override
  String get success => '成功';

  @override
  String get failed => '失败';

  @override
  String get disarm => '解锁';

  @override
  String get noEmergencyControlRecords => '暂无紧急控制记录';

  @override
  String get reason => '原因';

  @override
  String daysAgo(int days) {
    return '$days天前';
  }

  @override
  String hoursAgo(int hours) {
    return '$hours小时前';
  }

  @override
  String minutesAgo(int minutes) {
    return '$minutes分钟前';
  }

  @override
  String get justNow => '刚刚';

  @override
  String get flightControllerCalibrationComplete => '飞控校准完成';

  @override
  String get xCoordinate => 'X坐标';

  @override
  String get yCoordinate => 'Y坐标';

  @override
  String get parameterRange => '范围';

  @override
  String get setButton => '设置';

  @override
  String get dfuDevice => 'DFU设备';

  @override
  String get rtspStream => 'RTSP推流';

  @override
  String get openIpcSettings => 'OpenIpc设置';

  @override
  String get mavlinkData => 'MAVLink数据';

  @override
  String get aiSettings => 'AI 设置';

  @override
  String get afterSales => '售后';

  @override
  String get afterSalesSubmit => '提交售后';

  @override
  String get afterSalesQuery => '进度查询';

  @override
  String get afterSalesOrderNo => '订单号';

  @override
  String get afterSalesOrderNoHint => '请输入订单号';

  @override
  String get afterSalesOrderNoRequired => '请填写订单号';

  @override
  String get afterSalesProductType => '产品类型';

  @override
  String get afterSalesProductTypeHint => '请输入产品类型';

  @override
  String get afterSalesProductTypeRequired => '请填写产品类型';

  @override
  String get afterSalesReturnTrackingNo => '寄回单号';

  @override
  String get afterSalesReturnTrackingHint => '请输入寄回快递单号';

  @override
  String get afterSalesReturnTrackingRequired => '请填写寄回单号';

  @override
  String get afterSalesProductPhotos => '产品照片';

  @override
  String get afterSalesPhotoProductPhysical => '产品实际实物图（必传）';

  @override
  String get afterSalesPhotoOrderScreenshot => '订单截图（必传）';

  @override
  String get afterSalesPhotoExtras => '补充图片（选填，可多张）';

  @override
  String get afterSalesPhotosRequired => '请上传产品实物图与订单截图';

  @override
  String get afterSalesSelectPhoto => '选择图片';

  @override
  String get afterSalesSelectPhotos => '选择产品照片';

  @override
  String get afterSalesSubmitButton => '提交';

  @override
  String get afterSalesSubmitSuccess => '提交成功';

  @override
  String get afterSalesSubmitFailed => '提交失败';

  @override
  String get afterSalesQueryButton => '查询';

  @override
  String get afterSalesMyList => '我的售后';

  @override
  String get afterSalesStatusSubmitted => '售后提交';

  @override
  String get afterSalesStatusReturningToService => '返厂途中';

  @override
  String get afterSalesStatusInspecting => '检修中';

  @override
  String get afterSalesStatusReturningToCustomer => '寄回途中';

  @override
  String get afterSalesStatusCompleted => '确认完结';

  @override
  String get afterSalesConfirmComplete => '确认完成';

  @override
  String get afterSalesRepairResult => '检修结果';

  @override
  String get afterSalesContactName => '联系人';

  @override
  String get afterSalesContactNameHint => '请输入联系人姓名';

  @override
  String get afterSalesContactPhone => '电话';

  @override
  String get afterSalesContactPhoneHint => '请输入联系电话';

  @override
  String get afterSalesShippingAddress => '收货地址';

  @override
  String get afterSalesShippingAddressHint => '请输入收货地址（寄回产品用）';

  @override
  String get afterSalesDamageDescription => '问题描述';

  @override
  String get afterSalesDamageDescriptionHint => '请描述产品故障现象、损坏部位等，便于我们快速处理';

  @override
  String get afterSalesContactInfoSection => '联系与收货信息';

  @override
  String get aiServiceType => 'AI 服务类型';

  @override
  String get localKnowledgeBase => '本地知识库（免费）';

  @override
  String get localKnowledgeBaseTitle => '本地知识库';

  @override
  String get localKnowledgeBaseDescription => '使用本地知识库回答问题，无需API Key，完全免费';

  @override
  String get deepSeekAI => 'DeepSeek AI（需要API Key）';

  @override
  String get deepSeekAIDescription => '使用DeepSeek AI增强回答，需要配置API Key';

  @override
  String get localKnowledgeBaseMode =>
      '本地知识库模式：\n• 完全免费，无需API Key\n• 基于已导入的文档和网页内容\n• 建议先批量导入 ArduPilot 和飞蛋科技文档\n• 可在\"知识库管理\"中添加更多内容';

  @override
  String get deepSeekAIMode =>
      'DeepSeek AI模式：\n• 需要配置API Key\n• 提供更智能的回答\n• 可以结合本地知识库使用';

  @override
  String get rollChannel => '横滚';

  @override
  String get pitchChannel => '俯仰';

  @override
  String get yawChannel => '偏航';

  @override
  String get throttleChannel => '油门';

  @override
  String get aileronChannel => '副翼';

  @override
  String get elevatorChannel => '升降舵';

  @override
  String get rudderChannel => '方向舵';

  @override
  String get flightModeNotSet => '未设置';

  @override
  String get gyroscope => '陀螺仪';

  @override
  String get gyroscope2 => '陀螺仪2';

  @override
  String get accelerometer => '加速度计';

  @override
  String get accelerometer2 => '加速度计2';

  @override
  String get compass => '罗盘';

  @override
  String get esc => '电调';

  @override
  String get compass2 => '罗盘2';

  @override
  String get barometer => '气压计';

  @override
  String get gps => 'GPS';

  @override
  String get calibrated => '已校准';

  @override
  String get notCalibrated => '未校准';

  @override
  String get statusUnknown => '状态未知';

  @override
  String get detectedStatusUnknown => '已检测到（状态未知）';

  @override
  String get detectedNotEnabled => '已检测到（未启用）';

  @override
  String get battery1Monitor => '电池1监控器';

  @override
  String get battery2Monitor => '电池2监控器';

  @override
  String get battery1Capacity => '电池1电量';

  @override
  String get battery2Capacity => '电池2电量';

  @override
  String get gcsFailsafe => 'GCS故障保护';

  @override
  String get ekfFailsafe => 'EKF故障保护';

  @override
  String get battery1LowFailsafe => '电池1低电量故障保护';

  @override
  String get battery1CriticalFailsafe => '电池1临界电量故障保护';

  @override
  String get battery2LowFailsafe => '电池2低电量故障保护';

  @override
  String get battery2CriticalFailsafe => '电池2临界电量故障保护';

  @override
  String get rtl => 'RTL';

  @override
  String get gpsLocked => '已定位';

  @override
  String get gpsNotLocked => '未定位';

  @override
  String get satellites => '颗卫星';

  @override
  String get compassSelection => '罗盘选择（可多选）：';

  @override
  String get compassNotDetected => '未检测到罗盘';

  @override
  String get defaultValue => '默认';

  @override
  String get aircraftOrientation => '飞机方向（AHRS_ORIENTATION）：';

  @override
  String get airspeedInformation => '空速计信息：';

  @override
  String get model => '型号';

  @override
  String get enableAirspeed => '启用空速计';

  @override
  String get airspeedCalibrationInstruction1 => '1. 确保空速管未堵塞且连接正常';

  @override
  String get airspeedCalibrationInstruction2 => '2. 飞行器处于静止状态';

  @override
  String get airspeedCalibrationInstruction3 => '3. 在无风环境下进行校准（风速 < 3 m/s）';

  @override
  String get airspeedCalibrationInstruction4 => '4. 点击\"开始校准\"';

  @override
  String get airspeedCalibrationInstruction5 => '5. 重要：空速管必须保持开放，不能被堵塞';

  @override
  String get airspeedCalibrationInstruction6 => '6. 直到校准完成（通常需要5-10秒）';

  @override
  String get rcCalibrationInstructions => '校准说明';

  @override
  String get rcCalibrationInstruction1 => '1. 点击\"开始校准\"后，移动所有摇杆和开关到极限位置';

  @override
  String get rcCalibrationInstruction2 => '2. 观察红色条到达边界，记录最大最小值';

  @override
  String get rcCalibrationInstruction3 => '3. 点击\"保存校准\"按钮，系统会自动记录中位值并保存结果';

  @override
  String get saving => '保存中...';

  @override
  String get statusColon => '状态: ';

  @override
  String voiceRecognized(String text) {
    return '识别: $text';
  }

  @override
  String voiceCommand(String command) {
    return '命令: $command';
  }

  @override
  String voiceError(String error) {
    return '错误: $error';
  }

  @override
  String get voiceCommandLeft => '左转';

  @override
  String get voiceCommandRight => '右转';

  @override
  String get voiceCommandForward => '前进';

  @override
  String get voiceCommandBackward => '后退';

  @override
  String get voiceCommandAscend => '上升';

  @override
  String get voiceCommandDescend => '下降';

  @override
  String get voiceCommandHoldAltitude => '保持高度';

  @override
  String get voiceCommandRtl => '返航';

  @override
  String get voiceCommandLand => '降落';

  @override
  String get voiceCommandHover => '悬停';

  @override
  String get voiceCommandAltHold => '定高';

  @override
  String get voiceCommandGuided => '引导';

  @override
  String get voiceCommandArm => '解锁';

  @override
  String get voiceCommandDisarm => '锁定';

  @override
  String get voiceCommandUnknown => '未知命令';

  @override
  String get voiceCommandValidationFailed => '命令验证失败: 当前状态不允许执行此命令';

  @override
  String get voiceCommandExecutionSuccess => '执行成功';

  @override
  String get voiceCommandExecutionFailed => '执行失败';

  @override
  String get voiceListening => '正在监听...';

  @override
  String get voiceNotListening => '未监听';

  @override
  String get voiceStopListening => '停止监听';

  @override
  String get voiceStartListening => '开始监听';

  @override
  String get webviewInitFailed => 'WebView初始化失败';

  @override
  String get webviewWindowsRequiresWebview2 => 'Windows平台需要WebView2运行时支持。';

  @override
  String get webviewInstallWebview2Step1 =>
      '1. 确保已安装Microsoft Edge WebView2运行时';

  @override
  String get webviewInstallWebview2Step2 => '2. 运行: flutter pub get';

  @override
  String get webviewInstallWebview2Step3 => '3. 重新构建并启动应用';

  @override
  String get setupFailedCheckConnection => '设置失败，请检查连接';

  @override
  String get firmwareUpgradeComplete => '固件升级完成！';

  @override
  String get deviceWillAutoReboot => '设备将自动重启';

  @override
  String get gpsStatus => 'GPS状态';

  @override
  String get satellitesUnit => '颗';

  @override
  String get loadingBinFile => '加载BIN文件';

  @override
  String get loadingBinFileProgress => '加载中...';

  @override
  String get binFileLoadSuccess => 'BIN文件加载成功';

  @override
  String get demDataDownloadComplete => 'DEM数据下载完成';

  @override
  String get demTerrainDataManagement => 'DEM地形数据管理';

  @override
  String get terrainDataManagement => '地形数据管理';

  @override
  String get demTerrainTab => 'DEM（3D回放）';

  @override
  String get srtmTerrainTab => 'SRTM（飞控地形）';

  @override
  String get terrainLoadProgress => '地形负载进度';

  @override
  String get terrainLoadComplete => '完成';

  @override
  String get terrainLoadFailed => '地形加载失败';

  @override
  String get srtmPrefetchChina => '预下载中国区域';

  @override
  String get srtmPrefetchChinaTitle => '预下载 SRTM 瓦片';

  @override
  String get srtmPrefetchChinaMessage =>
      '将按需下载中国陆地区域所需的 SRTM3 高程瓦片（约 1°×1°/块），用于 MAVLink 地形协议向飞控提供地形数据。下载量较大，建议在 Wi-Fi 下进行。是否继续？';

  @override
  String get srtmDownloading => '正在下载 SRTM 瓦片…';

  @override
  String get srtmDownloadComplete => 'SRTM 瓦片下载完成';

  @override
  String get srtmNoTilesCached => '暂无已缓存 SRTM 瓦片';

  @override
  String get srtmConfirmClearCache => '确定清除所有 SRTM 瓦片缓存？';

  @override
  String srtmCacheSummary(int count, String sizeMb) {
    return '已缓存 $count 个瓦片，共 $sizeMb MB';
  }

  @override
  String daysAgoUsed(int days) {
    return '$days天前使用';
  }

  @override
  String get urlFormatIncorrect => 'URL格式不正确，请以http://或https://开头';

  @override
  String get aiAssistant => 'AI 助手';

  @override
  String get aiTutorial => 'AI调参教程';

  @override
  String get aiTuning => 'AI 调参';

  @override
  String get openInSystemBrowser => '在系统浏览器中打开';

  @override
  String get inputYourQuestion => '输入您的问题...';

  @override
  String get send => '发送';

  @override
  String get view3d => '3D视图';

  @override
  String channelConfigNotImplemented(String modelName) {
    return '$modelName 的通道配置待实现';
  }

  @override
  String get quad4Plus1Tail => '4+1垂起（平尾）';

  @override
  String get quad4Plus2Tilt => '4+2倾转（平尾）';

  @override
  String get apiKeyValidationSuccess => 'API Key 验证成功！';

  @override
  String get apiKeyValidationFailed => 'API Key 验证失败，请检查是否正确';

  @override
  String apiKeyValidationError(String error) {
    return '验证过程出错: $error';
  }

  @override
  String get apiKeySaved => 'API Key 已保存';

  @override
  String get apiKeyCleared => 'API Key 已清除';

  @override
  String get confirmClearApiKeyMessage => '确定要清除 API Key 吗？清除后 AI 功能将无法使用。';

  @override
  String get featureSwitches => '功能开关';

  @override
  String get enableAIFeature => '启用 AI 功能';

  @override
  String get enableAIFeatureDescription => '开启后，将显示 AI 助手悬浮按钮和相关功能';

  @override
  String get aiParameterValidation => 'AI 参数验证';

  @override
  String get aiParameterValidationDescription => '启用后，参数检测将使用 AI 进行深度分析';

  @override
  String get aiParameterValidationNotSupported => '当前页面不支持AI参数验证';

  @override
  String get aiSmartQA => 'AI 智能问答';

  @override
  String get aiSmartQADescription => '启用后，智能问答将使用 AI 增强回答';

  @override
  String get aiReplySpeech => '朗读 AI 回复';

  @override
  String get aiReplySpeechDescription =>
      'AI 回答完成后自动语音播报。需开启系统/应用内的「语音播报」，且设备支持 TTS。';

  @override
  String get aiVoiceInput => '语音输入';

  @override
  String get aiVoiceInputStop => '停止聆听';

  @override
  String get aiVoiceInputUnavailable => '当前平台不支持语音输入';

  @override
  String get aiVoiceInputInitFailed => '语音识别不可用，请检查麦克风与系统权限';

  @override
  String get aiRequiresLogin => '请先登录';

  @override
  String get aiRequiresLoginDescription => '登录后可开启并使用 AI 智能问答、参数验证、调参建议等功能。';

  @override
  String get aiRequiresLoginToUse => '请先登录后再使用 AI 功能。';

  @override
  String get knowledgeBaseSupportedContent =>
      '支持内容：\n• 从网页URL自动抓取内容\n• 从本地Markdown/Text文件添加\n• 手动添加自定义内容';

  @override
  String get deepSeekProvidesPowerfulAI => 'DeepSeek 提供强大的 AI 能力，可以：';

  @override
  String get enhancedParameterValidation => '增强参数验证，提供更准确的建议';

  @override
  String get smartQA => '智能问答，回答飞控相关问题';

  @override
  String get sufficientFreeQuota => '免费额度充足，适合日常使用';

  @override
  String get apiKeyConfiguration => 'API Key 配置';

  @override
  String get configured => '已配置';

  @override
  String get notConfigured => '未配置';

  @override
  String get pleaseEnterDeepSeekApiKey => '请输入 DeepSeek API Key';

  @override
  String get knowledgeBaseImportProgress => '知识库导入进度';

  @override
  String get importing => '正在导入...';

  @override
  String get instructions => '使用说明';

  @override
  String get instructionStep1 => '访问 DeepSeek 平台注册账号';

  @override
  String get instructionStep2 => '在 API Keys 页面创建 API Key';

  @override
  String get instructionStep3 => '复制 API Key 并粘贴到上方输入框';

  @override
  String get instructionStep4 => '点击\"测试连接\"验证 API Key';

  @override
  String get instructionStep5 => '验证成功后点击\"保存\"';

  @override
  String get apiKeySecurityNotice =>
      'API Key 将安全存储在设备本地，不会上传到服务器。请妥善保管您的 API Key，不要泄露给他人。';

  @override
  String get apiProvider => 'API 服务商';

  @override
  String apiProviderSwitchedTo(String name) {
    return 'API 服务商已切换为: $name';
  }

  @override
  String get takeoffSettings => '抛飞设置';

  @override
  String get landingSettings => '降落设置';

  @override
  String get otherSettings => '其他设置';

  @override
  String get tiltSettings => '倾转设置';

  @override
  String get transitionSettings => '转换设置';

  @override
  String get assistSettings => '辅助设置';

  @override
  String get motorSettings => '电机设置';

  @override
  String get rateLimitSettings => '速率限制';

  @override
  String get speedAndAngleSettings => '速度和角度设置';

  @override
  String get loiterSettings => '悬停设置';

  @override
  String get verticalSpeedSettings => '垂直速度设置';

  @override
  String get waypointNavigationSettings => '航点导航设置';

  @override
  String get copterPilotModeSettings => '手控模式速度';

  @override
  String get copterPilotSpeedHorizontal => '手控最大水平速度';

  @override
  String get copterPilotSpeedHorizontalDescription =>
      'PILOT_SPEED：自稳/定高/悬停下摇杆最大水平速度（cm/s，ArduCopter）。';

  @override
  String get copterPilotClimbSpeed => '手控最大上升速度';

  @override
  String get copterPilotClimbSpeedDescription =>
      'PILOT_SPEED_UP：手控最大上升速度（cm/s）。';

  @override
  String get copterPilotDescentSpeed => '手控最大下降速度';

  @override
  String get copterPilotDescentSpeedDescription =>
      'PILOT_SPEED_DN：手控最大下降速度（cm/s）。';

  @override
  String get copterPilotAccelVertical => '手控最大垂直加速度';

  @override
  String get copterPilotAccelVerticalDescription =>
      'PILOT_ACCEL_Z：手控垂直油门最大加速度（cm/s²）。';

  @override
  String get copterRtlReturnSpeed => '返航水平速度';

  @override
  String get copterRtlReturnSpeedDescription =>
      'RTL_SPEED：返航时水平速度（cm/s）。0 表示使用 WPNAV 速度。';

  @override
  String get copterLandSettings => '降落设置';

  @override
  String get copterLandSpeed => '降落速度';

  @override
  String get copterLandSpeedDescription =>
      'LAND/RTL 降落最后阶段的垂直下降速度（LAND_SPD_MS 为 m/s，旧版 LAND_SPEED 为 cm/s）';

  @override
  String get copterLandSpeedHigh => '降落高速阶段速度';

  @override
  String get copterLandSpeedHighDescription =>
      '降落第一阶段下降速度；为 0 时使用航点下降速度（WPNAV_SPEED_DN）';

  @override
  String get copterAcroRateSettings => '特技模式角速率限制';

  @override
  String get copterAcroRollRate => '特技最大横滚角速率';

  @override
  String get copterAcroRollRateDescription =>
      'MC_ACRO_R_RATE：特技模式最大横滚角速率（deg/s）。';

  @override
  String get copterAcroPitchRate => '特技最大俯仰角速率';

  @override
  String get copterAcroPitchRateDescription =>
      'MC_ACRO_P_RATE：特技模式最大俯仰角速率（deg/s）。';

  @override
  String get copterAcroYawRate => '特技最大偏航角速率';

  @override
  String get copterAcroYawRateDescription =>
      'MC_ACRO_Y_RATE：特技模式最大偏航角速率（deg/s）。';

  @override
  String get inavTabSetup => '设置';

  @override
  String get inavTabCalibration => '校准';

  @override
  String get inavTabMixer => '混控';

  @override
  String get inavTabOutputs => '输出';

  @override
  String get inavTabPorts => '端口';

  @override
  String get inavTabConfiguration => '配置';

  @override
  String get inavTabFailsafe => '失控保护';

  @override
  String get inavTabPidTuning => 'PID 调整';

  @override
  String get inavTabAdvancedTuning => '进阶调整';

  @override
  String get inavTabProgramming => '编程';

  @override
  String get inavTabReceiver => '接收机';

  @override
  String get inavTabModes => '模式';

  @override
  String get inavTabAdjustments => '调整';

  @override
  String get inavTabGps => 'GPS';

  @override
  String get inavTabMagnetometer => '罗盘';

  @override
  String get inavMagHelp =>
      '罗盘板对齐与校准。航向/俯仰/横滚为已保存设置下的值；北=0°，东=90°，南=180°，西=270°。校准时请在空中缓慢旋转飞行器各轴。';

  @override
  String get inavMagCalibrate => '罗盘校准';

  @override
  String get inavMagBoardAlignment => '板对齐 (align_board_*)';

  @override
  String get inavMagBoardInfo =>
      '板级传感器安装方向，与 align_board_roll / align_board_pitch / align_board_yaw 对应。';

  @override
  String get inavMagRoll => 'Roll';

  @override
  String get inavMagPitch => 'Pitch';

  @override
  String get inavMagYaw => 'Yaw';

  @override
  String get inavTabMissionControl => '任务控制';

  @override
  String get inavTabOsd => 'OSD';

  @override
  String get inavTabLedStrip => 'LED 灯带';

  @override
  String get inavTabSensors => '传感器';

  @override
  String get inavTabLogging => '日志';

  @override
  String get inavLoggingNote =>
      '数据<span style=\"color: red\">仅会</span>在此页面记录，关闭此页面将会 <span style=\"color: red\">取消</span> 数据记录，并且应用将会返回<strong>\"普通配置\"</strong>状态。<br />你可以选择合适的全局刷新率，飞控出于性能考虑，只会每<strong>1</strong>秒写入一次日志。';

  @override
  String get inavLoggingSamplesSaved => '采样已保存';

  @override
  String get inavLoggingLogSize => '记录大小：';

  @override
  String get inavLoggingSpeed => '采样间隔';

  @override
  String get inavLoggingStart => '开始记录';

  @override
  String get inavLoggingStop => '停止记录';

  @override
  String get inavLoggingButtonLogFile => '选择记录文件';

  @override
  String get inavLoggingErrorOneProperty => '至少需要选择一个数据集来记录';

  @override
  String get inavLoggingErrorLogFile => '请选择记录文件';

  @override
  String get inavLoggingErrorNotConnected => '请先<strong>连接</strong>';

  @override
  String get inavTabOnboardLogging => '黑匣子';

  @override
  String get inavTabCli => 'CLI命令行';

  @override
  String get inavRefresh => '刷新';

  @override
  String get inavSave => '保存';

  @override
  String get inavSaving => '保存中…';

  @override
  String get inavReadOnly => '只读';

  @override
  String get inavCapabilities => '能力';

  @override
  String get inavConfiguratorVersion => '配置程序版本';

  @override
  String get inavFcFirmwareVersion => '飞控固件版本';

  @override
  String get inavSensorStatusGyro => '陀螺仪';

  @override
  String get inavSensorStatusGyroShort => '陀螺';

  @override
  String get inavSensorStatusAccel => '加速度计';

  @override
  String get inavSensorStatusAccelShort => '加速';

  @override
  String get inavSensorStatusBaro => '气压计';

  @override
  String get inavSensorStatusBaroShort => '气压';

  @override
  String get inavSensorStatusMag => '磁力计';

  @override
  String get inavSensorStatusMagShort => '磁';

  @override
  String get inavSensorStatusGps => 'GPS';

  @override
  String get inavSensorStatusGpsShort => 'GPS';

  @override
  String get inavSensorStatusSonar => '超声波/测距';

  @override
  String get inavSensorStatusSonarShort => '声呐';

  @override
  String get inavSensorAirspeed => '空速';

  @override
  String get inavSensorAirspeedShort => '速度';

  @override
  String get inavSensorOpticalFlow => '光流';

  @override
  String get inavSensorOpticalFlowShort => '光流';

  @override
  String get inavSensorDataFlashNotFound => '未找到数据闪存芯片';

  @override
  String get inavSensorDataFlashFreeSpace => '数据闪存: 剩余 ';

  @override
  String get inavGpsStatus => 'GPS 状态';

  @override
  String get inavSensorsTitle => '传感器';

  @override
  String get inavBlackboxTitle => '黑匣子';

  @override
  String get inavPortsTitle => '端口';

  @override
  String get inavFailsafeTitle => '失控保护';

  @override
  String get inavOsdTitle => 'OSD';

  @override
  String get inavAdjustmentsTitle => '调整';

  @override
  String get inavAdjustmentsNoDataHint => '无调整数据，请检查连接或刷新';

  @override
  String get inavProgrammingPlaceholder => 'INAV 编程：JavaScript 脚本编辑与上传功能暂未实现。';

  @override
  String get inavTabSearch => '搜索';

  @override
  String get inavSearchHint => '搜索设置…';

  @override
  String get inavSearchNoResults => '未找到匹配的参数';

  @override
  String get inavProgrammingLogicConditions => '逻辑条件';

  @override
  String get inavProgrammingPidControllers => 'PID 控制器';

  @override
  String get inavNoLogicConditions => '无逻辑条件';

  @override
  String get inavNoProgrammablePids => '无可编程 PID';

  @override
  String get inavLogicId => '#';

  @override
  String get inavLogicEnabled => '启用';

  @override
  String get inavLogicOp => '操作';

  @override
  String get inavLogicAType => 'A 类型';

  @override
  String get inavLogicAVal => 'A 值';

  @override
  String get inavLogicBType => 'B 类型';

  @override
  String get inavLogicBVal => 'B 值';

  @override
  String get inavLogicActivator => '激活';

  @override
  String get inavLogicFlags => '标志';

  @override
  String get inavPidId => '#';

  @override
  String get inavPidEnabled => '启用';

  @override
  String get inavPidSetpoint => '设定点';

  @override
  String get inavPidMeasurement => '测量';

  @override
  String get inavPidP => 'P';

  @override
  String get inavPidI => 'I';

  @override
  String get inavPidD => 'D';

  @override
  String get inavPidFF => 'FF';

  @override
  String get inavPidOutput => '输出';

  @override
  String get inavPidTabMain => '主PID增益';

  @override
  String get inavPidTabOther => '附加PID增益';

  @override
  String get inavPidTabRates => 'Rates & Expo';

  @override
  String get inavPidTabFilters => '滤波器';

  @override
  String get inavPidTabMechanics => '机械特性';

  @override
  String get inavPidSelectDefaults => '选择默认值';

  @override
  String get inavPidResetController => '重置 PID';

  @override
  String get inavPidAxisRoll => '横滚';

  @override
  String get inavPidAxisPitch => '俯仰';

  @override
  String get inavPidAxisYaw => '偏航';

  @override
  String get inavPidProportional => '比例(P)';

  @override
  String get inavPidIntegral => '积分(I)';

  @override
  String get inavPidDerivative => '微分(D)';

  @override
  String get inavPidFeedForward => '前馈';

  @override
  String get inavPidNoData => '未加载 PID 数据';

  @override
  String get inavPidOtherTitle => '其它 PID';

  @override
  String get inavPidFiltersTitle => '滤波器';

  @override
  String get inavPidMechanicsTitle => '机械特性';

  @override
  String get inavPidRatesTitle => 'Rates & Expo';

  @override
  String get inavEzTuneTitle => 'EZ Tune';

  @override
  String get inavEzTuneEnabledTips =>
      '启用时，Ez Tune 将覆盖多个 INAV 设置以简化调整，仅需 7 个滑块即可自动调整其它设置。适合新用户与快速调新机。高级构建不建议使用，会覆盖所有设置；启用后本页 PID 设置将由 Ez Tune 覆盖。';

  @override
  String get inavEzTuneEnable => '启用';

  @override
  String get inavPreview => '预览';

  @override
  String get inavConfiguration => '配置';

  @override
  String get inavEscProtocol => '电调协议';

  @override
  String get inavServoRate => '舵机速率';

  @override
  String get inav3dDeadbandLow => '3D 死区下限';

  @override
  String get inav3dDeadbandHigh => '3D 死区上限';

  @override
  String get inav3dNeutral => '3D 中位';

  @override
  String get inavMotors => '电机';

  @override
  String get inavMaster => '总控';

  @override
  String get inavName => '名称';

  @override
  String get inavMiddle => '中位';

  @override
  String get inavMin => '最小';

  @override
  String get inavMax => '最大';

  @override
  String get inavRate => '速率';

  @override
  String get inavReverse => '反向';

  @override
  String get inavMotor => '电机';

  @override
  String get inavServo => '舵机';

  @override
  String get inavServos => '舵机';

  @override
  String get inavLiveMode => '实时模式';

  @override
  String get inavUpdate => '更新';

  @override
  String get inavAccelerationNoiseRms => '加速度噪声 RMS';

  @override
  String get inavCurrentA => '电流 [A]';

  @override
  String get inavVoltageV => '电压 [V]';

  @override
  String get inavMappingTable => '映射表';

  @override
  String get inavOutputMappingNotLoaded => '输出映射未加载';

  @override
  String get inavFunction => '功能';

  @override
  String get inavMotorMixer => '电机混控';

  @override
  String get inavThrottle => '油门';

  @override
  String get inavRoll => '横滚';

  @override
  String get inavPitch => '俯仰';

  @override
  String get inavYaw => '偏航';

  @override
  String get inavAdd => '添加';

  @override
  String get inavInput => '输入';

  @override
  String get inavFixedValue => '固定值';

  @override
  String get inavWeight => '权重';

  @override
  String get inavSpeed => '速度';

  @override
  String get inavActive => '激活';

  @override
  String get inavServoMixer => '舵机混控';

  @override
  String get inavPwmOutputDisabledWarning =>
      'PWM 输出已禁用，电机和舵机输出无法工作。请在下方启用 PWM_OUTPUT_ENABLE。';

  @override
  String get inavPwmOutputEnableDetailed => '启用 PWM 输出（PWM_OUTPUT_ENABLE）';

  @override
  String get inavMotorStopConfigMismatchWarning =>
      '电机停止配置与当前平台类型不匹配，请检查 MOTOR_STOP（motorstop_on_low）。';

  @override
  String get inavMotorStopDetailed => '电机停止（MOTOR_STOP / motorstop_on_low）';

  @override
  String get inavIdleThrottleDetailed => '怠速油门（throttle_idle）';

  @override
  String get inavThrottleScaleDetailed => '油门比例（throttle_scale）';

  @override
  String get inavMotorPolesDetailed => '电机极数（motor_poles）';

  @override
  String inavIdleThrottleDigitalTip(Object currentPercent) {
    return '提示：数字协议（如 DShot）建议怠速油门 > 7%（当前 $currentPercent%）。';
  }

  @override
  String inavIdleThrottleAnalogTip(Object currentPercent) {
    return '提示：模拟协议建议怠速油门 > 10%（当前 $currentPercent%）。';
  }

  @override
  String get inavReversibleMotorsDetailed => '可逆电机（REVERSIBLE_MOTORS）';

  @override
  String get inavReversibleMotorsTip => '提示：启用可逆电机需要电调支持 3D/可逆模式，并正确设置死区与中位。';

  @override
  String inavMotorIndexShort(Object index) {
    return '电机$index';
  }

  @override
  String get inavMotorTestModeNotes =>
      '电机测试模式提示：\n请先拆下桨叶并保持安全距离。\n解锁状态下不允许进入测试模式。';

  @override
  String get inavTestModeDisabledWhileArmed => '测试模式（解锁时禁用）';

  @override
  String get inavEnableMotorOutputControlTestMode => '启用电机输出控制（开启测试模式）';

  @override
  String inavOutputTimerLabel(
      Object ledSuffix, Object outputIndex, Object timerIndex) {
    return 'S$outputIndex$ledSuffix（定时器 $timerIndex）';
  }

  @override
  String get inavThrottleRangeWarning => '油门值应在 [0..1] 范围内';

  @override
  String get inavWizardAssignMotorIndexHint => '为每个电机位置分配电机编号。\n每个编号必须唯一。';

  @override
  String inavMotorPosition(Object index) {
    return '电机位置 $index';
  }

  @override
  String get inavInvalidMotorMappingDuplicate => '映射无效（存在重复电机编号）。';

  @override
  String get inavApply => '应用';

  @override
  String inavMotorHash(Object index) {
    return '电机 #$index';
  }

  @override
  String get inavEzTunePreview => 'PID 预览';

  @override
  String get inavEzTuneRatePreview => '速率预览';

  @override
  String get inavPidStabilizedRates => '自稳速率';

  @override
  String get inavPidStabilizedExpo => '自稳曲线';

  @override
  String get inavPidManualRates => '手动速率';

  @override
  String get inavPidManualExpo => '手动曲线';

  @override
  String get inavPidLimits => '限制';

  @override
  String get inavPidRateDynamics => '速率动态';

  @override
  String get inavPidMainFilters => '主滤波器';

  @override
  String get inavPidAdvancedFilters => '高级滤波器';

  @override
  String get inavPidDtermFilters => 'D-term 滤波器';

  @override
  String get inavPidRpmFilters => 'RPM 滤波器';

  @override
  String get inavPidITermMechanics => 'I-term 机械特性';

  @override
  String get inavPidDTermMechanics => 'D-term 机械特性';

  @override
  String get inavPidTpaMechanics => '推力PID衰减';

  @override
  String get inavPidFwLevelTrim => '固定翼水平调整';

  @override
  String get inavPidNoRates => '未加载 Rates 数据';

  @override
  String get inavPidNoRateProfile => '未加载 Rate Profile。';

  @override
  String get inavPidNoRateDynamics => '固件未返回 Rate Dynamics。';

  @override
  String get inavAdvTuningSectionLaunch => '固定翼发射设置';

  @override
  String get inavAdvTuningSectionFixedWingLanding => '固定翼着陆设置';

  @override
  String get inavAdvTuningSectionPower => '电池估算设置';

  @override
  String get inavAdvTuningSectionFixedWingNav => '固定翼导航设置';

  @override
  String get inavAdvTuningSectionMultiRotorNav => '多旋翼导航设置';

  @override
  String get inavAdvTuningSectionMultirotorBraking => '多旋翼刹车模式设置';

  @override
  String get inavAdvTuningSectionRth => '返航设置';

  @override
  String get inavAdvTuningSectionGeozone => '地理围栏设置';

  @override
  String get inavAdvTuningSectionGeneralNav => '通用导航设置';

  @override
  String get inavAdvTuningSectionWaypoint => '航点飞行设置';

  @override
  String get inavAdvTuningSectionAutoLanding => '自动降落设置';

  @override
  String get inavAdvTuningLaunchIdleThr => '怠速油门';

  @override
  String get inavAdvTuningLaunchIdleDelay => '怠速油门延迟';

  @override
  String get inavAdvTuningWiggleWakeIdle => '摆动唤醒怠速';

  @override
  String get inavAdvTuningLaunchMaxAngle => '最大抛出角度';

  @override
  String get inavAdvTuningLaunchMotorDelay => '油门延迟';

  @override
  String get inavAdvTuningLaunchMinTime => '最小发射启动时间';

  @override
  String get inavAdvTuningLaunchSpinupTime => '电机加速时间';

  @override
  String get inavAdvTuningLaunchThr => '发射油门';

  @override
  String get inavAdvTuningLaunchClimbAngle => '爬升角度';

  @override
  String get inavAdvTuningLaunchTimeout => '发射超时';

  @override
  String get inavAdvTuningLaunchMaxAltitude => '最大高度';

  @override
  String get inavAdvTuningLaunchEndTime => '结束过渡时间';

  @override
  String get inavAdvTuningFwLandApproachLength => '最终进场长度';

  @override
  String get inavAdvTuningFwLandFinalApproachPitch2throttle =>
      '最终进场时俯仰到油门比率修改器';

  @override
  String get inavAdvTuningFwLandGlideAlt => '滑行阶段初始高度';

  @override
  String get inavAdvTuningFwLandFlareAlt => '停滞阶段初始高度';

  @override
  String get inavAdvTuningFwLandGlidePitch => '滑行阶段俯仰值';

  @override
  String get inavAdvTuningFwLandFlarePitch => '停滞阶段俯仰值';

  @override
  String get inavAdvTuningFwLandMaxTailwind => '最大顺风';

  @override
  String get inavAdvTuningIdlePower => '怠速功率';

  @override
  String get inavAdvTuningCruisePower => '巡航功率';

  @override
  String get inavAdvTuningCruiseSpeed => '巡航速度';

  @override
  String get inavAdvTuningRthEnergyMargin => '返航所需能量';

  @override
  String get inavAdvTuningMinThrottle => '最小油门';

  @override
  String get inavAdvTuningMaxThrottle => '最大油门';

  @override
  String get inavAdvTuningCruiseThrottle => '巡航油门';

  @override
  String get inavAdvTuningAllowManualThrIncrease => '允许手动增加油门';

  @override
  String get inavAdvTuningMinThrottleDownPitch => '最小油门俯冲俯仰';

  @override
  String get inavAdvTuningPitchToThrottle => '俯仰到油门';

  @override
  String get inavAdvTuningPitch2thrSmoothing => '俯仰到油门平滑';

  @override
  String get inavAdvTuningPitch2thrThreshold => '俯仰到油门阈值';

  @override
  String get inavAdvTuningMaxBankAngle => '最大横滚角';

  @override
  String get inavAdvTuningNavManualClimbRate => '手动爬升率';

  @override
  String get inavAdvTuningMaxClimbAngle => '最大爬升角';

  @override
  String get inavAdvTuningMaxDiveAngle => '最大俯冲角';

  @override
  String get inavAdvTuningCruiseYawRate => '巡航偏航率';

  @override
  String get inavAdvTuningLoiterRadius => '绕圈半径';

  @override
  String get inavAdvTuningLoiterDirection => '绕圈方向';

  @override
  String get inavAdvTuningControlSmoothness => '控制平滑度';

  @override
  String get inavAdvTuningSoaringMotorStop => '滑翔电机停止';

  @override
  String get inavAdvTuningSoaringPitchDeadband => '滑翔俯仰死区';

  @override
  String get inavAdvTuningAltControlResponse => '高度控制响应';

  @override
  String get inavAdvTuningUserControlMode => '用户控制模式';

  @override
  String get inavAdvTuningDefaultAutoSpeed => '默认自动速度';

  @override
  String get inavAdvTuningMaxAutoSpeed => '最大自动速度';

  @override
  String get inavAdvTuningMaxManualSpeed => '最大手动速度';

  @override
  String get inavAdvTuningNavAutoClimbRate => '自动爬升率';

  @override
  String get inavAdvTuningAltholdThrottle => '高度保持油门';

  @override
  String get inavAdvTuningHoverThrottle => '悬停油门';

  @override
  String get inavAdvTuningWpSlowdown => '航点减速';

  @override
  String get inavAdvTuningBrakingSpeedThreshold => '刹车速度阈值';

  @override
  String get inavAdvTuningBrakingDisengageSpeed => '刹车解除速度';

  @override
  String get inavAdvTuningBrakingTimeout => '刹车超时';

  @override
  String get inavAdvTuningBrakingBoostFactor => '刹车增强系数';

  @override
  String get inavAdvTuningBrakingBoostTimeout => '刹车增强超时';

  @override
  String get inavAdvTuningBoostSpeedThreshold => '增强速度阈值';

  @override
  String get inavAdvTuningBoostDisengageSpeed => '增强解除速度';

  @override
  String get inavAdvTuningBrakingBankAngle => '刹车横滚角';

  @override
  String get inavAdvTuningRthAltMode => '返航高度模式';

  @override
  String get inavAdvTuningRthAltitude => '返航高度';

  @override
  String get inavAdvTuningRthHomeAltitude => '返航到家高度';

  @override
  String get inavAdvTuningClimbFirst => '返航前爬升';

  @override
  String get inavAdvTuningTwoStageClimbMode => '两阶段爬升模式';

  @override
  String get inavAdvTuningTwoStageAltitude => '两阶段高度';

  @override
  String get inavAdvTuningUseLinearDescent => '使用线性下降';

  @override
  String get inavAdvTuningLinearDescentStartDistance => '线性下降起始距离';

  @override
  String get inavAdvTuningClimbIgnoreEmerg => '爬升忽略紧急';

  @override
  String get inavAdvTuningAltControlOverride => '高度控制覆盖';

  @override
  String get inavAdvTuningTrackbackMode => '轨迹返回模式';

  @override
  String get inavAdvTuningTrackbackDistance => '轨迹返回距离';

  @override
  String get inavAdvTuningSafehomeUsageMode => '安全着陆点模式';

  @override
  String get inavAdvTuningSafehomeMaxDistance => '安全着陆点最大距离';

  @override
  String get inavAdvTuningTailFirst => '机尾优先';

  @override
  String get inavAdvTuningAllowLanding => '返航之后降落';

  @override
  String get inavAdvTuningMinRthDistance => '最小返航距离';

  @override
  String get inavAdvTuningAbortThreshold => '返航终止阈值';

  @override
  String get inavAdvTuningFailsafeMissionDelay => '失控保护任务延迟';

  @override
  String get inavAdvTuningDetectionDistance => '检测距离';

  @override
  String get inavAdvTuningAvoidAltitudeRange => '避障高度范围';

  @override
  String get inavAdvTuningSafeAltitudeDistance => '安全高度距离';

  @override
  String get inavAdvTuningSafehomeAsInclusive => '安全点视为包含区';

  @override
  String get inavAdvTuningSafehomeZoneAction => '安全点区域动作';

  @override
  String get inavAdvTuningMrStopDistance => '多旋翼停止距离';

  @override
  String get inavAdvTuningNoWayHomeAction => '无法返航动作';

  @override
  String get inavAdvTuningMaxAltitude => '最大航行高度';

  @override
  String get inavAdvTuningOverridesMotorStop => '覆盖电机停止';

  @override
  String get inavAdvTuningWaypointRadius => '航点半径';

  @override
  String get inavAdvTuningWaypointSafeDistance => '航点安全距离';

  @override
  String get inavAdvTuningLoadOnBoot => '启动时加载';

  @override
  String get inavAdvTuningEnforceAltitude => '强制高度';

  @override
  String get inavAdvTuningFwTrackingAccuracy => '固定翼跟踪精度';

  @override
  String get inavAdvTuningFwTrackingMaxAngle => '固定翼跟踪最大角';

  @override
  String get inavAdvTuningFwTurnSmoothing => '固定翼转弯平滑';

  @override
  String get inavAdvTuningMissionRestart => '任务重启';

  @override
  String get inavAdvTuningMaxAltVspd => '最大高度垂直速度';

  @override
  String get inavAdvTuningSlowdownMaxAlt => '减速最大高度';

  @override
  String get inavAdvTuningSlowdownMinAlt => '减速最小高度';

  @override
  String get inavAdvTuningMinAltVspd => '最小高度垂直速度';

  @override
  String get inavAdvTuningEmergencyDescentRate => '紧急下降率';

  @override
  String get inavAdvTuningHeadingHoldRateLimit => '航向保持速率限制';

  @override
  String inavGvarLabel(String index) {
    return 'GVAR $index';
  }

  @override
  String get inavMixerWizard => '电机混控向导';

  @override
  String get inavApplyPresetTitle => '应用预设规则';

  @override
  String get inavApplyPresetContent => '这将加载预设混控规则并应用到飞控。保存后飞控将重启。';

  @override
  String get inavSaveAndReboot => '保存并重启';

  @override
  String get inavPlatformConfig => '平台配置';

  @override
  String get inavPlatformType => '平台类型';

  @override
  String get inavMotorDirection => '电机方向';

  @override
  String get inavNormal => '正向';

  @override
  String get inavReversed => '反向';

  @override
  String get inavMixerControlProfileLinking => '混控控制配置联动';

  @override
  String get inavTimerOutputs => '定时器输出';

  @override
  String get inavTimerAuto => 'AUTO';

  @override
  String get inavTimerMotors => 'MOTORS';

  @override
  String get inavTimerServos => 'SERVOS';

  @override
  String get inavMixerPreset => '混控预设';

  @override
  String get inavPreset => '预设';

  @override
  String get inavMixerNotLoaded => '混控未加载';

  @override
  String get inavLogicConditions => '逻辑条件';

  @override
  String get inavLogicConditionsNotSupported => '固件未返回 Logic conditions（或不支持）。';

  @override
  String get inavLogicConditionsSimplifiedNote =>
      '简化版编辑器：Enabled / Activator / Operation / OperandA/B type+value / Flags。（后续可继续按 INAV 的 operand 类型 UI 细化。）';

  @override
  String get inavLoadAndApply => '加载并应用';

  @override
  String get inavLoad => '加载';

  @override
  String get inavTimerOutputsNotRead => '未读取输出映射（或固件未返回可用 timer）';

  @override
  String inavTimerLabel(String n) {
    return '定时器 $n';
  }

  @override
  String get inavCopy => '复制';

  @override
  String get inavPaste => '粘贴';

  @override
  String get inavClear => '清空';

  @override
  String get inavSend => '发送';

  @override
  String get inavSearch => '搜索';

  @override
  String get inavCliPlaceholder => '在此输入命令';

  @override
  String get inavMissionSafehomeGeozone => '返航点 / 地理围栏';

  @override
  String get inavPageNotAvailable => '该页面在当前固件下不可用';

  @override
  String get inavSensorConnected => '已连接';

  @override
  String get inavSensorDisconnected => '未连接';

  @override
  String get inavSaveEeprom => '保存EEPROM';

  @override
  String get inavLoadOsdData => '加载 OSD 数据';

  @override
  String get inavOsdLoading => 'OSD 数据加载中（需要固件支持 MSP2 OSD API）…';

  @override
  String get inavGpsNavigateToPorts => '前往端口配置';

  @override
  String get inavGpsStatusHint => 'GPS 状态与定位信息。端口与协议配置请在「端口」页面为相应串口启用 GPS 功能。';

  @override
  String get inavGpsStatusHintWithPorts =>
      'GPS 状态与定位信息。端口与协议配置请点击「前往端口配置」或左侧「端口」菜单。';

  @override
  String get inavUnsavedChanges => '未保存更改';

  @override
  String get inavSynchronized => '已同步';

  @override
  String get inavError => '错误';

  @override
  String get inavReadOnlyPrefix => '只读';

  @override
  String get inavPortsIdentifier => '标识';

  @override
  String get inavPortsConfiguration => '配置';

  @override
  String get inavPortsTelemetry => '遥测';

  @override
  String get inavPortsSerialRx => '串口接收';

  @override
  String get inavPortsSensors => '传感器';

  @override
  String get inavPortsPeripherals => '外设';

  @override
  String get inavPortsFunction => '功能';

  @override
  String get inavDisabled => '禁用';

  @override
  String get inavMspBaud => 'MSP 波特率';

  @override
  String get inavTelemetryBaud => '遥测波特率';

  @override
  String get inavBaud => '波特率';

  @override
  String get inavAuto => '自动';

  @override
  String get inavPortsHelpLead => '注意:';

  @override
  String get inavPortsHelpBody => '并非所有组合功能都有效，当飞控检测到端口冲突时便会重置这个端口的设置';

  @override
  String get inavPortsHelpDanger => '一个UART端口只能设置一个功能,同时设置两个功能，保存后会重置所有端口设置';

  @override
  String get inavPortsNoConfig => '未读取到端口配置。';

  @override
  String get inavMspPortWarning => 'MSP 端口警告';

  @override
  String get inavMspPortWarningLead => '注意：';

  @override
  String get inavMspPortWarningText =>
      '在超过两个 UART 端口上启用 MSP 可能干扰 USB 通信。建议在不需要 MSP 的端口上关闭它。';

  @override
  String get inavLedStripLoading =>
      'LED Strip 数据加载中（需要固件支持 MSP2 LED_STRIP_CONFIG_EX）…';

  @override
  String get inavLoadLedStrip => '加载 LED Strip 配置';

  @override
  String get inavLedStripNoData => '固件未返回 LED strip 数据。';

  @override
  String get inavLedGrid => 'LED 网格 (16×16)';

  @override
  String get inavProperties => '属性';

  @override
  String get inavLedStripHint => '网格编辑、功能选择、方向/颜色/修饰；保存写入 EEPROM，可选重启。';

  @override
  String get inavBaseFunction => '基础功能';

  @override
  String get inavOverlays => '叠加';

  @override
  String get inavDirections => '方向';

  @override
  String get inavColorIndex => '颜色索引';

  @override
  String get inavParams => '参数 (0..63)';

  @override
  String get inavBlackboxHint =>
      '存储状态、Blackbox 配置；保存写入 EEPROM。擦除 Dataflash 前请确认。下载日志功能后续补齐。';

  @override
  String get inavEraseDataflash => '擦除 Dataflash';

  @override
  String get inavDataflash => 'Dataflash';

  @override
  String get inavSdcard => 'SD 卡';

  @override
  String get inavBlackboxNotSupported => '固件不支持或未读取';

  @override
  String get inavDevice => '设备';

  @override
  String get inavRateNum => '速率分子';

  @override
  String get inavRateDen => '速率分母';

  @override
  String get inavIncludeFlagsHex => '包含标志 (十六进制)';

  @override
  String get inavResetSettings => '恢复默认设置';

  @override
  String get inavSoftSerialWarning => 'SoftSerial 可能对时序敏感';

  @override
  String get inavMsp => 'MSP';

  @override
  String get inavSetupHint =>
      '此页面用于检查姿态/传感器状态与电池/GPS 信息，并可一键「重置设置」。与 INAV 原版一致：重置会触发飞控重启，应用将自动重连。';

  @override
  String get inavCalibMagTitle => '罗盘校准';

  @override
  String get inavCalibOpflowTitle => '光流计校准';

  @override
  String get inavProcessing => '处理中…';

  @override
  String get inavCalibAccStartTitle => '加速度计校准';

  @override
  String get inavCalibAccStartContent =>
      '将飞控板依照图示摆放，然后按下「校准」按键。重复 6 个方位动作并且尽量保持稳定。';

  @override
  String get inavCalibAccDoneTitle => '校准完成';

  @override
  String get inavCalibAccDoneContent => '加速度计校准完成，检查数值并保存。';

  @override
  String get inavCalibAccTitle => '加速度计校准';

  @override
  String get inavCalibAccNote =>
      '注意 : 如果陀螺仪以不同角度安装或安装在飞控下方，请依照图示中陀螺仪指向的步骤进行校准，否则将无法完成校准';

  @override
  String get inavCalibAccValues => '加速度计数值';

  @override
  String get inavCalibAccCalibrate => '校准加速度计';

  @override
  String get inavCalibAccReset => '重置加速度计校准';

  @override
  String get inavCalibMagStart => '开始罗盘校准';

  @override
  String get inavCalibOpflowStart => '开始光流校准';

  @override
  String get inavCalibMagButton => '校准罗盘';

  @override
  String get inavCalibOpflowButton => '校准光流计';

  @override
  String get inavCalibMagHint => '开始校准之后，您有 30 秒的时间将飞行器旋转到各个方向(前后左右上下)';

  @override
  String get inavCalibOpflowHint =>
      '按下按钮后你有 30 秒时间把飞机拿在空中，向两侧倾斜但不要有水平位移。注意光流传感器任何时候都需要朝向地面。';

  @override
  String get inavModesHint =>
      '为每个模式 (Box) 配置 AUX 通道与 PWM 范围；保存后写入 EEPROM，无需重启。';

  @override
  String get inavAddRange => '添加范围';

  @override
  String get inavModeId => '模式 ID';

  @override
  String get inavAuxChannel => 'AUX 通道';

  @override
  String get inavRange => '范围';

  @override
  String get inavFailsafeStage2Title => 'Stage 2 失控设置';

  @override
  String get inavNoData => '暂无数据';

  @override
  String get inavFailsafeStage2Action => 'Stage 2 失控动作';

  @override
  String get inavFailsafeDelay => '失控延时 (0.1s)';

  @override
  String get inavFailsafeThrottle => '失控油门 (us)';

  @override
  String get inavFailsafeOffDelay => '失控关断延时 (0.1s)';

  @override
  String get inavMinDistanceLimit => '启用最小距离限制';

  @override
  String get inavMinDistanceCm => '最小距离 (cm)';

  @override
  String get inavMinDistanceProc => '最小距离动作';

  @override
  String get inavUseStage2 => '沿用 Stage 2';

  @override
  String get inavResetAndReboot => '重置并重启';

  @override
  String get inavConfirmReset => '确认重置设置';

  @override
  String get inavConfirmResetContent => '该操作会恢复默认配置并重启飞控，可能导致飞控配置丢失。确定继续？';

  @override
  String get inavCancel => '取消';

  @override
  String get inavClose => '关闭';

  @override
  String get inavArmingChecks => '解锁前检查';

  @override
  String get inavBlockedUavNotLevel => '飞行器处于水平状态';

  @override
  String get inavBlockedSensorsCalibrating => '即时校准';

  @override
  String get inavBlockedSystemOverloaded => 'CPU 负载';

  @override
  String get inavBlockedNavigationSafety => '导航处于安全状态';

  @override
  String get inavBlockedCompassNotCalibrated => '罗盘已校准';

  @override
  String get inavBlockedAccelerometerNotCalibrated => '加速度计已校准';

  @override
  String get inavBlockedInvalidSetting => '设置已验证';

  @override
  String get inavBlockedHardwareFailure => '硬件处于正常状态';

  @override
  String get inavItem => '项目';

  @override
  String get inavValue => '值';

  @override
  String get inavCellCount => '电芯数';

  @override
  String get inavBatteryVoltage => '电池电压';

  @override
  String get inavBatteryPercent => '电量统计';

  @override
  String get inavBatteryRemaining => '电池剩余容量';

  @override
  String get inavBatteryFullWhenPlugged => '电池充满时插入';

  @override
  String get inavUseCapacityThresholds => '电池使用上限阈值';

  @override
  String get inavPowerW => '功率';

  @override
  String get inavMahDrawn => '已用容量';

  @override
  String get inavWhDrawn => '已用容量';

  @override
  String get inavGpsFixType => '定位类型';

  @override
  String get inavGpsSatCount => '卫星数';

  @override
  String get inavGpsLat => '纬度';

  @override
  String get inavGpsLon => '经度';

  @override
  String get inavGpsFixNone => '无定位';

  @override
  String get inavGpsFix2d => '2D';

  @override
  String get inavGpsFix3d => '3D';

  @override
  String get inavGpsStats => 'GPS 统计';

  @override
  String get inavMap => '地图';

  @override
  String get inavGpsWaiting => '等待 GPS 数据…';

  @override
  String get inavGpsAlt => '海拔';

  @override
  String get inavGpsSpeed => '速度';

  @override
  String get inavGpsDistanceToHome => '距返航点';

  @override
  String get inavGpsHdop => 'HDOP';

  @override
  String get inavGpsEph => 'EPH';

  @override
  String get inavGpsEpv => 'EPV';

  @override
  String inavGpsUnknown(String n) {
    return '未知($n)';
  }

  @override
  String get inavGpsNotFound => '未检测到 GPS（或未启用）';

  @override
  String get inavGpsNotRead => 'GPS 数据未读取';

  @override
  String get inavWebView2Required => '3D 需要 WebView2 Runtime（Windows）';

  @override
  String get inavWebView2Hint => '请安装 Microsoft Edge WebView2 Runtime。';

  @override
  String get inavSwitchTo2d => '切换到 2D';

  @override
  String get inav3dLoadFailed => '3D 加载失败';

  @override
  String get inavRetry => '重试';

  @override
  String get inavInfo => '信息';

  @override
  String get inavInstruments => '仪表';

  @override
  String get inavSwitchTo3d => '切换到 3D';

  @override
  String get inavAttitudeNotLoaded => '姿态数据未加载（需要 MSP_ATTITUDE）';

  @override
  String get inavAttitudeModel => '姿态 / 模型 (Attitude)';

  @override
  String get inavSetupItem => '项目';

  @override
  String get inavSetupX => 'X';

  @override
  String get inavSetupY => 'Y';

  @override
  String get inavSetupZ => 'Z';

  @override
  String get inavConfigHelpNote =>
      '配置树来自 INAV Setting API。点击分组展开。保存写入 EEPROM 并重启。';

  @override
  String get inavConfigPageHelp =>
      '此页面用于配置传感器硬件、功能开关、电压/电流计、VTX、云台、头追等。保存会写入 EEPROM 并重启飞控，随后将自动重连。';

  @override
  String get inavReceiverHint =>
      '配置接收机类型、通道映射与 RC 平滑；保存后写入 EEPROM 并重启。虚拟摇杆仅在接收机类型为 MSP 时可用。';

  @override
  String get inavRcChannels => 'RC 通道';

  @override
  String get inavChannelMap => '通道映射 (RC Map)';

  @override
  String get inavVirtualJoystick => '虚拟摇杆';

  @override
  String get inavVirtualJoystickTitle => '虚拟摇杆';

  @override
  String get inavVirtualJoystickHint =>
      'INAV 原版在浏览器中通过新窗口打开虚拟摇杆，用于无遥控器时测试。本应用暂不提供独立摇杆窗口；连接时请使用真实接收机或模拟器。';

  @override
  String get inavOk => '确定';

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
  String get inavNotRead => '未读取';

  @override
  String get inavStep => '步骤';

  @override
  String inavStepNumber(Object number) {
    return 'Step $number';
  }

  @override
  String get inavProject => '项目';

  @override
  String get inavMagCalibrated => '罗盘已校准';

  @override
  String get inavCfgSensors => '传感器';

  @override
  String get inavCfgAccelerometer => '加速度计';

  @override
  String get inavCfgMagnetometer => '磁力计';

  @override
  String get inavCfgBarometer => '气压计';

  @override
  String get inavCfgPitot => '空速管';

  @override
  String get inavCfgRangefinder => '测距';

  @override
  String get inavCfgOpticalFlow => '光流';

  @override
  String get inavCfgI2cSpeed => 'I2C 速度';

  @override
  String get inavCfgI2c400Warning => '建议使用 800KHZ（部分硬件在 400KHZ 下可能出现 I2C 错误）。';

  @override
  String get inavCfgI2cLowWarning => 'I2C 速度过低，可能导致传感器通信异常。';

  @override
  String get inavCfgFeatures => '功能';

  @override
  String get inavCfgVoltageCurrent => '电压 / 电流传感器';

  @override
  String get inavCfgVoltageMeterType => '电压表类型';

  @override
  String get inavCfgBatteryScale => '电池刻度 (vbatscale)';

  @override
  String get inavCfgBatteryVoltage => '电池电压';

  @override
  String get inavCfgBatteryCurrent => '电池电流';

  @override
  String get inavCfgVoltageSource => '电压源';

  @override
  String get inavCfgRaw => '原始';

  @override
  String get inavCfgSagCompensated => '压降补偿';

  @override
  String get inavCfgCurrentMeterType => '电流表类型';

  @override
  String get inavCfgCurrentScale => '电流刻度';

  @override
  String get inavCfgCurrentOffset => '电流偏移';

  @override
  String get inavCfgCurrentMeterNotRead => '固件未返回 CURRENT_METER_CONFIG。';

  @override
  String get inavCfgBatterySettings => '电池设置';

  @override
  String get inavCfgMiscNotRead => '未读取到 MISC 配置。';

  @override
  String get inavCfgCells => '电芯数 (bat_cells)';

  @override
  String get inavCfgCellDetectVoltage => '电芯检测电压';

  @override
  String get inavCfgMinCellVoltage => '最低电芯电压';

  @override
  String get inavCfgMaxCellVoltage => '最高电芯电压';

  @override
  String get inavCfgWarningCellVoltage => '电芯警告电压';

  @override
  String get inavCfgCapacityUnit => '容量单位';

  @override
  String get inavCfgMah => 'mAh';

  @override
  String get inavCfgMwh => 'mWh';

  @override
  String get inavCfgCapacity => '容量';

  @override
  String get inavCfgCapacityWarning => '容量警告 (%)';

  @override
  String get inavCfgCapacityCritical => '容量危急 (%)';

  @override
  String get inavCfgVtx => '图传 (VTX)';

  @override
  String get inavCfgVtxNote => '仅在合法的地方使用图传飞行，请始终参考VTX用户手册和当地法规!';

  @override
  String get inavCfgVtxBand => '频段';

  @override
  String get inavCfgVtxChannel => '频道';

  @override
  String get inavCfgVtxPower => '功率等级';

  @override
  String get inavCfgVtxLowPowerDisarm => '当飞行器上锁时切换为低功率';

  @override
  String get inavCfgGimbal => '云台';

  @override
  String get inavCfgSensitivity => '灵敏度';

  @override
  String get inavCfgPanChannel => '水平通道';

  @override
  String get inavCfgTiltChannel => '俯仰通道';

  @override
  String get inavCfgRollChannel => '横滚通道';

  @override
  String get inavCfgHeadtracker => '头追';

  @override
  String get inavCfgType => '类型';

  @override
  String get inavCfgPanRatio => '水平比例';

  @override
  String get inavCfgTiltRatio => '俯仰比例';

  @override
  String get inavCfgRollRatio => '横滚比例';

  @override
  String get inavCfgNotSupported => '不支持';

  @override
  String inavCfgLabelNotRead(Object label) {
    return '$label 未读取';
  }

  @override
  String get inavRcReceiverType => '接收机类型';

  @override
  String get inavRcSerialRx => 'Serial RX';

  @override
  String get inavRcSerialRxInverted => 'Serial RX 反相';

  @override
  String get inavRcSerialRxHalfduplex => 'Serial RX 半双工';

  @override
  String get inavRcFrSkyOptions => 'FrSky 选项';

  @override
  String get inavRcFrskyPitchRoll => 'FrSky 俯仰/横滚';

  @override
  String get inavRcSmartportFuelUnit => 'SmartPort 燃油单位';

  @override
  String get inavRcMapNote =>
      '配置 ROLL/PITCH/YAW/THROTTLE 对应的 RC 通道。保存写入 MSP_RX_MAP 并重启。';

  @override
  String get inavRcConfigNotRead => '未读取到接收机配置';

  @override
  String get inavRcNoData => '暂无RC数据';

  @override
  String get inavRcMapTo => '映射到';

  @override
  String get inavRcDeadband => 'RC 死区';

  @override
  String get inavRcDeadbandLabel => '遥控器死区';

  @override
  String get inavRcYawDeadband => '偏航死区';

  @override
  String get inavRcRssiSmooth => 'RSSI 与 RC 平滑';

  @override
  String get inavRcRssiChannel => 'RSSI 通道';

  @override
  String get inavRcRssiSource => 'RSSI 源';

  @override
  String get inavRcSmoothing => 'RC 平滑';

  @override
  String get inavRcThrottle => '油门';

  @override
  String get inavRcThrottleMid => '油门中位';

  @override
  String get inavRcThrottleExpo => '油门曲线';

  @override
  String get inavModesHideUnused => '隐藏未使用的模式';

  @override
  String get inavModesConfig => '模式配置';

  @override
  String get inavModesOther => '手动模式';

  @override
  String get inavModesNoData => '暂无模式数据';

  @override
  String get inavModesNoDataHint => '请点击刷新或添加模式范围';

  @override
  String get inavCfgFeatureGeozone => '地理围栏';

  @override
  String get inavCfgFeatureFwAutotrim => '固定翼自动配平';

  @override
  String get inavCfgFeatureBatProfileAutoswitch => '电池配置自动切换';

  @override
  String get inavCfgFeatureThrVbatComp => '油门电压补偿';

  @override
  String get inavCfgFeatureTxProfSel => '发射机配置选择';

  @override
  String get inavCfgFeatureFwLaunch => '固定翼发射';

  @override
  String get inavCfgFeatureAirmode => '空中模式';

  @override
  String get inavCfgFeatureOsd => 'OSD';

  @override
  String get inavCfgFeatureSoftspi => '软SPI';

  @override
  String get inavCfgFeaturePwmOutputEnable => 'PWM输出使能';

  @override
  String get inavCfgFeatureBlackbox => '黑匣子';

  @override
  String get inavCfgFeatureDashboard => '仪表盘';

  @override
  String get inavCfgFeatureLedStrip => 'LED灯带';

  @override
  String get inavCfgFeatureRssiAdc => 'RSSI ADC';

  @override
  String get inavCfgFeatureReversibleMotors => '反转电机';

  @override
  String get inavCfgFeatureTelemetry => '遥测';

  @override
  String get inavCfgFeatureGps => 'GPS';

  @override
  String get inavCfgFeatureSoftserial => '软串口';

  @override
  String get inavCfgFeatureVbat => '电池电压';

  @override
  String get inavCfgFeatureCurrentMeter => '电流计';

  @override
  String get inavAdvTuningTitle => '进阶调整';

  @override
  String get inavAdvTuningRefresh => '刷新';

  @override
  String get inavAdvTuningRefreshBusy => '刷新中…';

  @override
  String get inavAdvTuningSaveReboot => '保存并重启';

  @override
  String get inavAdvTuningSaveBusy => '保存中…';

  @override
  String get inavAdvTuningSubtitleFw => '固定翼调整';

  @override
  String get inavAdvTuningSubtitleMr => '多旋翼调整';

  @override
  String get inavAdvTuningSubtitleGeneric => '通用调整';

  @override
  String get inavAdvTuningHeaderAirplane => '固定翼进阶调整';

  @override
  String get inavAdvTuningHeaderMultirotor => '多旋翼进阶调整';

  @override
  String get inavAdvTuningHeaderGeneric => '进阶调整：通用设置';

  @override
  String get inavConfigurationFeatureEnabled => '启用';

  @override
  String get speedNavigationSettings => '速度和导航设置';

  @override
  String get cruiseSpeed => '巡航速度';

  @override
  String get cruiseSpeedDescription => '自动模式下的目标速度';

  @override
  String get waypointOvershoot => '航点过冲';

  @override
  String get waypointOvershootDescription => '允许越过航点的最大距离';

  @override
  String get navl1Period => 'L1导航周期';

  @override
  String get navl1PeriodDescription => 'L1控制器周期，影响转弯平滑度';

  @override
  String get navl1Damping => 'L1导航阻尼';

  @override
  String get navl1DampingDescription => 'L1控制器阻尼系数';

  @override
  String get turnRadius => '转弯半径';

  @override
  String get turnRadiusDescription => '车辆最小转弯半径，0表示使用默认值';

  @override
  String get turnMaxG => '最大转弯G力';

  @override
  String get turnMaxGDescription => '转弯时的最大横向加速度';

  @override
  String get throttleSettings => '油门设置';

  @override
  String get cruiseThrottle => '巡航油门';

  @override
  String get cruiseThrottleDescription => '自动模式下的巡航油门';

  @override
  String get throttleMin => '最小油门';

  @override
  String get throttleMinDescription => '油门输出的最小值';

  @override
  String get throttleMax => '最大油门';

  @override
  String get throttleMaxDescription => '油门输出的最大值';

  @override
  String get auxChannelSettings => '辅助通道设置';

  @override
  String get ch7Option => '通道7功能';

  @override
  String get ch7OptionDescription => 'RC7/AUX1通道功能选项';

  @override
  String get ch8Option => '通道8功能';

  @override
  String get ch8OptionDescription => 'RC8/AUX2通道功能选项';

  @override
  String get ch9Option => '通道9功能';

  @override
  String get ch9OptionDescription => 'RC9/AUX3通道功能选项';

  @override
  String get ch10Option => '通道10功能';

  @override
  String get ch10OptionDescription => 'RC10/AUX4通道功能选项';

  @override
  String get roverPresetTitle => '车船机型预设';

  @override
  String get roverPresetSubtitle => '选择车型类型和尺寸，一键应用优化参数';

  @override
  String get roverPresetSelectType => '1. 选择车型类型';

  @override
  String get roverPresetSelectSteering => '2. 选择转向方式';

  @override
  String get roverPresetSelectDrive => '3. 选择驱动方式';

  @override
  String get roverPresetSelectSize => '4. 选择尺寸';

  @override
  String get roverPresetPreview => '参数预览';

  @override
  String get roverPresetWiring => '接线说明';

  @override
  String get roverPresetApply => '应用参数';

  @override
  String get roverPresetApplying => '应用中...';

  @override
  String get roverPresetCancel => '取消';

  @override
  String get roverPresetServo1 => 'SERVO1';

  @override
  String get roverPresetServo2 => 'SERVO2';

  @override
  String get roverPresetServo3 => 'SERVO3';

  @override
  String get roverPresetServo4 => 'SERVO4';

  @override
  String get roverPresetWiringDiagram => '舵机接线布局图';

  @override
  String get roverPresetServoConfig => 'SERVO通道配置';

  @override
  String roverPresetParamCount(Object count) {
    return '$count项参数将被应用';
  }

  @override
  String get missionTemplate => '模板';

  @override
  String get missionTemplateEditorTitle => '模板编辑器';

  @override
  String get missionTemplateEditorSubtitle => '预设几何航线并按参数生成航点';

  @override
  String get missionTemplateShapeType => '图形类型';

  @override
  String get missionTemplateShapeParams => '图形参数';

  @override
  String get missionTemplateReferencePoint => '基准点';

  @override
  String get missionTemplateReferenceHome => 'HOME点';

  @override
  String get missionTemplateReferenceMapCenter => '地图中心';

  @override
  String get missionTemplateReferenceSelectedWaypoint => '当前选中航点';

  @override
  String get missionTemplateBasicSettings => '基础设置';

  @override
  String get missionTemplateWaypointAltitude => '航点高度';

  @override
  String get missionTemplateHorizontalSpeed => '水平速度';

  @override
  String get missionTemplateVerticalSpeed => '垂直速度';

  @override
  String get missionTemplateShapeCircle => '圆形';

  @override
  String get missionTemplateShapeHexagon => '六边形';

  @override
  String get missionTemplateShapeBow => '弓形';

  @override
  String get missionTemplateShapeStar => '星形';

  @override
  String get missionTemplateDiameter => '圆的直径';

  @override
  String get missionTemplateSideLength => '边长';

  @override
  String get missionTemplateLength => '长';

  @override
  String get missionTemplateWidth => '宽';

  @override
  String get missionTemplateWaypointCount => '航点数量';

  @override
  String get missionTemplateDirection => '生成方向';

  @override
  String get missionTemplateClockwise => '顺时针';

  @override
  String get missionTemplateCounterClockwise => '逆时针';

  @override
  String get missionTemplateStartPoint => '起始点';

  @override
  String get missionTemplateTop => '顶部';

  @override
  String get missionTemplateRight => '右侧';

  @override
  String get missionTemplateBottom => '底部';

  @override
  String get missionTemplateLeft => '左侧';

  @override
  String get missionTemplateType => '类型';

  @override
  String get missionTemplateHexFlatTop => '横边置顶';

  @override
  String get missionTemplateHexPointyTop => '尖角置顶';

  @override
  String get missionTemplateTopLeft => '左上';

  @override
  String get missionTemplateTopRight => '右上';

  @override
  String get missionTemplateBottomLeft => '左下';

  @override
  String get missionTemplateBottomRight => '右下';

  @override
  String get missionTemplateGenerateWaypoints => '生成航点';

  @override
  String get missionTemplateNeedFinishDrawingArea => '请先完成或取消区域绘制';

  @override
  String get missionTemplateInvalidParams => '模板参数无效，请先调整';

  @override
  String missionTemplateGeneratedCount(int count) {
    return '已生成 $count 个模板航点';
  }

  @override
  String get compassCalibrationWarning => '校准提示';

  @override
  String get compassCalibrationWarningContent => '请在开阔区域，确保附近没有强磁设备，避免干扰校准过程。';

  @override
  String get magneticDeclinationSettings => '磁偏角设置';

  @override
  String get autoMagneticDeclination => '自动磁偏角';

  @override
  String get autoMagneticDeclinationDescription => '根据GPS位置自动计算磁偏角';

  @override
  String get manualMagneticDeclination => '手动磁偏角';

  @override
  String get manualMagneticDeclinationDescription => '手动设置磁偏角（度）';

  @override
  String get compassConfiguration => '指南针配置';

  @override
  String get compassLearningMode => '指南针学习模式';

  @override
  String get compassLearningModeDescription => '开启后飞行中自动学习磁力计校准';

  @override
  String get primaryCompass => '主指南针';

  @override
  String get primaryCompassDescription => '选择主要使用的指南针';

  @override
  String get compass3 => '指南针3';

  @override
  String get calibrationFitness => '校准适应度';

  @override
  String get calibrationFitnessDescription => '校准质量要求，值越小要求越严格';

  @override
  String get fitnessNormal => '普通';

  @override
  String get fitnessStrict => '严格';

  @override
  String get fitnessRelaxed => '宽松';

  @override
  String get compassList => '指南针列表';

  @override
  String compassDetectedCount(int count) {
    return '检测到：$count 个';
  }

  @override
  String get compassTypeInternal => '内置';

  @override
  String get compassTypeExternal => '外置';

  @override
  String get compassStatusActive => '工作中';

  @override
  String get compassStatusInactive => '未激活';

  @override
  String get compassCalibrationTitle => '指南针校准';

  @override
  String get compassCalibrationDescription => '校准指南针传感器以获得准确的方向数据';

  @override
  String get enableKeyboardControl => '启用键盘控制';

  @override
  String get keyMappingDescription => '键位说明';

  @override
  String get keyUp => '上升';

  @override
  String get keyDown => '下降';

  @override
  String get keyLeft => '左旋';

  @override
  String get keyRight => '右旋';

  @override
  String get keyForward => '前进';

  @override
  String get keyBackward => '后退';

  @override
  String get keyMoveLeft => '左移';

  @override
  String get keyMoveRight => '右移';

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
  String get remoteId => '远程 ID';

  @override
  String get remoteIdScreenSubtitle =>
      'OpenDroneID：通过 MAVLink 向飞控发送操控员位置与航空器识别信息（需机载远程 ID 支持）。';

  @override
  String get remoteIdSendWhenConnected => '连接飞机时发送远程 ID 数据';

  @override
  String get remoteIdRequireArmStatus =>
      '仅在收到 OPEN_DRONE_ID_ARM_STATUS 后发送（推荐）';

  @override
  String get remoteIdUaGrade => 'UA 类型';

  @override
  String get remoteIdUasId => '航空器 / UAS ID';

  @override
  String get remoteIdSendOperatorId => '发送操控员 ID';

  @override
  String get remoteIdOperatorId => '操控员 ID';

  @override
  String get remoteIdSendSelfId => '发送自描述（飞行目的）';

  @override
  String get remoteIdSelfId => '自描述文本';

  @override
  String get remoteIdGroundStationPosition => '地面站位置';

  @override
  String get remoteIdLatitude => '纬度';

  @override
  String get remoteIdLongitude => '经度';

  @override
  String get remoteIdAltitude => '高度 (m)';

  @override
  String get remoteIdHeading => '航向';

  @override
  String get remoteIdHorizontalAccuracy => '水平精度 (m)';

  @override
  String get remoteIdHeadingNA => '无';

  @override
  String get remoteIdLocationLiveGnss => '实时 GNSS（本设备）';

  @override
  String get remoteIdLocationFixed => '固定位置';

  @override
  String get remoteIdFixedLat => '固定纬度';

  @override
  String get remoteIdFixedLon => '固定经度';

  @override
  String get remoteIdFixedAlt => '固定高度 (m, WGS84)';

  @override
  String get remoteIdArmStatusTitle => '远程 ID 解锁状态';

  @override
  String get remoteIdArmGood => '远程 ID 正常，可解锁';

  @override
  String get remoteIdArmBlocked => '远程 ID 预解锁失败';

  @override
  String get remoteIdArmTooltipOk => '远程 ID：就绪';

  @override
  String get remoteIdArmTooltipPreArm => '远程 ID：预解锁未通过 / 未就绪';

  @override
  String get remoteIdArmErrorHintPrefix => '提示：';

  @override
  String get remoteIdArmErrorHintGeneric =>
      '请参考机载远程 ID 模块说明。常见处理：为本机打开定位并获得稳定 GNSS；在「远程 ID」中开启连接后发送并保持数传畅通；确认飞机 GPS 已 3D 定点。';

  @override
  String get remoteIdArmErrorTokenLqc =>
      '位置质量等级（LQC）可能不满足模块或标准要求，请改善 GNSS 环境与精度。';

  @override
  String get remoteIdArmErrorTokenLoc =>
      '航空器位置（OPEN_DRONE_ID_LOCATION）缺失、过期或未通过校验。';

  @override
  String get remoteIdArmErrorTokenOpLoc =>
      '地面站发送的操纵员位置（OPEN_DRONE_ID_SYSTEM）无效、过期、精度不足或未持续更新。';

  @override
  String get remoteIdArmErrBadLocData =>
      '航空器位置消息编码/校验失败，请检查经纬高、速度、时间戳及飞控是否持续发送 LOCATION。';

  @override
  String get remoteIdArmErrBadSysData =>
      '系统/操纵员区域消息编码/校验失败，请检查 OPEN_DRONE_ID_SYSTEM 各字段与时间戳。';

  @override
  String get remoteIdArmErrBadId => 'Basic ID 消息编码/校验失败，请检查 UAS ID 长度与可打印字符。';

  @override
  String get remoteIdArmErrBadSelfId => '自描述消息编码/校验失败，请检查字数与字符。';

  @override
  String get remoteIdArmErrBadOpId => '操纵员 ID 消息编码/校验失败，请检查长度与字符。';

  @override
  String get remoteIdArmErrArmStatusNotAvailable =>
      '长时间未收到机载远程 ID 模块的 ARM_STATUS。请检查模块接线、供电、串口/CAN 波特率及 DID_* 参数。';

  @override
  String get remoteIdArmErrSystemNotAvailable =>
      '模块侧未收到有效的 SYSTEM（操纵员位置）数据。请确认连接飞机后地面站约 1Hz 发送 OPEN_DRONE_ID_SYSTEM。';

  @override
  String get remoteIdArmErrOperatorLocation =>
      '需要操纵员位置但未就绪。请为本机开启定位或于「远程 ID」中使用固定操纵员位置。';

  @override
  String get remoteIdArmErrUaTypeBasicId =>
      'Basic ID 中需要有效的 UA 类型。请在地面站或飞控 DID_* 中设置机型/识别信息。';

  @override
  String get remoteIdArmErrLostTransmitter => '与远程 ID 发射端心跳中断数秒。请检查模块连接与固件。';

  @override
  String get remoteIdWaitingArmStatus => '正在等待飞控上报 OPEN_DRONE_ID_ARM_STATUS…';

  @override
  String get remoteIdLocationPermissionHint => '使用实时位置需要定位权限。';

  @override
  String get remoteIdDroneIdBanner =>
      '本页为机载 DID_* 参数。地面站远程 ID 广播请使用：主菜单 → 远程 ID。';

  @override
  String get remoteIdOpenFullPage => '打开远程 ID 页面';

  @override
  String get remoteIdUaTypeNone => '未声明';

  @override
  String get remoteIdUaTypeAeroplane => '固定翼';

  @override
  String get remoteIdUaTypeMultirotor => '直升机/多旋翼';

  @override
  String get remoteIdUaTypeOther => '其他';

  @override
  String get ridScannerTitle => '附近远程 ID';

  @override
  String get uomRegistrationTitle => 'UOM 实名登记';

  @override
  String get uomRegistrationFcSerialTitle => '飞控序列号';

  @override
  String get uomRegistrationConnectFcToView => '请连接飞控后查看';

  @override
  String get uomRegistrationCopySerial => '复制序列号';

  @override
  String get uomRegistrationSerialCopied => '飞控序列号已复制到剪贴板';

  @override
  String get uomRegistrationSerialCopyNeedConnection => '请先连接飞控并等待飞控 ID 上报后再复制';

  @override
  String get uomRegistrationUomOfficialTitle => 'UOM 官网';

  @override
  String get uomRegistrationOpenOfficial => '打开官网';

  @override
  String get uomRegistrationTutorialTitle => '实名登记教程';

  @override
  String get uomRegistrationWatchTutorial => '观看教程';

  @override
  String get uomRegistrationCannotOpenLink => '无法打开链接，请检查网络或浏览器';

  @override
  String get ridScannerSubtitle => '通过蓝牙与 Wi‑Fi 接收 OpenDroneID 广播（Android）。';

  @override
  String get ridScannerStartSearch => '开始搜索';

  @override
  String get ridScannerStopSearch => '停止搜索';

  @override
  String get ridScannerNoAircraft => '尚未发现航空器。';

  @override
  String get ridScannerSourceBle => '蓝牙';

  @override
  String get ridScannerSourceWifi => 'Wi‑Fi';

  @override
  String get ridScannerSourceWifiNan => 'Wi‑Fi NaN';

  @override
  String get ridScannerSetAsMine => '设为我的';

  @override
  String get ridScannerDroneId => '无人机 ID';

  @override
  String get ridScannerDroneLocation => '无人机位置';

  @override
  String get ridScannerOperatorLocation => '操作员位置';

  @override
  String get ridScannerStatus => '状态';

  @override
  String get ridScannerHeading => '航向';

  @override
  String get ridScannerRelativeAlt => '相对高度';

  @override
  String get ridScannerSeaAlt => '海拔高度';

  @override
  String get ridScannerOpLocType => '位置类型';

  @override
  String get ridScannerUnknown => '未知';

  @override
  String get ridScannerNone => '无';

  @override
  String get ridScannerPermissionHint => '需要定位权限；Android 12 及以上还需要蓝牙扫描与连接权限。';

  @override
  String get ridScannerNearbyWifiOptional =>
      '未授予「附近 Wi‑Fi 设备」权限，Wi‑Fi 路径可能收不到数据；蓝牙扫描仍会进行。';

  @override
  String get ridScannerLegacyAndroidBleOnlyNote =>
      'Android 13 以下无法从系统 Wi‑Fi 扫描结果读取 Beacon 中的 Remote ID。本页使用蓝牙 + Wi‑Fi NaN（Aware，需手机硬件支持）；航空器需通过 NaN 广播方可在旧系统上走 Wi‑Fi 路径。';

  @override
  String get ridScannerMapOverlayTitle => '主界面地图显示';

  @override
  String get ridScannerMapOverlaySubtitle =>
      '打开后自动开始搜索；在后台持续运行，并在地面站主地图用单独图标标出附近航空器（与已连接飞机区分）。不需要时请关闭以省电。';

  @override
  String get ridScannerHelpTitle => '附近远程 ID 说明';

  @override
  String get ridScannerHelpBody =>
      'Android：蓝牙 + Wi‑Fi（Beacon / NaN）接收附近航空器 OpenDroneID 广播。\n\niPhone / iPad：可通过蓝牙扫描附近广播（系统对可解析的广告数据有限制，发现率因设备而异）。\n\nWindows / macOS / Linux 电脑端：当前版本不支持附近 Remote ID 硬件扫描，请使用 Android 手机或平板。\n\nAndroid 13 以下无法从系统 Wi‑Fi 扫描读取 Beacon 中的 Remote ID；本应用在 Android 上会使用蓝牙并在支持时使用 Wi‑Fi NaN（Aware）。\n\n「主界面地图显示」开启后，即使离开本页也会保持扫描。';

  @override
  String get ridScannerHelpClose => '关闭';

  @override
  String get ridScannerDeviceAddress => '设备地址';

  @override
  String get ridScannerDetailTitle => '详细信息';

  @override
  String get ridScannerEmptyWhenSwitchOff =>
      '请打开上方「主界面地图显示」开关，将自动开始搜索并在主地图标出附近航空器。';

  @override
  String get ridScannerNonAndroidBleNote =>
      '本机为蓝牙扫描；Wi‑Fi（Beacon / NaN）被动接收仅在 Android 上提供。';

  @override
  String get ridScannerIosBleOnlyNote =>
      'iPhone / iPad：可通过蓝牙扫描附近 Remote ID；Wi‑Fi（Beacon / NaN）仅在 Android 上提供。';

  @override
  String get ridScannerDesktopNoScanNote =>
      '电脑端（Windows / macOS / Linux）当前版本不支持蓝牙或 Wi‑Fi 硬件扫描附近 Remote ID。请在 Android 手机或平板上使用本功能。';

  @override
  String get ridScannerScanModeTitle => '扫描来源';

  @override
  String get ridScannerScanModeSubtitle =>
      'Wi‑Fi 路径在 Android 13+ 需「附近 Wi‑Fi 设备」权限；切换模式会清空下列列表。';

  @override
  String get ridScannerScanModeBle => '蓝牙';

  @override
  String get ridScannerScanModeWifi => 'Wi‑Fi';

  @override
  String get ridScannerScanModeBoth => '蓝牙+Wi‑Fi';

  @override
  String get ridScannerProximityAlertTitle => '近距离报警';

  @override
  String get ridScannerProximityAlertSubtitle =>
      '扫描开启时，若任一已解码且具备有效广播位置的航空器与本机 GNSS 水平距离小于下方设定值，将循环播放系统提示音，直至离开该距离。';

  @override
  String get ridScannerProximityDistanceLabel => '报警距离（米）';

  @override
  String get ridScannerProximityDistanceHint => '10～10000 米';

  @override
  String get ardupilotPidTuneAnalysisTitle => 'PID 日志分析';

  @override
  String get ardupilotPidTuneMenuEntry => 'PID 调参分析';

  @override
  String get ardupilotPidTuneDisclaimer =>
      '本功能仅为离线辅助：结果不保证最优，不能替代机上 AUTOTUNE。试飞前请在安全环境验证。';

  @override
  String get ardupilotPidTuneExportParam => '导出 .param';

  @override
  String get ardupilotPidTuneUseAi => '使用 AI';

  @override
  String get ardupilotPidTuneAiPrivacyHint =>
      '开启后，将发送摘要化指标及 PID 参数名与数值。需在系统设置中打开 AI 总开关。';

  @override
  String get ardupilotPidTuneReanalyze => '重新分析';

  @override
  String get ardupilotPidTuneCurrentValue => '当前值';

  @override
  String get ardupilotPidTuneSuggestedValue => '建议值';

  @override
  String get ardupilotPidTuneChangePercent => '变化率';

  @override
  String get ardupilotPidTuneStartAnalysis => '开始分析';

  @override
  String get ardupilotPidTuneSendFullParms => '全量 PARM 供 AI';

  @override
  String get ardupilotPidTuneSendExtendedLog => '扩展日志摘要供 AI';

  @override
  String get ardupilotPidTuneAdvancedAiTitle => 'AI 与上传内容';

  @override
  String get ardupilotPidTuneFullParmsSubtitle =>
      '上传末态参数（键数过多时会截断并标记），需点击开始分析后才发往云端。';

  @override
  String get ardupilotPidTuneExtendedLogSubtitle =>
      '聚合 MODE/VIBE/CTUN 摘要；需重新扫描日志，仅在点击开始分析时执行。';

  @override
  String get ardupilotPidTuneResultsTab => '分析结果';

  @override
  String get ardupilotPidTuneLogEvalTitle => '日志与跟踪评估';

  @override
  String get ardupilotPidTuneEvalFootnote =>
      '以上为基于本地指标的启发式结论，请结合本段日志的飞行模式与工况理解。';

  @override
  String get ardupilotPidTunePidCompareSection => 'PID 建议参数对比';

  @override
  String get ardupilotPidTuneParseWarningsTitle => '解析与数据说明';

  @override
  String get ardupilotPidTuneEvalVehicleMulticopter => '多旋翼（角速率日志）';

  @override
  String get ardupilotPidTuneEvalVehicleQuadplane => '垂起（固定翼 + Q 模式双套角速率 PID）';

  @override
  String get ardupilotPidTuneEvalVehiclePlane => '固定翼或其他（非多旋翼角速率日志）';

  @override
  String ardupilotPidTuneEvalVehicleLine(String vehicle) {
    return '机型推断：$vehicle';
  }

  @override
  String ardupilotPidTuneEvalRateSamples(String count, String hz) {
    return 'RATE 有效采样：$count 点（约 $hz Hz）。';
  }

  @override
  String ardupilotPidTuneEvalParmCount(String count) {
    return '日志中解析到的参数条目：$count。';
  }

  @override
  String get ardupilotPidTuneEvalLowData => 'RATE 采样很少，图表与指标可能不稳定，请谨慎参考。';

  @override
  String ardupilotPidTuneEvalAxisWorst(String axis, String rms) {
    return '三轴中「$axis」RMS 跟踪误差最大（$rms °/s），可优先检查该轴阻尼、滤波与机械松动。';
  }

  @override
  String ardupilotPidTuneEvalHighFreq(String axis, String pct) {
    return '「$axis」15Hz 以上误差能量占比较高（$pct%），需留意机械共振、陀螺噪声或 D 项/滤波设置。';
  }

  @override
  String ardupilotPidTuneEvalLargeRms(String axis, String rms) {
    return '「$axis」角速率跟踪 RMS 偏大（$rms °/s），可能存在欠阻尼、积分饱和或外扰。';
  }

  @override
  String ardupilotPidTuneEvalVeryLargeRms(String axis, String rms) {
    return '「$axis」RMS 误差很高（$rms °/s），请确认该段日志处于角速率控制下，并检查增益与振动。';
  }

  @override
  String ardupilotPidTuneEvalPeakSpike(String axis, String peak, String ratio) {
    return '「$axis」尖峰误差达 $peak °/s（约 $ratio 倍 RMS），可能与模式切换、饱和或短时冲击有关。';
  }

  @override
  String ardupilotPidTuneEvalDominant(String axis, String hz) {
    return '「$axis」误差主频约 $hz Hz，可与功率谱中桨叶/电机/机体相关峰对比。';
  }

  @override
  String ardupilotPidTuneEvalAiConfidence(String value) {
    return 'AI 置信度：$value';
  }

  @override
  String get ardupilotPidTuneEvalAiWarningsTitle => 'AI 提示';

  @override
  String get ardupilotPidTuneDataNotes => '数据说明';

  @override
  String ardupilotPidTuneDataNotesCountTap(int count) {
    return '数据说明（$count 条）· 点击查看详情';
  }

  @override
  String pidWriteSuccessAndSavedToFcStorage(int count) {
    return '已写入 $count 项参数，并已尝试保存到飞控存储';
  }

  @override
  String pidWritePartialFailure(
      int okCount, int failedCount, String failedNames) {
    return '成功 $okCount 项，失败 $failedCount 项：$failedNames';
  }

  @override
  String get pidNoData => '暂无数据';

  @override
  String get pidWriteToFc => '写入飞控';

  @override
  String get pidMore => '更多';

  @override
  String get pidAiEnableRequiredHint => '请先登录，并在「系统设置 -> AI 设置」中开启 AI';

  @override
  String get pidAiPreviewHint =>
      '需登录并在「系统设置 -> AI 设置」中开启 AI 总开关后，才能使用云端分析；此处可先查看开关与说明。';

  @override
  String pidAxisSummary(String rms, String hz, String ratio) {
    return 'RMS 误差 $rms 度/秒 | 主频 $hz Hz | 高频能量占比 $ratio%';
  }

  @override
  String get pidCurveApproximationHint =>
      '曲线由 ATT/CTUN 角速度近似生成（未含 RATE），不等同于角速度闭环日志。';

  @override
  String get pidNoTimeDomainData => '无时域数据';

  @override
  String get pidErrorPowerSpectrumRelative => '误差功率谱（相对值）';

  @override
  String get pidNoFrequencyDomainData => '无频域数据';

  @override
  String get pidHertzUnit => '赫兹';

  @override
  String get pidAiNotes => 'AI 说明';

  @override
  String get pidLegendText => '图例：蓝=目标 橙=实际 绿=误差';

  @override
  String get pidFixedWingRateLoopTitle =>
      '固定翼（速率环：RLL_RATE / PTCH_RATE / YAW_RATE）';

  @override
  String get pidVtolQModeTitle => '垂起 / Q 模式（Q_A_RAT）';

  @override
  String get pidNoParametersToDisplay => '暂无参数可显示';

  @override
  String pidNoParametersToDisplayInSection(String title) {
    return '$title：暂无参数可显示';
  }

  @override
  String get pidRuleSuggestion => '规则建议';

  @override
  String get pidFinalSuggestion => '最终建议';

  @override
  String get authLogin => '登录';

  @override
  String get authRegister => '注册';

  @override
  String get authSkipLogin => '暂不登录';

  @override
  String get authSnackEnterEmailPhonePassword => '请输入邮箱/手机号和密码';

  @override
  String get authLoginFailed => '登录失败';

  @override
  String get authEnterEmail => '请输入邮箱';

  @override
  String get authInvalidEmailFormat => '邮箱格式不正确';

  @override
  String get authEnterValidPhone => '请输入正确的手机号';

  @override
  String get authEnterNickname => '请输入昵称';

  @override
  String get authPasswordMinLength6 => '密码至少6位';

  @override
  String get authPasswordMismatch => '两次密码不一致';

  @override
  String get authEnterVerificationCode => '请输入验证码';

  @override
  String get authRegisterFailed => '注册失败';

  @override
  String get authLabelEmailOrPhone => '邮箱或手机号';

  @override
  String get authHintPhoneDigitsOnly => '手机号仅数字';

  @override
  String get authLabelPassword => '密码';

  @override
  String get authForgotPasswordLink => '忘记密码？';

  @override
  String get authNoAccountGoRegister => '还没有账号？去注册';

  @override
  String get authLabelEmail => '邮箱';

  @override
  String get authHintEmailForLogin => '用于登录';

  @override
  String get authLabelVerificationCode => '验证码';

  @override
  String get authHintVerificationCode6Digits => '6位数字';

  @override
  String get authPleaseEnterEmailFirst => '请先输入邮箱';

  @override
  String get authVerificationSentCheckEmail => '验证码已发送，请查收邮件';

  @override
  String get authSendFailed => '发送失败';

  @override
  String get authGetVerificationCode => '获取验证码';

  @override
  String get authLabelPhone => '手机号';

  @override
  String get authHintPhoneInputDigitsOnly => '仅输入数字';

  @override
  String get authLabelNickname => '昵称';

  @override
  String get authHintPasswordAtLeast6 => '至少6位';

  @override
  String get authLabelConfirmPassword => '确认密码';

  @override
  String get authRecoverPasswordTitle => '找回密码';

  @override
  String get authRecoverPasswordIntro => '请输入注册邮箱，我们将发送验证码到您的邮箱。';

  @override
  String get authHintEmailReceiveCode => '用于接收验证码';

  @override
  String get authLabelNewPassword => '新密码';

  @override
  String get authLabelConfirmNewPassword => '确认新密码';

  @override
  String get authButtonResetPassword => '重置密码';

  @override
  String get authEnterValidEmail => '请输入正确的邮箱';

  @override
  String get authPasswordResetSuccess => '密码已重置，请登录';

  @override
  String get authResetFailed => '重置失败';

  @override
  String get authWrongCredentials => '邮箱/手机号或密码错误';

  @override
  String get authProvideEmailPhonePassword => '请提供邮箱/手机号和密码';

  @override
  String get authEmailAlreadyRegistered => '该邮箱已注册';

  @override
  String get authPhoneAlreadyRegistered => '该手机号已注册';

  @override
  String get authUsernameAlreadyRegistered => '该用户名已注册';

  @override
  String get authNicknameTaken => '该昵称已被使用';

  @override
  String get authVerificationWrongOrExpired => '验证码错误或已过期';

  @override
  String get authVerificationExpired => '验证码已过期';

  @override
  String get authSendVerificationFailed => '发送验证码失败';

  @override
  String get authSendCodeTooFrequent => '发送过于频繁，请60秒后再试';

  @override
  String get authProvidePhoneAndCode => '请提供手机号和验证码';

  @override
  String get authPhoneInvalid => '手机号无效';

  @override
  String get authEmailNotRegistered => '该邮箱未注册';

  @override
  String get authInvalidScene => '无效的请求参数';

  @override
  String get authSessionExpired => '登录已过期，请重新登录';

  @override
  String get authProvideCurrentAndNewPassword => '请提供当前密码和新密码';

  @override
  String get authCurrentPasswordWrong => '当前密码错误';

  @override
  String get authNewPasswordMinLength6 => '新密码至少6位';

  @override
  String get authProvidePasswordAndNewPhone => '请提供当前密码和新手机号';

  @override
  String get authWrongPassword => '密码错误';

  @override
  String get authEnter11DigitPhone => '请输入11位手机号';

  @override
  String get authPhoneUsedByOtherAccount => '该手机号已被其他账号使用';

  @override
  String get pointsRedeemScreenTitle => '积分兑换';

  @override
  String get pointsRedeemRewardCoupon50 => '50 无门槛券';

  @override
  String get pointsRedeemRewardAet405aWing => 'AET-405A-WING';

  @override
  String get pointsRedeemRewardAetH743Basic => 'AET-H743-BASIC';

  @override
  String get pointsRedeemRewardAetU7 => 'AET-U7 飞控';

  @override
  String get pointsRedeemConfirmTitle => '确认兑换';

  @override
  String pointsRedeemConfirmMessage(int points, String title) {
    return '确定使用 $points 积分兑换「$title」？\n兑换后将扣减 $points 积分，并生成兑换码。';
  }

  @override
  String get pointsRedeemConfirmSubmit => '确定兑换';

  @override
  String get pointsRedeemSuccessSnack => '兑换成功，请复制兑换码联系客服';

  @override
  String pointsRedeemFailed(String error) {
    return '兑换失败: $error';
  }

  @override
  String get pointsRedeemCopied => '已复制到剪贴板';

  @override
  String pointsRedeemCurrentPoints(int total) {
    return '当前积分：$total';
  }

  @override
  String get pointsRedeemCodeUsageHint => '兑换码可复制给客服使用。';

  @override
  String pointsRedeemPointsCost(int points) {
    return '$points 积分';
  }

  @override
  String get pointsRedeemAction => '兑换';

  @override
  String get pointsRedeemInsufficient => '积分不足';

  @override
  String pointsRedeemLastRedemption(String title) {
    return '本次兑换：$title';
  }

  @override
  String pointsRedeemRedeemedAt(String time) {
    return '兑换时间：$time';
  }

  @override
  String get pointsRedeemCopy => '复制';

  @override
  String get pointsRedeemHistoryTitle => '兑换记录';

  @override
  String get pointsRedeemEmptyHistory => '暂无兑换记录';

  @override
  String get pointsRedeemStatusVerified => '已核销';

  @override
  String pointsRedeemVerifiedAt(String time) {
    return '核销时间：$time';
  }

  @override
  String get pointsRedeemUnknownReward => '兑换';

  @override
  String get fcRouterNotConnectedCannotOpen => '未连接，无法进入飞控设置';

  @override
  String get fcRouterProbingMsp => '正在探测 MSP…';

  @override
  String get fcRouterDetectingProtocol => '正在识别协议…';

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
      'Betaflight 配置器（MSP 接入）—— 本页为占位，后续按 betaflight-configurator 源码移植。';

  @override
  String get bfPlaceholderNotMspBody => '当前未连接 MSP 飞控，或协议非 Betaflight。';

  @override
  String get bfPlaceholderRefNote =>
      '参考：将 betaflight-configurator 克隆到本地后，可对照其 src 下的 MSP 与各 Tab 实现对应功能。';

  @override
  String get bfPlaceholderCliNote =>
      'CLI：可复用 INAV 的 CLI 页逻辑（MSP 透传或 EEPROM 写），需适配 BF 的 CLI 命令集。';

  @override
  String get bfPlaceholderRefButtonLabel => '参考 D:\\betaflight-configurator 移植';

  @override
  String get inavSettingsLoadCatalog => '加载参数';

  @override
  String get inavSettingsSaveEeprom => '保存EEPROM';

  @override
  String get inavSettingsReboot => '重启';

  @override
  String get inavSettingsSearchHint => '搜索 setting 名称…';

  @override
  String get inavSettingsLoading => '正在加载…';

  @override
  String get inavSettingsEmptyList => '暂无参数（点击“加载参数”）';

  @override
  String get inavSettingsNoSearchMatch => '未找到匹配项（先点“加载参数”）';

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
  String get inavSettingsEditorWrite => '写入';

  @override
  String get inavSettingsEditorSelect => '选择';

  @override
  String get inavSettingsEditorValue => '值';

  @override
  String get inavSettingsEnterValidDecimal => '请输入合法小数';

  @override
  String get inavSettingsEnterValidInteger => '请输入合法整数';

  @override
  String get roverConfigTitle => '车船机型配置';

  @override
  String get roverConfigSubtitle => '选择车型和尺寸，一键应用优化参数';

  @override
  String get roverConfigApplyParams => '应用参数';

  @override
  String get roverConfigTabPreview => '参数预览';

  @override
  String get roverConfigTabWiring => '接线说明';

  @override
  String get roverConfigStep1ChooseType => '1. 选择车型类型';

  @override
  String get roverConfigStep2SteeringDrive => '2. 选择转向与驱动';

  @override
  String get roverConfigStep2OmniType => '2. 选择全向轮类型';

  @override
  String get roverConfigChooseBoatSize => '选择船型尺寸';

  @override
  String roverConfigChooseSizeNumbered(String step) {
    return '$step. 选择尺寸';
  }

  @override
  String get roverConfigSelectVehicleFirst => '请选择车型配置';

  @override
  String roverConfigParamsToApply(int count) {
    return '共 $count 项参数将被应用';
  }

  @override
  String roverConfigParamsCountItems(int count) {
    return '$count项';
  }

  @override
  String get roverParamCategoryBase => '基础设置';

  @override
  String get roverParamCategorySteeringPid => '转向PID';

  @override
  String get roverParamCategoryFilter => '滤波器';

  @override
  String get roverParamCategoryNavigation => '导航参数';

  @override
  String get roverParamCategoryThrottle => '油门设置';

  @override
  String get roverParamCategorySpeed => '速度限制';

  @override
  String get roverParamCategoryTurn => '转向参数';

  @override
  String get roverParamCategoryServo => '舵机配置';

  @override
  String get roverParamCategoryFailsafe => '失控保护';

  @override
  String get roverParamCategoryBrake => '刹车设置';

  @override
  String get roverParamCategoryOther => '其他参数';

  @override
  String get roverConfigServoLayoutTitle => '舵机接线布局图';

  @override
  String get roverConfigWiringCaption => '接线说明';

  @override
  String get roverConfigServoChannelTitle => 'SERVO通道配置';

  @override
  String get roverConfigServoUnconfigured => '未配置';

  @override
  String roverConfigServoFunctionN(int n) {
    return '功能$n';
  }

  @override
  String roverConfigSetParamFailed(String name) {
    return '设置参数 $name 失败';
  }

  @override
  String get heliConfigTitle => '直升机机型配置';

  @override
  String get heliConfigSubtitle => '选择机型类型和尺寸，一键应用优化参数';

  @override
  String get heliConfigApplyParams => '应用参数';

  @override
  String get heliConfigStep1MainType => '1. 选择主类型';

  @override
  String get heliConfigTraditionalMobileTitle => '传统单旋翼';

  @override
  String get heliConfigTraditionalMobileSubtitle => '带尾桨控制';

  @override
  String get heliConfigDualMobileTitle => '双旋翼无尾桨';

  @override
  String get heliConfigDualMobileSubtitle => '共轴/纵列/横列';

  @override
  String get heliConfigStep2Size => '2. 选择尺寸';

  @override
  String get heliSizeSmall => '小';

  @override
  String get heliSizeMedium => '中';

  @override
  String get heliSizeLarge => '大';

  @override
  String get heliDualModeCoaxial => '共轴';

  @override
  String get heliDualModeTandem => '纵列';

  @override
  String get heliDualModeTransverse => '横列';

  @override
  String get heliConfigTraditionalDesktopTitle => '传统单旋翼带尾桨';

  @override
  String get heliConfigTraditionalDesktopDesc => '最常见的直升机布局，通过尾桨抵消主旋翼扭矩';

  @override
  String get heliConfigDualDesktopTitle => '双旋翼无尾桨';

  @override
  String get heliConfigDualDesktopDesc => '共轴、纵列式或横列式布局，无需尾桨';

  @override
  String get heliConfigStep2SizeDesktop => '2. 选择尺寸';

  @override
  String get heliSizeCardSmallTitle => '小型电动';

  @override
  String get heliSizeCardSmallSub => '450-500级 | 1-2kg';

  @override
  String get heliSizeCardMediumTitle => '中型电/油动';

  @override
  String get heliSizeCardMediumSub => '600-700级 | 3-6kg';

  @override
  String get heliSizeCardLargeTitle => '大型油动/涡轴';

  @override
  String get heliSizeCardLargeSub => '800+级 | 8kg+';

  @override
  String get heliConfigStep2DualMode => '2. 选择双旋翼模式';

  @override
  String get heliDualModeCardCoaxDesc => '上下旋翼共轴反转';

  @override
  String get heliDualModeCardTandemDesc => '前后双旋翼，如Chinook';

  @override
  String get heliDualModeCardTransverseDesc => '左右双旋翼，如V-22';

  @override
  String get heliConfigStep3DualSize => '3. 选择尺寸';

  @override
  String get heliConfigSelectTypeHint => '选择机型类型和尺寸查看参数';

  @override
  String heliConfigParamsToApply(int count) {
    return '共 $count 项参数将被应用';
  }

  @override
  String heliConfigParamsCountItems(int count) {
    return '$count项';
  }

  @override
  String get heliConfigWiringHint => '选择机型类型和尺寸查看接线说明';

  @override
  String get heliConfigServoOutputWiring => '舵机/输出通道接线';

  @override
  String heliConfigPhysicalConnection(String detail) {
    return '物理连接: $detail';
  }

  @override
  String get heliConfigServoUnused => '未使用';

  @override
  String get heliConfigWiringTipTraditional =>
      '传统单旋翼接线提示：\\n• 主电机接 SERVO1\\n• 斜盘舵机接 SERVO3-5（3个舵机）\\n• 尾桨舵机接 SERVO6\\n• 确保电调信号线与飞控输出通道正确对应\\n• 检查舵机行程和方向，必要时使用 SERVOx_REVERSED 参数调整';

  @override
  String get heliConfigWiringTipDual =>
      '双旋翼接线提示：\\n• 主旋翼电机接 SERVO1\\n• 副旋翼电机接 SERVO2\\n• 主斜盘舵机接 SERVO3-5\\n• 副斜盘舵机接 SERVO6-8\\n• 共轴机型两个电机同轴反转，差速控制偏航\\n• 确保主副旋翼转向相反以抵消扭矩';

  @override
  String get heliParamCategoryBase => '基础设置';

  @override
  String get heliParamCategoryPid => 'PID控制';

  @override
  String get heliParamCategoryFilter => '滤波器';

  @override
  String get heliParamCategoryAccel => '加速度限制';

  @override
  String get heliParamCategorySwash => '斜盘/总距';

  @override
  String get heliParamCategoryRsc => 'RSC转速控制';

  @override
  String get heliParamCategoryThrottleCurve => '油门曲线';

  @override
  String get heliParamCategoryGovernor => '调速器';

  @override
  String get heliParamCategoryTail => '尾桨设置';

  @override
  String get heliParamCategoryDdfp => 'DDFP尾桨';

  @override
  String get heliParamCategoryDualRotor => '双旋翼专用';

  @override
  String get heliParamCategoryHover => '悬停设置';

  @override
  String get heliParamCategoryOther => '其他参数';

  @override
  String get heliParamCategoryVibration => '振动抑制';

  @override
  String heliConfigSetParamFailed(String name) {
    return '设置参数 $name 失败';
  }

  @override
  String get rtkNtripTitle => 'RTK / NTRIP 校正注入';

  @override
  String get rtkNtripTargetPrefix => 'MAVLink 目标 (sys/comp)';

  @override
  String get rtkNtripCasterUrl => 'Caster 地址';

  @override
  String get rtkNtripUrlHint => 'http://用户:密码@主机:端口/挂载点';

  @override
  String get rtkNtripV1 => 'NTRIP 1.0（HTTP/1.0 GET）';

  @override
  String get rtkNtripGgaSource => 'GGA 近似位置';

  @override
  String get rtkNtripGgaMissionHome => '任务规划家点';

  @override
  String get rtkNtripGgaTelemetryHome => '飞控 HOME_POSITION';

  @override
  String get rtkNtripGgaManual => '手动经纬度 / 高度 (m)';

  @override
  String get rtkNtripLat => '纬度 (°)';

  @override
  String get rtkNtripLon => '经度 (°)';

  @override
  String get rtkNtripAltM => '高度 (m)';

  @override
  String get rtkNtripStatCaster => 'Caster 下行：';

  @override
  String get rtkNtripStatVehicle => '发往飞控 RTCM：';

  @override
  String get rtkNtripError => '错误';

  @override
  String get rtkNtripStart => '开始注入';

  @override
  String get rtkNtripStop => '停止';

  @override
  String get rtkNtripMenu => 'RTK';

  @override
  String get rtkTopBarRtk1 => 'RTK1';

  @override
  String get rtkTopBarRtk2 => 'RTK2';

  @override
  String get rtkUnifiedInjectTitle => 'RTK 全功能注入';

  @override
  String get rtkSectionSourceInject => '数据源与注入';

  @override
  String get rtkSectionAutoConfig => '自动配置';

  @override
  String get rtkSectionStatusMonitor => '状态监控';

  @override
  String get rtkSectionBaseManagement => '基站管理';

  @override
  String get rtkSectionExecutionFeedback => '执行反馈';

  @override
  String rtkPlatformTarget(String platform, String system, String component) {
    return '平台: $platform · 目标: $system/$component';
  }

  @override
  String rtkCapabilitySummary(String serial, String autoConfig, String ntrip) {
    return '能力限制: 串口=$serial 自动配置=$autoConfig NTRIP=$ntrip';
  }

  @override
  String get rtkCapabilityAvailable => '可用';

  @override
  String get rtkCapabilityUnavailable => '不可用';

  @override
  String get rtkFeedbackHasFailures => '存在部分失败项';

  @override
  String get rtkFeedbackAutoConfigSuccess => '自动配置执行成功';

  @override
  String rtkFeedbackSummary(String summary) {
    return '摘要: $summary';
  }

  @override
  String get rtkFailureCopied => '失败明细已复制到剪贴板';

  @override
  String get rtkCopyFailureDetail => '复制失败明细';

  @override
  String rtkFailureDetailTitle(String count) {
    return '失败命令明细 ($count)';
  }

  @override
  String get rtkLabelDataSource => '数据源';

  @override
  String get rtkLabelInjectMode => '注入模式';

  @override
  String get rtkInjectGpsRtcmData => 'GPS_RTCM_DATA';

  @override
  String get rtkInjectGpsInjectData => 'GPS_INJECT_DATA';

  @override
  String rtkSerialPortsAvailable(String ports) {
    return '可用: $ports';
  }

  @override
  String get rtkSerialPortsUnavailable => '未枚举到串口';

  @override
  String get rtkEnableReceiverAutoConfig => '启用接收机自动配置';

  @override
  String get rtkSurveyDurationSec => 'Survey时长';

  @override
  String get rtkSurveyAccuracyM => 'Survey精度';

  @override
  String get rtkAckRetry => 'ACK重试';

  @override
  String get rtkAckTimeoutMs => 'ACK超时';

  @override
  String get rtkApplySurveyInMode => '执行 Survey-In 模式';

  @override
  String get rtkApplyFixedBaseMode => '执行固定基站模式';

  @override
  String get rtkMetricInput => '输入';

  @override
  String get rtkMetricOutput => '输出';

  @override
  String get rtkMetricTotalIn => '总入';

  @override
  String get rtkMetricTotalOut => '总出';

  @override
  String rtkRtcmTypes(String types) {
    return 'RTCM类型: $types';
  }

  @override
  String get rtkFailureAckTimeout => 'ACK超时';

  @override
  String get rtkFailureAckNack => '设备返回NACK';

  @override
  String get rtkFailureWriteError => '写入失败';

  @override
  String get rtkCurrentBaseNotSet => '当前基站: 未设置';

  @override
  String rtkCurrentBaseValue(String name, String lat, String lon, String alt) {
    return '当前基站: $name ($lat, $lon, ${alt}m)';
  }

  @override
  String get rtkSaveCurrentBase => '保存当前基站';

  @override
  String rtkExportedCount(String count) {
    return '已导出 $count 条到剪贴板区域日志';
  }

  @override
  String get rtkExportListDebug => '导出列表(调试日志)';

  @override
  String get rtkSearchBaseLabel => '搜索基站（名称/坐标）';

  @override
  String get rtkActionUse => '使用';

  @override
  String get unableToAccessFilePath => '无法访问文件路径';

  @override
  String get pleaseSelectParamFormatFile => '请选择 .param 格式文件';

  @override
  String get rcCalibrationNotConnectedStart => '当前未连接，无法开始校准';

  @override
  String get rcCalibrationChannelInputAbnormalCancelled => '通道 1 输入异常，已取消校准';

  @override
  String get rcCalibrationNotConnectedSave => '未连接飞控，无法保存校准';

  @override
  String rcCalibrationSaveChannelFailed(String channelNum) {
    return '保存通道 $channelNum 失败';
  }

  @override
  String rcCalibrationPartialSaveFailed(int successCount, int failCount) {
    return '部分通道保存失败（成功：$successCount，失败：$failCount）';
  }

  @override
  String rcCalibrationSaveFailed(String error) {
    return '保存校准失败：$error';
  }

  @override
  String get rcCalibrationSaveReverseSettingFailed => '保存反向设置失败';

  @override
  String motorTestPercentBelowSpinArmWarning(
      int percent, int motSpinArmPercent) {
    return '百分比（$percent%）低于 MOT_SPIN_ARM（$motSpinArmPercent%），电机可能无法启动。建议提高到至少 $motSpinArmPercent%。';
  }

  @override
  String waypointInputError(String error) {
    return '输入错误：$error';
  }

  @override
  String get editWaypoint => '编辑航点';

  @override
  String get commandType => '命令类型';

  @override
  String get waypointEditNonNavHint =>
      '说明：此类命令在任务执行到上一项并进入该项后触发，触发时机由任务顺序决定，而非本条存储的经纬度（坐标通常仅用于地图显示）。若需在特定位置触发，请在此命令前于该位置插入航点。';

  @override
  String get waypointCoordFallbackError =>
      '无法确定备用坐标：请从地图添加航点，或确保任务中已有带坐标的航点/家点位置。';

  @override
  String get statusTextPrefixPreArm => '预解锁：';

  @override
  String get statusTextPrefixArm => '解锁：';

  @override
  String statusTextTrimOkRollPitchYaw(String roll, String pitch, String yaw) {
    return '遥控器水平微调(Trim)完成：横滚 $roll，俯仰 $pitch，航向 $yaw';
  }

  @override
  String get statusTextAccelerometerCalibrationCompleted => '加速度计校准已完成';

  @override
  String get statusTextBeginningInsCalibrationDoNotMovePlane =>
      '开始 INS 校准，请勿移动飞机';

  @override
  String get statusText3dAccelCalibrationNeeded => '需要进行 3D 加速度计校准';

  @override
  String get statusTextAccelsCalibratedRequiresReboot => '加速度计已校准，需重启飞控';

  @override
  String get statusTextAccelsInconsistent => '加速度计数据不一致';

  @override
  String get statusTextAccelsNotHealthy => '加速度计状态异常';

  @override
  String get statusTextAdsbThreatDetected => '检测到 ADS-B 威胁目标';

  @override
  String get statusTextAhrsNotUsingConfiguredType => 'AHRS：未使用已配置的 AHRS 类型';

  @override
  String get statusTextAhrsWaitingForHome => 'AHRS：等待 HOME 点建立';

  @override
  String get statusTextAhrsNotHealthy => 'AHRS 状态异常';

  @override
  String get statusTextAhrsDcmActive => 'AHRS：DCM 已激活';

  @override
  String get statusTextAhrsEkf2Active => 'AHRS：EKF2 已激活';

  @override
  String get statusTextAhrsEkf3Active => 'AHRS：EKF3 已激活';

  @override
  String get statusTextMustBeDisarmedForMotorTest => '电机测试需要先解除解锁';

  @override
  String statusTextEkf3ImuTiltAlignmentComplete(String imu) {
    return 'EKF3 IMU$imu 倾角对准完成';
  }

  @override
  String statusTextEkf3ImuInitialised(String imu) {
    return 'EKF3 IMU$imu 已初始化';
  }

  @override
  String statusTextEkf3ImuInitialYawAlignmentComplete(String imu) {
    return 'EKF3 IMU$imu 初始偏航对准完成';
  }

  @override
  String statusTextEkf3ImuOriginSet(String imu) {
    return 'EKF3 IMU$imu 原点已设置';
  }

  @override
  String statusTextEkf3ImuMagInitialYawAlignmentComplete(
      String imu, String mag) {
    return 'EKF3 IMU$imu MAG$mag 初始偏航对准完成';
  }

  @override
  String statusTextEkf3ImuMagInFlightYawAlignmentComplete(
      String imu, String mag) {
    return 'EKF3 IMU$imu MAG$mag 空中偏航对准完成';
  }

  @override
  String statusTextEkf2ImuTiltAlignmentComplete(String imu) {
    return 'EKF2 IMU$imu 倾角对准完成';
  }

  @override
  String statusTextEkf2ImuInitialised(String imu) {
    return 'EKF2 IMU$imu 已初始化';
  }

  @override
  String statusTextEkf2ImuInitialYawAlignmentComplete(String imu) {
    return 'EKF2 IMU$imu 初始偏航对准完成';
  }

  @override
  String statusTextEkf2ImuOriginSet(String imu) {
    return 'EKF2 IMU$imu 原点已设置';
  }

  @override
  String statusTextSensorNotFound(String sensor, String index) {
    return '$sensor[$index]：未找到传感器';
  }

  @override
  String statusTextEscBlheliInstalledOnPort(String port) {
    return 'ESC：BLHeli 已安装于端口 $port';
  }

  @override
  String statusTextEscMotorsMask(String count, String mask) {
    return 'ESC：$count 个电机，掩码 $mask';
  }

  @override
  String statusTextAirspeedInitFailed(String index) {
    return '空速计 $index 初始化失败';
  }

  @override
  String statusTextAirspeedNotInitializedCannotCal(String index) {
    return '空速计 $index 未初始化，无法校准';
  }

  @override
  String statusTextRcoutOutputBanner(
      String pwmRange, String dshotRange, String neopRange) {
    return ' PWM $pwmRange，DShot300 $dshotRange，NeoPixel $neopRange';
  }

  @override
  String get statusTextArdupilotReady => 'ArduPilot 就绪';

  @override
  String get statusTextInitialisingArdupilot => '正在初始化 ArduPilot';

  @override
  String get statusTextCalibratingBarometer => '正在校准气压计';

  @override
  String get statusTextBaroNoSensorsSkippingCalibration => '气压计：未找到传感器，跳过校准';

  @override
  String get statusTextBaroSkippingCalibrationAfterWdgReset => '气压计：看门狗复位后跳过校准';

  @override
  String get statusTextNoAirspeedSensor => '未检测到空速计';

  @override
  String get statusTextAirspeedSkippingCal => '空速计：跳过校准';

  @override
  String get statusTextWarningArmingChecksDisabled => '警告：解锁检查已禁用';

  @override
  String get statusTextConfigErrorFixProblemThenReboot => '配置错误：请修复问题后重启';

  @override
  String get statusTextClearingMission => '正在清除任务';

  @override
  String get statusTextMissionContinue => '任务继续';

  @override
  String get statusTextMissionReturnedToInterruptedWp => '任务：已返回中断的航点';

  @override
  String get statusTextFailedToAllocateWindowForIns => 'INS 内存窗口分配失败';

  @override
  String get statusTextInsUnableToInitialiseDriver => 'INS：无法初始化驱动';

  @override
  String get statusTextSkippingInsCalibration => '跳过 INS 校准';

  @override
  String get statusTextTcalFinishedAllImus => '温度校准已完成（全部 IMU）';

  @override
  String get statusTextBeginningInsCalibrationDoNotMoveVehicle =>
      '开始 INS 校准，请勿移动载具';

  @override
  String get statusTextFlightModeChangeFailed => '飞行模式切换失败';

  @override
  String get statusTextMustBeArmedForTakeoff => '起飞需要先解锁';

  @override
  String get statusTextLandComplete => '降落完成';

  @override
  String get statusTextParachuteReleased => '降落伞：已释放';

  @override
  String get statusTextOdidLostOperatorLocation => 'OpenDroneID：丢失操控者位置';

  @override
  String get statusTextOdidLostTransmitter => 'OpenDroneID：丢失发射器';

  @override
  String get statusTextOdidTransmitterOk => 'OpenDroneID：发射器正常';

  @override
  String get statusTextLandingSequenceStart => '降落流程开始';

  @override
  String get statusTextLandingSequenceActive => '降落流程进行中';

  @override
  String get statusTextTerrainAllocationFailed => '地形：内存分配失败';

  @override
  String get statusTextStartingEscCalibration => '开始 ESC 校准';

  @override
  String get statusTextTakeoffWaitingForRudderRelease => '起飞等待方向舵回中';

  @override
  String get statusTextDisarmRudderDisarmDisabled => '解除解锁：方向舵解锁已禁用';

  @override
  String get statusTextRudderDisarmDisabled => '方向舵解锁：已禁用';

  @override
  String get statusTextFailedToSetFieldElevationArmed => '无法设置场高：已解锁';

  @override
  String get statusTextCannotCalibrateWithQTrimPitchSet =>
      '已设置 Q_TRIM_PITCH，无法校准';

  @override
  String get statusTextGroundStart => '地面启动';

  @override
  String get statusTextGroundStartWithDelay => '地面启动（延时）';

  @override
  String get statusTextAlreadyFlyingNoTakeoff => '已在飞行中，无法再次起飞';

  @override
  String statusTextAhrsFilterActive(String filter) {
    return 'AHRS：$filter 已激活';
  }

  @override
  String statusTextBarometerCalibrationComplete(String index) {
    return '气压计 $index 校准完成';
  }

  @override
  String statusTextAirspeedCalibrated(String index) {
    return '空速计 $index 校准完成';
  }

  @override
  String statusTextAirspeedCalibratedWithOffset(String index, String offset) {
    return '空速计 $index 校准完成，偏移 = $offset';
  }

  @override
  String statusTextAirspeedCalibrationStarted(String index) {
    return '空速计 $index 开始校准';
  }

  @override
  String statusTextAirspeedUnhealthy(String index) {
    return '空速计 $index 状态异常';
  }

  @override
  String statusTextEkf3ImuForcedReset(String imu) {
    return 'EKF3 IMU$imu 强制复位';
  }

  @override
  String statusTextEkf3ImuYawAligned(String imu) {
    return 'EKF3 IMU$imu 偏航对准完成';
  }

  @override
  String statusTextEkf3ImuStoppedAiding(String imu) {
    return 'EKF3 IMU$imu 已停止辅助导航';
  }

  @override
  String statusTextEkf3ImuStartedRelativeAiding(String imu) {
    return 'EKF3 IMU$imu 已开始相对导航辅助';
  }

  @override
  String statusTextEkf3ImuIsUsingGps(String imu) {
    return 'EKF3 IMU$imu 正在使用 GPS';
  }

  @override
  String statusTextGpsDetected(String index, String type) {
    return 'GPS $index：检测到 $type';
  }

  @override
  String statusTextEscBadChannel(String channel) {
    return 'ESC：通道 $channel 无效';
  }

  @override
  String statusTextEscRunningTestOnChannel(String channel) {
    return 'ESC：正在测试通道 $channel';
  }

  @override
  String statusTextEscTestResult(String result) {
    return 'ESC：测试$result';
  }

  @override
  String statusTextFieldElevationSet(String meters) {
    return '场高已设置：$meters m';
  }

  @override
  String get statusTextEnteredVtolMode => '已进入 VTOL 模式';

  @override
  String get statusTextExitedVtolMode => '已退出 VTOL 模式';

  @override
  String get statusTextInvalidVtolMode => 'VTOL 模式无效';

  @override
  String get statusTextVtolNotAvailable => 'VTOL 不可用';

  @override
  String get statusTextVtolTransitionOnlyInAuto => 'VTOL 转换仅在 AUTO 模式下可用';

  @override
  String get statusTextTransitionAirspeedWait => '等待转换空速';

  @override
  String get statusTextTransitionDone => '模式转换完成';

  @override
  String get statusTextTransitionFailedExceededTimeLimit => '模式转换失败：超时';

  @override
  String get statusTextTransitionFwDone => '固定翼模式转换完成';

  @override
  String get statusTextFailedCompleteTakeoffWithinTimeLimit => '未能在限时内完成起飞';

  @override
  String get statusTextFailedCompleteTakeoffExcessiveWind => '起飞失败：风速过大';

  @override
  String get statusTextUserTakeoffOnlyInGuidedMode => '用户起飞仅在 GUIDED 模式下可用';

  @override
  String get statusTextEngineRunning => '发动机运行中';

  @override
  String get statusTextStartingEngine => '正在启动发动机';

  @override
  String get statusTextStoppedEngine => '发动机已停止';

  @override
  String get statusTextEngineAlreadyRunning => '发动机：已在运行';

  @override
  String get statusTextEngineAboveRedlineRpm => '发动机：超过红线转速';

  @override
  String get statusTextEngineMaxCrankAttemptsReached => '发动机起动次数已达上限';

  @override
  String get statusTextEngineStartControlDisabledByAux => '发动机：辅助功能已禁用启动控制';

  @override
  String get statusTextUncommandedEngineStop => '发动机意外停转';

  @override
  String get statusTextUnknownEfiType => '未知 EFI 类型';

  @override
  String get statusTextSmartRtlDeactivatedInitFailed => 'SmartRTL 已停用：初始化失败';

  @override
  String get statusTextSmartRtlLowOnSpace => 'SmartRTL 存储空间不足';

  @override
  String get statusTextTerminatingDueToDualLoss => '双重失效保护：正在终止';

  @override
  String get statusTextTerminatingDueToFenceBreach => '电子围栏越界：正在终止';

  @override
  String get statusTextTerminatingDueToRcFailure => '遥控失效：正在终止';

  @override
  String get statusTextUnableToTerminateNotConfigured => '无法终止：未配置终止功能';

  @override
  String get statusTextAfsNotEnabledCantTerminate => 'AFS 未启用，无法终止飞行器';

  @override
  String get statusTextAfsStateAfsAuto => 'AFS 状态：AFS_AUTO';

  @override
  String get statusTextAfsStateAfsAutoGcsOk => 'AFS 状态：AFS_AUTO，地面站已恢复';

  @override
  String get statusTextAfsStateAfsAutoGpsOk => 'AFS 状态：AFS_AUTO，GPS 已恢复';

  @override
  String get statusTextAfsStateDataLinkLoss => 'AFS 状态：数据链路丢失';

  @override
  String get statusTextAfsStateGpsLoss => 'AFS 状态：GPS 丢失';

  @override
  String get statusTextAdsbIdent => 'ADS-B：识别信号已触发';

  @override
  String get statusTextAdsbUnableInitializeDriver => 'ADS-B：无法初始化驱动';

  @override
  String get statusTextAdsbUnableInitializeVehicleList => 'ADS-B：无法初始化飞行器列表';

  @override
  String get statusTextLandingAbortSequenceStart => '中止降落流程开始';

  @override
  String get statusTextLandDescendStarted => '降落下降阶段开始';

  @override
  String get statusTextLandFinalStarted => '最终进近阶段开始';

  @override
  String get statusTextLandingConfigErrorInvalidLandType =>
      '降落配置错误：LAND_TYPE 无效';

  @override
  String get statusTextInLandingSequenceMissionReset => '降落流程中：任务已重置';

  @override
  String get statusTextUnableRestartLandingSequence => '无法重新开始降落流程';

  @override
  String get statusTextUnableStartLandingSequence => '无法开始降落流程';

  @override
  String get statusTextLandingGearDeploy => '起落架：放下';

  @override
  String get statusTextLandingGearRetract => '起落架：收起';

  @override
  String get statusTextManualRecoveryStarted => '手动恢复已开始';

  @override
  String get statusTextReturnPathActive => '返航路径已激活';

  @override
  String get statusTextReturnPathStarted => '返航路径已开始';

  @override
  String get statusTextRejectingRtlCloserLand => '拒绝 RTL：若任务继续可使用更近降落点';

  @override
  String get statusTextMinAltFenceEnabledAuto => '最低高度围栏已启用（自动）';

  @override
  String get statusTextPayloadPlaceAborted => '载荷投放已中止';

  @override
  String get statusTextOutOfMemoryForUpload => '上传内存不足';

  @override
  String get statusTextRestoredWatchdogHome => '已恢复看门狗 HOME 点';

  @override
  String get statusTextSoaringDisabled => '滑翔：已禁用';

  @override
  String get statusTextSoaringEnabledAutomaticModeChanges => '滑翔：已启用，自动切换模式';

  @override
  String get statusTextSoaringEnabledManualModeChanges => '滑翔：已启用，手动切换模式';

  @override
  String get statusTextNetInitialized => '网络：已初始化';

  @override
  String get statusTextNetBackendFailed => '网络：后端失败';

  @override
  String get statusTextNetBackendInitFailed => '网络：后端初始化失败';

  @override
  String get statusTextFlowCalFailedToStart => '光流校准：启动失败';

  @override
  String get statusTextFailedToInitializeMavftp => 'MAVFTP 初始化失败';

  @override
  String get statusTextFtpDisabled => 'FTP 已禁用';

  @override
  String statusTextUnsupportedFtpOpcode(String opcode) {
    return '不支持的 FTP 操作：$opcode';
  }

  @override
  String get statusTextCompassCalRequiresRebootAfterPriorityChange =>
      '罗盘优先级变更后需重启才能校准';

  @override
  String get statusTextCompassCalObjectNotInitialised => '罗盘校准对象未初始化';

  @override
  String get statusTextCompassCalRequiresGpsLock => '罗盘校准需要 GPS 定位';

  @override
  String get statusTextCompassCalibratorCannotStartThread => '罗盘校准：无法启动校准线程';

  @override
  String get statusTextCompassCalibrationFailedToStart => '罗盘校准启动失败';

  @override
  String get statusTextDisarmToAllowCompassCalibration => '请先锁定再执行罗盘校准';

  @override
  String get statusTextMagNoPositionAvailable => '罗盘：无可用位置信息';

  @override
  String get statusTextMagWmmTableError => '罗盘：地磁模型表错误';

  @override
  String statusTextAllocationErrorUnableToAllocate(String resource) {
    return '无法分配 $resource';
  }

  @override
  String get statusTextTrimOverMaximumTenDegrees => '微调超过最大 10 度';

  @override
  String get statusTextUnsupportedTrimRotation => '不支持的微调旋转';

  @override
  String statusTextMissionTwoItems(String index, String item) {
    return '任务：$index $item';
  }

  @override
  String statusTextMissionThreeItems(String index, String item, String value) {
    return '任务：$index $item $value';
  }

  @override
  String statusTextMissionJump(String index, String current, String total) {
    return '任务：$index 跳转 $current/$total';
  }

  @override
  String get statusTextFlightPlanReceived => '飞行计划已接收';

  @override
  String get statusTextFlightPlanUpdateRejected => '飞行计划更新被拒绝';

  @override
  String get statusTextMissionUploadTimeout => '任务上传超时';

  @override
  String get statusTextMissionCompleteChangingModeToRtl => '任务完成，切换为 RTL 模式';

  @override
  String get statusTextAutoMissionChangedRestartedCommand => '自动任务已变更，已重新开始执行';

  @override
  String get statusTextAutoMissionChangedFailedRestartCommand =>
      '自动任务已变更，但重新开始执行失败';

  @override
  String get statusTextAutoMissingTakeoffCmd => '自动模式：缺少起飞指令';

  @override
  String get statusTextAircraftInAutoWithoutRunningMission => '自动模式下无正在运行的任务';

  @override
  String get statusTextTakeoffWaypointRequired => '需要起飞航点';

  @override
  String get statusTextModeChangeAutoRtlFailedNoLandingSequence =>
      '切换 AUTO RTL 失败：未找到降落序列';

  @override
  String get statusTextModeChangeAutoRtlFailedNoReturnPath =>
      '切换 AUTO RTL 失败：未找到返航路径';

  @override
  String get statusTextModeChangeAutoRtlFailedNoReturnPathOrLanding =>
      '切换 AUTO RTL 失败：未找到返航路径或降落序列';

  @override
  String statusTextModeChangeDeniedInFenceRecovery(Object mode) {
    return '切换至 $mode 被拒绝：电子围栏恢复中';
  }

  @override
  String statusTextModeChangeDeniedGcsEntryDisabled(Object mode) {
    return '切换至 $mode 被拒绝：地面站切换已禁用 (FLTMODE_GCSBLOCK)';
  }

  @override
  String statusTextModeChangeDeniedWhileInBreach(Object mode) {
    return '切换至 $mode 被拒绝：围栏越界中';
  }

  @override
  String statusTextModeChangeDeniedWithReason(Object mode, Object reason) {
    return '切换至 $mode 被拒绝：$reason';
  }

  @override
  String get statusTextLoiterOrbitsComplete => '盘旋圈数已完成';

  @override
  String get statusTextLoiterTimeComplete => '盘旋时间已完成';

  @override
  String get statusTextLoiterToAltComplete => '盘旋至高度已完成';

  @override
  String get statusTextReachedAltitude => '已到达目标高度';

  @override
  String get statusTextNeedMavlink2ForItemTransfer => '任务项传输需要 MAVLink2';

  @override
  String get statusTextGotMissionItemUseMissionItemInt =>
      '收到 MISSION_ITEM，地面站应发送 MISSION_ITEM_INT';

  @override
  String get statusTextGotMissionRequestUseMissionRequestInt =>
      '收到 MISSION_REQUEST，应使用 MISSION_REQUEST_INT';

  @override
  String get statusTextStartingVtolLandApproachPath => '开始 VTOL 降落进近路径';

  @override
  String get statusTextUnableToStartFindLandingAbortSequence => '无法找到/启动降落中止序列';

  @override
  String get statusTextNavScriptTimeOut => '导航脚本超时';

  @override
  String get statusTextNavScriptTimeTimedOut => 'NavScriptTime 超时';

  @override
  String statusTextReachedWaypoint(String index, String distance) {
    return '已到达航点 #$index，距离 ${distance}m';
  }

  @override
  String statusTextPassedWaypoint(String index, String distance) {
    return '已通过航点 #$index，距离 ${distance}m';
  }

  @override
  String statusTextReachedCommand(String index) {
    return '已到达指令 #$index';
  }

  @override
  String statusTextDelayingSeconds(String seconds) {
    return '延时 $seconds 秒';
  }

  @override
  String statusTextTakeoffCompleteAt(String altitude) {
    return '起飞完成，高度 ${altitude}m';
  }

  @override
  String statusTextTakeoffLevelOffStartingAt(String altitude) {
    return '起飞平飞开始，高度 ${altitude}m';
  }

  @override
  String get statusTextClimbingToTkoffAltThenLoitering => '正在爬升至起飞高度，随后盘旋';

  @override
  String get statusTextAboveTkoffAltLoitering => '已超过起飞高度，正在盘旋';

  @override
  String statusTextTakeoffToAltDistHeading(
      String alt, String dist, String heading) {
    return '起飞至 ${alt}m，盘旋距离 ${dist}m，航向 $heading°';
  }

  @override
  String get statusTextThrottleArmed => '油门已解锁';

  @override
  String get statusTextThrottleDisarmed => '油门已锁定';

  @override
  String statusTextAutolandDirection(String direction) {
    return '自动降落方向= $direction';
  }

  @override
  String statusTextTriggeredAutoGpsSpeed(String speed) {
    return 'AUTO 已触发，GPS 速度 = $speed';
  }

  @override
  String statusTextArmedAutoXaccelWaiting(String accel, String seconds) {
    return 'AUTO 已解锁，纵向加速度 = $accel m/s²，等待 $seconds 秒';
  }

  @override
  String get statusTextTimeoutAuto => 'AUTO 超时';

  @override
  String get statusTextBadLaunchAuto => 'AUTO 起飞姿态异常';

  @override
  String statusTextTakeoffTimeoutLowSpeed(String speed) {
    return '起飞超时：速度 $speed m/s，低于 4 m/s';
  }

  @override
  String statusTextMissionStartingCircle(String current, String total) {
    return '任务：开始盘旋 $current/$total';
  }

  @override
  String statusTextWatchdogResumeWp(String index) {
    return '看门狗：恢复航点 $index';
  }

  @override
  String statusTextLoiterToAltStuckAt(String altitude) {
    return '盘旋至高度卡住在 $altitude';
  }

  @override
  String statusTextSkippingInvalidCmd(String index) {
    return '跳过无效指令 #$index';
  }

  @override
  String statusTextOnlyItemsSupported(String count) {
    return '最多仅支持 $count 个任务项';
  }

  @override
  String statusTextHoldingCourse(
      String course, String speed, String remaining) {
    return '保持航向 $course，速度 ${speed}m/s（$remaining）';
  }

  @override
  String statusTextReachedDescentRate(String rate) {
    return '已到达下降率 $rate m/s';
  }

  @override
  String statusTextSetAirspeed(String speed) {
    return '设置空速 $speed m/s';
  }

  @override
  String statusTextSetGroundspeed(String speed) {
    return '设置地速 $speed';
  }

  @override
  String statusTextSetInverted(String value) {
    return '设置倒飞 $value';
  }

  @override
  String statusTextSetThrottle(String value) {
    return '设置油门 $value';
  }

  @override
  String statusTextSelectedApproachPath(String distance) {
    return '选择进近路径 $distance';
  }

  @override
  String statusTextEkf2ImuForcedReset(String imu) {
    return 'EKF2 IMU$imu 强制复位';
  }

  @override
  String statusTextEkf2ImuStoppedAiding(String imu) {
    return 'EKF2 IMU$imu 已停止辅助导航';
  }

  @override
  String statusTextEkf2ImuIsUsingGps(String imu) {
    return 'EKF2 IMU$imu 正在使用 GPS';
  }

  @override
  String statusTextEkf2ImuIsUsingExternalNav(String imu) {
    return 'EKF2 IMU$imu 正在使用外部导航数据';
  }

  @override
  String statusTextEkf3ImuEmergencyYawReset(String imu) {
    return 'EKF3 IMU$imu 紧急偏航复位';
  }

  @override
  String statusTextEkf3ImuGsfNotEnoughMemory(String imu) {
    return 'EKF3 IMU$imu GSF：内存不足';
  }

  @override
  String statusTextEkf3ImuIsUsingExternalNav(String imu) {
    return 'EKF3 IMU$imu 正在使用外部导航数据';
  }

  @override
  String statusTextEkf3ImuIsUsingRangeBeacons(String imu) {
    return 'EKF3 IMU$imu 正在使用信标测距';
  }

  @override
  String statusTextEkf3ImuMagGroundMagAnomaly(String imu, String mag) {
    return 'EKF3 IMU$imu MAG$mag 地磁异常，偏航已重新对准';
  }

  @override
  String statusTextBatteryStatus(
      String index, String state, String voltage, String mah) {
    return '电池 $index：$state ${voltage}V，已用 $mah mAh';
  }

  @override
  String statusTextAdsbFoundTransceiverOnChannel(String channel) {
    return 'ADS-B：在通道 $channel 检测到收发器';
  }

  @override
  String statusTextAbortingTerminationDueTo(String reason) {
    return '中止终止：$reason';
  }

  @override
  String statusTextMagCompassDevidRemoved(String index, String devid) {
    return '罗盘：#$index（DEVID $devid）已移除';
  }

  @override
  String statusTextMagCompassDevidReplaced(String index, String devid) {
    return '罗盘：#$index（DEVID $devid）已更换';
  }

  @override
  String statusTextCanBusMessage(String bus, String message) {
    return 'CAN[$bus] $message';
  }

  @override
  String get statusTextAirspeed1NotHealthy => '空速计 1 状态异常';

  @override
  String get statusTextAltDisparity => '高度差异过大';

  @override
  String get statusTextAltitudeDisparity => '高度差异过大';

  @override
  String get statusTextAutoModeNotArmable => 'AUTO 模式下不可解锁';

  @override
  String get statusTextBatteryBelowMinArmingCapacity => '电池容量低于最小解锁阈值';

  @override
  String get statusTextBatteryBelowMinArmingVoltage => '电池电压低于最小解锁阈值';

  @override
  String get statusTextBatteryUnhealthy => '电池状态异常';

  @override
  String get statusTextBatteryFailsafe => '电池失效保护触发';

  @override
  String get statusTextBatteryLowVoltageFailsafe => '电池低压失效保护触发';

  @override
  String get statusTextBatteryCriticalVoltageFailsafe => '电池严重低压失效保护触发';

  @override
  String get statusTextBatteryLowCapacityFailsafe => '电池低容量失效保护触发';

  @override
  String get statusTextBatteryCriticalCapacityFailsafe => '电池严重低容量失效保护触发';

  @override
  String get statusTextBatteryFailsafeMisconfiguration => '电池失效保护参数配置错误';

  @override
  String get statusTextBatteryCapacityFailsafeCriticalGteLow =>
      '电池容量失效保护配置错误（严重阈值>=低阈值）';

  @override
  String get statusTextBatteryVoltageFailsafeCriticalGteLow =>
      '电池电压失效保护配置错误（严重阈值>=低阈值）';

  @override
  String get statusTextCompassNotCalibrated => '罗盘未校准';

  @override
  String get statusTextCompassCalibratedRequiresReboot => '罗盘已校准，需重启飞控';

  @override
  String get statusTextCompassCalibrationRunning => '罗盘校准进行中';

  @override
  String get statusTextCompassOffsetsTooHigh => '罗盘偏移量过高';

  @override
  String get statusTextCompassesInconsistent => '多罗盘数据不一致';

  @override
  String get statusTextCheckMagField => '磁场强度异常';

  @override
  String get statusTextEkfAttitudeBad => 'EKF 姿态估计异常';

  @override
  String get statusTextEkfPositionVariance => 'EKF 位置估计方差过大';

  @override
  String get statusTextEkfVelocityVariance => 'EKF 速度估计方差过大';

  @override
  String get statusTextEkfCompassVariance => 'EKF 罗盘估计方差过大';

  @override
  String get statusTextEkfHeightVariance => 'EKF 高度估计方差过大';

  @override
  String get statusTextFenceRequiresPosition => '电子围栏需要有效定位';

  @override
  String get statusTextFenceEnabledNeedPositionEstimate => '电子围栏已启用，需要位置估计';

  @override
  String get statusTextGpsGlitch => 'GPS 数据异常抖动';

  @override
  String get statusTextGpsBlendingUnhealthy => 'GPS 融合状态异常';

  @override
  String get statusTextGpsGlitching => 'GPS 数据抖动异常';

  @override
  String get statusTextHighGpsHdop => 'GPS HDOP 过高';

  @override
  String get statusTextHomeTooFarFromEkfOrigin => 'HOME 点距离 EKF 原点过远';

  @override
  String get statusTextGyrosInconsistent => '陀螺仪数据不一致';

  @override
  String get statusTextGyrosNotCalibrated => '陀螺仪未校准';

  @override
  String get statusTextGyrosNotHealthy => '陀螺仪状态异常';

  @override
  String get statusTextNeedAltEstimate => '需要高度估计';

  @override
  String get statusTextNeedPositionEstimate => '需要位置估计';

  @override
  String get statusTextNeed3dFix => '需要 3D 定位';

  @override
  String get statusTextRcNotCalibrated => '遥控器未校准';

  @override
  String get statusTextRcNotFound => '未检测到遥控器信号';

  @override
  String get statusTextRcCalibrating => '遥控器校准进行中';

  @override
  String get statusTextRtlModeNotArmable => 'RTL 模式下不可解锁';

  @override
  String get statusTextSafetySwitch => '安全开关未解除';

  @override
  String get statusTextWaitingForRc => '等待遥控器信号';

  @override
  String get statusTextThrottleFailsafe => '油门失效保护触发';

  @override
  String get statusTextThrottleBelowFailsafe => '油门低于失效保护阈值';

  @override
  String get statusTextVehicleTooFarFromEkfOrigin => '飞行器距离 EKF 原点过远';

  @override
  String get statusTextWinchUnhealthy => '绞盘状态异常';

  @override
  String get statusTextCheckBoardVoltage => '请检查飞控板电压';

  @override
  String statusTextModeNotArmable(String mode) {
    return '$mode 模式下不可解锁';
  }

  @override
  String statusTextGpsBadFix(String index) {
    return 'GPS $index：定位状态差';
  }

  @override
  String statusTextGpsNoFix(String index) {
    return 'GPS $index：未定位';
  }

  @override
  String statusTextGpsNotHealthy(String index) {
    return 'GPS $index：状态异常';
  }

  @override
  String statusTextGpsNotFound(String index) {
    return 'GPS $index：未检测到设备';
  }

  @override
  String statusTextCompassNotHealthy(String index) {
    return '罗盘 $index 状态异常';
  }

  @override
  String statusTextGpsAltError(String meters) {
    return 'GPS 高度误差 $meters m';
  }

  @override
  String statusTextGpsAhrsDifferBy(String meters) {
    return 'GPS 与 AHRS 位置相差 $meters m';
  }

  @override
  String statusTextGpsPositionsDifferBy(String meters) {
    return '双 GPS 位置相差 $meters m';
  }

  @override
  String statusTextEkf3YawInconsistentBy(String deg) {
    return 'EKF3 偏航不一致（相差 $deg°）';
  }

  @override
  String statusTextEkf3RollPitchInconsistentBy(String deg) {
    return 'EKF3 横滚/俯仰不一致（相差 $deg°）';
  }

  @override
  String statusTextGyroRateBelowLoopRate(
      String index, String rateHz, String loopRateHz) {
    return '陀螺仪 $index 速率 ${rateHz}Hz 低于循环频率 ${loopRateHz}Hz';
  }

  @override
  String statusTextRcChannelMaxBelow(String axis, String value) {
    return '遥控 $axis 通道最大值低于 $value';
  }

  @override
  String statusTextRcChannelMinAbove(String axis, String value) {
    return '遥控 $axis 通道最小值高于 $value';
  }

  @override
  String statusTextRcStickNotNeutral(String axis) {
    return '$axis杆未回中';
  }

  @override
  String get statusTextRcxMaxLessThanTrim => 'RCx_MAX 小于 RCx_TRIM';

  @override
  String get statusTextRcxMinGreaterThanTrim => 'RCx_MIN 大于 RCx_TRIM';

  @override
  String statusTextSameNodeIdForMultipleGps(String nodeId) {
    return '多个 GPS 使用了相同 Node ID $nodeId';
  }

  @override
  String get statusTextTokenFailsafe => '失效保护';

  @override
  String get statusTextTokenMisconfiguration => '配置错误';

  @override
  String get statusTextTokenNotHealthy => '状态异常';

  @override
  String get statusTextTokenNotCalibrated => '未校准';

  @override
  String get statusTextTokenCalibrationRunning => '校准进行中';

  @override
  String get statusTextTokenRequiresReboot => '需要重启';

  @override
  String get statusTextTokenInconsistent => '数据不一致';

  @override
  String get statusTextTokenCritical => '严重';

  @override
  String get statusTextTokenLow => '低';

  @override
  String get statusTextTokenBattery => '电池';

  @override
  String get statusTextTokenCompass => '罗盘';

  @override
  String get statusTextTokenAirspeed => '空速计';

  @override
  String get statusTextTokenBarometer => '气压计';

  @override
  String get statusTextTokenGyro => '陀螺仪';

  @override
  String get statusTextTokenAccel => '加速度计';

  @override
  String get statusTextTokenFence => '电子围栏';

  @override
  String get statusTextTokenPositionEstimate => '位置估计';

  @override
  String get statusTextTokenNotFound => '未检测到';

  @override
  String get statusTextTokenWaitingForHome => '等待 HOME 点';

  @override
  String get statusTextTokenNotUsingConfigured => '未使用已配置的';

  @override
  String statusTextImuPrefix(String index) {
    return 'IMU$index：';
  }

  @override
  String get statusTextNormalSampling => '正常采样';

  @override
  String get statusTextFastSampling => '快速采样';

  @override
  String get statusTextRcoutPrefix => 'RC输出：';

  @override
  String get statusTextChibiosPrefix => 'ChibiOS 版本：';

  @override
  String get statusTextAxisRoll => '横滚';

  @override
  String get statusTextAxisPitch => '俯仰';

  @override
  String get statusTextAxisYaw => '偏航';

  @override
  String get statusTextAxisThrottle => '油门';

  @override
  String get statusTextHardwareSafetySwitch => '硬件安全开关未解除';

  @override
  String get statusTextSystemNotInitialized => '系统未初始化';

  @override
  String get statusTextNoSdCard => '未检测到 SD 卡';

  @override
  String get statusTextLoggingFailed => '日志记录失败';

  @override
  String get statusTextLoggingNotStarted => '日志未启动';

  @override
  String get statusTextCheckFence => '请检查电子围栏配置';

  @override
  String get statusTextFencesInvalid => '电子围栏配置无效';

  @override
  String get statusTextFencesEnabledButNoneSelected => '电子围栏已启用但未选择任何围栏';

  @override
  String get statusTextTerrainDisabled => '地形功能已禁用';

  @override
  String get statusTextTerrainRequiredButDisabled => '需要地形功能但当前已禁用';

  @override
  String get statusTextTerrainDataExpiredPossibleErrors => '地形数据已过期，可能导致错误';

  @override
  String get statusTextWaitingForTerrainData => '等待地形数据';

  @override
  String get statusTextModeRequiresMission => '当前模式需要任务航点';

  @override
  String get statusTextModeNotQmode => '当前模式不是 QMODE';

  @override
  String get statusTextInLandingSequence => '处于降落流程中';

  @override
  String get statusTextQAssistSpeedNotSet => 'Q_ASSIST_SPEED 未设置';

  @override
  String get statusTextQuadplaneEnabledButNotRunning => '已启用 QuadPlane 但未运行';

  @override
  String statusTextQuadplaneInitialisedFrame(String frame) {
    return 'QuadPlane 已初始化，$frame';
  }

  @override
  String get statusTextQEnableZero => 'Q_ENABLE 为 0（垂起未启用）';

  @override
  String get statusTextHalQuadplaneEnabledZero =>
      '固件未编译垂起支持（HAL_QUADPLANE_ENABLED=0）';

  @override
  String get statusTextNotEnoughMemoryForQuadplane => '内存不足，无法启用 QuadPlane';

  @override
  String statusTextUnsupportedQFrameClass(String classId) {
    return '不支持的 Q_FRAME_CLASS：$classId';
  }

  @override
  String get statusTextQuadplaneNeedsSchedLoopRate =>
      'QuadPlane 需要 SCHED_LOOP_RATE >= 100';

  @override
  String get statusTextSetQFwdThrUseToZero => '请将 Q_FWD_THR_USE 设置为 0';

  @override
  String get statusTextSetTailsitOrTiltEnableZero =>
      '请将 TAILSIT_ENABLE 或 TILT_ENABLE 其中之一设为 0';

  @override
  String get statusTextTailsitterSetupNotCompleteReboot => '尾座机配置未完成，请重启';

  @override
  String get statusTextTiltrotorSetupNotCompleteReboot => '倾转旋翼配置未完成，请重启';

  @override
  String get statusTextUnsetRtlAutolandOrQRtlMode =>
      '请在 RTL_AUTOLAND 与 Q_RTL_MODE 中关闭其中一个';

  @override
  String get statusTextFsGcsEnableRemovedSeeFsOptions =>
      'FS_GCS_ENABLE=2 已移除，请检查 FS_OPTIONS';

  @override
  String get statusTextGcsFailsafeOn => '地面站失效保护触发';

  @override
  String get statusTextRadioFailsafeOn => '遥控失效保护触发';

  @override
  String get statusTextMotorsEmergencyStopped => '电机已紧急停止';

  @override
  String get statusTextMotorInterlockEnabled => '电机联锁处于启用状态';

  @override
  String get statusTextMotorInterlockNotConfigured => '未配置电机联锁';

  @override
  String get statusTextMotorsCheckFrameClassAndType => '电机配置异常：请检查机架类型与布局';

  @override
  String get statusTextMotorsCheckMotPwmRange =>
      '电机 PWM 范围配置异常，请检查 MOT_PWM_MIN/MAX';

  @override
  String get statusTextMotorsSpinArmGreaterThanSpinMin =>
      'MOT_SPIN_ARM 大于 MOT_SPIN_MIN';

  @override
  String get statusTextMotorsNoServoFunctionSetToMotor =>
      '存在电机输出未配置 SERVOx_FUNCTION=MotorX';

  @override
  String get statusTextInvalidMulticopterFrameClass => '多旋翼 FRAME_CLASS 配置无效';

  @override
  String get statusTextInvertedFlightOptionNotSupported => '不支持倒飞选项';

  @override
  String get statusTextLeaning => '机体倾斜角过大';

  @override
  String get statusTextInterlockEstopConflictTradHeliOnly =>
      '联锁与急停功能冲突（仅传统直升机）';

  @override
  String get statusTextCollectiveBelowFailsafeTradHeliOnly =>
      '总距低于失效保护阈值（仅传统直升机）';

  @override
  String get statusTextOpenDroneIdArmStatusNotAvailable =>
      'OpenDroneID：ARM_STATUS 不可用';

  @override
  String get statusTextOpenDroneIdSystemNotAvailable =>
      'OpenDroneID：SYSTEM 不可用';

  @override
  String get statusTextOpenDroneIdOperatorLocationMustBeSet =>
      'OpenDroneID：必须设置操作者位置';

  @override
  String get statusTextOpenDroneIdUaTypeRequiredInBasicId =>
      'OpenDroneID：BasicID 需要设置 UA_TYPE';

  @override
  String get statusTextRtlAltTypeAboveTerrainNoRangefinder =>
      'RTL_ALT_TYPE 为地形高度，但无可用测距仪';

  @override
  String get statusTextRtlAltTypeAboveTerrainNoTerrainData =>
      'RTL_ALT_TYPE 为地形高度，但无可用地形数据';

  @override
  String get statusTextRtlAltTypeAboveTerrainAltExceedsRangefinder =>
      'RTL_ALT_TYPE 为地形高度，但 RTL_ALT 超出测距仪量程';

  @override
  String get statusTextCheckAcroBalRollPitch => '请检查 ACRO_BAL_ROLL/PITCH 参数';

  @override
  String get statusTextCheckAngleMax => '请检查 ANGLE_MAX 参数';

  @override
  String get statusTextCheckFsThrValue => '请检查 FS_THR_VALUE 参数';

  @override
  String get statusTextCheckPilotSpeedUp => '请检查 PILOT_SPEED_UP 参数';

  @override
  String get statusTextCheckQAngleMax => '请检查 Q_ANGLE_MAX 参数';

  @override
  String get statusTextModeNotArmableGeneric => '当前模式不可解锁';

  @override
  String get statusTextInvalidThrFsValueForReversedThrottle =>
      '反向油门输入下 THR_FS_VALUE 配置无效';

  @override
  String get statusTextVtolFwdThrottleIsNotZero => 'VTOL 前进油门不为 0';

  @override
  String get statusTextOaRequiresReboot => '避障配置变更后需要重启';

  @override
  String get statusTextApRelayNotAvailable => 'AP_Relay 不可用';

  @override
  String get statusTextAuxiliaryAuthorisationRefused => '辅助授权被拒绝';

  @override
  String get statusTextTooManyAuxiliaryAuthorisers => '辅助授权器数量过多';

  @override
  String get statusTextMemoryLowForAuxiliaryAuthorisation => '辅助授权内存不足';

  @override
  String get statusTextDisarmSwitchOn => '上锁开关处于开启状态';

  @override
  String get statusTextDownloadingLogs => '正在下载日志';

  @override
  String get statusTextMountCheckType => '云台配置异常，请检查 TYPE';

  @override
  String get statusTextMountNotHealthy => '云台状态异常';

  @override
  String get statusTextParamStorageFailed => '参数存储失败';

  @override
  String get statusTextParameterStorageFull => '参数存储空间已满';

  @override
  String get statusTextTerrainOutOfMemory => '地形模块内存不足';

  @override
  String get statusTextVehicleOutsideFence => '飞行器在电子围栏外';

  @override
  String get statusTextFenceBreachCleared => '电子围栏越界已解除';

  @override
  String get statusTextFenceTypeMaxAlt => '最大高度';

  @override
  String get statusTextFenceTypeCircle => '圆形';

  @override
  String get statusTextFenceTypePolygon => '多边形';

  @override
  String get statusTextFenceTypeMinAlt => '最低高度';

  @override
  String statusTextFenceBreachedDynamic(Object types, Object fenceWord) {
    return '$types围栏越界';
  }

  @override
  String statusTextFenceActiveDynamic(Object types, Object fenceWord) {
    return '$types围栏已启用';
  }

  @override
  String statusTextFenceAutoEnabledDynamic(Object types, Object fenceWord) {
    return '$types围栏已自动启用';
  }

  @override
  String statusTextFenceAutoDisabledDynamic(Object types, Object fenceWord) {
    return '$types围栏已自动禁用';
  }

  @override
  String statusTextFenceClearedMarginBreachDynamic(
      Object types, Object fenceWord) {
    return '$types围栏边距越界已解除';
  }

  @override
  String statusTextFenceMarginNearDynamic(
      Object types, Object fenceWord, Object distance) {
    return '$types围栏距边距 ${distance}m';
  }

  @override
  String get statusTextVisOdomNotHealthy => '视觉里程计状态异常';

  @override
  String get statusTextVisOdomOutOfMemory => '视觉里程计内存不足';

  @override
  String get statusTextNoCloseRallyPointLocated => '未找到足够近的备降点';

  @override
  String get statusTextNoMissionLibraryPresent => '任务库不存在';

  @override
  String get statusTextNoRallyLibraryPresent => '备降点库不存在';

  @override
  String get statusTextChuteHasNoChannel => '降落伞未配置通道';

  @override
  String get statusTextChuteHasNoRelay => '降落伞未配置继电器';

  @override
  String get statusTextChuteIsReleased => '降落伞已释放';

  @override
  String get statusTextCannotCheckRallyWithoutPosition => '无定位信息，无法检查备降点';

  @override
  String get statusTextAdsbOutOfMemory => 'ADSB 内存不足';

  @override
  String get statusTextBatchSamplingRequiresReboot => '批量采样配置变更后需重启';

  @override
  String get statusTextBendyRulerOaRequiresReboot => 'BendyRuler 避障配置变更后需重启';

  @override
  String get statusTextCrashDumpDataDetected => '检测到崩溃转储数据';

  @override
  String get statusTextDijkstraOaRequiresReboot => 'Dijkstra 避障配置变更后需重启';

  @override
  String get statusTextDroneCanFailedAccessStorage => 'DroneCAN：访问存储失败';

  @override
  String get statusTextDuplicateAuxSwitchOptions => '辅助开关功能配置重复';

  @override
  String get statusTextEkf3WaitingForGpsConfigData => 'EKF3 正在等待 GPS 配置数据';

  @override
  String get statusTextFailedToOpenMissionStg => '无法打开 mission.stg';

  @override
  String get statusTextFenceMarginLessThanFenceRadius =>
      'FENCE_MARGIN 小于 FENCE_RADIUS';

  @override
  String get statusTextFenceMarginTooBig => 'FENCE_MARGIN 过大';

  @override
  String get statusTextEscChangeToMspMode => 'ESC：切换至 MSP 模式';

  @override
  String get statusTextEscChangeToBlheliMode => 'ESC：切换至 BLHeli 模式';

  @override
  String get statusTextFettecInvalidMotorMask => 'FETtec：电机掩码无效';

  @override
  String get statusTextFettecNoUart => 'FETtec：未配置 UART';

  @override
  String get statusTextFettecNotInitialised => 'FETtec：未初始化';

  @override
  String get statusTextFftCalibratingNoise => 'FFT 正在进行噪声校准';

  @override
  String get statusTextFftSelfTestFailedMaxErrorHz => 'FFT 自检失败，最大误差超限';

  @override
  String get statusTextFftStillAnalyzing => 'FFT 仍在分析中';

  @override
  String get statusTextGeneratorNotHealthy => '发电机状态异常';

  @override
  String get statusTextGeneratorNoBackendDriver => '发电机后端驱动不可用';

  @override
  String get statusTextInOsdMenu => '当前处于 OSD 菜单';

  @override
  String get statusTextMarginLessThanInclusionCircleRadius => '边界距离小于包含圆半径';

  @override
  String get statusTextMultipleSerialPortsForRcInput => '多个串口被同时配置为 RC 输入';

  @override
  String get statusTextSameRangefinderOnDifferentCanPorts =>
      '不同 CAN 端口上出现相同测距仪实例';

  @override
  String get statusTextTemperatureCalRunning => '温度校准进行中';

  @override
  String statusTextFlightModeRestored(String mode) {
    return '飞行模式 $mode 已恢复';
  }

  @override
  String statusTextBoardVoltageOutOfRange(
      String voltageText, String minV, String maxV) {
    return '飞控板电压（$voltageText）超出范围 $minV-${maxV}V';
  }

  @override
  String statusTextServoVoltageTooLow(String voltageText, String minV) {
    return '舵机电压过低（$voltageText < ${minV}V）';
  }

  @override
  String statusTextScriptingFailedToStart(String name) {
    return '脚本：$name 启动失败';
  }

  @override
  String statusTextScriptingOutOfMemory(String name) {
    return '脚本：$name 内存不足';
  }

  @override
  String statusTextFailedCreateLogDirectory(String path, String errorCode) {
    return '创建日志目录失败 $path：$errorCode';
  }

  @override
  String statusTextInvalidFenceValue(String fenceParam) {
    return '$fenceParam 参数值无效';
  }

  @override
  String statusTextFenceValueLessThan(String left, String right) {
    return '$left 小于 $right';
  }

  @override
  String statusTextDronecanDuplicateNode(String nodeA, String nodeB) {
    return 'DroneCAN：节点 ID 冲突 $nodeA/$nodeB';
  }

  @override
  String statusTextDronecanFailedAddNode(String node) {
    return 'DroneCAN：添加节点 $node 失败';
  }

  @override
  String statusTextDronecanNodeUnhealthy(String node) {
    return 'DroneCAN：节点 $node 状态异常';
  }

  @override
  String statusTextEkf3VelError(String ekfIndex, String errorValue) {
    return 'EKF$ekfIndex 速度误差 $errorValue';
  }

  @override
  String statusTextScriptingCrcIncorrect(String phase, String crc) {
    return '脚本：$phase CRC 不匹配，期望 $crc';
  }

  @override
  String statusTextPinAssignmentInvalid(
      String module, String pin, String value) {
    return '${module}_PIN$pin=$value 配置无效';
  }

  @override
  String statusTextPinConflictSetServoFunction(
      String module, String pin, String value, String servo) {
    return '${module}_PIN$pin=$value 与 SERVO${servo}_FUNCTION 冲突，请设为 -1';
  }

  @override
  String statusTextRangefinderPinNotSet(String index) {
    return 'RNGFND${index}_PIN 未设置';
  }

  @override
  String statusTextRpmPinNotSet(String index) {
    return 'RPM${index}_PIN 未设置';
  }

  @override
  String statusTextGpsStillConfiguring(String index) {
    return 'GPS $index 仍在配置中';
  }

  @override
  String statusTextGpsPrimaryButTypeZero(String index) {
    return 'GPS $index：被设为主 GPS 但 TYPE=0';
  }

  @override
  String statusTextGpsYawNotAvailable(String index) {
    return 'GPS$index 偏航不可用';
  }

  @override
  String statusTextGpsNodeNotSetAsInstance(String node, String instance) {
    return 'GPS Node $node 未设置为实例 $instance';
  }

  @override
  String statusTextGpsAltErrorSeeBaroAlterrMax(String meters) {
    return 'GPS 高度误差 ${meters}m（参考 BARO_ALTERR_MAX）';
  }

  @override
  String statusTextHeaterTempLow(String temp, String threshold) {
    return '加热温度过低（$temp < $threshold）';
  }

  @override
  String statusTextInternalErrors(String code, String line, String extra) {
    return '内部错误 $code 行:$line $extra';
  }

  @override
  String statusTextMainLoopSlow(String currentHz, String targetHz) {
    return '主循环过慢（${currentHz}Hz < ${targetHz}Hz）';
  }

  @override
  String statusTextRequestedRateForMessageTooFastIncreaseSchedLoopRate(
      String messageId) {
    return '消息 ID $messageId 请求速率过高。请提高 SCHED_LOOP_RATE';
  }

  @override
  String get statusTextRequestedRateTooFastIncreaseSchedLoopRate =>
      '请求速率过高。请提高 SCHED_LOOP_RATE';

  @override
  String get statusTextIncreaseSchedLoopRate => '请提高 SCHED_LOOP_RATE';

  @override
  String statusTextNoApMessageForMavlinkId(String messageId) {
    return '未找到 mavlink 消息 ID $messageId 的 ap_message 映射';
  }

  @override
  String statusTextUnknownApMessageForMavlinkId(String messageId) {
    return '未知的 mavlink 消息 ID $messageId 的 ap_message 映射';
  }

  @override
  String get statusTextModeChannelAndRcxOptionConflict => '模式通道与 RCx_OPTION 冲突';

  @override
  String get statusTextOsdType2NotCompatibleWithFirstOsd =>
      'OSD_TYPE2 与主 OSD 不兼容';

  @override
  String statusTextPiccoloCanServoNotDetected(String servo) {
    return 'PiccoloCAN：舵机 $servo 未检测到';
  }

  @override
  String statusTextPinDisabledIsrFlood(String pin) {
    return '引脚 $pin 已禁用（ISR 过载）';
  }

  @override
  String statusTextPrxNoData(String index) {
    return 'PRX$index：无数据';
  }

  @override
  String statusTextPrxNotConnected(String index) {
    return 'PRX$index：未连接';
  }

  @override
  String statusTextRangefinderNotConnected(String index) {
    return '测距仪 $index：未连接';
  }

  @override
  String statusTextServoxFunctionOnDisabledChannel(String value) {
    return 'SERVOx_FUNCTION=$value 配置在禁用通道上';
  }

  @override
  String get statusTextServoxMaxLessThanTrim => 'SERVOx_MAX 小于 SERVOx_TRIM';

  @override
  String get statusTextServoxMinGreaterThanTrim => 'SERVOx_MIN 大于 SERVOx_TRIM';

  @override
  String statusTextAirspeedMinTooLow(String value) {
    return 'AIRSPEED_MIN 过低（$value m/s）';
  }

  @override
  String statusTextRollLimitDegTooSmall(String value) {
    return 'ROLL_LIMIT_DEG 过小（$value）';
  }

  @override
  String statusTextPtchLimMaxDegTooSmall(String value) {
    return 'PTCH_LIM_MAX_DEG 过小（$value）';
  }

  @override
  String statusTextPtchLimMinDegTooLarge(String value) {
    return 'PTCH_LIM_MIN_DEG 过大（$value）';
  }

  @override
  String statusTextThrottleTrimNotNearCenterStick(String value) {
    return '油门微调未接近中位（$value）';
  }

  @override
  String get alertSeverityEmergency => '紧急';

  @override
  String get alertSeverityAlert => '警报';

  @override
  String get alertSeverityCritical => '严重';

  @override
  String get alertSeverityError => '错误';

  @override
  String get alertSeverityWarning => '警告';

  @override
  String get alertSeverityNotice => '通知';

  @override
  String get alertSeverityInfo => '信息';

  @override
  String get alertHistoryTitle => '历史报警';

  @override
  String get alertHistoryEmpty => '暂无历史报警';

  @override
  String get alertHistoryClearTooltip => '清空历史报警';

  @override
  String get alertHistoryTooltip => '历史报警';

  @override
  String get telemetryHudMetricModeLabel => '模式';

  @override
  String get telemetryHudMetricAutoMission => '自动航线';

  @override
  String statusTextFettecInvalidPoleCount(String value) {
    return 'FETtec：极对数无效（$value）';
  }

  @override
  String statusTextFettecEscNotRunning(String running, String total) {
    return 'FETtec：$running/$total 个 ESC 未运行';
  }

  @override
  String statusTextFettecEscNotSendingTelem(String count, String total) {
    return 'FETtec：$count/$total 个 ESC 未发送遥测';
  }

  @override
  String statusTextFftConfigMaxHz(String maxHz, String limitHz) {
    return 'FFT 配置异常：MAXHZ ${maxHz}Hz > ${limitHz}Hz';
  }

  @override
  String statusTextFftCalibratedTriple(String hz1, String hz2, String hz3) {
    return 'FFT 已校准：${hz1}Hz/${hz2}Hz/${hz3}Hz';
  }

  @override
  String statusTextFftResolutionIncreaseLength(String hz) {
    return 'FFT 分辨率为 ${hz}Hz，建议增加长度';
  }

  @override
  String statusTextBadParameterMustBeGreaterThanZero(String param) {
    return '参数错误：$param 必须大于 0';
  }

  @override
  String statusTextRadioMaxTooLow(String axis) {
    return '$axis 通道最大值过低';
  }

  @override
  String statusTextRadioMinTooHigh(String axis) {
    return '$axis 通道最小值过高';
  }

  @override
  String statusTextMissingMissionItem(String item) {
    return '任务缺少项目：$item';
  }

  @override
  String get statusTextMotorsSpinMinTooHigh => 'MOT_SPIN_MIN 过高';

  @override
  String statusTextProximityTooClose(
      String deg, String meters, String wantMeters) {
    return '近距障碍告警：方位 $deg°，距离 ${meters}m（需大于 ${wantMeters}m）';
  }

  @override
  String get statusTextL10nGenTestKey => 'l10n gen test';

  @override
  String get analyzeToolsTitle => '分析工具';

  @override
  String get analyzeToolsDescription => 'MAVLink 消息检测与振动监测。';

  @override
  String get analyzeToolsRequiresConnection => '请先连接飞行器后再使用分析工具。';

  @override
  String get mavlinkInspectorTitle => 'MAVLink 检测';

  @override
  String get vibrationAnalyzeTitle => '振动';

  @override
  String get vibrationNoData => '尚未收到振动数据。';

  @override
  String get vibrationClipCount => 'Clip count';

  @override
  String get vibrationAccel1 => 'Accel 1';

  @override
  String get vibrationAccel2 => 'Accel 2';

  @override
  String get vibrationAccel3 => 'Accel 3';

  @override
  String get mavlinkInspectorChart1 => '图表 1';

  @override
  String get mavlinkInspectorChart2 => '图表 2';

  @override
  String get mavlinkInspectorMessages => '消息';

  @override
  String get mavlinkInspectorFields => '字段';

  @override
  String get mavlinkInspectorCharts => '图表';

  @override
  String get mavlinkInspectorNoMessages => '尚未收到 MAVLink 消息。';

  @override
  String get mavlinkInspectorSelectMessage => '请从列表中选择一条消息。';

  @override
  String get mavlinkInspectorMessage => '消息';

  @override
  String get mavlinkInspectorCount => '计数';

  @override
  String get mavlinkInspectorActualRate => '实际频率';

  @override
  String get mavlinkInspectorSetRate => '设置频率';

  @override
  String get mavlinkInspectorRateDefault => '默认';

  @override
  String get mavlinkInspectorFieldName => '名称';

  @override
  String get mavlinkInspectorFieldValue => '值';

  @override
  String get mavlinkInspectorFieldType => '类型';

  @override
  String get mavlinkInspectorPlot1 => '绘制1';

  @override
  String get mavlinkInspectorPlot2 => '绘制2';

  @override
  String get fcPx4ArmingSubtitle =>
      'PX4 起飞前检查与断路器（非 ArduPilot ARMING_CHECK 位掩码）。';

  @override
  String get fcPx4PreflightChecks => '起飞前检查';

  @override
  String get fcPx4CircuitBreakers => '断路器';

  @override
  String get fcPx4ParamsNotLoaded => '参数未加载，请从工具栏刷新参数。';

  @override
  String get fcPx4FailsafeSubtitle => 'PX4 失控保护、返航与地理围栏参数。';

  @override
  String get fcPx4FailsafeActions => '失控动作';

  @override
  String get fcPx4RtlSettings => '返航';

  @override
  String get fcPx4Geofence => '地理围栏';

  @override
  String get fcPx4AirframeSelection => '机架（SYS_AUTOSTART）';

  @override
  String get fcPx4AutostartDescription => '选择机架自动启动 ID，修改后可能需要重启飞控。';

  @override
  String get fcPx4Airframe4001 => '通用四旋翼';

  @override
  String get fcPx4Airframe4011 => '通用六旋翼';

  @override
  String get fcPx4Airframe4500 => '通用固定翼';

  @override
  String get fcPx4Airframe4600 => '通用 VTOL 四旋翼';

  @override
  String get fcPx4Airframe4901 => '通用地面车';

  @override
  String get fcPx4Airframe5001 => '通用船';

  @override
  String get fcPx4Airframe6001 => '通用水下 ROV';

  @override
  String get fcPx4Airframe6002 => '通用潜艇';

  @override
  String get fcPx4Airframe7001 => '通用直升机';

  @override
  String get fcPx4Airframe8001 => '通用飞艇';

  @override
  String fcPx4AirframeGeneric(int id) {
    return '机架 $id';
  }

  @override
  String get fcPx4SafetyLowBattery => '低电量';

  @override
  String get fcPx4SafetyRcLoss => '遥控丢失';

  @override
  String get fcPx4SafetyDataLink => '数据链丢失';

  @override
  String get fcPx4SerialSubtitle => '物理串口波特率与 MAVLink 实例（MAV_0/1/2）路由。';

  @override
  String get fcPx4SerialPhysical => '物理口（SER_*）';

  @override
  String get fcPx4SerialMav0 => 'MAVLink 实例 0';

  @override
  String get fcPx4SerialMav1 => 'MAVLink 实例 1';

  @override
  String get fcPx4SerialMav2 => 'MAVLink 实例 2';

  @override
  String get fcPx4CbrkCheckEnabled => '启用检查';

  @override
  String get fcPx4CbrkCheckDisabled => '断路（禁用检查）';

  @override
  String get fcPx4CbrkCurrentValue => '当前值';

  @override
  String get fcPx4RcMapTitle => '遥控通道映射';

  @override
  String get fcPx4ModeRcMapHint =>
      'PX4 使用 RC_MAP_* 而非 RCn_OPTION。请在遥控器设置中配置，此处只读显示。';

  @override
  String get parameterNoLocalDocumentationPx4 =>
      '本地 PX4 元数据中无说明，请参阅 PX4 用户指南或 QGroundControl 参数编辑器。';

  @override
  String get fcPx4CalibrationTitle => 'PX4 传感器校准';

  @override
  String get fcPx4CalibrationHint => '请按飞控 STATUSTEXT [cal] 提示操作，必要时重启。';

  @override
  String get fcPx4CalGyro => '陀螺仪';

  @override
  String get fcPx4CalAccel => '加速度计';

  @override
  String get fcPx4CalMag => '磁罗盘';

  @override
  String get fcPx4CalLevel => '水平校准';

  @override
  String get statusTextHighLatencyEnabled => '高延迟链路已启用';

  @override
  String get statusTextHighLatencyDisabled => '高延迟链路已关闭';

  @override
  String statusTextHlFailurePrefix(String flags) {
    return '高延迟链路故障：$flags';
  }

  @override
  String get hlFailureFlagGps => 'GPS';

  @override
  String get hlFailureFlagDiffPress => '差压';

  @override
  String get hlFailureFlagAbsPress => '绝压';

  @override
  String get hlFailureFlag3dAccel => '三轴加速度计';

  @override
  String get hlFailureFlag3dGyro => '三轴陀螺仪';

  @override
  String get hlFailureFlag3dMag => '三轴磁力计';

  @override
  String get hlFailureFlagTerrain => '地形';

  @override
  String get hlFailureFlagBattery => '电池';

  @override
  String get hlFailureFlagRc => '遥控接收机';

  @override
  String get hlFailureFlagOffboard => '机载链路';

  @override
  String get hlFailureFlagEngine => '发动机';

  @override
  String get hlFailureFlagGeofence => '地理围栏';

  @override
  String get hlFailureFlagEstimator => '状态估计器';

  @override
  String get hlFailureFlagMission => '任务';

  @override
  String get navForum => '论坛';

  @override
  String get forumSearch => '搜索';

  @override
  String get forumSearchHint => '搜索帖子…';

  @override
  String get forumCreatePost => '发帖';

  @override
  String get forumPublish => '发布';

  @override
  String get forumCategory => '分区';

  @override
  String get forumPostTitle => '标题';

  @override
  String get forumPostBody => '正文';

  @override
  String get forumAddImages => '添加图片';

  @override
  String get forumSelectCategory => '请选择分区';

  @override
  String get forumTitleBodyRequired => '请填写标题和正文';

  @override
  String get forumPostCreated => '发帖成功';

  @override
  String get forumPostFailed => '发帖失败';

  @override
  String get forumLoginToPost => '登录后即可发帖';

  @override
  String get forumLoginToReply => '登录后即可回复';

  @override
  String get forumLoginToLike => '登录后即可点赞';

  @override
  String get forumLoginToReport => '登录后即可举报';

  @override
  String get forumLoadFailed => '加载失败';

  @override
  String get forumEmpty => '暂无帖子';

  @override
  String get forumEmptyHint => '成为第一个发帖的人吧';

  @override
  String get forumAllCategories => '全部';

  @override
  String get forumPostDetail => '帖子详情';

  @override
  String get forumNotFound => '帖子不存在';

  @override
  String get forumComments => '评论';

  @override
  String get forumReplyHint => '写下你的回复…';

  @override
  String get forumReplyFailed => '回复失败';

  @override
  String get forumReport => '举报';

  @override
  String get forumReportReason => '举报原因（可选）';

  @override
  String get forumReportSubmitted => '举报已提交';

  @override
  String get forumNoResults => '未找到相关帖子';

  @override
  String get forumConfigShare => '配置分享';

  @override
  String get forumConfigImport => '导入配置';

  @override
  String get forumConfigEmpty => '暂无共享配置';

  @override
  String get forumConfigLoadFailed => '加载配置失败';

  @override
  String get forumDelete => '删除';

  @override
  String get forumDeleteConfirm => '确定删除这条帖子？删除后无法恢复。';

  @override
  String get forumDeleteSuccess => '帖子已删除';

  @override
  String get forumDeleteFailed => '删除失败';

  @override
  String get hubCommonTools => '常用工具';

  @override
  String get hubDevicesSection => '设备与配件';

  @override
  String get hubComplianceSection => '合规';

  @override
  String get hubMissionPrepSection => '任务准备';

  @override
  String get hubSupportSection => '工程与售后';

  @override
  String get hubFindAircraft => '找飞机';

  @override
  String get hubFindAircraftSubtitle => '选择定位来源并导航到飞机位置';

  @override
  String get hubAm32Configurator => 'AM32 调参';

  @override
  String get hubAm32ConfiguratorSubtitle => 'USB 直连或经飞控蓝牙透传';

  @override
  String get am32LogErrorPrefix => '错误：';

  @override
  String get am32ConnectionApPassthroughUsb => 'USB · ArduPilot 透传';

  @override
  String get am32ConnectionApPassthroughBluetooth => '蓝牙 · ArduPilot 透传';

  @override
  String get am32ConnectionDirectUsb => 'USB · 直连 ESC';

  @override
  String get am32ConnectionModeLabel => '连接方式';

  @override
  String get am32PreflightTitle => '连接预检';

  @override
  String get am32PreflightAcknowledgeRisk => '已知风险，仍继续';

  @override
  String get am32ReadFromEsc => '从 ESC 读取';

  @override
  String get am32Reading => '读取中…';

  @override
  String get am32WriteToEsc => '写入 ESC';

  @override
  String get am32Saving => '保存中…';

  @override
  String get am32EscSectionTitle => '电调';

  @override
  String get am32TabBase => '基础 Base';

  @override
  String get am32TabTune => 'Tune';

  @override
  String get am32LogTitle => '日志';

  @override
  String get am32EmptyTitle => '尚未读取电调参数';

  @override
  String get am32EmptyMessageCanRead => '点击上方「从 ESC 读取」加载 EEPROM，再选择电调进行编辑。';

  @override
  String get am32EmptyMessageBlocked => '请先解决预检提示，或勾选「已知风险」后再读取。';

  @override
  String get am32SyncSectionTitle => '同步';

  @override
  String get am32SyncAllEscsTitle => '修改同步到全部 ESC';

  @override
  String get am32SyncAllEscsSubtitle => 'Tune 页参数可一键对齐多路电调';

  @override
  String am32FirmwareSubtitle(String version) {
    return '固件 $version';
  }

  @override
  String get am32ErrSerialWriteFailed => '串口写入失败';

  @override
  String get am32ErrSerialTimeout => '等待电调响应超时';

  @override
  String get am32ErrNotConnected => '未连接设备';

  @override
  String get am32ErrNoDataStream => '无数据流';

  @override
  String am32ErrInitFlashFailed(int esc) {
    return 'ESC #$esc：InitFlash 失败';
  }

  @override
  String get am32ErrReadEepromFailed => '读取 EEPROM 失败';

  @override
  String get am32ErrSettingsLengthMismatch => '参数长度与 EEPROM 布局不一致';

  @override
  String am32ErrWriteFailed(int esc) {
    return '写入 ESC #$esc 失败';
  }

  @override
  String am32ErrFourWayAck(int ack, int cmd) {
    return 'Four-way 协议错误（ack=$ack, cmd=$cmd）';
  }

  @override
  String get am32ErrDirectInitWriteFailed => '直连初始化写入失败';

  @override
  String get am32ErrDirectInitNoResponse => '直连初始化无响应';

  @override
  String get am32ErrDirectInitShortResponse => '直连初始化响应过短';

  @override
  String get am32ErrDirectSetAddressFailed => '直连读：设置地址失败';

  @override
  String get am32ErrDirectReadFailed => '直连读数据失败';

  @override
  String get am32ErrDirectSetAddressWriteFailed => '直连写：设置地址失败';

  @override
  String get am32ErrDirectSendBufferFailed => '直连写：发送数据失败';

  @override
  String am32ErrUnknownMcu(String signature) {
    return '未知 MCU 签名 $signature';
  }

  @override
  String am32ErrEscSlot(int esc, String detail) {
    return 'ESC #$esc：$detail';
  }

  @override
  String am32ErrGeneric(String detail) {
    return '$detail';
  }

  @override
  String am32LogExpectedEscCount(int count) {
    return '预期电调数量：$count';
  }

  @override
  String am32LogMspPassthroughEscCount(int count) {
    return 'MSP 透传：检测到 $count 路 ESC';
  }

  @override
  String am32LogNoChanges(int esc) {
    return 'ESC #$esc 无变更';
  }

  @override
  String am32LogWroteSettings(int esc) {
    return '已写入 ESC #$esc 参数';
  }

  @override
  String get am32PreflightNotConnected => '未连接设备';

  @override
  String get am32PreflightDirectNeedsUsb => '直连 ESC 需 USB 串口连接';

  @override
  String get am32PreflightDirectHint => '直连模式：请确认已接 ESC 编程口而非飞控 MAVLink 口';

  @override
  String get am32PreflightUsbPassthroughNeedsUsb => 'USB 飞控透传需 USB 连接';

  @override
  String get am32PreflightBtNeedsBluetooth => '蓝牙透传需蓝牙连接飞控';

  @override
  String get am32PreflightBtUnstable => '蓝牙透传可能不稳定，失败时请改用 USB';

  @override
  String get am32PreflightNotArdupilot => '当前非 ArduPilot 固件，透传可能不可用';

  @override
  String get am32PreflightSuggestDshot =>
      '建议将电机/油门输出设为 DShot 后再透传（MOT_PWM_TYPE 或 SERVO_BLH_OTYPE）';

  @override
  String get am32PreflightBlhOtype => 'SERVO_BLH_OTYPE 未配置 AM32/BLHeli 类型';

  @override
  String am32PreflightBlhMask(String channels) {
    return '固定翼请设置 SERVO_BLH_MASK 包含油门通道 S$channels';
  }

  @override
  String get am32PreflightSafety => '拆桨、电调上电、USB 保持连接';

  @override
  String get am32PreflightBlhAuto =>
      '请开启 SERVO_BLH_AUTO，或设置 SERVO_BLH_MASK 包含电机/油门通道';

  @override
  String get am32PrepTitle => 'AM32 / BLHeli 透传准备';

  @override
  String get am32PrepSubtitle => '配置 DShot 与透传通道后重启飞控，即可在枢纽「AM32 调参」中调试电调';

  @override
  String get am32PrepReady => '已就绪';

  @override
  String get am32PrepNotReady => '未就绪';

  @override
  String get am32PrepCheckDshot => '输出协议为 DShot';

  @override
  String get am32PrepCheckMask => 'SERVO_BLH_MASK 已覆盖电机/油门通道';

  @override
  String get am32PrepCheckAutoOn => 'SERVO_BLH_AUTO 已开启';

  @override
  String get am32PrepDetectedChannels => '检测到通道';

  @override
  String get am32PrepDshotTarget => '目标 DShot';

  @override
  String get am32PrepOneClick => '一键配置并提示重启';

  @override
  String get am32PrepBlhAuto => 'SERVO_BLH_AUTO（自动透传电机通道）';

  @override
  String get am32PrepBlhAutoHint => '多旋翼 / 车船推荐开启；固定翼请用下方 MASK 勾选通道';

  @override
  String get am32PrepMaskChannels => 'SERVO_BLH_MASK 通道';

  @override
  String get am32PrepAppliedNeedReboot => '参数已写入，请重启飞控后再打开 AM32 调参';

  @override
  String get hubFlightSimulation => '模拟飞行';

  @override
  String get hubFlightSimulationSubtitle => '航点规划与 SITL 仿真';

  @override
  String get hubTrackerFirmwareSubtitle => '跟踪天线与固件';

  @override
  String get hubDtu4gSubtitle => '云追踪与远程协助';

  @override
  String get hubRtkSubtitle => 'RTK / NTRIP 注入';

  @override
  String get hubRemoteIdSubtitle => 'GCS 远程 ID 广播';

  @override
  String get hubRidScannerSubtitle => '蓝牙 / Wi‑Fi 接收';

  @override
  String get hubUomSubtitle => '实名登记与报送';

  @override
  String get hubOfflineMapSubtitle => '预下载任务区域';

  @override
  String get hubFcManualSubtitle => '按型号查看说明文档';

  @override
  String get hubWiringDiagram => '接线图';

  @override
  String get hubWiringDiagramSubtitle => '按飞控型号查阅';

  @override
  String get hubFeedback => '问题反馈';

  @override
  String get hubFeedbackSubtitle => 'BUG、产品与客服反馈';

  @override
  String get hubAfterSalesSubtitle => '提交售后与进度查询';

  @override
  String get hubSelectFcModel => '选择飞控型号';

  @override
  String get hubConnectQuick => '连接设备';

  @override
  String get hubImportConfig => '导入配置';

  @override
  String get hubAiLogAnalysis => 'AI 日志分析';

  @override
  String get hubMissionControl => '任务控制台';

  @override
  String get hubEnterMissionConsole => '进入地图任务控制台';

  @override
  String get hubAgcGroundControl => 'AGC MISSION CONTROL';

  @override
  String get hubMissionTagline => '地图航线 · 实时视频 · 一键起飞';

  @override
  String get hubWelcomeTitle => '欢迎使用 AGC';

  @override
  String get hubWelcomeBody => '连接飞控，开始调试或飞行';

  @override
  String get hubOpenMap => '进入地图';

  @override
  String get hubConnectFlightController => '连接飞控';

  @override
  String get tutorialInAppSection => '应用内教程';

  @override
  String get tutorialArdupilotWingTitle => 'AGC + ArduPilot 固定翼教程';

  @override
  String get tutorialArdupilotWingSubtitle => '应用内图文教程';

  @override
  String get tutorialUomAuthTitle => '实名认证教程';

  @override
  String get tutorialUomAuthSubtitle => 'UOM 无人机实名登记';

  @override
  String tutorialChapterCount(int count) {
    return '$count 章节';
  }

  @override
  String get tutorialOpenFullBook => '打开全书';

  @override
  String get tutorialCategoryAgcFc => 'AGC 飞控说明书';

  @override
  String get tutorialCategoryFcHardware => '飞控硬件文档';

  @override
  String get tutorialCategorySensorAccessory => '传感器与配件';

  @override
  String get tutorialCategoryOther => '其他';

  @override
  String get broadcastLabelUrgent => '紧急';

  @override
  String get broadcastLabelWarning => '提醒';

  @override
  String get broadcastLabelInfo => '公告';

  @override
  String get wiringDiagramTitle => '接线图';

  @override
  String get wiringDiagramPx4Message =>
      'PX4 接线图请参考固件文档或 QGC；本入口为 ArduPilot 专用。';

  @override
  String get fcManualSelectHint => '选择飞控型号查看详细说明';

  @override
  String get fcManual405Description => '固定翼入门飞控';

  @override
  String get fcManual743BasicDescription => 'H7高性能飞控基础版';

  @override
  String get fcManualU7Description => '旗舰级U7飞控';

  @override
  String get fcManual743AirDescription => 'H7高性能飞控航空版';

  @override
  String get docTranslating => '正在翻译文档…';

  @override
  String get docTranslationFailed => '翻译不可用，已显示中文原文。';

  @override
  String get telemetryHudRemainingDistance => '剩余距离';

  @override
  String get telemetryHudEstimatedTime => '预计时间';

  @override
  String get telemetryHudTotalDistance => '总里程';

  @override
  String get telemetryHudMaxAltitude => '最大高度';

  @override
  String get telemetryHudMaxSpeed => '最大速度';

  @override
  String get telemetryHudVideoSignal => '图传信号';

  @override
  String get telemetryHudRcSignal => '遥控信号';

  @override
  String get telemetryHudLinkQuality => '链路质量';

  @override
  String get telemetryHudGpsEph => 'GPS EPH';

  @override
  String get telemetryHudArmLabel => 'ARM';

  @override
  String get telemetryHudDisarmLabel => 'DISARM';

  @override
  String get telemetryHudDtuTrackingTab => '4G追踪';

  @override
  String get telemetryHudCollapse => '收回';

  @override
  String get telemetryHudExpandFlightPanel => '展开飞行状态';

  @override
  String get telemetryHudMetricAirSpeed => '空速';

  @override
  String get telemetryHudMetricHeading => '航向';

  @override
  String get telemetryHudMetricGpsSatellite => '卫星定位';

  @override
  String get telemetryHudCurrent => '电流';

  @override
  String get findAircraftSignInFor4g => '请先登录账号以使用 4G 模块定位';

  @override
  String get findAircraftNoBinding => '尚未绑定 4G 模块，请先绑定 IMEI';

  @override
  String get findAircraftBindSelectFirst => '请先绑定并选择 4G 模块';

  @override
  String get findAircraftFromSessionCache => '来自当前 4G 会话缓存';

  @override
  String get findAircraftCloudPosition => '4G 模块云端定位';

  @override
  String get findAircraftLbsPosition => '基站（LBS）近似定位';

  @override
  String get findAircraftConnectFirst => '请先连接飞控';

  @override
  String get findAircraftNoGpsData => '当前无有效飞行 GPS 数据';

  @override
  String get findAircraftTelemetryPosition => '当前飞行遥测定位';

  @override
  String get findAircraftWeakGpsPosition => '飞行定位（GPS 定位较弱）';

  @override
  String get findAircraftInvalidCoords => '请输入有效的经纬度';

  @override
  String get findAircraftInvalidCoordsWgs84 => '请输入有效的纬度与经度（WGS84）';

  @override
  String get findAircraftNoCloudGps => '云端暂无该模块的有效 GPS，请确认模块在线';

  @override
  String get findAircraftOfflineStale => '4G 模块定位（设备离线，数据可能过期）';

  @override
  String get findAircraftManualCoords => '手动输入坐标';

  @override
  String get findAircraftLocationLabel => '飞机位置';

  @override
  String get findAircraftRefreshFirst => '请先刷新定位';

  @override
  String get findAircraftCoordsCopied => '坐标已复制';

  @override
  String get findAircraftPositionSource => '定位来源';

  @override
  String get findAircraft4gModule => '4G 模块定位';

  @override
  String get findAircraft4gModuleSubtitle => '使用已绑定 4G 数传/定位器的云端 GPS';

  @override
  String get findAircraftCurrentFlight => '当前飞行定位';

  @override
  String get findAircraftCurrentFlightSubtitle => '使用已连接飞控的实时遥测 GPS';

  @override
  String get findAircraftManualInput => '手动输入';

  @override
  String get findAircraftManualInputSubtitle => '输入 WGS84 经纬度（度）';

  @override
  String get findAircraft4gModuleSection => '4G 模块';

  @override
  String get findAircraftBindImei => '去绑定 IMEI';

  @override
  String get findAircraftBoundModule => '已绑定模块';

  @override
  String get findAircraftManageBindings => '管理绑定';

  @override
  String get findAircraftCoordsSection => '坐标输入';

  @override
  String get findAircraftLatitudeWgs84 => '纬度 (WGS84)';

  @override
  String get findAircraftLongitudeWgs84 => '经度 (WGS84)';

  @override
  String get findAircraftResolvedPosition => '定位结果';

  @override
  String get findAircraftRefreshPosition => '刷新定位';

  @override
  String get findAircraftRefreshPositionTooltip => '从所选来源获取最新位置';

  @override
  String get findAircraftNoCoordsYet => '尚未获取坐标。点右上角刷新，或直接一键导航（将自动解析）。';

  @override
  String get findAircraftCopyCoords => '复制坐标';

  @override
  String get findAircraftNavigate => '一键导航';

  @override
  String get findAircraftLatitudeShort => '纬度';

  @override
  String get findAircraftLongitudeShort => '经度';

  @override
  String get findAircraftUpdatedAt => '更新时间';

  @override
  String get feedbackTitle => '问题反馈';

  @override
  String get feedbackSubmitTab => '提交反馈';

  @override
  String get feedbackMyTab => '我的反馈';

  @override
  String get feedbackSignInToSubmit => '登录后可提交问题反馈';

  @override
  String get feedbackCategory => '反馈类别';

  @override
  String get feedbackDescription => '问题描述';

  @override
  String get feedbackDescriptionHint => '请描述问题、复现步骤与期望结果…';

  @override
  String get feedbackScreenshotsOptional => '截图（选填，最多 4 张）';

  @override
  String get feedbackAddScreenshot => '添加截图';

  @override
  String get feedbackSubmit => '提交';

  @override
  String get feedbackSignInToView => '登录后查看我的反馈';

  @override
  String get feedbackEmpty => '暂无反馈记录';

  @override
  String get feedbackMaxImages => '最多 4 张图片';

  @override
  String get feedbackDescribeRequired => '请填写问题描述';

  @override
  String get feedbackSubmitSuccess => '提交成功';

  @override
  String get feedbackSubmitFailed => '提交失败';

  @override
  String get feedbackCategorySoftwareBug => '软件 BUG';

  @override
  String get feedbackCategoryProductIssue => '产品问题';

  @override
  String get feedbackCategoryServiceAttitude => '客服态度';

  @override
  String get feedbackCategoryOther => '其他';

  @override
  String get feedbackStatusOpen => '待处理';

  @override
  String get feedbackStatusReplied => '已回复';

  @override
  String get feedbackStatusClosed => '已关闭';

  @override
  String get feedbackDetailTitle => '反馈详情';

  @override
  String get feedbackStaffLabel => '客服';

  @override
  String get feedbackSendFailed => '发送失败';

  @override
  String get feedbackAddDetailsHint => '追加说明…';

  @override
  String get forumCategoryGeneral => '综合讨论';

  @override
  String get forumCategoryHardware => '硬件与装机';

  @override
  String get forumCategoryFirmware => '固件与调参';

  @override
  String get forumCategoryHelp => '求助与反馈';

  @override
  String get forumDeleteComment => '删除评论';

  @override
  String get forumReply => '回复';

  @override
  String get forumDefaultUser => '用户';

  @override
  String get videoThermalRtspUrlHint => '热成像 RTSP 地址（可选）';

  @override
  String get videoThermalPipEnable => '启用热成像画中画（PIP）';

  @override
  String get videoRtspAutoTelemetry => '自动连接 UDP 数传（聚合 V4）';

  @override
  String get videoRtspAutoTelemetryOffHint =>
      '关闭后，RTSP 只显示视频，不会自动连接 8888 UDP 数传。';

  @override
  String get videoThermalPip => '热成像画中画';

  @override
  String get videoSwapMainThermal => '主/热成像切换';

  @override
  String get paramConfigCategoryServo => '舵机参数';

  @override
  String get paramConfigCategorySerial => '串口配置';

  @override
  String get paramConfigCategoryNavigation => '导航参数';

  @override
  String get paramConfigCategoryBattery => '电池管理';

  @override
  String get paramConfigCategoryRc => '遥控器';

  @override
  String get paramConfigCategoryOther => '其他参数';

  @override
  String get hubAetDatalinkSubtitle => '地面 USB：状态、对频、LoRa 档与组网';

  @override
  String get aetDatalinkTabTitle => '飞蛋数传';

  @override
  String get aetDatalinkRequiresConnection => '请先连接地面数传 USB（或无线网络）。';

  @override
  String get aetDatalinkFooterBrand => 'AET-DL数传';

  @override
  String get aetDatalinkConnection => '连接';

  @override
  String get aetDatalinkConnected => '已连接';

  @override
  String get aetDatalinkNotConnected => '未连接';

  @override
  String get aetDatalinkWifiSsid => '无线网络名称';

  @override
  String get aetDatalinkStatus => '本机状态';

  @override
  String get aetDatalinkNoStatus => '尚未收到状态，请点「刷新状态」或检查 USB 链路。';

  @override
  String get aetDatalinkFieldVersion => '固件版本';

  @override
  String get aetDatalinkFieldLora => '射频档位';

  @override
  String get aetDatalinkFieldMode => '工作模式';

  @override
  String get aetDatalinkFieldNid => '网络编号';

  @override
  String get aetDatalinkFieldFreq => '工作频点';

  @override
  String get aetDatalinkFieldSlot => '时隙链路';

  @override
  String get aetDatalinkFieldFrames => '空口帧统计';

  @override
  String get aetDatalinkFieldUsb => 'USB 桥接';

  @override
  String get aetDatalinkUsbDisconnected => 'USB 未连接';

  @override
  String get aetDatalinkSlotActive => '时隙已启用';

  @override
  String get aetDatalinkSlotIdle => '时隙未启用';

  @override
  String get aetDatalinkRoleLabel => '角色';

  @override
  String aetDatalinkFramesTxRx(String tx, String rx) {
    return '发送 $tx · 接收 $rx';
  }

  @override
  String aetDatalinkUsbStats(String ok, String drop) {
    return '正常 $ok 字节 · 丢弃 $drop';
  }

  @override
  String aetDatalinkFreqMhz(String freq) {
    return '$freq 兆赫';
  }

  @override
  String get aetDatalinkPairing => '对频与清网';

  @override
  String get aetDatalinkPairingHint => '请按拨码说明操作；一对多（P2M）主机对频完成后点「完成组网」。';

  @override
  String get aetDatalinkPairStart => '开始对频';

  @override
  String get aetDatalinkClearNet => '清除组网';

  @override
  String get aetDatalinkWork => '完成组网';

  @override
  String get aetDatalinkLoraTitle => 'LoRa 射频档';

  @override
  String get aetDatalinkLoraFast => '高速';

  @override
  String get aetDatalinkLoraBalanced => '均衡';

  @override
  String get aetDatalinkLoraLong => '远距';

  @override
  String get aetDatalinkLoraLongWarning => '「远距」档通信距离更远，但数据速率明显下降，两端须协商为同一档位。';

  @override
  String get aetDatalinkPeers => '组网成员';

  @override
  String get aetDatalinkPeersEmpty => '点击「刷新成员」查看已入网设备。';

  @override
  String get aetDatalinkRefreshPeers => '刷新成员';

  @override
  String get aetDatalinkAdvanced => '高级调试';

  @override
  String get aetDatalinkMute => '暂停遥测透传';

  @override
  String get aetDatalinkUnmute => '恢复遥测透传';

  @override
  String get aetDatalinkPing => '空口测试';

  @override
  String get aetDatalinkRefreshStatus => '刷新状态';

  @override
  String get aetDatalinkErrorTimeout => '命令超时或发送失败，请重试。';

  @override
  String get aetDatalinkMsgPairStarted => '对频流程已启动';

  @override
  String get aetDatalinkMsgClrOk => '已清除组网信息';

  @override
  String get aetDatalinkMsgMuteOk => '已暂停飞控遥测透传';

  @override
  String get aetDatalinkMsgUnmuteOk => '已恢复飞控遥测透传';

  @override
  String get aetDatalinkMsgWorkIgnored => '当前状态无法完成组网';

  @override
  String get aetDatalinkPeersKindP2p => '点对点组网';

  @override
  String get aetDatalinkPeersKindP2m => '一对多组网';

  @override
  String get aetDatalinkPeersKindNone => '未组网';

  @override
  String aetDatalinkLoraSwitchFailed(String detail) {
    return '射频档位切换失败：$detail';
  }

  @override
  String get inavLoggingErrorWebUnsupported => 'Web 版本不支持保存到本地文件';

  @override
  String get inavLoggingErrorWriteFailed => '写日志文件失败，请检查路径与权限';

  @override
  String get inavSearchPlaceholder => '搜索设置…';

  @override
  String get inavSearchTypeHint => '输入至少 3 个字符，搜索页面与设置项';

  @override
  String get inavSearchResultsEmpty => '没有匹配的页面或设置项';

  @override
  String get inavTabLanding => '欢迎';

  @override
  String get inavTabOptions => '选项';

  @override
  String get inavTabSitl => 'SITL';

  @override
  String get inavTabJavaScriptProgramming => 'JS 编程';

  @override
  String get inavTabFirmwareFlasher => '固件烧写';

  @override
  String get inavGpsMessageRate => '更新时间';

  @override
  String get inavGpsTotalMessages => '所有信息';

  @override
  String get inavGpsErrors => '错误';

  @override
  String get inavGpsTimeouts => '超时';

  @override
  String get inavRcSerialRxHelp => '串口接收机：使用前请先在「端口」页配置对应串口。';

  @override
  String get inavSticksWarning1 =>
      '此摇杆可让 INAV 在没有遥控器或接收机的情况下解锁与测试。但该功能并非用于飞行，测试时严禁安装螺旋桨。';

  @override
  String get inavSticksWarning2 => '此功能不保证对飞行器的可靠控制。若未拆除螺旋桨，极可能造成严重人身伤害。';

  @override
  String get inavSticksEnable => '启用摇杆';

  @override
  String get inavSticksActive => '摇杆已启用 —— 请务必拆除螺旋桨';

  @override
  String get inavSticksLinkLost => 'MSP 连接已断开，摇杆已停用。';

  @override
  String get inavAlways => '总是';

  @override
  String get inavNoServoConfigured =>
      '混控规则里还没有配置任何舵机。请先在舵机混控里添加一条规则，之后才能在这里调它的输出。';

  @override
  String inavLogicConditionLabel(int n) {
    return '逻辑条件 $n';
  }

  @override
  String get inavRcSmoothingFactor => '自动平滑系数';

  @override
  String get inavCfgVtxNoBand => 'None';

  @override
  String get inavCfgVtxNoBandHelp => '已手动设置VTX频率。选择一个频段将覆盖当前配置的频率。';

  @override
  String get inavCfgVtxLowPower0 => '禁用';

  @override
  String get inavCfgVtxLowPower1 => '永远';

  @override
  String get inavCfgVtxLowPower2 => '直到第一次解锁';

  @override
  String get inavLogicOperandA => '操作对象 A';

  @override
  String get inavLogicOperandB => '操作对象 B';

  @override
  String get inavLogicStatus => '状态';

  @override
  String get inavProgPidEnabled => '已启动';

  @override
  String get inavProgPidMeasurement => '测量方式';

  @override
  String get inavProgGainP => 'P-gain';

  @override
  String get inavProgGainI => 'I-gain';

  @override
  String get inavProgGainD => 'D-gain';

  @override
  String get inavProgGainFF => 'FF-gain';

  @override
  String get inavSetupPwmDisabled => 'PWM 输出已禁用。电机和舵机无法工作，请到「输出」页开启 PWM 输出。';

  @override
  String get inavSetupMixerNotConfigured => '混控没有配置，请到「混控」页设置。';

  @override
  String inavSetupResetZaxis(String value) {
    return '重置 Z 轴, 补偿: $value 度';
  }
}

/// The translations for Chinese, as used in Taiwan (`zh_TW`).
class AppLocalizationsZhTw extends AppLocalizationsZh {
  AppLocalizationsZhTw() : super('zh_TW');

  @override
  String get appName => 'AGC GCS';

  @override
  String get navHome => '首頁';

  @override
  String get navTelemetry => '遙測';

  @override
  String get navTutorial => '教程';

  @override
  String get navTools => '工具';

  @override
  String get startFlight => '開始飛行';

  @override
  String get startFlightSubtitle => '準備就緒，執行你的任務';

  @override
  String get goAction => 'GO';

  @override
  String get videoTransmission => '視頻圖傳';

  @override
  String get dataAnalysis => '數據分析';

  @override
  String get connectDeviceFirst => '請先連接設備';

  @override
  String get returnToHub => '返回樞紐';

  @override
  String get points => '積分';

  @override
  String get login => '登入 / 帳號';

  @override
  String get loginToUseCloudFeatures => '登入後可使用雲端配置與積分';

  @override
  String get firmwareVersion => '韌體版本';

  @override
  String get armStatus => '解鎖狀態';

  @override
  String get battery => '電池';

  @override
  String get hubConnectSubtitle => '連接飛控與設備';

  @override
  String get hubFlightControlSubtitle => '參數配置與調試';

  @override
  String get hubMissionSubtitle => '航點任務與航線';

  @override
  String get hubVideoSubtitle => '即時視頻與圖傳';

  @override
  String get hubDataSubtitle => '日誌分析與回放';

  @override
  String get hubSystemSubtitle => '通用設定與工具';

  @override
  String get settings => '設定';

  @override
  String get systemSettings => '系統設定';

  @override
  String get connectionSettings => '連線設定';

  @override
  String get flightControlSettings => '飛控設定';

  @override
  String get parameterSettings => '參數設定';

  @override
  String get language => '語言';

  @override
  String get languageSettings => '語言設定';

  @override
  String get darkMode => '深色模式';

  @override
  String get switchAppTheme => '切換應用主題';

  @override
  String get followSystem => '跟隨系統';

  @override
  String get lightTheme => '白色主題';

  @override
  String get darkTheme => '黑色主題';

  @override
  String get glassStrength => '毛玻璃強度';

  @override
  String get glassStrengthDescription => '調整黑色主題下卡片/面板的透明度與磨砂程度，避免出現實心黑塊。';

  @override
  String get lowPerformanceMode => '低效能模式';

  @override
  String get lowPerformanceModeDescription =>
      '降低 GPU 與記憶體占用：純色面板（無磨砂）、減少地圖瓦片快取、關閉天地圖注記層、簡化航跡與任務航線繪製。';

  @override
  String get restoreDefault => '恢復預設';

  @override
  String get generalSettings => '通用設定';

  @override
  String get storageSettings => '儲存設定';

  @override
  String get about => '關於';

  @override
  String get versionInfo => '版本資訊';

  @override
  String get userAgreement => '使用者協議';

  @override
  String get privacyPolicy => '隱私政策';

  @override
  String get notificationSettings => '通知設定';

  @override
  String get manageNotificationPermissions => '管理通知權限';

  @override
  String get mapCacheManagement => '地圖快取管理';

  @override
  String get viewAndClearMapCache => '查看和清理地圖快取';

  @override
  String get offlineMapDownload => '離線地圖預下載';

  @override
  String get startOfflineMapDownload => '開始下載離線地圖';

  @override
  String get zoomRange => '縮放範圍';

  @override
  String get pleaseSelectDownloadArea => '請先選擇要下載的區域';

  @override
  String get pleaseSelectDownloadAreaHint => '點擊地圖新增頂點（至少3個點），形成藍色區域後再開始下載。';

  @override
  String get offlineMapCacheAutoEnabled => '已自動開啟離線地圖快取（離線地圖需要快取讀取）';

  @override
  String get offlineMapDownloading => '正在下載離線地圖…';

  @override
  String offlineMapProgress(
      Object completed, Object total, Object skipped, Object failed) {
    return '進度：$completed/$total（跳過 $skipped，失敗 $failed）';
  }

  @override
  String get offlineMapDownloadCompleted => '離線地圖下載完成';

  @override
  String get offlineMapDownloadCancelled => '離線地圖下載已取消';

  @override
  String get offlineMapDownloadFailed => '離線地圖下載失敗';

  @override
  String get offlineMapEstimateTitle => '預估資訊';

  @override
  String offlineMapEstimateTiles(Object tiles) {
    return '瓦片數量（不含圖層）：$tiles';
  }

  @override
  String offlineMapEstimateRequests(Object requests, Object layers) {
    return '總請求數：$requests（圖層數：$layers）';
  }

  @override
  String offlineMapEstimateSize(Object size) {
    return '估算大小：$size';
  }

  @override
  String get offlineMapEstimateUnavailable => '無法估算（請先選擇區域）';

  @override
  String offlineMapTooLarge(Object requests, Object size) {
    return '離線包過大：預計 $requests 個請求，約 $size。請縮小區域或縮放範圍。';
  }

  @override
  String get offlineMapTooLargeHint => '估算結果過大，建議縮小區域或降低縮放範圍。';

  @override
  String get offlineMapSelectArea => '繪製區域';

  @override
  String get offlineMapBrowseMode => '瀏覽地圖';

  @override
  String get offlineMapUndoLastPoint => '撤銷上一個點';

  @override
  String get offlineMapLocateCurrentPosition => '定位到目前位置';

  @override
  String get offlineMapLocationServiceDisabled => '定位服務未啟用';

  @override
  String get offlineMapLocationPermissionDenied => '定位權限被拒絕';

  @override
  String get offlineMapLocationPermissionDeniedForever => '定位權限被永久拒絕，請到系統設定中開啟';

  @override
  String get offlineMapLocationFailed => '定位失敗';

  @override
  String get offlineMapLocationFallbackToDefault =>
      '沒有定位權限（或定位不可用），已定位到預設位置（陽澄湖）';

  @override
  String get offlineMapDownloadedRegions => '已下載區域';

  @override
  String get offlineMapNoDownloadedRegions => '暫無已下載區域（下載完成後會自動保存記錄）';

  @override
  String get offlineMapRegionTime => '時間';

  @override
  String get offlineMapRegionRequests => '請求數';

  @override
  String get offlineMapDeleteRegionRecordHint => '刪除此區域記錄（不刪除瓦片）';

  @override
  String get offlineMapDeleteRegionRecordNote =>
      '提示：刪除只移除記錄，不會清除瓦片。如需清理瓦片請到「地圖快取管理」。';

  @override
  String get offlineMapImportPackage => '匯入離線地圖包';

  @override
  String get offlineMapExportPackage => '匯出地圖包';

  @override
  String get offlineMapImportFromFile => '從檔案匯入';

  @override
  String get offlineMapPackageImporting => '正在匯入離線地圖包…';

  @override
  String get offlineMapPackageExporting => '正在匯出離線地圖包…';

  @override
  String get offlineMapPackageImportCompleted => '離線地圖包匯入完成';

  @override
  String get offlineMapPackageExportCompleted => '離線地圖包匯出完成';

  @override
  String get offlineMapPackageImportFailed => '離線地圖包匯入失敗';

  @override
  String get offlineMapPackageExportFailed => '離線地圖包匯出失敗';

  @override
  String get offlineMapPackageInvalid => '無效的離線地圖包（缺少或損壞 manifest.json）';

  @override
  String get offlineMapPackageNoTiles => '該區域沒有可匯出的離線瓦片';

  @override
  String get offlineMapPackageConfirmImport => '確認匯入';

  @override
  String get offlineMapPackageInfo => '地圖包資訊';

  @override
  String offlineMapPackageSource(String source) {
    return '圖源：$source';
  }

  @override
  String offlineMapPackageZoom(int min, int max) {
    return '縮放：z$min-$max';
  }

  @override
  String offlineMapPackageTiles(int count) {
    return '瓦片數：$count';
  }

  @override
  String offlineMapPackageSize(String size) {
    return '大小：$size';
  }

  @override
  String get offlineMapPackageSkipExisting => '跳過已存在的瓦片';

  @override
  String get offlineMapPackageOverwriteExisting => '覆蓋已存在的瓦片';

  @override
  String get offlineMapPackageTileCountMismatch => '匯入完成，但實際瓦片數與包內記錄不一致';

  @override
  String get offlineMapPackageImportHint =>
      '支援 .agcmap.zip 或 .zip 格式，匯入後可在離線模式下使用';

  @override
  String get offlineMapPackageSelectFile => '選擇地圖包檔案';

  @override
  String get offlineMapPackageSaveFile => '儲存地圖包';

  @override
  String get offlineMapPackageExportContent => '匯出內容';

  @override
  String get offlineMapPackageExportCombined => '預下載 + 快取';

  @override
  String get offlineMapPackageExportCombinedHint =>
      '合併已預下載瓦片和有效瀏覽快取，重複瓦片優先使用預下載。';

  @override
  String get offlineMapPackageExportPrefetch => '僅預下載';

  @override
  String get offlineMapPackageExportPrefetchHint => '只匯出離線地圖下載中預下載的瓦片。';

  @override
  String get offlineMapPackageExportCache => '僅瀏覽快取';

  @override
  String get offlineMapPackageExportCacheHint => '只匯出瀏覽地圖時產生且仍有效的快取瓦片。';

  @override
  String get redownload => '重新下載';

  @override
  String get downloadSettings => '下載設定';

  @override
  String get manageDownloadOptions => '管理下載選項';

  @override
  String get connection => '連線';

  @override
  String get notConnected => '未連線';

  @override
  String get connected => '已連線';

  @override
  String get connectedDevices => '已連接設備';

  @override
  String get noConnectedDevices => '暫無已連接設備';

  @override
  String get personalization => '個人化';

  @override
  String get mapSettings => '地圖設定';

  @override
  String get vectorMap => '向量地圖';

  @override
  String get telemetrySettings => '遙測設定';

  @override
  String get loadTelemetrySettingsFailed => '載入遙測設定失敗';

  @override
  String get relativeToAir => '相對於空氣的速度';

  @override
  String get interfaceSettings => '介面設定';

  @override
  String get interfaceMainPanelLayout => '主面板佈局';

  @override
  String get interfaceMainPanelLayoutHint => '姿態儀與底部狀態列會綁定為一個整體，可在主面板內拖曳調整位置。';

  @override
  String get interfaceBottomAreaSize => '底部區域大小';

  @override
  String get interfaceAttitudeIndicatorStyle => '姿態儀樣式';

  @override
  String get interfaceAttitudeStyleDefault => '預設樣式';

  @override
  String get interfaceAttitudeStyleMp => 'MP 樣式';

  @override
  String get interfaceAttitudeStyleHud => 'HUD 樣式';

  @override
  String get interfaceScreenOrientation => '螢幕方向';

  @override
  String get interfaceScreenOrientationHint => '設定全域方向策略：自動旋轉 / 僅直向 / 僅橫向';

  @override
  String get orientationAutoRotate => '自動旋轉';

  @override
  String get orientationPortraitOnly => '僅直向';

  @override
  String get orientationLandscapeOnly => '僅橫向';

  @override
  String get orientationSwitchedToAutoRotate => '已切換為自動旋轉';

  @override
  String get orientationSwitchedToPortraitOnly => '已切換為僅直向';

  @override
  String get orientationSwitchedToLandscapeOnly => '已切換為僅橫向';

  @override
  String get voiceSettings => '語音播報設定';

  @override
  String get voiceControl => '語音控制';

  @override
  String get voiceControlShortSubtitle => '語音識別指令與狀態；下發飛控指令需已連線。啟用本功能無需先連線飛控。';

  @override
  String get voiceWakePrefixLabel => '喚醒前綴（可選）';

  @override
  String get voiceWakePrefixHint => '例如：飛蛋飛蛋';

  @override
  String get voiceAllowModeSwitch => '允許語音切換飛行模式';

  @override
  String get voiceGuidedRequiresArmed => '指點/高度/環繞需已解鎖';

  @override
  String get voiceAllowArmTakeoffLand => '允許語音確認解鎖/上鎖/起飛/降落';

  @override
  String get voiceAllowArmTakeoffLandHint =>
      '預設關閉。開啟後需說「確認解鎖」「確認起飛」等句式；易誤觸，請在安全環境自負風險。';

  @override
  String get voiceMaxGuidedDistance => '語音引導最大距離（公尺）';

  @override
  String get voiceControlEnabled => '啟用語音控制';

  @override
  String get voiceMicPermissionRequired => '使用語音控制需要麥克風權限，請在系統設定中允許。';

  @override
  String get voiceOpenPermissionSettings => '開啟應用程式設定';

  @override
  String get voiceSpeechRecognitionPermissionRequired =>
      '需要系統「語音識別」權限（與麥克風不同），請在設定中允許 AGC。';

  @override
  String get voiceSpeechUnavailableShort => '本機無法進行語音識別，請檢查系統語音服務或相關元件。';

  @override
  String get voiceRecognizerUnavailableAutoDisabled => '本裝置不支援語音辨識，已自動關閉語音控制。';

  @override
  String get voiceAutoListeningStatus => '自動監聽：可直接說出指令';

  @override
  String get voiceControlPhraseHints =>
      '可說：返航/回家/RTH、暫停或停止任務、恢復航線、環繞/轉圈/繞飛；模式含漂移、剎車、自動調參、無 GPS 引導、固定翼訓練/熱氣流、Q 垂穩/懸停/盤旋等；相對高度增減、「飛到/保持在…公尺」定相對起飛點高度；方位加距離（如正東五十公尺、前方一百公尺）；機頭朝向（如機頭朝北、航向九十度）。可問航向、離家多遠、電量、模式、高度、速度、GPS、解鎖、鏈路與狀態摘要。「確認解鎖/上鎖/起飛/降落」僅在上項開關開啟後有效。喚醒前綴用法同上。';

  @override
  String get voiceVoiceControlDisabledHint => '請先開啟「啟用語音控制」以開始監聽。';

  @override
  String get voiceVoiceControlRecognitionStillBackground =>
      '已關閉語音執行，識別仍可能在背景繼續。';

  @override
  String get voiceSettingsMenuSubtitle => '飛行狀態與告警等的語音播報（TTS），不是對著麥克風下發聲控指令。';

  @override
  String get voiceControlMenuSubtitle => '麥克風語音辨識飛控指令與問答；與上一項「語音播報設定」裡的播報不同。';

  @override
  String voiceWakePrefixMismatch(String prefix) {
    return '需先以喚醒前綴「$prefix」開頭（可在語音控制中修改）。';
  }

  @override
  String get voiceWakeListeningHint => '已喚醒，請說出指令';

  @override
  String get voiceSttPreferOnDevice => '優先裝置端語音辨識';

  @override
  String get voiceSttPreferOnDeviceHint => '弱網時可嘗試；本機不支援時會退回線上辨識。';

  @override
  String get voiceSttDictationMode => '聽寫模式（長句）';

  @override
  String get voiceSttDictationModeHint => '適合較長口令；若辨識變差可關閉改回搜尋模式。';

  @override
  String get voiceUnknownCommandSnack => '未辨識的語音指令';

  @override
  String get voiceQueryBatteryLabel => '電量';

  @override
  String get voiceQueryFlightModeLabel => '飛行模式';

  @override
  String get voiceQueryAltitudeLabel => '高度';

  @override
  String get voiceQuerySpeedLabel => '速度';

  @override
  String get voiceQueryGpsLabel => 'GPS';

  @override
  String get voiceQueryArmedLabel => '解鎖狀態';

  @override
  String get voiceQueryLinkLabel => '鏈路';

  @override
  String get voiceQuerySummaryLabel => '狀態摘要';

  @override
  String get voiceQueryOrbitLabel => '環繞';

  @override
  String get voiceQueryPauseMissionLabel => '暫停任務';

  @override
  String get voiceQueryResumeMissionLabel => '繼續任務';

  @override
  String get voiceQueryHomeRefreshLabel => '刷新返航點';

  @override
  String get voiceQueryHeadingLabel => '航向';

  @override
  String get voiceQueryDistanceHomeLabel => '離家距離';

  @override
  String get voiceParsedAbsoluteAlt => '相對起飛點高度';

  @override
  String get voiceParsedYawHeading => '機頭朝向';

  @override
  String get voiceParsedArm => '確認解鎖';

  @override
  String get voiceParsedDisarm => '確認上鎖';

  @override
  String get voiceParsedTakeoff => '確認起飛';

  @override
  String get voiceParsedLand => '確認降落';

  @override
  String get voiceDirNorthShort => '北';

  @override
  String get voiceDirEastShort => '東';

  @override
  String get voiceDirSouthShort => '南';

  @override
  String get voiceDirWestShort => '西';

  @override
  String get logFile => '日誌檔案';

  @override
  String get notCreated => '未建立';

  @override
  String get mainMenu => '主選單';

  @override
  String get missionPlanning => '任務規劃';

  @override
  String get flightData => '飛行資料';

  @override
  String get moreData => '更多資料';

  @override
  String get moreDataSpeedMotion => '速度與運動';

  @override
  String get moreDataAttitude => '姿態';

  @override
  String get moreDataBatteryPower => '電池與電源';

  @override
  String get moreDataLinkRc => '鏈路/遙控';

  @override
  String get moreDataSystemInfo => '系統資訊';

  @override
  String get moreDataMissionNav => '任務/導航';

  @override
  String get moreDataSensors => '感測器';

  @override
  String get moreDataCourseOverGround => '對地航向';

  @override
  String get moreDataLocalX => '本地X (NED)';

  @override
  String get moreDataLocalY => '本地Y (NED)';

  @override
  String get moreDataLocalZ => '本地Z (NED)';

  @override
  String get moreDataVerticalAccuracy => '垂直精度';

  @override
  String get moreDataGps2Fix => 'GPS2定位';

  @override
  String get moreDataGps2Satellites => 'GPS2衛星';

  @override
  String get moreDataRtkGps1 => 'RTK GPS1';

  @override
  String get moreDataRtkGps2 => 'RTK GPS2';

  @override
  String get moreDataRtkSatellites => 'RTK衛星';

  @override
  String get moreDataRtkHealth => 'RTK健康';

  @override
  String get moreDataRtkAccuracy => 'RTK精度';

  @override
  String get moreDataAirSpeed => '空速';

  @override
  String get moreDataVx => 'Vx';

  @override
  String get moreDataVy => 'Vy';

  @override
  String get moreDataVz => 'Vz';

  @override
  String get moreDataLocalVx => '本地Vx';

  @override
  String get moreDataLocalVy => '本地Vy';

  @override
  String get moreDataLocalVz => '本地Vz';

  @override
  String get moreDataRollSpeed => '橫滾角速度';

  @override
  String get moreDataPitchSpeed => '俯仰角速度';

  @override
  String get moreDataYawSpeed => '偏航角速度';

  @override
  String get moreDataCurrent => '電流';

  @override
  String get moreDataBatteryRemaining => '剩餘電量';

  @override
  String get moreDataCpuLoad => 'CPU負載';

  @override
  String get moreDataVcc => 'Vcc電壓';

  @override
  String get moreDataServoVoltage => '舵機電壓';

  @override
  String get moreDataLinkQualityGcs => 'GCS鏈路品質';

  @override
  String get moreDataRcChannels => 'RC通道數';

  @override
  String get moreDataCrsfUplinkRssi => '上行RSSI';

  @override
  String get moreDataCrsfDownlinkRssi => '下行RSSI';

  @override
  String get moreDataCrsfUplinkSnr => '上行SNR';

  @override
  String get moreDataCrsfDownlinkSnr => '下行SNR';

  @override
  String get moreDataCrsfRfMode => 'RF模式';

  @override
  String get moreDataCrsfTxPower => '發射功率';

  @override
  String get moreDataPrearm => '預檢';

  @override
  String get moreDataPrearmOk => '通過';

  @override
  String get moreDataPrearmFail => '未通過';

  @override
  String get moreDataCustomMode => '自訂模式';

  @override
  String get moreDataSystemId => '系統ID';

  @override
  String get moreDataComponentId => '組件ID';

  @override
  String get moreDataMavType => '機型類型';

  @override
  String get moreDataAutopilot => '自動駕駛儀';

  @override
  String get moreDataFcModel => '飛控型號';

  @override
  String get moreDataBootTime => '啟動時長';

  @override
  String get moreDataLastUpdate => '最後更新';

  @override
  String get moreDataMissionCount => '任務總數';

  @override
  String get moreDataMissionCurrent => '當前序號';

  @override
  String get moreDataNavWpDist => '航點距離';

  @override
  String get moreDataNavAltError => '高度誤差';

  @override
  String get moreDataNavAspdError => '空速誤差';

  @override
  String get moreDataNavXtrackError => '橫向誤差';

  @override
  String get moreDataNavBearing => '導航方位';

  @override
  String get moreDataImuAccel => '加速度';

  @override
  String get moreDataImuGyro => '陀螺儀';

  @override
  String get moreDataImuMag => '磁力計';

  @override
  String get moreDataDistanceSensor => '測距';

  @override
  String get moreDataDistanceSensorType => '測距類型';

  @override
  String get moreDataNotAvailable => '--';

  @override
  String moreDataSecondsAgo(int seconds) {
    return '$seconds秒前';
  }

  @override
  String moreDataMinutesAgo(int minutes) {
    return '$minutes分鐘前';
  }

  @override
  String moreDataBootDuration(int hours, int minutes, int seconds) {
    return '$hours時$minutes分$seconds秒';
  }

  @override
  String get locate => '定位';

  @override
  String get useManualCoordinates => '使用手動座標';

  @override
  String get noValidCoordinates => '暫無有效座標資料';

  @override
  String get invalidCoordinates => '座標無效';

  @override
  String get openMapFailed => '打開地圖失敗';

  @override
  String get waypointList => '航點清單';

  @override
  String get flightControllerManual => '飞控说明书';

  @override
  String get viewDetailedDocumentation => '查看詳細文檔';

  @override
  String get videoSettings => '影片設定';

  @override
  String get simplifiedChinese => '簡體中文';

  @override
  String get english => '英文';

  @override
  String get traditionalChinese => '繁體中文';

  @override
  String get selectLanguage => '選擇語言';

  @override
  String get currentLanguage => '目前語言';

  @override
  String get cancel => '取消';

  @override
  String get confirm => '確認';

  @override
  String get friendlyReminderTitle => '溫馨提示';

  @override
  String get flightComplianceReminderMessage =>
      '請遵守飛行相關法規，合法合規開展飛行活動；飛行前務必向 UOM 及相關部門完成報備，嚴禁超高飛行，切實保障自身及他人人身安全。\n\n安全責任聲明：\n1. 本 App 是飛行輔助工具，不能替代飛手的判斷與操作，飛行的全部安全責任由飛手承擔。\n2. 起飛前請確認飛行器狀態、電量、槳葉、GPS 與返航點設定正常，並確認所在空域允許飛行。\n3. 參數寫入、韌體升級、編隊自動飛行與舵機投放存在風險，可能導致飛行器失控或墜毀，請在空曠安全環境下謹慎操作。\n4. 請勿在人群上方、機場淨空區、禁飛區或視距外飛行。\n\n點擊「確認」表示您已理解並接受上述風險。';

  @override
  String get flightComplianceConfirm => '確認';

  @override
  String get ok => '確定';

  @override
  String get save => '儲存';

  @override
  String get load => '載入';

  @override
  String get reset => '重設';

  @override
  String get enable => '啟用';

  @override
  String get enabled => '已啟用';

  @override
  String get disable => '停用';

  @override
  String get disabled => '停用';

  @override
  String get aiLocked => '未解鎖';

  @override
  String get normal => '正常';

  @override
  String get reversed => '反向';

  @override
  String get connect => '連線';

  @override
  String get disconnect => '斷開';

  @override
  String get add => '新增';

  @override
  String get edit => '編輯';

  @override
  String get delete => '刪除';

  @override
  String get clear => '清除';

  @override
  String get upload => '上傳';

  @override
  String get download => '下載';

  @override
  String get calibration => '校準';

  @override
  String get parameters => '參數';

  @override
  String get mode => '模式';

  @override
  String get firmware => '韌體';

  @override
  String get update => '更新';

  @override
  String get firmwareUpdate => '韌體升級';

  @override
  String get flightMode => '飛行模式';

  @override
  String get flightStatus => '飛行狀態';

  @override
  String get armedStatus => '解鎖/鎖定狀態';

  @override
  String get flightModeSettings => '飛行模式設定';

  @override
  String get waypoint => '航點';

  @override
  String get takeoff => '起飛';

  @override
  String get land => '降落';

  @override
  String get returnToLaunch => '返航';

  @override
  String get loiter => '盤旋';

  @override
  String get infiniteLoiter => '無限盤旋';

  @override
  String get unknown => '未知';

  @override
  String get complete => '完成';

  @override
  String get draw => '繪製';

  @override
  String get area => '區域';

  @override
  String get uploading => '上傳中...';

  @override
  String get downloading => '下載';

  @override
  String get home => 'HOME';

  @override
  String get altitude => '海拔高度';

  @override
  String get coordinates => '座標';

  @override
  String get finish => '完成';

  @override
  String get setAndReboot => '設定並重啟';

  @override
  String get confirmSetting => '確認設定';

  @override
  String get retry => '重試';

  @override
  String get appInitializationFailed => '應用初始化失敗';

  @override
  String get errorMessage => '錯誤訊息';

  @override
  String get enableVoiceBroadcast => '啟動語音播報';

  @override
  String get alarmSettings => '報警設置';

  @override
  String get broadcastSettings => '播報設定';

  @override
  String get speedAlarm => '速度警報';

  @override
  String get voltageAlarm => '電壓警報';

  @override
  String get altitudeAlarm => '高度警報';

  @override
  String get flightModeBroadcast => '飛行模式播報';

  @override
  String get unlockStatusBroadcast => '解鎖狀態播報';

  @override
  String get testVoiceBroadcast => '測試語音播報';

  @override
  String get telemetryBroadcastInterval => '遙測播報間隔';

  @override
  String get telemetryBroadcastIntervalDescription => '設定遙測狀態播報的時間間隔（秒）';

  @override
  String get kmh => 'km/h';

  @override
  String get voltage => '電壓';

  @override
  String get selectFlightMode => '選擇飛行模式';

  @override
  String get refreshParameters => '重新整理參數';

  @override
  String get dtuFcAllParamsHint =>
      '4G 數傳：建議在各設定子頁檢視/修改參數；僅在必要時使用下方「重新整理參數」進行全量下載。';

  @override
  String get noParametersAvailableClickRefresh => '暫無參數資料\n請點選「重新整理參數」按鈕載入';

  @override
  String get importParameters => '匯入參數';

  @override
  String get exportParameters => '匯出參數';

  @override
  String get uploadParamConfig => '分享配置';

  @override
  String get downloadParamConfig => '下載網路配置';

  @override
  String get paramConfigUploader => '上傳者';

  @override
  String get paramConfigAircraftModel => '機型/機架';

  @override
  String get paramConfigCategory => '分類';

  @override
  String get paramConfigWingspan => '翼展';

  @override
  String get paramConfigSize => '尺寸大小';

  @override
  String get paramConfigDescription => '說明';

  @override
  String get paramConfigSelectImage => '選擇預覽圖';

  @override
  String get paramConfigFromGallery => '從相簿選擇';

  @override
  String get paramConfigTakePhoto => '相機拍照';

  @override
  String get paramConfigUploadSuccess => '配置上傳成功';

  @override
  String get paramConfigUploadFailed => '配置上傳失敗';

  @override
  String get paramConfigUploadRateLimited => '上傳過於頻繁，請稍後再試（60 秒內最多 3 次）';

  @override
  String get paramConfigDownloadSuccess => '配置下載成功，已匯入參數';

  @override
  String get paramConfigDownloadFailed => '配置下載失敗';

  @override
  String get paramConfigLoginFailed => '登入失敗，請檢查網路';

  @override
  String get paramConfigNoParams => '請先連線並載入參數';

  @override
  String get paramConfigUnknownVehicle => '無法識別機型，暫不支援上傳';

  @override
  String get paramConfigNoConfigs => '該分類下暫無配置';

  @override
  String get paramConfigDetail => '配置詳情';

  @override
  String get paramConfigLoadingParams => '正在載入參數…';

  @override
  String get paramConfigConfirmImport => '確認匯入';

  @override
  String get paramConfigFrameSubtype => '機架子類';

  @override
  String get paramConfigUploadTime => '上傳時間';

  @override
  String get paramConfigFlightControllerModel => '飛控型號';

  @override
  String get paramConfigUnknownFcModel => '未知飛控型號';

  @override
  String get paramConfigParamCount => '參數';

  @override
  String get paramConfigParamCategory => '參數分類';

  @override
  String get paramConfigAllParams => '全部參數';

  @override
  String get paramConfigViewAllParams => '≡ 查看所有參數 →';

  @override
  String get paramConfigVersion => '版本';

  @override
  String get paramConfigValidationFillAll => '請填寫上傳者、翼展與說明';

  @override
  String get paramConfigValidationFillAllRover => '請填寫上傳者、尺寸大小與說明';

  @override
  String get paramConfigValidationDescMin => '說明至少需要20個字';

  @override
  String get paramConfigValidationImageRequired => '上傳配置必須選擇預覽圖';

  @override
  String get paramConfigRequireConnection => '請先建立連線';

  @override
  String get paramConfigRequireMavlink => '分享配置需要 MAVLink 固件';

  @override
  String get paramConfigImportingProgress => '正在匯入參數…';

  @override
  String get paramConfigImportDoneRestart => '匯入完成，請重啟飛控使參數生效';

  @override
  String get paramConfigVtolMismatchMessage =>
      '當前機架與所選配置類型不一致（垂起/非垂起），參數可能不兼容，是否仍要匯入？';

  @override
  String get paramApplyHardwareWiringHint =>
      '請確認實機硬體配置與接線（電調協議、電機/舵機通道等）與即將寫入的參數一致，再繼續。';

  @override
  String get paramConfigImportAnyway => '仍要匯入';

  @override
  String get paramConfigDownloadsSuffix => '次下載';

  @override
  String get qEnableSwitchLabel => '垂起 (Q_ENABLE)';

  @override
  String get qEnableRestartPrompt => '垂起開關已設置，需重啟飛控後生效。是否現在重啟？';

  @override
  String get rebootFlightController => '重啟飛控';

  @override
  String get startCalibration => '開始校準';

  @override
  String get continueCalibration => '繼續校準';

  @override
  String get saveCalibration => '儲存校準';

  @override
  String get cancelCalibration => '取消校準';

  @override
  String get startTest => '開始測試';

  @override
  String get continueUpload => '繼續上傳';

  @override
  String get startFirmwareFlash => '開始刷寫';

  @override
  String get calculateAndSet => '計算並設置';

  @override
  String get applyParameters => '套用參數';

  @override
  String get confirmAndSetRootParameter => '確認並設定根參數';

  @override
  String get rebootLater => '稍後重啟';

  @override
  String get rebootNow => '立即重啟';

  @override
  String get stillSave => '仍要儲存';

  @override
  String get confirmCancel => '確定取消';

  @override
  String get close => '關閉';

  @override
  String get preset => '預設';

  @override
  String get clearAll => '清除全部';

  @override
  String get write => '寫入';

  @override
  String get local => '本機';

  @override
  String get network => '網路';

  @override
  String get reinitializeUsbNetworkCard => '重新初始化 USB 網卡';

  @override
  String get trackLineColor => '軌跡線顏色';

  @override
  String get trackLineWidth => '軌跡線寬度';

  @override
  String get thick => '粗';

  @override
  String get medium => '中';

  @override
  String get thin => '細';

  @override
  String get aircraftIcon => '飛機圖標';

  @override
  String get virtualJoystick => '虛擬搖桿';

  @override
  String get elrsTransmitterSettings => 'ELRS 高頻頭';

  @override
  String get elrsAndroidOnlyMessage => 'ELRS USB 高頻頭當前僅支持 Android。';

  @override
  String get elrsTransmitterSettingsSubtitle => 'USB 連接，CRSF 參數與鏈路';

  @override
  String get elrsUsbDevices => 'USB 設備';

  @override
  String get elrsRefreshDeviceList => '重新整理列表';

  @override
  String get elrsConnect => '連接';

  @override
  String get elrsDisconnect => '斷開';

  @override
  String get elrsNoUsbDevices => '無 USB 設備';

  @override
  String get elrsFieldDeviceName => '設備名';

  @override
  String get elrsFieldSerial => '序列埠號';

  @override
  String get elrsFieldHwVer => '硬體版本';

  @override
  String get elrsFieldFwVer => '韌體版本';

  @override
  String get elrsFieldFieldCount => '欄位數量';

  @override
  String get elrsFieldParamVer => '參數版本';

  @override
  String get elrsLinkPower => 'Power↑';

  @override
  String get elrsLinkRate => 'Rate';

  @override
  String get elrsLinkLqUp => 'LQ↑';

  @override
  String get elrsLinkLqDown => 'LQ↓';

  @override
  String get elrsAuthorized => '已授權連接硬體';

  @override
  String get rcInputMode => '遙控輸出';

  @override
  String get rcInputModeMavlink => '飛控 (MAVLink)';

  @override
  String get rcInputModeElrs => '高頻頭 (CRSF USB)';

  @override
  String get rcInputModeHint => '同屏只啟用一種虛擬遙控層。高頻頭模式需 Android USB 接模塊。';

  @override
  String get elrsTransmitterControl => 'ELRS 遙控層';

  @override
  String get elrsTransmitterControlEnable => '顯示 ELRS 遙控層';

  @override
  String get elrsNavConnect => 'USB 連接';

  @override
  String get elrsNavMainOutput => '主介面與輸出';

  @override
  String get elrsNavModel => '模型與通道';

  @override
  String get elrsNavModule => '模塊參數';

  @override
  String get elrsModelSettingsTitle => '模型設定';

  @override
  String get elrsChannelInputTitle => '通道輸入';

  @override
  String get elrsChannelMixTitle => '通道混合';

  @override
  String get elrsChannelOutputTitle => '通道輸出';

  @override
  String get elrsStickTrimTitle => '搖桿微調';

  @override
  String get elrsOverlayAuxChannelsTitle => '輔助通道 CH5–9';

  @override
  String get elrsJoystickType => '虛擬搖桿類型';

  @override
  String get elrsJoystickPro => '專業';

  @override
  String get elrsJoystickSimple => '簡單';

  @override
  String get elrsVoltageTelemetry => '回傳電壓';

  @override
  String get elrsCellCount => '電芯數 (S)';

  @override
  String get elrsVoltCalibration => '校準 (V)';

  @override
  String get elrsChannel => '通道';

  @override
  String get elrsMinMax => '極值 (µs)';

  @override
  String get elrsDirection => '方向';

  @override
  String get elrsForward => '正向';

  @override
  String get elrsReverse => '反向';

  @override
  String get elrsInputSource => '輸入源';

  @override
  String get elrsRatio => '比例';

  @override
  String get elrsExpo => '指數';

  @override
  String get elrsDeadzone => '死區';

  @override
  String get elrsAddMix => '+ 新增混合';

  @override
  String get elrsReset => '重置';

  @override
  String get elrsTrimThrottle => '油門';

  @override
  String get elrsTrimYaw => '偏航';

  @override
  String get elrsTrimPitch => '俯仰';

  @override
  String get elrsTrimRoll => '橫滾';

  @override
  String get elrsModuleReadField => '讀取 CRSF 參數欄位';

  @override
  String get elrsModuleFieldIndex => '欄位索引';

  @override
  String get elrsModuleRead => '讀取';

  @override
  String get elrsModuleRawJson => '原始 JSON';

  @override
  String get elrsModuleAutoScan => '正在從高頻頭讀取模塊參數…';

  @override
  String get elrsModuleRescan => '重新讀取';

  @override
  String get elrsModuleNeedUsb => '請先連接高頻頭 USB';

  @override
  String get elrsModuleNoFieldCount =>
      '尚未收到模塊參數欄位數量（設備資訊幀）。請先點「重新掃描」，或重新插拔 USB；連接後應用會自動請求一次參數目錄。';

  @override
  String get elrsModuleNoRows => '未獲取到可顯示的參數項';

  @override
  String get elrsModuleFolder => '資料夾';

  @override
  String get elrsModuleChunksIncomplete => '分片未完，僅顯示摘要';

  @override
  String elrsModuleShownOfTotal(int shown, int total) {
    return '已展示 $shown / $total 個欄位（其餘多為隱藏項或讀取超時）';
  }

  @override
  String get virtualJoystickDescription => '無遙控器時，透過 MAVLink 在主介面顯示虛擬搖桿控制飛機。';

  @override
  String get virtualJoystickHandMode => '搖桿手型';

  @override
  String get americanHand => '美國手（Mode 2）';

  @override
  String get japaneseHand => '日本手（Mode 1）';

  @override
  String get virtualJoystickThrottleCenter => '油門搖桿自動回中';

  @override
  String get virtualJoystickRequiresMavlink => '虛擬搖桿僅在 MAVLink 連線時可用。';

  @override
  String get virtualJoystickSettings => '配置虛擬搖桿手型和油門回中行為';

  @override
  String get virtualJoystickThrottleCenterHint =>
      '開啟後油門搖桿會自動回到中心位置，關閉後油門搖桿會保持在當前位置';

  @override
  String get virtualJoystickDirectControl => '無接收機直接控制';

  @override
  String get virtualJoystickDirectControlHint =>
      '開啟後持續發送 RC 通道覆蓋（RC_CHANNELS_OVERRIDE），適用於多旋翼、固定翼、車、船等所有機型，可純虛擬搖桿控制，無需實體接收機；與 Mission Planner 搖桿一致。若仍無效請檢查飛控 RC_OPTIONS 等參數。同時連接遙控器時虛擬搖桿會覆蓋實體遙控。';

  @override
  String get currentColor => '當前顏色';

  @override
  String get clickToChange => '點擊更改';

  @override
  String get selectColor => '選擇顏色';

  @override
  String get positionInformation => '位置資訊';

  @override
  String get longitude => '經度';

  @override
  String get latitude => '緯度';

  @override
  String get longitudeCopiedToClipboard => '經度已複製到剪貼板';

  @override
  String get latitudeCopiedToClipboard => '緯度已複製到剪貼板';

  @override
  String get relativeAltitude => '相對高度';

  @override
  String get fixType => '定位類型';

  @override
  String get satelliteCount => '衛星數量';

  @override
  String get horizontalAccuracy => '水平精度';

  @override
  String get altitudeSettings => '高度設定';

  @override
  String get relativeAltitudeDescription => '相對於起飛點的高度';

  @override
  String get absoluteAltitude => '絕對高度';

  @override
  String get absoluteAltitudeDescription => '相對於海平面的高度';

  @override
  String get relativeAltitudeM => '相對高度 (m)';

  @override
  String get absoluteAltitudeM => '海拔高度 (m)';

  @override
  String get missionAltitudeConfirmHint => '以下為相對 HOME 的高度，非海平面海拔。';

  @override
  String get terrainAltitudeM => '地形高度 (m)';

  @override
  String get missionAltModeTitle => '高度模式';

  @override
  String get missionAltModeRelative => '相對 HOME';

  @override
  String get missionAltModeAbsolute => '絕對海拔';

  @override
  String get missionAltModeTerrain => '相對地形';

  @override
  String get missionDefaultAltTitle => '預設高度 (m)';

  @override
  String get missionVerifyHeight => '驗證高度';

  @override
  String get guidedAltRelativeHomeM => '相對 HOME 高度 (m)';

  @override
  String get guidedAltFrameTitle => '高度參考';

  @override
  String get guidedAltFrameAbsolute => '絕對海拔';

  @override
  String get guidedAltFrameRelative => '相對 HOME';

  @override
  String get guidedAltFrameTerrain => '相對地形';

  @override
  String get guidedCopterRelativeOnlyHint => '多旋翼實際按相對 HOME 高度飛行。';

  @override
  String get missionHomePlanningHint =>
      '規劃 HOME（海拔）與機載 RTL HOME 不同；上傳後可同步 DO_SET_HOME。';

  @override
  String get speedSettings => '速度設定';

  @override
  String get groundSpeed => '地速';

  @override
  String get groundSpeedDescription => '相對於地面的速度';

  @override
  String get airspeed => '空速';

  @override
  String get welcomeToApp =>
      '歡迎使用 AGC GCS 應用。本隱私政策旨在幫助您了解我們如何收集、使用和保護您的個人資訊。請仔細閱讀以下內容:';

  @override
  String get weCollectInformation => '我們收集以下必要資訊以提供無人機控制和監控服務:';

  @override
  String get locationInformation => '位置資訊';

  @override
  String get weUseInformation => '我們使用收集的資訊用於:';

  @override
  String get weProtectInformation => '我們採取嚴格的安全措施保護您的個人資訊,不會向第三方洩露您的資料。';

  @override
  String get yourRights => '您有權訪問、修改或刪除您的個人資訊。如需幫助,請聯繫我們。';

  @override
  String get policyUpdates => '我們可能會不定期更新本隱私政策。更新後的政策將在應用內公佈。';

  @override
  String get disagree => '不同意';

  @override
  String get agreeAndContinue => '同意並繼續';

  @override
  String get userCenter => '用戶中心';

  @override
  String get username => '用戶名';

  @override
  String get editProfile => '編輯資料';

  @override
  String get history => '歷史記錄';

  @override
  String get myFavorites => '我的收藏';

  @override
  String get downloadManagement => '下載管理';

  @override
  String get helpCenter => '幫助中心';

  @override
  String get aboutUs => '關於我們';

  @override
  String get logout => '退出登錄';

  @override
  String get parameterValidation => '參數驗證';

  @override
  String get error => '錯誤';

  @override
  String get warning => '警告';

  @override
  String get information => '資訊';

  @override
  String get info => '信息';

  @override
  String get allParametersValidated => '所有參數驗證通過！';

  @override
  String get optimizationSuggestions => '優化建議';

  @override
  String get downloadDemData => '下載DEM資料';

  @override
  String get region => '區域';

  @override
  String get estimatedSize => '估算大小';

  @override
  String get confirmDownloadDemData => '確定要下載該區域的DEM資料嗎？';

  @override
  String get requestingServer => '正在請求伺服器...';

  @override
  String downloadingProgress(String progress) {
    return '下載中: $progress%';
  }

  @override
  String get downloadFailed => '下載失敗';

  @override
  String get logTimeUnknown => '時間未知';

  @override
  String get areaAlreadyDownloaded => '該區域已下載';

  @override
  String get loadKnowledgeBaseFailed => '載入知識庫失敗';

  @override
  String get pleaseEnterUrl => '請輸入URL';

  @override
  String get loadingContentFromUrl => '正在從URL載入內容...';

  @override
  String get successfullyAddedFromUrl => '已成功從URL添加知識庫條目';

  @override
  String get loadFromUrlFailed => '從URL載入失敗';

  @override
  String get pleaseEnterWebsiteUrl => '請輸入網站URL';

  @override
  String get confirmBatchImport => '確認批量導入';

  @override
  String get batchImportDescription => '批量導入網站內容可能需要較長時間（幾分鐘到幾十分鐘），並且會消耗網路流量。';

  @override
  String get suggestions => '建議：';

  @override
  String get continueText => '是否繼續？';

  @override
  String get clearExpiredCache => '已清理過期快取';

  @override
  String get clearExpiredCacheFailed => '清理過期快取失敗';

  @override
  String get clearFailed => '清理失敗';

  @override
  String get clearAllCache => '清理所有快取';

  @override
  String get confirmClearAllCache => '確定要清理所有地圖快取嗎？此操作不可恢復。';

  @override
  String get allCacheCleared => '已清理所有快取';

  @override
  String get clearAllCacheFailed => '清理所有快取失敗';

  @override
  String get sequenceNumber => '序號';

  @override
  String get altitudeM => '高度(m)';

  @override
  String get command => '命令';

  @override
  String get noWaypointData => '暫無航點資料';

  @override
  String get openFolder => '開啟資料夾';

  @override
  String get confirmClear => '確認清除';

  @override
  String get confirmClearAllWaypoints => '確定要清除所有航點嗎？';

  @override
  String get confirmImport => '確認匯入';

  @override
  String get confirmReboot => '確認重啟';

  @override
  String get calibrationIncomplete => '校準未完成';

  @override
  String get confirmSave => '確認儲存';

  @override
  String get confirmCancelCalibration => '確定要取消遙控校準嗎？所有未儲存的校準資料將遺失。';

  @override
  String get startRcCalibration => '開始遙控校準';

  @override
  String get cannotCalibrate => '無法校準';

  @override
  String get fcUnlockedCalibrateWarning =>
      '飛控已解鎖，請先鎖定飛控後再進行校準。\n校準需要在未解鎖狀態下進行。';

  @override
  String get fcNotConnectedCalibrateWarning => '未連線到飛控，請先連線後再進行校準。';

  @override
  String importComplete(int count) {
    return '匯入完成：$count 條';
  }

  @override
  String get cannotGetParameterConfig => '無法取得參數設定';

  @override
  String get detectedQuadplaneMode => '偵測到垂起模式';

  @override
  String get confirmSetSingleEngineTailParameters => '確認設定單發平尾參數';

  @override
  String get confirmSetSingleEngineVTailParameters => '確認設定單發V尾參數';

  @override
  String get confirmSetSingleEngineFlyingWingParameters => '確認設定單發飛翼參數';

  @override
  String get confirmSetDualEngineTailParameters => '確認設定雙發平尾參數';

  @override
  String get confirmSetDualEngineVTailParameters => '確認設定雙發V尾參數';

  @override
  String get confirmSetY3QuadplaneTailParameters => '確認設定Y3垂起(平尾)參數';

  @override
  String get confirmSetY3QuadplaneVTailParameters => '確認設定Y3垂起(V尾)參數';

  @override
  String get confirmSet4Plus1QuadplaneParameters => '確認設定4+1垂起（平尾）參數';

  @override
  String get confirmSet4Plus2TiltParameters => '確認設定4+2傾轉參數';

  @override
  String get confirmSetTwoAxisTiltParameters => '確認設定兩軸傾轉參數';

  @override
  String get newVersionFound => '發現新版本';

  @override
  String get updateContent => '更新內容';

  @override
  String get updateLater => '稍後更新';

  @override
  String get updateNow => '立即更新';

  @override
  String get noUpdateNotes => '暫無更新說明';

  @override
  String get searchParameterName => '搜尋參數名稱...';

  @override
  String get requestingParameterList => '正在請求參數清單...';

  @override
  String get refreshingParameters => '正在重新整理參數...';

  @override
  String get pidNamedRefreshSubtitle => '正在從飛控依名稱請求參數，項目較多時可能需要數十秒，請稍候';

  @override
  String pidNamedRefreshProgress(int received, int total) {
    return '已收到 $received / $total';
  }

  @override
  String get parameterName => '參數名稱';

  @override
  String get parameterValue => '參數值';

  @override
  String get parameterDescription => '參數說明';

  @override
  String get parameterNoLocalDocumentation =>
      '本地參數庫未收錄此參數說明（常見於新韌體新增參數）。請至 ArduPilot 官方文件或對應機型的參數清單查詢。';

  @override
  String get fixedWingPidSettings => '固定翼PID設定';

  @override
  String get basicTuning => '基本調參';

  @override
  String get debugSettingsDescription => '除錯設定,用於調整飛機的飛行特性。';

  @override
  String get frameSettings => '機架設定';

  @override
  String get videoTransmissionSettings => '圖傳設定';

  @override
  String get receiverSettings => '接收機設定';

  @override
  String get gpsSettings => 'GPS設定';

  @override
  String get gpsModeLabel => 'GPS 模式';

  @override
  String get gpsModeSerial => '串口 GPS';

  @override
  String get gpsModeCan => 'CAN GPS';

  @override
  String get gpsSerialPort => 'GPS 端口';

  @override
  String get gpsCanBus => 'CAN 總線';

  @override
  String get gpsCanBus1 => 'CAN1';

  @override
  String get gpsCanBus2 => 'CAN2';

  @override
  String get confirmSetGpsParameters => '確認設定 GPS 參數';

  @override
  String gpsConfirmSerial(int port) {
    return '模式: 串口 GPS, 端口$port';
  }

  @override
  String gpsConfirmCan(String canBus) {
    return '模式: CAN GPS, $canBus';
  }

  @override
  String gpsParametersSetSerial(int port, String rebootHint) {
    return 'GPS 參數已設定: 串口 GPS, 端口$port\n$rebootHint';
  }

  @override
  String gpsParametersSetCan(String canBus, String rebootHint) {
    return 'GPS 參數已設定: CAN GPS, $canBus\n$rebootHint';
  }

  @override
  String get gpsRebootHint => '請斷電重啟飛控以使 GPS/CAN 配置生效';

  @override
  String get notConnectedCannotSetGpsParameters => '未連接到飛控，無法設定 GPS 參數';

  @override
  String gpsPortConflictWarning(int port, int protocol) {
    return '警告: 端口$port當前協議為$protocol，應用後將覆蓋現有配置';
  }

  @override
  String gpsClearSerialGpsPortsHint(String ports) {
    return '將清除以下串口 GPS 配置: $ports';
  }

  @override
  String get gpsRevertCanGpsModeHint =>
      '將退出 CAN GPS 模式（GPS 改回串口 AUTO）；CAN 總線參數保持不變，電調等設備不受影響';

  @override
  String get launchSettings => '固定翼設定';

  @override
  String get quadplaneSettings => '垂起設定';

  @override
  String get copterSettings => '多軸設置';

  @override
  String port(int port) {
    return '端口';
  }

  @override
  String get none => '無';

  @override
  String get channel => '頻道';

  @override
  String get navigationControl => '導航控制（L1導航參數）';

  @override
  String get angleLimits => '角度限制';

  @override
  String get servoControl => '舵機控制（舵機到控制面映射）';

  @override
  String get needEnableQuadplaneMode => '需要啟用垂起模式';

  @override
  String get needDisableQuadplaneMode => '需要停用垂起模式';

  @override
  String get launchAndRtlParameters => '拋飛和返航參數';

  @override
  String get wingspanSelection => '翼展選擇';

  @override
  String get servoChannelConfiguration => '舵機通道設定';

  @override
  String parameterSetSuccessfully(String paramName, String paramValue) {
    return '參數 $paramName 設定成功: $paramValue';
  }

  @override
  String parameterSetCommandSent(
      String paramName, String paramValue, String currentValue) {
    return '參數 $paramName 設定命令已發送\n期望: $paramValue, 目前: $currentValue\n請檢查飛控是否支援此參數';
  }

  @override
  String parameterSetFailed(String paramName) {
    return '參數 $paramName 設定失敗\n請檢查連線狀態';
  }

  @override
  String batchParametersSaveSuccess(int count) {
    return '已儲存 $count 項參數';
  }

  @override
  String parameterSetException(String error) {
    return '參數設定異常: $error';
  }

  @override
  String parameterExportedTo(String filename) {
    return '參數已匯出到: $filename';
  }

  @override
  String get confirmRebootFc => '確定要重啟飛控嗎？\n';

  @override
  String parameterImportComplete(int successCount, int errorCount) {
    return '參數匯入完成: 成功 $successCount 個, 失敗 $errorCount 個\n\n';
  }

  @override
  String get saveParameterFile => '儲存參數檔案';

  @override
  String get parameterCategoryCanSettings => 'CAN 設定';

  @override
  String get parameterCategoryGpsSettings => 'GPS 設定';

  @override
  String get parameterCategoryImuSettings => 'IMU 設定';

  @override
  String get parameterCategorySerialSettings => '串口設定';

  @override
  String get parameterCategoryRcSettings => '遙控設定';

  @override
  String get parameterCategoryBatterySettings => '電池設定';

  @override
  String get parameterCategoryFlightModes => '飛行模式';

  @override
  String get parameterCategoryWaypointNavigation => '航點導航';

  @override
  String get parameterCategoryArmingSettings => '解鎖設定';

  @override
  String get parameterCategoryMagnetometer => '磁力計';

  @override
  String get parameterCategoryAttitude => '姿態';

  @override
  String get parameterCategoryServo => '舵機';

  @override
  String get parameterCategoryMotor => '電機';

  @override
  String get parameterCategoryCompass => '羅盤';

  @override
  String get parameterCategoryEsc => '電調';

  @override
  String get parameterCategoryFailsafe => '失控保護';

  @override
  String get parameterCategorySafetySettings => '安全設定';

  @override
  String get parameterCategoryBoardSettings => '板載設定';

  @override
  String get parameterCategoryObstacleAvoidance => '避障';

  @override
  String get parameterCategoryNavigation => '導航';

  @override
  String get parameterCategoryEkfFilter => 'EKF 濾波';

  @override
  String get parameterCategoryEkf2Filter => 'EKF2 濾波';

  @override
  String get parameterCategoryEkf3Filter => 'EKF3 濾波';

  @override
  String parameterLoadingProgress(String percent) {
    return '正在載入參數… $percent%';
  }

  @override
  String parameterReceivedCount(int count) {
    return '已接收：$count';
  }

  @override
  String get noMatchingParametersFound => '未找到匹配的參數';

  @override
  String get noParametersInCategory => '該分類下暫無參數';

  @override
  String get parameterSettingNotSupportedInCrsf => 'CRSF 協議不支援參數設定';

  @override
  String get parameterCannotSetNotConnected => '未連線，無法設定參數';

  @override
  String get parameterSelectFileTitle => '選擇參數檔案';

  @override
  String get parameterFileSelectionTimedOut => '檔案選擇逾時，請重試';

  @override
  String get parameterSelectParamFileTitle => '選擇參數檔案（.param）';

  @override
  String get parameterNoValidParamsInFile => '檔案中未找到有效參數';

  @override
  String get parameterCannotImportNotConnected => '未連線，無法匯入參數';

  @override
  String parameterImportCompletedNoReboot(int successCount, int errorCount) {
    return '匯入完成：成功 $successCount 個，失敗 $errorCount 個\n沒有參數寫入成功，未執行重啟';
  }

  @override
  String parameterImportFailed(String error) {
    return '參數匯入失敗：$error';
  }

  @override
  String get parameterNoParamsToExport => '沒有可匯出的參數';

  @override
  String parameterExportFailed(String error) {
    return '參數匯出失敗：$error';
  }

  @override
  String get parameterCannotResetNotConnected => '未連線，無法重置參數';

  @override
  String get parameterConfirmResetAllTitle => '確認重置全部參數';

  @override
  String get parameterConfirmResetAllContent =>
      '此操作會將所有參數恢復為預設值。\n\n警告：\n1. 所有自定義參數將被清除\n2. 飛控將自動重啟\n3. 重啟後連線會暫時中斷\n\n確定要繼續嗎？';

  @override
  String get parameterResetCompletedAllRestored => '參數重置完成\n全部參數已恢復預設值';

  @override
  String get parameterResetCompletedPartialStillLoading =>
      '參數已重置\n部分參數可能仍在載入中，請稍後點擊「刷新參數」進行確認。';

  @override
  String get parameterResetFailedCannotSendReboot => '參數重置失敗：無法發送重啟命令，請檢查連線狀態';

  @override
  String parameterResetFailed(String error) {
    return '參數重置失敗：$error';
  }

  @override
  String get parameterCannotRebootNotConnected => '未連線，無法重啟飛控';

  @override
  String parameterRebootConfirmDisconnectHint(String confirmText) {
    return '$confirmText 重啟後連線會中斷，需要重新連線。';
  }

  @override
  String get parameterFcRebootingPleaseWait => '飛控正在重啟，請稍候...';

  @override
  String get parameterRebootCommandSentAutoLoad => '重啟命令已發送，重連後將自動載入參數...';

  @override
  String get parameterAutoReconnectFailedManualReconnect =>
      '自動重連失敗，請在連線設定中手動重連，並在連線成功後刷新參數。';

  @override
  String get parameterReconnectedAutoLoading => '已重連，正在自動載入參數...';

  @override
  String get parameterFailedToSendReboot => '發送重啟命令失敗';

  @override
  String get quickSettingsOpenIpcVideoTransmitter => 'OpenIPC 圖傳';

  @override
  String get quickSettingsSbusReceiver => 'SBUS（接收機）';

  @override
  String get quickSettingsElrsReceiver => 'ELRS（接收機）';

  @override
  String get quickSettingsMlrsReceiver => 'MLRS（接收機）';

  @override
  String quickSettingsVideoTransmissionParamsSet(String type) {
    return '圖傳參數已設定：$type';
  }

  @override
  String get quickSettingsSignInRequiredNetworkConfig => '請先登入後再使用上傳/下載網路配置';

  @override
  String get quickSettingsLoadingCategories => '正在載入分類...';

  @override
  String get quickSettingsNoSubcategoriesInCategory => '該分類下暫無子分類';

  @override
  String get quickSettingsLoadingConfigurations => '正在載入配置...';

  @override
  String get quickSettingsDailyDownloadLimitReached =>
      '該配置今日已下載 3 次，已達每日上限，請明日再試。';

  @override
  String get quickSettingsDownloadPermissionCheckFailed => '下載權限檢查失敗';

  @override
  String get quickSettingsNameRefreshUnsupportedInProtocol => '當前協議不支援按名稱刷新參數';

  @override
  String get quickSettingsCurrentFrameConfiguration => '當前機架配置';

  @override
  String get quickSettingsFrameParamsApplied => '機架參數已套用';

  @override
  String get quickSettingsConfigureVehicleParams => '配置機型參數';

  @override
  String get quickSettingsVehicleConfigHint =>
      '點擊上方按鈕進入機型配置頁面，選擇車/船類型和尺寸後一鍵套用最佳化參數。';

  @override
  String get quickSettingsDownloadCountRecordFailed => '下載完成，但記錄下載次數失敗';

  @override
  String get quickSettingsMultirotorPresetHint => '多旋翼機架預設，套用後將重啟飛控並寫入剩餘參數。';

  @override
  String quickSettingsFcModelNotSupportFrameProfile(String modelName) {
    return '$modelName 暫不支援該機型參數配置';
  }

  @override
  String get quickSettingsFrameQuadPlus => '四軸+';

  @override
  String get quickSettingsFrameQuadX => '四軸X';

  @override
  String get quickSettingsFrameQuadWide => '四軸寬體';

  @override
  String get quickSettingsFrameQuadHTail => '四軸H尾';

  @override
  String get quickSettingsFrameQuadVTail => '四軸V尾';

  @override
  String get quickSettingsFrameQuadATail => '四軸A尾';

  @override
  String get quickSettingsFrameHexPlus => '六軸+';

  @override
  String get quickSettingsFrameHexX => '六軸X';

  @override
  String get quickSettingsFrameY6 => 'Y6';

  @override
  String get quickSettingsFrameY6B => 'Y6B';

  @override
  String get quickSettingsFrameY6F => 'Y6F';

  @override
  String get quickSettingsFrameOcta => '八軸';

  @override
  String get quickSettingsFrameOctaX => '八軸X';

  @override
  String get quickSettingsFrameOctaQuad => '八軸四旋翼';

  @override
  String get quickSettingsFrameOctaQuadX => '八軸四旋翼X';

  @override
  String get quickSettingsFrameTri => '三軸';

  @override
  String get quickSettingsServoMapSingleEngineTail =>
      'S1: 油門\nS2: 無\nS3: 副翼\nS4: 副翼\nS5: 升降舵\nS6: 方向舵\nS7-S12: 無';

  @override
  String get quickSettingsServoMapSingleEngineVTail =>
      'S1: 油門\nS2: 無\nS3: 副翼\nS4: 副翼\nS5: V尾左\nS6: V尾右';

  @override
  String get quickSettingsServoMapSingleEngineFlyingWing =>
      'S1: 油門\nS2: 無\nS3: 升降副翼左\nS4: 升降副翼右';

  @override
  String get quickSettingsServoMapTwinEngineTail =>
      'S1: 油門1\nS2: 油門2\nS3: 副翼\nS4: 副翼\nS5: 升降舵\nS6: 方向舵';

  @override
  String get quickSettingsServoMapTwinEngineVTail =>
      'S1: 油門1\nS2: 油門2\nS3: 副翼\nS4: 副翼\nS5: V尾左\nS6: V尾右';

  @override
  String get quickSettingsServoMapY3VtolTail =>
      'S1: 電機2（Y3前右）\nS2: 電機1（Y3前左）\nS3: 傾轉電機左\nS4: 傾轉電機右\nS5: 副翼左\nS6: 副翼右\nS7: 升降舵\nS8: 方向舵\nS11: 電機4（Y3後推）';

  @override
  String get quickSettingsServoMapY3VtolVTail =>
      'S1: 電機2（Y3前右）\nS2: 電機1（Y3前左）\nS3: 傾轉電機左\nS4: 傾轉電機右\nS5: 副翼左\nS6: 副翼右\nS7: V尾左\nS8: V尾右\nS11: 電機4（Y3後推）';

  @override
  String get quickSettingsServoMap4Plus1Vtol =>
      'S1: 電機1（垂起前左）\nS2: 電機2（垂起前右）\nS3: 升降舵\nS4: 方向舵\nS5: 副翼左\nS6: 副翼右\nS7: 電機3（垂起後左）\nS8: 電機4（垂起後右）\nS11: 油門（前推電機）';

  @override
  String get quickSettingsServoMap4Plus2Tilt =>
      'S1: 電機1（右前，傾轉）\nS2: 電機2（左後，固定）\nS3: 傾轉舵機左\nS4: 傾轉舵機右\nS5: 副翼左\nS6: 副翼右\nS7: 電機3（左前，傾轉）\nS8: 電機4（右後，固定）\nS9: 升降舵\nS10: 方向舵';

  @override
  String get quickSettingsServoMapTwoAxisTilt =>
      'S1: 電機1（前左垂起）\nS2: 電機2（前右垂起）\nS3: 副翼左\nS4: 副翼右\nS5: 傾轉電機左\nS6: 傾轉電機右\nS7-S12: 保持預設\n\n適用於雙傾轉電機佈局（如 V-22）';

  @override
  String get quickSettingsServoFunctionNone => '無';

  @override
  String get quickSettingsServoFunctionThrottle => '油門';

  @override
  String get quickSettingsServoFunctionMotor1 => '電機1';

  @override
  String get quickSettingsServoFunctionMotor2 => '電機2';

  @override
  String get quickSettingsServoFunctionMotor3 => '電機3';

  @override
  String get quickSettingsServoFunctionMotor4 => '電機4';

  @override
  String get quickSettingsServoFunctionTiltMotorLeft => '傾轉電機左';

  @override
  String get quickSettingsServoFunctionTiltMotorRight => '傾轉電機右';

  @override
  String get quickSettingsServoFunctionAileron => '副翼';

  @override
  String get quickSettingsServoFunctionElevator => '升降舵';

  @override
  String get quickSettingsServoFunctionRudder => '方向舵';

  @override
  String get quickSettingsServoFunctionVTailLeft => 'V尾左';

  @override
  String get quickSettingsServoFunctionVTailRight => 'V尾右';

  @override
  String get quickSettingsServoFunctionElevonLeft => '升降副翼左';

  @override
  String get quickSettingsServoFunctionElevonRight => '升降副翼右';

  @override
  String quickSettingsServoFunctionGeneric(int function) {
    return '功能$function';
  }

  @override
  String get videoRecording => '視頻錄製';

  @override
  String get startRecording => '開始錄製';

  @override
  String get recordingInProgress => '正在錄製';

  @override
  String recordingStartFailed(String error) {
    return '錄製啟動失敗: $error';
  }

  @override
  String get recordingStartFailedGeneral => '錄製啟動失敗';

  @override
  String get recordingStartFailedVideoNotEnabled => '錄製啟動失敗，請確保視頻已啟用';

  @override
  String get recordingStartFailedVideoSourceNotSupported => '錄製啟動失敗，當前視頻源不支持錄製';

  @override
  String get recordingStartFailedVideoNotConnected => '錄製啟動失敗，請確保視頻已連接';

  @override
  String get savePath => '保存路徑';

  @override
  String get cannotOpenFileManager => '無法打開文件管理器';

  @override
  String get reinitializeException => '重新初始化異常';

  @override
  String recordingStoppedFileSaved(String filename) {
    return '錄製已停止\n檔案已儲存: $filename';
  }

  @override
  String get basicPid => '基礎PID';

  @override
  String get quadplanePid => '垂起PID';

  @override
  String get extendedTuning => '擴展調參';

  @override
  String get hoverRate => '懸停速率';

  @override
  String get period => '週期';

  @override
  String get damping => '阻尼';

  @override
  String get timeConstant => '時間常數';

  @override
  String get otherMix => '其它混合';

  @override
  String get rudderMix => '舵混合';

  @override
  String get cruise => '巡航';

  @override
  String get min => '最小:';

  @override
  String get max => '最大:';

  @override
  String get rotationRate => '旋轉速率';

  @override
  String get navigationAngle => '導航角度';

  @override
  String get turnMax => '轉向最大';

  @override
  String get basicAdjustment => '基本調整';

  @override
  String get climbSensitivity => '爬升靈敏度';

  @override
  String get spinWhenArmed => '解鎖時旋轉';

  @override
  String get spinWhenArmedDescription => '調整電機旋轉的量使其能夠標識已解鎖。應小於\"最小推力\"。';

  @override
  String get minThrust => '最小推力';

  @override
  String get minThrustDescription => '調整載具移動所需的最小推力值。應大於\"解鎖時旋轉\"。';

  @override
  String get autoTuning => '自動調參';

  @override
  String get inFlightTuning => '飛行中調參';

  @override
  String get throttleAcceleration => '油門加速度';

  @override
  String get throttleRate => '油門速率';

  @override
  String get altitudeHold => '高度保持';

  @override
  String get speed => '速度';

  @override
  String get radius => '半徑';

  @override
  String get climbSpeed => '上升速度';

  @override
  String get descentSpeed => '下降速度';

  @override
  String get loiterSpeed => '留待速度';

  @override
  String get noConnectionCannotLoadParameters => '未連接飛控，無法載入參數';

  @override
  String get selectFirmwareFile => '選擇韌體檔案';

  @override
  String get firmwareDirectoryNotFound => '未找到可用的韌體目錄';

  @override
  String get firmwareDownloadComplete => '韌體下載完成';

  @override
  String get operationFailed => '操作失敗';

  @override
  String get networkError => '網路錯誤';

  @override
  String get parseError => '解析錯誤';

  @override
  String get noFirmwareFilesInDirectory => '該目錄下沒有可用的韌體檔案或子目錄';

  @override
  String get downloadCenter => '下載中心';

  @override
  String get feidanTechnology => '飛蛋科技';

  @override
  String get fileName => '檔案名稱';

  @override
  String get fileSize => '大小';

  @override
  String get fileDate => '日期';

  @override
  String get selectFlightControllerModel => '選擇飛控型號';

  @override
  String get editorOptions => '編輯器選項';

  @override
  String get displayName => '顯示名稱';

  @override
  String get hdLayout => '高清佈局';

  @override
  String get showGrid => '顯示網格';

  @override
  String get unsavedChanges => '有未儲存的變更';

  @override
  String get confirmWrite => '確認寫入';

  @override
  String get saveCurrentLayout => '儲存當前佈局';

  @override
  String get systemPreset => '系統預設';

  @override
  String get notStarted => '未開始';

  @override
  String get sixPointCalibration => '6面校準';

  @override
  String get levelCalibration => '水平校準';

  @override
  String get calibrationSuccess => '校準成功';

  @override
  String get accelerometerCalibration => '加速度計校準';

  @override
  String get compassCalibration => '羅盤校準';

  @override
  String get airspeedCalibration => '空速計校準';

  @override
  String get rcSettings => '遙控設定';

  @override
  String get other => '其他';

  @override
  String get batteryMonitoring => '電池監控';

  @override
  String get batteryCapacity => '電池容量';

  @override
  String get minArmVoltage => '最小解鎖電壓';

  @override
  String get basicSettings => '基本設定';

  @override
  String get sensorSettings => '感測器設定';

  @override
  String get hideAdvanced => '隱藏高級';

  @override
  String get showAdvanced => '顯示高級';

  @override
  String get voltageMeasurementPort => '電壓測量端口';

  @override
  String get currentMeasurementPort => '電流測量端口';

  @override
  String get voltageMultiplier => '電壓倍數';

  @override
  String get ampPerVolt => '安培/伏特';

  @override
  String get currentCompensation => '電流補償';

  @override
  String get currentOffset => '電流補償';

  @override
  String get battery2 => '電池2';

  @override
  String get testDuration => '測試時長';

  @override
  String get test => '測試';

  @override
  String get testInSequence => '按順序測試';

  @override
  String get motorTestEnabled => '電機已啟用';

  @override
  String get enableMotorTest => '啟用電機測試';

  @override
  String get currentCompensationDescription => '用於校準電流檢測的零點偏移';

  @override
  String get sensorPreset => '感測器預設';

  @override
  String get selectSensorPresetDescription =>
      '選擇常用電池感測器預設，自動配置電壓倍數、安培/伏特等參數。選擇\"其他\"可手動配置。';

  @override
  String get calculate => '計算';

  @override
  String get enterValue => '輸入值';

  @override
  String get selectedMonitorSum => '所選監控器總和';

  @override
  String get noAction => '無動作';

  @override
  String get returnToHome => '返航';

  @override
  String get terminate => '終止';

  @override
  String get generalFailsafeTrigger => '通用故障保護觸發器';

  @override
  String get groundStationFailsafe => '地面站故障保護';

  @override
  String get shortLossOfControlSettings => '短失控設定';

  @override
  String get shortLossOfControlAction => '短失控動作';

  @override
  String get shortLossOfControlTimeout => '短失控超時';

  @override
  String get seconds => '秒';

  @override
  String get longLossOfControlSettings => '長失控設定';

  @override
  String get longLossOfControlAction => '長失控動作';

  @override
  String get longLossOfControlTimeout => '長失控超時';

  @override
  String get rcFailsafe => '遙控器故障保護';

  @override
  String get groundStationTimeout => '地面站超時';

  @override
  String get lowVoltageAction => '低位動作:';

  @override
  String get cannotIdentifyFirmwareType => '無法識別韌體類型';

  @override
  String get channelOutputSettings => '通道輸出設定';

  @override
  String get motorTest => '電機測試';

  @override
  String get escCalibration => '電調校準';

  @override
  String get escCalRemovePropsWarning => '電調校準前必須卸下所有螺旋槳！';

  @override
  String get escCalAllMotorsNote => '將全部電機/電調一次性同步校準（非逐個單獨校準）。如有需要先完成遙控器校準。';

  @override
  String get escCalNotConnected => '請先連接飛控。';

  @override
  String get escCalStartAll => '開始全部電調校準';

  @override
  String get escCalStartVtolAll => '開始全部 VTOL 電調校準';

  @override
  String get escCalSetParamFailed => '設定參數失敗，請確認韌體為 ArduCopter 3.3+ 或相容版本。';

  @override
  String get escCalCommandFailed => '傳送校準命令失敗。';

  @override
  String get escCalCopterStarted => '已設定 ESC_CALIBRATION=3，請按下方步驟斷電/上電。';

  @override
  String get escCalQuadPlaneStarted =>
      '已自動設定 Q_ESC_CAL=1，無需在參數表手動修改。請切換到 QSTABILIZE 並按下方步驟操作。';

  @override
  String get escCalCopterTitle => 'ArduCopter — 全部 ESC（MOT_PWM）';

  @override
  String get escCalCopterStepsTitle => '後續步驟（需手動斷電/上電）：';

  @override
  String get escCalCopterSteps =>
      '斷開 USB 和電池，讓飛控完全斷電\n僅連接電池上電\n如有安全開關，按下直至校準完成\n等待 ESC 提示音表示校準完成\n正常斷電並重新上電\n切換到「電機測試」Tab 逐路驗證';

  @override
  String get escCalQuadPlaneTitle => '垂起固定翼 — 全部 VTOL 電機 ESC（Q_M_PWM）';

  @override
  String get escCalQuadPlaneModeLabel => '校準模式：';

  @override
  String get escCalQuadPlaneMode1 => '模式 1 — 解鎖後油門桿控制全部 VTOL 電機';

  @override
  String get escCalQuadPlaneMode1Hint => '推薦；油門桿推最大再最低';

  @override
  String get escCalQuadPlaneMode2 => '模式 2 — 解鎖後全部 VTOL 電機滿油門';

  @override
  String get escCalQuadPlaneMode2Hint => '解鎖後所有 VTOL 電機輸出最大 PWM';

  @override
  String get escCalQuadPlaneActiveHint =>
      '校準進行中 — 完成後飛控會自動將 Q_ESC_CAL 歸零；中途退出請點「關閉電調校準」，或重啟飛控。';

  @override
  String get escCalQuadPlaneStepsMode1Title => 'VTOL 電調校準步驟：';

  @override
  String get escCalQuadPlaneStepsMode1 =>
      '拆槳；僅飛控上電（USB），ESC 先不接電池\n切 QSTABILIZE；解除安全開關（如有）（Q_ESC_CAL=1 已由「開始」按鈕自動設定，無需手動改參數）\n解鎖；油門桿推到最大（Q_ESC_CAL=1 下未解鎖時輸出為 0，必須先解鎖才能校準）\n給 ESC 接電池；等待 beep\n油門最低並上鎖\n確認介面顯示 Q_ESC_CAL=0（飛控自動歸零）；若仍為 1 則重啟飛控，或點「關閉電調校準」';

  @override
  String get escCalQuadPlaneStepsMode2Title => 'VTOL 電調校準步驟（模式 2）：';

  @override
  String get escCalQuadPlaneStepsMode2 =>
      '拆槳；僅飛控上電（USB），ESC 先不接電池\n切 QSTABILIZE；解除安全開關（如有）（Q_ESC_CAL=2 需手動設定或選用模式 2 開始）\n解鎖（全部 VTOL 電機滿油門；未解鎖時輸出為 0，必須先解鎖）\n給 ESC 接電池；等待 beep\n上鎖\n確認介面顯示 Q_ESC_CAL=0（飛控自動歸零）；若仍為 1 則重啟飛控，或點「關閉電調校準」';

  @override
  String get escCalPx4Title => 'PX4 — 全部 ESC PWM 最小/最大';

  @override
  String get escCalPx4UsbNote => '需 USB 連接；僅無線數傳可能無法完成校準。';

  @override
  String get escCalPx4Started => '已傳送 ESC 校準命令。';

  @override
  String get escCalPx4Idle => '點擊開始後按螢幕提示操作。';

  @override
  String get escCalPx4ConnectBattery => '請在安全條件下連接電池。';

  @override
  String get escCalPx4Calibrating => '正在校準 ESC…';

  @override
  String get escCalPx4Success => 'ESC 校準完成，可斷開電池。';

  @override
  String get escCalPx4Failed => 'ESC 校準失敗';

  @override
  String get escCalPx4Steps =>
      '卸下所有螺旋槳\n使用 USB 連接\n點擊開始全部電調校準\n按提示連接電池\n等待完成訊息\n切換到「電機測試」Tab 驗證';

  @override
  String get escCalDshotSkipMessage => '偵測到 DShot/數位電調協定 — 通常無需 PWM 端點校準。';

  @override
  String get escCalUnsupported => '目前機型不支援自動 ESC 校準。';

  @override
  String get escCalCruiseOnlyIntro =>
      '本機使用油門通道電調，請按下方巡航/前拉油門指引操作（無一鍵 MAVLink 命令）。';

  @override
  String get escCalCruiseThrottleTitle => '巡航/前拉油門 ESC';

  @override
  String get escCalCruiseThrottleSubtitle =>
      '適用於功能為「油門」(function 70) 的通道，如 4+1 尾推。電調自學習流程，不使用 Q_ESC_CAL。若電調接在飛控 Throttle 輸出上，未解鎖時油門通常鎖在最低，需拆槳後解鎖（或切 MANUAL 並解除安全開關）再操作；直連接收機則無需解鎖。';

  @override
  String get escCalCruiseMethod1Title => '方法 A — 遙控器 + 電調學習';

  @override
  String get escCalCruiseMethod1Steps =>
      '拆下螺旋槳\n若電調經飛控 Throttle 輸出：拆槳後解鎖飛控（確保安全開關已解除）；直連接收機可跳過\n遙控器油門推到最大\n給 ESC 上電\n等待 ESC 提示音（最大行程已記錄）\n油門推到最低\n等待確認音\n完成後上鎖';

  @override
  String get escCalGoToMotorTest => '前往電機測試驗證';

  @override
  String get escCalCancel => '關閉電調校準';

  @override
  String get escCalCancelHint =>
      '未完成校準時可點此手動退出（將 Q_ESC_CAL / ESC_CALIBRATION 歸零）。';

  @override
  String escCalQEscCalStillActive(int value) {
    return 'Q_ESC_CAL 仍為 $value，校準完成後飛控會自動歸零；若未歸零請重啟飛控或點「關閉電調校準」';
  }

  @override
  String get escCalCancelDone => '已關閉電調校準。';

  @override
  String get escCalCancelFailed => '關閉電調校準失敗。';

  @override
  String get escProtocolTitle => '電調輸出協議';

  @override
  String get escProtocolRebootHint => '參數已寫入，請重啟飛控後生效。';

  @override
  String get escProtocolDshotNoCalHint => '無需 PWM 行程校準';

  @override
  String get escProtocolGroupTitle => '定時器分組';

  @override
  String get escProtocolGroupHwdef => '硬體分組（板型庫）';

  @override
  String get escProtocolGroupRcOut => '飛控當前輸出（RCOut）';

  @override
  String get escProtocolGroupRcOutPrimaryHint => '以下為飛控執行時實際上報的分組，以此為準。';

  @override
  String get escProtocolGroupHwdefFallbackHint => 'RCOut 尚未收到，以下為板型庫參考（可能不準確）。';

  @override
  String get escProtocolServoOverrideTitle => '巡航/尾推通道協議覆蓋';

  @override
  String get escProtocolGlobalHint => '同一定時器組內只能使用一種協議；此處為全域或通道覆蓋設定。';

  @override
  String get escProtocolPwmMin => 'PWM 最小值';

  @override
  String get escProtocolPwmMax => 'PWM 最大值';

  @override
  String get escProtocolPwmUnit => '微秒';

  @override
  String get escProtocolPx4NoEditable => '該參數為唯讀展示，請在參數表中修改。';

  @override
  String get escProtocolPx4Fallback =>
      '未探測到可編輯的 PX4 協議參數。請在參數表中搜尋 PWM、DSHOT 或 UAVCAN。';

  @override
  String get escProtocolBoardLabel => '識別板型';

  @override
  String get escProtocolGroupUnknownBoard => '未知板型，僅展示 RCOut 實際協議。';

  @override
  String escProtocolGroupId(int id) {
    return '組 $id';
  }

  @override
  String get escProtocolRcOutInit => 'RCOut 初始化中…';

  @override
  String get escProtocolRcOutPending => '等待飛控發送 RCOut 訊息（連線後數秒內出現）。';

  @override
  String get escProtocolChannelMapping => '通道功能對應';

  @override
  String get all => '全部';

  @override
  String get powerSettingsDescription => '電源設定, 用於配置電池監控和電源管理參數。';

  @override
  String get battery1 => '電池1';

  @override
  String get minArmingVoltage => '最小解鎖電壓';

  @override
  String get parametersSavedRestartRequired => '參數已儲存。如需生效，請手動重啟飛控。';

  @override
  String get portName => '端口名稱';

  @override
  String get baudRate => '波特率';

  @override
  String get protocol => '協議';

  @override
  String get options => '選項';

  @override
  String selectSerialPortBaudRate(int portNum) {
    return '選擇串口$portNum的波特率';
  }

  @override
  String serialPortBaudRateSet(int portNum, int baudRate) {
    return '串口$portNum波特率已設定為$baudRate';
  }

  @override
  String selectSerialPortProtocol(int portNum) {
    return '選擇串口$portNum的協議';
  }

  @override
  String get pleaseConnectFlightController => '請先連線飛控';

  @override
  String get rotorSpeedControl => '旋翼轉速控制';

  @override
  String get rotorStartTime => '旋翼啟動時間';

  @override
  String get rotorStartTimeDescription => '旋翼從怠速到設定轉速的啟動時間';

  @override
  String get idleCollective => '怠速總距';

  @override
  String get idleCollectiveDescription => '旋翼怠速時的總距百分比';

  @override
  String get rotorSpeedSetpoint => '旋翼轉速設定值';

  @override
  String get rotorSpeedSetpointDescription => '目標旋翼轉速';

  @override
  String get minCollective => '最小總距';

  @override
  String get minCollectiveDescription => '斜盤總距在最低槳距位對應的舵機 PWM（微秒），H_COL_MIN';

  @override
  String get maxCollective => '最大總距';

  @override
  String get maxCollectiveDescription => '斜盤總距在最高槳距位對應的舵機 PWM（微秒），H_COL_MAX';

  @override
  String get helicopterType => '旋翼頭類型';

  @override
  String get heliFrameType => '機架類型';

  @override
  String get heliFrameTypeDescription => '選擇直升機機架類型';

  @override
  String get helicopterTypeTraditional => '傳統單旋翼';

  @override
  String get helicopterTypeCoaxial => '共軸雙旋翼';

  @override
  String get rscMode => '轉速控制模式';

  @override
  String get rscModeNone => '無 (固定油門)';

  @override
  String get rscModeThrottleCurve => '油門曲線';

  @override
  String get rscModeExternalGov => '外部調速器';

  @override
  String get rscModeEscGov => '電調調速器';

  @override
  String get rscModeArotor => 'A轉子';

  @override
  String get rscModeARotorBailout => 'A轉子救援';

  @override
  String get rscModeDescription => '旋翼轉速控制模式';

  @override
  String get midCollective => '中位總距';

  @override
  String get midCollectiveDescription => '零升力（或零槳距）時斜盤總距舵機 PWM（微秒），H_COL_MID';

  @override
  String get colAngMin => '最小槳距角';

  @override
  String get colAngMinDescription => '對應最小總距的槳距角';

  @override
  String get colAngMax => '最大槳距角';

  @override
  String get colAngMaxDescription => '對應最大總距的槳距角';

  @override
  String get helicopterSwashplateSettings => '斜盤舵機';

  @override
  String get svManual => '舵機手動測試';

  @override
  String get svManualDescription => '啟用後可在地面測試舵機';

  @override
  String get cycMax => '最大週期變距';

  @override
  String get cycMaxDescription => '最大俯仰/橫滾週期變距角度';

  @override
  String get swLin => '線性補償';

  @override
  String get swLinDescription => 'CCPM線性混合補償';

  @override
  String get swRot => '旋轉補償';

  @override
  String get swRotDescription => 'CCPM旋轉混合補償';

  @override
  String get helicopterTailSettings => '尾槳控制';

  @override
  String get tailType => '尾槳類型';

  @override
  String get tailTypeDescription => '尾槳控制方式';

  @override
  String get tailTypeNone => '無尾槳';

  @override
  String get tailTypeServo => '伺服尾槳';

  @override
  String get tailTypeExternalGyro => '外部陀螺';

  @override
  String get tailTypeDDVP => '直驅變距';

  @override
  String get tailTypeDDFP => '直驅定距';

  @override
  String get tailSpeed => '尾槳轉速';

  @override
  String get tailSpeedDescription => '尾槳目標轉速';

  @override
  String get gyroGain => '陀螺增益';

  @override
  String get gyroGainDescription => '尾槳陀螺儀增益';

  @override
  String get tailDeadzone => '尾槳死區';

  @override
  String get tailDeadzoneDescription => '尾槳輸出死區';

  @override
  String get helicopterVibrationSettings => '振動抑制';

  @override
  String get vibeFreq => '旋翼頻率';

  @override
  String get vibeFreqDescription => '主旋翼振動頻率';

  @override
  String get notchEnable => '陷波濾波器';

  @override
  String get notchEnableDescription => '旋翼頻率陷波濾波器';

  @override
  String get notchFreq => '陷波頻率';

  @override
  String get notchFreqDescription => '陷波器中心頻率';

  @override
  String get notchBandwidth => '陷波帶寬';

  @override
  String get notchBandwidthDescription => '陷波器帶寬';

  @override
  String get pitchIGain => '俯仰I增益';

  @override
  String get pitchIGainDescription => '俯仰軸積分增益';

  @override
  String get pitchDGain => '俯仰D增益';

  @override
  String get pitchDGainDescription => '俯仰軸微分增益';

  @override
  String get rollIGain => '橫滾I增益';

  @override
  String get rollIGainDescription => '橫滾軸積分增益';

  @override
  String get rollDGain => '橫滾D增益';

  @override
  String get rollDGainDescription => '橫滾軸微分增益';

  @override
  String get yawIGain => '偏航I增益';

  @override
  String get yawIGainDescription => '偏航軸積分增益';

  @override
  String get yawDGain => '偏航D增益';

  @override
  String get yawDGainDescription => '偏航軸微分增益';

  @override
  String get pidGain => 'PID增益';

  @override
  String get pitchPGain => '俯仰P增益';

  @override
  String get pitchPGainDescription => '俯仰姿態控制的比例增益';

  @override
  String get rollPGain => '橫滾P增益';

  @override
  String get rollPGainDescription => '橫滾姿態控制的比例增益';

  @override
  String get yawPGain => '偏航P增益';

  @override
  String get yawPGainDescription => '偏航姿態控制的比例增益';

  @override
  String get collectiveSettings => '總距設定';

  @override
  String get throttleRampTime => '油門斜坡時間';

  @override
  String get throttleRampTimeDescription => '從怠速到飛行怠速的油門斜坡時間';

  @override
  String get governorSettings => '調速器設定';

  @override
  String get governorRpmSetting => '旋翼轉速設定';

  @override
  String get governorRpmSettingDescription => '調速器維持的主旋翼轉速';

  @override
  String get governorRange => '調速器工作範圍';

  @override
  String get governorRangeDescription => '調速器介入的RPM範圍';

  @override
  String get governorTorqueLimiter => '扭矩限制器';

  @override
  String get governorTorqueLimiterDescription => '自動油門扭矩上升百分比';

  @override
  String get governorCompensation => '扭矩補償器';

  @override
  String get governorCompensationDescription => '補償密度高度變化';

  @override
  String get governorDroop => '下垂補償器';

  @override
  String get governorDroopDescription => '負載下的轉速降響應';

  @override
  String get governorFeedForward => '前饋';

  @override
  String get governorFeedForwardDescription => '突然載入時的油門響應';

  @override
  String get swashplateSettings => '斜盤設定';

  @override
  String get swashplateType => '斜盤類型';

  @override
  String get swashplateTypeDescription => '斜盤機械結構類型';

  @override
  String get swashplateColDir => '總距方向';

  @override
  String get swashplateColDirDescription => '總距正向移動對應俯仰正向';

  @override
  String get swashplateLinServo => '線性化斜盤舵機';

  @override
  String get swashplateLinServoDescription => '補償舵機搖臂旋轉導致的非線性輸出';

  @override
  String get swashplateCycMax => '最大循環變距';

  @override
  String get swashplateCycMaxDescription => '斜盤最大傾斜角度對應的PWM值';

  @override
  String get vibrationSettings => '振動抑制';

  @override
  String get harmonicNotchEnable => '諧波陷波濾波器';

  @override
  String get harmonicNotchEnableDescription => '啟用諧波陷波濾波器';

  @override
  String get harmonicNotchFreq => '中心頻率';

  @override
  String get harmonicNotchFreqDescription => '陷波濾波器中心頻率';

  @override
  String get harmonicNotchBw => '帶寬';

  @override
  String get harmonicNotchBwDescription => '陷波濾波器帶寬';

  @override
  String get harmonicNotchAtt => '衰減';

  @override
  String get harmonicNotchAttDescription => '陷波濾波器衰減幅度';

  @override
  String get steeringSettings => '轉向設定';

  @override
  String get steeringPGain => '轉向P增益';

  @override
  String get steeringPGainDescription => '轉向伺服的比例增益，控制轉向響應速度';

  @override
  String get steeringIGain => '轉向I增益';

  @override
  String get steeringIGainDescription => '轉向伺服的積分增益，用於消除穩態誤差';

  @override
  String get steeringDGain => '轉向D增益';

  @override
  String get steeringDGainDescription => '轉向伺服的微分增益，用於減少超調';

  @override
  String get throttleTrim => '油門微調';

  @override
  String get throttleTrimDescription => '油門中位微調值，用於補償車輛直線行駛';

  @override
  String get brakeSettings => '剎車設定';

  @override
  String get brakeRate => '剎車速率';

  @override
  String get brakeRateDescription => '剎車的減速度速率';

  @override
  String get waypointSpeed => '航點速度';

  @override
  String get turnOff => '關閉';

  @override
  String get turnOn => '啟用';

  @override
  String get motorTestDisabled => '電機測試已關閉';

  @override
  String position(String lat, String lon) {
    return '位置';
  }

  @override
  String get reverse => '反向';

  @override
  String get function => '功能';

  @override
  String get center => '中位';

  @override
  String get option => '選項';

  @override
  String get frame => '機架';

  @override
  String get rc => '遙控器';

  @override
  String get sensor => '感測器';

  @override
  String get power => '電源';

  @override
  String get safety => '安全';

  @override
  String get notSet => '未設定';

  @override
  String get frameType => '機架種類';

  @override
  String get frameTypeSelection => '機架類型選擇';

  @override
  String get frameModel => '機架類型';

  @override
  String get firmwareType => '韌體類型';

  @override
  String get roll => '橫滾';

  @override
  String get pitch => '俯仰';

  @override
  String get yaw => '偏航';

  @override
  String get throttle => '油門';

  @override
  String get aileron => '副翼';

  @override
  String get elevator => '升降舵';

  @override
  String get rudder => '方向舵';

  @override
  String get notDetected => '未檢測到';

  @override
  String get notEnabled => '未啟用';

  @override
  String get unhealthy => '不健康';

  @override
  String get notReady => '未準備好';

  @override
  String get ready => '已準備好';

  @override
  String get flightModeChannel => '飛行模式通道';

  @override
  String get otherChannelSwitchOptions => '其他通道開關選項';

  @override
  String get trajectoryLineColor => '軌跡線顏色';

  @override
  String get trajectoryLineWidth => '軌跡線寬度';

  @override
  String get l1ControlTurnControl => 'L1 控制 - 轉向控制';

  @override
  String get maxClimb => '最大爬升(m/s)';

  @override
  String get minDescent => '最小下降(m/s)';

  @override
  String get maxDescent => '最大下降(m/s)';

  @override
  String get pitchSuppression => 'Pitch抑制';

  @override
  String get pTo => 'P 至';

  @override
  String get rollPitchSensitivity => '橫滾/俯仰靈敏度';

  @override
  String get rollPitchSensitivityDescription => '如果飛行器反應較慢則向右滑動，反應太快則向左滑動。';

  @override
  String get climbSensitivityDescription => '向右滑動讓爬升更激進，向左讓爬升更溫柔。';

  @override
  String get throttle0To100 => '油門 0-100%';

  @override
  String get unknownDevice => '未知裝置';

  @override
  String get standardSerial => '标准串行';

  @override
  String get standardSerialPort => '通信端口';

  @override
  String get mayBeOccupied => '可能被占用';

  @override
  String get noUsbDevicesFound => '未找到USB裝置';

  @override
  String get cannotAccessPort => '无法访问串口';

  @override
  String get refreshDeviceListFailed => '刷新串口设备列表失败';

  @override
  String get pleaseSelectUsbDevice => '請先選擇USB裝置';

  @override
  String get usbSerialConnectionSuccess => 'USB串口连接成功';

  @override
  String get usbSerialConnectionFailed => 'USB串口连接失败';

  @override
  String get selectFirmwareDirectory => '选择固件目录';

  @override
  String get firmwareFileNotFound => '未找到固件文件';

  @override
  String get firmwareFileOrSubdirectoryNotFound => '该目录下没有可用的固件文件或子目录';

  @override
  String get fileNameColumn => '文件名';

  @override
  String get sizeColumn => '大小';

  @override
  String get dateColumn => '日期';

  @override
  String get missionUploadSuccess => '任务上传成功';

  @override
  String missionDownloadComplete(int count) {
    return '加载完成 $count 个航点';
  }

  @override
  String get syncHomeToFcAfterUpload => '上傳同步 HOME';

  @override
  String get syncHomeToFcAfterUploadTooltip =>
      '上傳成功後發送 MAV_CMD_DO_SET_HOME，使飛控 RTL 參考點與任務 seq=0 一致。無 GPS 或未定位時部分韌體可能拒收。';

  @override
  String get getLocationTimeout => '獲取位置超時';

  @override
  String get editHomePoint => '编辑HOME点';

  @override
  String get centerDisplay => '居中显示';

  @override
  String get setHomeToMyLocation => '設為我的位置';

  @override
  String get relativeWaypointTitle => '相對航點';

  @override
  String get relativeWaypointReferenceLabel => '參考點';

  @override
  String get relativeWaypointRefHome => 'HOME';

  @override
  String get relativeWaypointRefSelected => '目前選中航點';

  @override
  String get relativeWaypointRefLast => '最後一個航點';

  @override
  String get relativeWaypointBearingLabel => '方位角（真北，°）';

  @override
  String get relativeWaypointDistanceLabel => '距離（公尺）';

  @override
  String get relativeWaypointTrueNorthHint => '0°=正北，90°=正東；為真北，非磁北。';

  @override
  String get relativeWaypointInvalidDistance => '請輸入大於 0 的距離';

  @override
  String get relativeWaypointInvalidBearing => '請輸入有效方位角（度）';

  @override
  String get relativeWaypointAddTooltip => '依方位角與距離新增航點';

  @override
  String get waypointInsertAbove => '在上方插入航點';

  @override
  String get waypointInsertBelow => '在下方插入航點';

  @override
  String get missionSelectAll => '全選航點';

  @override
  String get missionClearSelection => '取消選擇';

  @override
  String get missionRotateAroundWaypoint => '繞點旋轉';

  @override
  String get missionPivotWaypoint => '旋轉中心航點';

  @override
  String get missionRotationAngle => '角度（°，順時針）';

  @override
  String get missionRotationTrueNorthHint => '在地圖平面內旋轉（俯視順時針）。';

  @override
  String get missionNoWaypointsSelected => '請先選擇航點';

  @override
  String get missionInvalidRotationAngle => '請輸入有效角度（度）';

  @override
  String get missionRotateBaselineTitle => '航線旋轉';

  @override
  String get missionRotatePoint1Label => '1號點';

  @override
  String get missionRotatePoint2Label => '2號點';

  @override
  String get missionRotateNorthAngleLabel => '沿北角度（°）';

  @override
  String get missionRotateNorthAngleHint => '0°=正北，90°=正東；真北順時針。';

  @override
  String get missionRotateAction => '旋轉';

  @override
  String get missionRotateBaselineTooFewPoints => '至少需要兩個基準點（HOME 或航點）。';

  @override
  String get missionRotateSamePoints => '1號點與2號點不能為同一位置。';

  @override
  String get missionRotatePivotNotSelected =>
      '請先選中包含1號點的航點（若1號為 HOME 則只需選中要旋轉的航點）。';

  @override
  String get missionTranslateTitle => '航線平移';

  @override
  String get missionTranslateReferenceLabel => '參考點';

  @override
  String get missionTranslateModeLabel => '平移方式';

  @override
  String get missionTranslateModePrecise => '精準移動';

  @override
  String get missionTranslateAngleLabel => '角度數值（°）';

  @override
  String get missionTranslateDistanceLabel => '相對距離（m）';

  @override
  String get missionTranslateHint => '以參考點為基準，依真北方位角與距離計算位移，再平移到已選航點。';

  @override
  String get missionTranslateAction => '平移';

  @override
  String get missionTranslateInvalidAngle => '請輸入有效角度（度）';

  @override
  String get missionTranslateInvalidDistance => '請輸入大於 0 的距離（公尺）';

  @override
  String get missionTranslateModeCoordinate => '指定經緯度';

  @override
  String get missionTranslateCoordFormatToggleTooltip => '在十進制度與度分秒之間切換';

  @override
  String get missionTranslateInvalidLon => '請輸入有效經度（-180 到 180）';

  @override
  String get missionTranslateInvalidLat => '請輸入有效緯度（-90 到 90）';

  @override
  String get missionTranslateInvalidDms => '請輸入有效的度、分、秒';

  @override
  String get missionAdvancedSettings => '進階設定';

  @override
  String get missionAdvancedSettingsTitle => '進階設定';

  @override
  String get missionAdvancedTurnMode => '轉彎方式';

  @override
  String get missionAdvancedClimbMode => '爬升方式';

  @override
  String get missionAdvancedClosedRoute => '閉合航線';

  @override
  String get missionAdvancedLoopBehavior => '循環行為';

  @override
  String get missionAdvancedLoopRepeatCount => '循環次數';

  @override
  String get missionAdvancedFinishAction => '結束行為';

  @override
  String get missionAdvancedReturnPoint => '返航點';

  @override
  String get missionAdvancedStartPoint => '起始點';

  @override
  String get missionAdvancedUploadNotAppliedHint =>
      '設定會隨任務儲存；閉合航線、循環與結束動作會在上傳時寫入任務序列；轉彎/爬升效果仍因韌體而異。';

  @override
  String get missionAdvancedInfiniteLoopRtlWarning =>
      '「無限循環」與結束行為「返航」組合可能不符合預期，是否繼續？';

  @override
  String get missionAdvancedClosedRouteFewPointsHint => '目前航點較少，閉合航線效果可能有限。';

  @override
  String get missionTurnModeStopTurning => '停止轉彎';

  @override
  String get missionTurnModeFixedPointTurn => '定點轉彎';

  @override
  String get missionTurnModeCoordinated => '協調轉彎';

  @override
  String get missionTurnModeAdaptiveCoordinated => '自適應協調轉彎';

  @override
  String get missionTurnModeNoTurn => '不轉彎';

  @override
  String get missionClimbModeCoordinated => '協調爬升';

  @override
  String get missionClimbModeSegmented => '定點爬升';

  @override
  String get missionLoopNone => '不循環';

  @override
  String get missionLoopFinite => '循環 N 次';

  @override
  String get missionLoopInfinite => '無限循環';

  @override
  String get missionFinishNone => '無';

  @override
  String get missionFinishRtl => '返航';

  @override
  String get missionFinishLoiter => '懸停';

  @override
  String get missionFinishLand => '降落';

  @override
  String get missionRefTakeoff => '起飛點';

  @override
  String get missionRefHome => 'HOME';

  @override
  String get missionRefCustom => '自訂';

  @override
  String get missionStartTakeoff => '起飛點';

  @override
  String get missionStartNearest => '距首航點最近';

  @override
  String get missionStartCustom => '指定點';

  @override
  String get missionClosedYes => '是';

  @override
  String get missionClosedNo => '否';

  @override
  String get altitudeMeters => '高度 (米)';

  @override
  String get noWaypoints => '暂无航点\n点击地图或\"添加航点\"按钮添加';

  @override
  String get loiterTurns => '盘旋圈数';

  @override
  String get loiterTime => '定时盘旋';

  @override
  String get loiterToAlt => '盘旋至高度';

  @override
  String get splineWaypoint => '样条航点';

  @override
  String get vtolTakeoff => '垂起起飛';

  @override
  String get vtolLand => '垂起降落';

  @override
  String get jump => '跳转';

  @override
  String get changeSpeed => '改变速度';

  @override
  String get missionDoChangeSpeedNoGeoSubtitle => '無經緯度（僅速度指令，非航點）';

  @override
  String get setServo => '设置舵机';

  @override
  String get digicamControl => '相机控制';

  @override
  String get imageStartCapture => '开始拍照';

  @override
  String get imageStopCapture => '停止拍照';

  @override
  String get videoStartCapture => '开始录像';

  @override
  String get videoStopCapture => '停止录像';

  @override
  String get testUpload => '测试上传';

  @override
  String get testUploadDescription =>
      '将测试上传1个航点（包含HOME点，共2个任务项）。\n\n测试位置：阳澄湖（31.4°N, 120.7°E）\n测试模式特点：\n• 无超时限制，将一直等待飞控响应\n• 用于调试MISSION_COUNT响应问题\n\n是否继续？';

  @override
  String get missionEmptyCannotUpload => '任务为空，无法上传';

  @override
  String get missionValidationFailed => '任务验证失败';

  @override
  String get showDialogError => '显示确认对话框时发生错误，请重试';

  @override
  String get fcUninitialized => '飞控未初始化';

  @override
  String get fcUninitializedDescription =>
      '飞控当前处于未初始化状态（MAV_STATE_UNINIT），这通常是由于PreArm检查失败导致。\n\n飞控可能会拒绝任务上传（返回MISSION_ACK type=15）。\n\n建议：\n• 检查并完成加速度计校准\n• 检查并完成罗盘校准（确保罗盘健康）\n• 等待GPS定位\n• 检查其他PreArm检查项\n\n是否仍然尝试上传？';

  @override
  String uploadMissionError(String error) {
    return '上传任务时发生错误: $error';
  }

  @override
  String get needAtLeast3Points => '至少需要3个点才能形成区域';

  @override
  String areaDrawingComplete(int count) {
    return '区域绘制完成，共$count个点';
  }

  @override
  String get clickMapToDrawArea => '請在地圖上點擊新增區域頂點（至少3個），完成後點擊底部「區域」按鈕產生航線';

  @override
  String get pleaseDrawAreaFirst => '请先绘制区域';

  @override
  String generatedWaypoints(int count) {
    return '已生成 $count 个航点';
  }

  @override
  String get missionEmptyCannotSave => '任务为空，无法保存';

  @override
  String get missionSaveSuccess => '任务保存成功';

  @override
  String get missionSaveFailed => '任务保存失败';

  @override
  String get missionLoadSuccess => '任务加载成功';

  @override
  String get missionLoadFailed => '任务加载失败或已取消';

  @override
  String get enterValidLatLon => '请输入有效的经纬度';

  @override
  String get latitudeRangeError => '纬度必须在-90到90之间';

  @override
  String get longitudeRangeError => '经度必须在-180到180之间';

  @override
  String parametersLoaded(int count) {
    return '已載入 $count 個參數';
  }

  @override
  String get notConnectedCannotRefresh => '未连接飞控，无法刷新参数';

  @override
  String get exitApp => '退出应用';

  @override
  String get exitConfirmDialogTitle => '退出確認';

  @override
  String get confirmExitApp => '確定要結束應用程式嗎？';

  @override
  String get exit => '退出';

  @override
  String get armed => '已解锁';

  @override
  String get disarmed => '已锁定';

  @override
  String get readyToArm => '準備解鎖';

  @override
  String get notReadyToArm => '未準備解鎖';

  @override
  String get mapFollowModeEnabled => '已开启地图跟随模式';

  @override
  String get mapFollowModeDisabled => '已关闭地图跟随模式';

  @override
  String get locatedToAircraft => '已定位到飛機位置';

  @override
  String get locatedToPhone => '已定位到手机位置';

  @override
  String get locatedToDefault => '已定位到默认位置（阳澄湖）';

  @override
  String get locationPermissionDenied => '定位權限被拒絕';

  @override
  String get satelliteMap => '影像图';

  @override
  String get tianditu => '天地图';

  @override
  String get googleMap => '谷歌地圖';

  @override
  String get gaodeMap => '高德地圖';

  @override
  String switchedTo(String layerName) {
    return '已切换到：$layerName';
  }

  @override
  String get communicationNotConnected => '通信未連接';

  @override
  String get lockCommandSent => '已发送锁定指令\n等待飞控确认...';

  @override
  String get lockCommandFailed => '发送锁定指令失败：连接未建立或发送错误';

  @override
  String get forceLockCommandSent => '已發送強制上鎖指令\n等待飛控確認...';

  @override
  String get unlockCommandSent => '已发送解锁指令\n等待飞控确认...';

  @override
  String get unlockCommandFailed => '发送解锁指令失败：连接未建立或发送错误';

  @override
  String get forceUnlockCommandSent => '已發送強制解鎖指令\n等待飛控確認...';

  @override
  String get notConnectedCannotMove => '未连接飞控，无法移动';

  @override
  String get protocolNotSupportedMove => '当前协议不支持移动功能（仅支持MAVLink）';

  @override
  String get guidedModeOptions => '引导模式选项';

  @override
  String get selectAction => '选择操作：';

  @override
  String get moveToHere => '移动到此处';

  @override
  String get pauseResume => '暂停/继续';

  @override
  String get orbitFlight => '环绕飞行';

  @override
  String get aircraftNotArmed => '未解锁请先解锁';

  @override
  String get cannotGetAircraftPosition => '无法获取飞机当前位置';

  @override
  String targetTooFar(String distance) {
    return '目标位置距离飞机${distance}km，超出5km限制\n请选择距离飞机5km以内的位置';
  }

  @override
  String targetPosition(String lat, String lon) {
    return '目标位置: $lat, $lon';
  }

  @override
  String distance(String distanceM, String distanceKm) {
    return '距离: ${distanceM}m (${distanceKm}km)';
  }

  @override
  String get enterTargetAltitude => '请输入目标高度（米，相对起飞点）：';

  @override
  String get altitudeExample => '例如: 50';

  @override
  String get altitudeMustBePositive => '高度必须大于0';

  @override
  String get setGuidedModeFailed => '设置GUIDED模式失败';

  @override
  String moveCommandSent(String lat, String lon, String alt, String dist) {
    return '移动指令已发送\n位置: $lat, $lon\n高度: ${alt}m\n距离: ${dist}m';
  }

  @override
  String get moveCommandFailed => '发送移动指令失败';

  @override
  String moveFailed(String error) {
    return '移动失败: $error';
  }

  @override
  String get rtlCommandSent => '返航命令已发送';

  @override
  String get rtlCommandFailed => '返航命令发送失败';

  @override
  String rtlFailed(String error) {
    return '返航失败: $error';
  }

  @override
  String get landCommandSent => '降落命令已发送';

  @override
  String get landCommandFailed => '降落命令发送失败';

  @override
  String landFailed(String error) {
    return '降落失败: $error';
  }

  @override
  String get enterTakeoffAltitude => '请输入目标高度（米，相对起飞点）：';

  @override
  String takeoffCommandSent(String alt) {
    return '起飞命令已发送\n目标高度: ${alt}m';
  }

  @override
  String get takeoffCommandFailed => '起飞命令发送失败';

  @override
  String takeoffFailed(String error) {
    return '起飞失败: $error';
  }

  @override
  String get pause => '暫停';

  @override
  String get resume => '继续';

  @override
  String pauseCommandSent(String action) {
    return '$action命令已发送';
  }

  @override
  String pauseCommandFailed(String action) {
    return '$action命令发送失败';
  }

  @override
  String pauseFailed(String action, String error) {
    return '$action失败: $error';
  }

  @override
  String centerPosition(String lat, String lon) {
    return '中心位置: $lat, $lon';
  }

  @override
  String get enterOrbitRadius => '请输入环绕半径（米）：';

  @override
  String get radiusExample => '例如: 50';

  @override
  String get radiusMustBePositive => '半径必须大于0';

  @override
  String orbitCommandSent(String lat, String lon, String radius) {
    return '环绕命令已发送\n中心: $lat, $lon\n半径: ${radius}m';
  }

  @override
  String get orbitCommandFailed => '环绕命令发送失败';

  @override
  String orbitFailed(String error) {
    return '环绕失败: $error';
  }

  @override
  String flightModeSwitchCommandSent(String mode) {
    return '已发送飞行模式切换指令: $mode\n等待飞控确认...';
  }

  @override
  String get flightModeSwitchCommandFailed => '发送飞行模式切换指令失败：连接未建立或发送错误';

  @override
  String get djiO3O4 => '大疆O3\\O4';

  @override
  String get snailVideoTransmitter => '蜗牛图传';

  @override
  String get analogVideoTransmitter => '模擬圖傳';

  @override
  String get analogVtxControlTitle => '模擬圖傳 VTX 控制';

  @override
  String get analogVtxControlPort => 'VTX 控制序列埠';

  @override
  String get analogVtxNotSupported => '當前韌體不支持 VTX 參數';

  @override
  String get analogVtxFrequency => '頻率 (MHz)';

  @override
  String analogVtxSerialConflict(int port, String protocol) {
    return '序列埠 $port 已被佔用（協議 $protocol），請更換 VTX 序列埠';
  }

  @override
  String get siyiReceiver => '思翼';

  @override
  String get confirmSetVideoTransmissionParameters => '确认设置图传参数';

  @override
  String videoTransmissionType(String type) {
    return '图传类型: $type';
  }

  @override
  String get confirmApplySettings => '确定要应用这些设置吗？';

  @override
  String get notConnectedCannotSetVideoTransmission => '未连接到飞控，无法设置图传参数';

  @override
  String videoTransmissionParametersSet(String type, int port) {
    return '图传参数已设置: $type, 端口$port';
  }

  @override
  String get notConnectedCannotSetTelemetryPort => '未连接到飞控，无法设置数传端口参数';

  @override
  String telemetryPortParametersSet(int port) {
    return '数传端口参数已设置: 端口$port';
  }

  @override
  String setRssiParametersFailed(String error) {
    return '设置RSSI参数失败: $error';
  }

  @override
  String get notConnectedCannotSetReceiverParameters => '未连接到飞控，无法设置接收机参数';

  @override
  String receiverParametersSet(String type, int port, String telemetryPort) {
    return '接收机参数已设置: $type, 端口$port$telemetryPort\n请断开USB连接，断电重启飞控以使RSSI配置生效';
  }

  @override
  String get loadingParameters => '正在加载参数...';

  @override
  String get noParameterData => '暂无参数数据\n请先加载参数';

  @override
  String serialPortProtocolSet(int portNum, String protocol) {
    return '串口$portNum協議已設置為$protocol';
  }

  @override
  String serialPortOptions(int portNum) {
    return '串口$portNum選項';
  }

  @override
  String serialPortOptionsUpdated(int portNum) {
    return '串口$portNum選項已更新';
  }

  @override
  String get helicopterSettings => '直升機設置';

  @override
  String get roverSettings => '車船設置';

  @override
  String get roverSettingsInMainMenu => '車船相關調參請開啟：飛控設定 → 快速設定 →「車船設定」分頁。';

  @override
  String get roverSteeringGuideFooter =>
      '與 ArduPilot `AP_MotorsUGV::frame_type` 一致：`FRAME_TYPE` 僅 0=預設/未定義、1=Omni3、2=OmniX、3=OmniPlus、4=Omni3Mecanum。前橋阿克曼、差速履帶等不屬於 4/5，請維持 0 並於「輸出」設定 SERVOn_FUNCTION（如 GroundSteering、Throttle）。';

  @override
  String get roverSteeringHint0 =>
      '預設/未定義 (0)：非全向 Omni 佈局（含常見阿克曼前輪轉向、差速履帶等）；維持此項並於輸出頁設定舵機/馬達功能。';

  @override
  String get roverSteeringHint1 => 'Omni3 (1)：三輪全向佈局，轉彎半徑小，可原地掉頭。';

  @override
  String get roverSteeringHint2 => 'OmniX (2)：四輪麥克納姆 X 型，可橫移、斜行並旋轉。';

  @override
  String get roverSteeringHint3 => 'OmniPlus (3)：四輪麥克納姆 Plus 型，與 X 型滾子方向組合不同。';

  @override
  String get roverSteeringHint4 =>
      'Omni3Mecanum (4)：三輪麥克納姆/全向組合；依 ArduPilot Rover 文件接線與 SERVO 功能。';

  @override
  String get roverFrameTypeList0 => '預設/未定義 (0)';

  @override
  String get roverFrameTypeList1 => 'Omni3 三輪全向 (1)';

  @override
  String get roverFrameTypeList2 => 'OmniX 四輪全向 X (2)';

  @override
  String get roverFrameTypeList3 => 'OmniPlus 四輪全向 Plus (3)';

  @override
  String get roverFrameTypeList4 => 'Omni3Mecanum 三輪麥克納姆 (4)';

  @override
  String get osdNoteRoverFirmware =>
      '車船（ArduRover）與其它 ArduPilot 載具共用同一套 OSD 參數命名，Mission Planner 亦無單獨「僅 Rover」的 OSD 資源包；條目是否可用取決於板載 OSD 與韌體編譯選項。';

  @override
  String get helicopterSettingsInMainMenu => '直升机专用设置可在主设置界面的\"直升机设置\"菜单中找到';

  @override
  String get hdVideoTransmissionType => '高清图传类型';

  @override
  String get videoTransmissionPortSettings => '图传端口设置';

  @override
  String portNumber(int port) {
    return '端口$port';
  }

  @override
  String get receiverType => '接收机类型';

  @override
  String get receiverPort => '接收机端口';

  @override
  String get telemetryPort => '数传端口';

  @override
  String get noneOption => '无';

  @override
  String get takeoffAltitude => '起飞高度';

  @override
  String get takeoffDistance => '起飞距离';

  @override
  String get takeoffLevelAltitude => '起飞平飞高度';

  @override
  String get takeoffLevelPitch => '起飞平飞俯仰角';

  @override
  String get meters => '米';

  @override
  String get degrees => '度';

  @override
  String get takeoffAltitudeDescription => '自动起飞时达到的目标高度';

  @override
  String get takeoffDistanceDescription => '固定翼模式下起飞滑跑的目标距离';

  @override
  String get takeoffLevelAltitudeDescription => '固定翼模式下起飞后平飞的目标高度';

  @override
  String get takeoffLevelPitchDescription => '固定翼模式下起飞后平飞的俯仰角度';

  @override
  String get confirmSetReceiverParameters => '确认设置接收机参数';

  @override
  String receiverClearOtherRcinPortsHint(String ports) {
    return '將清除以下串口 RCIN 配置: $ports';
  }

  @override
  String receiverTypeLabel(String type) {
    return '接收机类型: $type';
  }

  @override
  String receiverPortLabel(int port) {
    return '接收机端口: $port';
  }

  @override
  String telemetryPortLabel(int port) {
    return '数传端口: $port';
  }

  @override
  String get vistaSkyEnd => 'Vista天空端';

  @override
  String get takeoffMinAcceleration => '起飞最小加速度';

  @override
  String get rtlAltitude => '返航高度';

  @override
  String get rtlAltitudeReference => '返航高度参考系';

  @override
  String get finalLoiterAltitude => '最終盤旋高度:';

  @override
  String get takeoffMinAccelerationDescription => '固定翼模式下起飞所需的最小加速度';

  @override
  String get rtlAltitudeDescription => '返航模式下的目标高度（固定翼：0-1000米，默认100米）';

  @override
  String get rtlAltitudeReferenceDescription =>
      '返航高度参考系：0=相对HOME，1=相对地形（固定翼专用）';

  @override
  String get finalLoiterAltitudeDescription =>
      '最终盘旋高度（固定翼：0-1000米，0表示直接降落，默认0）';

  @override
  String get cmPerS2 => '厘米/秒²';

  @override
  String get takeoffMaxThrottle => '起飞最大油门';

  @override
  String get takeoffMaxThrottleDescription => '自动起飞时允许的最大油门百分比';

  @override
  String get rtlLoiterTime => '返航盘旋时间';

  @override
  String get rtlLoiterTimeDescription => '返航后在HOME上空盘旋时间（固定翼：0-3600秒，默认0）';

  @override
  String get autoLand => '自动降落';

  @override
  String get autoLandDescription =>
      '自动开始降落序列（固定翼：0=禁用，1=启用，2=仅在有DO_LAND_START任务项时启用）';

  @override
  String get descentSpeedDescription => '最终下降速度（固定翼：0.5-5米/秒，默认2米/秒）';

  @override
  String get rtlLoiterRadius => '返航盘旋半径';

  @override
  String get rtlLoiterRadiusDescription => '返航到达返航点后的盘旋半径（多旋翼）';

  @override
  String get loiterRadius => '盘旋半径';

  @override
  String get loiterRadiusDescription => '盘旋半径（固定翼单位为米，多旋翼单位为厘米）';

  @override
  String get navL1Period => '导航L1周期';

  @override
  String get navL1PeriodDescription => '固定翼模式下L1导航控制器的周期';

  @override
  String get centimeters => '厘米';

  @override
  String get metersPerSecond => '米/秒';

  @override
  String get metersOrCentimeters => '米/厘米';

  @override
  String get degreesPerSecond => '度/秒';

  @override
  String get percent => '%';

  @override
  String get secondsUnit => '秒';

  @override
  String get milliseconds => '毫秒';

  @override
  String get inputValue => '输入值';

  @override
  String get maxTiltAngle => '最大倾转角度';

  @override
  String get maxTiltAngleDescription => '倾转旋翼机电机的最大倾斜角度，确保在转换过程中不会超过安全角度';

  @override
  String get tiltRateUp => '倾转速率向上';

  @override
  String get tiltRateUpDescription => '倾转旋翼机电机的向上倾斜速率';

  @override
  String get tiltRateDown => '倾转速率向下';

  @override
  String get tiltRateDownDescription => '倾转旋翼机电机的向下倾斜速率';

  @override
  String get tiltMask => '倾转电机掩码';

  @override
  String get tiltMaskDescription =>
      '用于倾转旋翼机，指定哪些电机具有倾斜功能。位掩码：1=电机1, 2=电机2, 4=电机3, 8=电机4等';

  @override
  String get tiltType => '傾轉旋翼類型';

  @override
  String get tiltTypeDescription =>
      '傾轉旋翼類型（Q_TILT_MASK 非零時生效）：0=連續傾轉, 1=二態傾轉, 2=偏航矢量傾轉, 3=雙旋翼傾轉';

  @override
  String get tiltYawAngle => '傾轉偏航角度';

  @override
  String get tiltYawAngleDescription =>
      '垂直起降模式下傾轉舵機最小輸出對應的傾斜角度。需配合Q_TILT_TYPE=2使用，以啟用傾轉機（如傾轉四旋/三旋等）的偏航矢量控制；同時用於限制雙旋翼傾轉（Q_TILT_TYPE=3）在垂直起降模式下的前向運動範圍。';

  @override
  String get transitionTime => '转换时间';

  @override
  String get transitionTimeDescription => '从固定翼模式转换到旋翼模式（或反之）所需的时间';

  @override
  String get backTransitionTime => '反向转换时间';

  @override
  String get backTransitionTimeDescription => '从旋翼模式转换回固定翼模式所需的时间';

  @override
  String get transitionMaxPitch => '转换最大俯仰角';

  @override
  String get transitionMaxPitchDescription => '转换过程中的最大俯仰角度限制';

  @override
  String get transitionDeceleration => '转换减速度';

  @override
  String get transitionDecelerationDescription => '转换过程中的减速度';

  @override
  String get multirotorModeSpeed => '多旋翼模式速度';

  @override
  String get multirotorModeSpeedDescription => '从固定翼模式转换到多旋翼模式的最大空速';

  @override
  String get fixedWingModeSpeed => '固定翼模式速度';

  @override
  String get fixedWingModeSpeedDescription => '从多旋翼模式转换到固定翼模式的最小空速';

  @override
  String get fixedWingModeMinAltitude => '固定翼模式最小高度';

  @override
  String get fixedWingModeMinAltitudeDescription => '从多旋翼模式转换到固定翼模式的最小高度';

  @override
  String get verticalForwardAltitude => '垂直前飞高度';

  @override
  String get verticalForwardAltitudeDescription => '垂直前飞模式的高度';

  @override
  String get verticalForwardGain => '垂直前飞增益';

  @override
  String get verticalForwardGainDescription => '垂直前飞模式的增益系数';

  @override
  String get assistAngle => '辅助角度';

  @override
  String get assistAngleDescription => '固定翼模式下启用多旋翼辅助的最大俯仰角，超过此角度时启用多旋翼辅助';

  @override
  String get assistSpeed => '辅助速度';

  @override
  String get assistSpeedDescription => '固定翼模式下启用VTOL电机辅助的最小空速阈值';

  @override
  String get assistAltitude => '辅助高度';

  @override
  String get assistAltitudeDescription => '启用多旋翼辅助的高度阈值';

  @override
  String get assistDelay => '辅助延迟';

  @override
  String get assistDelayDescription => '启用多旋翼辅助的延迟时间';

  @override
  String get landSpeed => '降落速度';

  @override
  String get landSpeedDescription => 'VTOL模式下垂直降落时的下降速度';

  @override
  String get finalLandSpeed => '最终降落速度';

  @override
  String get finalLandSpeedDescription => 'VTOL模式下接近地面时的最终下降速度';

  @override
  String get finalLandAltitude => '最终降落高度';

  @override
  String get finalLandAltitudeDescription => '开始最终降落阶段的高度';

  @override
  String get landAngle => '降落角度';

  @override
  String get landAngleDescription => 'VTOL模式下降落时的最大俯仰角度';

  @override
  String get landAltitudeChangeRate => '降落高度变化率';

  @override
  String get landAltitudeChangeRateDescription => '降落过程中的高度变化率';

  @override
  String get landIceCut => '降落ICE切断';

  @override
  String get landIceCutDescription => '降落时是否切断ICE（内燃机）';

  @override
  String get idleAfterArm => '解锁后怠速';

  @override
  String get idleAfterArmDescription =>
      'MOT_SPIN_ARM / Q_M_SPIN_ARM 與 Mission Planner 一致為油門行程歸一化 0～1：例如 10%請輸入 0.1，勿輸入整十。若飛控誤存為約 10/15 請於參數頁÷100或於本頁改回小數後再儲存。';

  @override
  String get motorMinSpeed => '电机最小转速';

  @override
  String get motorMinSpeedDescription =>
      'MOT_SPIN_MIN / Q_M_SPIN_MIN（0～1）；例如 15%請輸入 0.15。勿誤填整數百分數以防油門過大。';

  @override
  String get motorMaxSpeed => '电机最大转速';

  @override
  String get motorMaxSpeedDescription =>
      'MOT_SPIN_MAX / Q_M_SPIN_MAX（0～1）；例如 95%請輸入 0.95。勿誤填整數以防映射錯誤。';

  @override
  String get hoverThrottle => '悬停油门值';

  @override
  String get hoverThrottleDescription =>
      'MOT_THST_HOVER / Q_M_THST_HOVER（0～1）；';

  @override
  String get hoverLearnTime => '懸停油門學習';

  @override
  String get hoverLearnTimeDescription =>
      '0=停用，1=飛行中僅學習（不寫入參數），2=學習並儲存至 Q_M_THST_HOVER';

  @override
  String get motorMinPwm => '电机最小PWM';

  @override
  String get motorMinPwmDescription => '电机的最小PWM值（通常1000）';

  @override
  String get motorMaxPwm => '电机最大PWM';

  @override
  String get motorMaxPwmDescription => '电机的最大PWM值（通常2000）';

  @override
  String get throttleCurveExpo => '油門曲線';

  @override
  String get throttleCurveExpoDescription => '油門曲線指數（0-1），影響中段油門靈敏度';

  @override
  String get yawHeadroom => '偏航餘量';

  @override
  String get yawHeadroomDescription => '偏航控制餘量（度/秒），保證偏航有足夠調節空間';

  @override
  String get rollRateMax => '橫滾最大速率';

  @override
  String get rollRateMaxDescription => '橫滾軸最大角速率（度/秒）';

  @override
  String get pitchRateMax => '俯仰最大速率';

  @override
  String get pitchRateMaxDescription => '俯仰軸最大角速率（度/秒）';

  @override
  String get yawRateMax => '偏航最大速率';

  @override
  String get yawRateMaxDescription => '偏航軸最大角速率（度/秒）';

  @override
  String get motorPwmType => '电机PWM类型';

  @override
  String get motorPwmTypeDescription => '电机PWM信号类型（如DSHOT、PWM等）';

  @override
  String get multirotorModeMaxAngle => '多旋翼模式最大角度';

  @override
  String get multirotorModeMaxAngleDescription => '多旋翼模式下的最大倾斜角度（值×100=实际角度）';

  @override
  String get multirotorModeMaxPitch => '多旋翼模式最大俯仰角';

  @override
  String get multirotorModeMaxPitchDescription => '多旋翼模式下的最大俯仰角度';

  @override
  String get multirotorModeAngle => '多旋翼模式角度';

  @override
  String get multirotorModeAngleDescription => '从固定翼模式转换到多旋翼模式的最大俯仰角';

  @override
  String get loiterSpeedDescription => 'VTOL模式下悬停时的水平移动速度';

  @override
  String get loiterRadiusVtol => '盘旋半径';

  @override
  String get loiterRadiusVtolDescription => 'VTOL模式下悬停时的盘旋半径';

  @override
  String get loiterMaxAcceleration => '盘旋最大加速度';

  @override
  String get loiterMaxAccelerationDescription => '盘旋模式下的最大加速度';

  @override
  String get loiterMaxAngle => '盘旋最大角度';

  @override
  String get loiterMaxAngleDescription => '盘旋模式下的最大倾斜角度';

  @override
  String get loiterBrakeAcceleration => '盘旋制动加速度';

  @override
  String get loiterBrakeAccelerationDescription => '盘旋制动时的加速度';

  @override
  String get loiterBrakeDelay => '盘旋制动延迟';

  @override
  String get loiterBrakeDelayDescription => '盘旋制动前的延迟时间';

  @override
  String get loiterBrakeJerk => '盘旋制动急动度';

  @override
  String get loiterBrakeJerkDescription => '盘旋制动时的急动度';

  @override
  String get loiterMinAltitude => '盘旋最小高度';

  @override
  String get loiterMinAltitudeDescription => '盘旋模式下的最小高度';

  @override
  String get loiterMaxAltitude => '盘旋最大高度';

  @override
  String get loiterMaxAltitudeDescription => 'VTOL模式下允许的最大悬停高度';

  @override
  String get rtlAltitudeVtol => '返航高度';

  @override
  String get rtlAltitudeVtolDescription => 'VTOL模式下返航时上升到的安全高度';

  @override
  String get rtlMinAltitude => '返航最小高度';

  @override
  String get rtlMinAltitudeDescription => '返航模式下的最小高度限制';

  @override
  String get rtlSpeed => '返航速度';

  @override
  String get rtlSpeedDescription => '返航模式下的目标空速';

  @override
  String get rtlMode => '返航模式';

  @override
  String get rtlModeDescription =>
      'Q_RTL_MODE（與韌體一致）：0=停用；1=啟用（進入 RTL 點半徑內切換 QRTL）；2=VTOL 進近；3=始終 QRTL';

  @override
  String get maxVerticalVelocity => '最大垂直速度';

  @override
  String get maxVerticalVelocityDescription => 'VTOL模式下允许的最大上升/下降速度';

  @override
  String get maxZAxisAcceleration => '最大Z轴加速度';

  @override
  String get maxZAxisAccelerationDescription => 'VTOL模式下允许的最大垂直加速度';

  @override
  String get waypointSpeedDescription => '航点导航模式下的水平移动速度';

  @override
  String get waypointSpeedUp => '航点上升速度';

  @override
  String get waypointSpeedUpDescription => '航点导航模式下的上升速度';

  @override
  String get waypointSpeedDown => '航点下降速度';

  @override
  String get waypointSpeedDownDescription => '航点导航模式下的下降速度';

  @override
  String get waypointRadius => '航点半径';

  @override
  String get waypointRadiusDescription => '航点导航时到达航点的半径（区别于盘旋半径）';

  @override
  String get waypointAcceleration => '航点加速度';

  @override
  String get waypointAccelerationDescription => '航点导航时的水平加速度';

  @override
  String get waypointZAxisAcceleration => '航点Z轴加速度';

  @override
  String get waypointZAxisAccelerationDescription => '航点导航时的垂直加速度';

  @override
  String get waypointJerk => '航点急动度';

  @override
  String get waypointJerkDescription => '航点导航时的急动度';

  @override
  String get waypointTerrainMargin => '航点地形边距';

  @override
  String get waypointTerrainMarginDescription => '航点导航时与地形的安全边距';

  @override
  String get degreesTimes100 => '度×100';

  @override
  String get cmPerS => '厘米/秒';

  @override
  String currentWingspan(String wingspan) {
    return '当前翼展: $wingspan';
  }

  @override
  String get tecsControl => 'TECS控制（能量管理系统）';

  @override
  String get tecsTimeConstant => 'TECS时间常数';

  @override
  String get tecsTimeConstantDescription => '总能量控制系统的时间常数';

  @override
  String get speedWeight => '速度权重';

  @override
  String get speedWeightDescription => 'TECS控制器中速度与高度的权重比例';

  @override
  String get maxPitchAngle => '最大俯仰角';

  @override
  String get maxPitchAngleDescription => '飞机允许的最大俯仰角度';

  @override
  String get minPitchAngle => '最小俯仰角';

  @override
  String get minPitchAngleDescription => '飞机允许的最小俯仰角度';

  @override
  String get maxClimbRate => '最大爬升率';

  @override
  String get maxClimbRateDescription => 'TECS允许的最大爬升速度';

  @override
  String get maxDescentRate => '最大下降率';

  @override
  String get maxDescentRateDescription => 'TECS允许的最大下降速度';

  @override
  String get altitudeControlFrequency => '高度控制频率';

  @override
  String get altitudeControlFrequencyDescription => 'TECS高度控制器的频率';

  @override
  String get navL1Damping => 'L1阻尼系数';

  @override
  String get navL1DampingDescription => 'L1导航控制器的阻尼系数';

  @override
  String get crossTrackIntegral => '交叉跟踪积分';

  @override
  String get crossTrackIntegralDescription => 'L1导航交叉跟踪的积分增益';

  @override
  String get maxRollAngle => '最大横滚角';

  @override
  String get maxRollAngleDescription => '飞机允许的最大横滚角度';

  @override
  String get angleMax => '自穩模式最大角度';

  @override
  String get angleMaxDescription => '自穩模式下允許的最大傾斜角度';

  @override
  String get pitchRateP => '俯仰速率P';

  @override
  String get pitchRatePDescription => '俯仰角速率控制的P增益';

  @override
  String get pitchRateI => '俯仰速率I';

  @override
  String get pitchRateIDescription => '俯仰角速率控制的I增益';

  @override
  String get pitchRateD => '俯仰速率D';

  @override
  String get pitchRateDDescription => '俯仰角速率控制的D增益';

  @override
  String get pitchRateFF => '俯仰速率前馈';

  @override
  String get pitchRateFFDescription => '俯仰角速率控制的前馈增益';

  @override
  String get pitchRateIMax => '俯仰速率I限制';

  @override
  String get pitchRateIMaxDescription => '俯仰角速率控制的积分限制';

  @override
  String get rollRateP => '横滚速率P';

  @override
  String get rollRatePDescription => '横滚角速率控制的P增益';

  @override
  String get rollRateI => '横滚速率I';

  @override
  String get rollRateIDescription => '横滚角速率控制的I增益';

  @override
  String get rollRateD => '横滚速率D';

  @override
  String get rollRateDDescription => '横滚角速率控制的D增益';

  @override
  String get rollRateFF => '横滚速率前馈';

  @override
  String get rollRateFFDescription => '横滚角速率控制的前馈增益';

  @override
  String get rollRateIMax => '横滚速率I限制';

  @override
  String get rollRateIMaxDescription => '横滚角速率控制的积分限制';

  @override
  String get pitchToServoP => '俯仰到舵机P';

  @override
  String get pitchToServoPDescription => '俯仰角到舵机输出的P增益';

  @override
  String get pitchTimeConstant => '俯仰时间常数';

  @override
  String get pitchTimeConstantDescription => '俯仰角到舵机输出的时间常数';

  @override
  String get pitchMaxRiseRate => '俯仰最大上升速率';

  @override
  String get pitchMaxRiseRateDescription => '俯仰舵机的最大上升速率';

  @override
  String get pitchMaxDescentRate => '俯仰最大下降速率';

  @override
  String get pitchMaxDescentRateDescription => '俯仰舵机的最大下降速率';

  @override
  String get rollToServoP => '横滚到舵机P';

  @override
  String get rollToServoPDescription => '横滚角到舵机输出的P增益';

  @override
  String get rollTimeConstant => '横滚时间常数';

  @override
  String get rollTimeConstantDescription => '横滚角到舵机输出的时间常数';

  @override
  String get rollMaxRate => '横滚最大速率';

  @override
  String get rollMaxRateDescription => '横滚舵机的最大速率';

  @override
  String get yawRollCoordination => '偏航橫滾協調';

  @override
  String get yawRollCoordinationDescription => '偏航控制中橫滾協調的比例';

  @override
  String get yawIntegral => '偏航积分';

  @override
  String get yawIntegralDescription => '偏航控制的積分增益';

  @override
  String get yawDamping => '偏航阻尼';

  @override
  String get yawDampingDescription => '偏航控制的阻尼系数';

  @override
  String get yawIMax => '偏航I限制';

  @override
  String get yawIMaxDescription => '偏航控制的积分限制';

  @override
  String get pidRateControl => 'PID速率控制（俯仰和横滚速率PID）';

  @override
  String currentFrameType(String type) {
    return '当前机架类型: $type';
  }

  @override
  String get frameTypeNotSet => '机架类型未设置';

  @override
  String unknownFrameType(int value) {
    return '未知 ($value)';
  }

  @override
  String inferredSize(String label, String range) {
    return '推断尺寸: $label ($range)';
  }

  @override
  String get sizeCategory => '尺寸分类';

  @override
  String get configurePresetParameters => '配置预设参数';

  @override
  String recommended(String value) {
    return '推荐: $value';
  }

  @override
  String get autoDetecting => '自动检测中...';

  @override
  String get pleaseSelectFlightControllerModel => '请先选择飞控型号';

  @override
  String get flightControllerManualNotAvailable => '该飞控暂未提供飞控说明书';

  @override
  String get redetect => '重新检测';

  @override
  String get missionSimHudTitle => '任務模擬';

  @override
  String get missionSimStatePaused => '暫停';

  @override
  String get missionSimStateRunning => '運行中';

  @override
  String get missionSimHudWp => '航點';

  @override
  String get missionSimHudGs => '地速';

  @override
  String get missionSimHudAlt => '高度';

  @override
  String get missionSimHudTime => '時間';

  @override
  String get missionSimHudProgress => '進度';

  @override
  String get missionSimPreviewNote => '預覽提示';

  @override
  String get missionSimCompletedHint => '模擬完成';

  @override
  String get missionSimNoPath => '無路徑';

  @override
  String get missionSimFlightTitle => '飛行模擬';

  @override
  String get missionSimVehicle => '載具類型';

  @override
  String get missionSimVehicleMultirotor => '多旋翼';

  @override
  String get missionSimVehicleFixedWing => '固定翼';

  @override
  String get missionSimVehicleVtol => '垂起';

  @override
  String missionSimSpeedMultiplier(Object multiplier) {
    return '${multiplier}x 速度';
  }

  @override
  String get missionSimResume => '繼續';

  @override
  String get missionSimPause => '暫停';

  @override
  String get missionSimFollowMap => '跟隨地圖';

  @override
  String get missionSimStart => '開始模擬';

  @override
  String get missionSimStop => '停止';

  @override
  String get missionSimReset => '重置';

  @override
  String get missionInsertTakeoffLoiter => '插入起飛盤旋';

  @override
  String get missionInsertLandingLoiter => '插入降落盤旋';

  @override
  String get missionInsertFixedWingLandingPattern => '插入固定翼著陸航線';

  @override
  String get missionSimToolbar => '模擬工具欄';

  @override
  String missionLoiterTemplateInserted(Object template) {
    return '已插入 $template';
  }

  @override
  String get missionFixedWingLandingDistanceTooSmall => '著陸距離過小';

  @override
  String get missionFixedWingLandingInvalidOptionalAlt => '可選高度輸入無效';

  @override
  String get missionFixedWingLandingPatternSubtitle => '設定固定翼著陸航線';

  @override
  String get missionLatitudeShort => '緯度';

  @override
  String get missionLongitudeShort => '經度';

  @override
  String get missionFixedWingLandingFinalApproachBearing => '最後進近航向（度）';

  @override
  String get missionFixedWingLandingDistLandToApproach => '著陸點到進近點距離（公尺）';

  @override
  String get missionFixedWingLandingDistApproachToPreApproach =>
      '進近點到預進近點距離（公尺）';

  @override
  String get missionFixedWingLandingCollinearHint => '著陸點/進近點/預進近點建議盡量共線';

  @override
  String get missionLandingLoiterAltLabel => '降落盤旋高度（公尺）';

  @override
  String get missionLoiterRadiusLabel => '盤旋半徑（公尺）';

  @override
  String get missionLoiterClockwise => '順時針';

  @override
  String get missionFixedWingLandingHeadingToNext => '飛向下一點航向（度）';

  @override
  String get missionFixedWingLandingXtrackLabel => '橫向偏差限制（公尺）';

  @override
  String get missionFixedWingLandingPreLoiterTitle => '預著陸盤旋';

  @override
  String get missionFixedWingLandingPreLoiterSubtitle => '在最後進近前可選盤旋';

  @override
  String get missionFixedWingLandingPreLoiterDistance => '預盤旋偏移距離（公尺）';

  @override
  String get missionFixedWingLandingPreLoiterTurns => '預盤旋圈數';

  @override
  String get missionFixedWingLandingPreLoiterAltOptional => '預盤旋高度（可選，公尺）';

  @override
  String get missionLandAbortAltLabel => '復飛高度（公尺）';

  @override
  String get missionTakeoffLoiterSheetTitle => '起飛盤旋設定';

  @override
  String get missionLandingLoiterSheetTitle => '降落盤旋設定';

  @override
  String get missionTakeoffLoiterSheetSubtitle => '設定起飛後可選盤旋參數';

  @override
  String get missionLandingLoiterSheetSubtitle => '設定降落前盤旋與復飛參數';

  @override
  String get missionTakeoffClimbAltLabel => '起飛爬升高度（公尺）';

  @override
  String get missionTakeoffLoiterAltLabel => '起飛盤旋高度（公尺）';

  @override
  String get missionTakeoffLoiterNorthOffsetLabel => '起飛盤旋北向偏移（公尺）';

  @override
  String get missionOptionalWgs84Title => '可選 WGS84 座標';

  @override
  String get missionLandingLoiterSouthOffsetLabel => '降落盤旋南向偏移（公尺）';

  @override
  String get frameClass => '机架类别';

  @override
  String currentValueInvalid(String value) {
    return '当前值: $value (无效)';
  }

  @override
  String get pleaseSelect => '请选择';

  @override
  String get descriptionLabel => '说明';

  @override
  String get pendingSupport => '待支持';

  @override
  String get frameTypeSettingDescription =>
      '机架类型设置会影响飞控的控制参数和飞行特性。请根据实际使用的机架类型进行选择。';

  @override
  String get singleEngineTail => '单发平尾';

  @override
  String get singleEngineVTail => '单发V尾';

  @override
  String get singleEngineFlyingWing => '单发飞翼';

  @override
  String get dualEngineTail => '双发平尾';

  @override
  String get dualEngineVTail => '双发V尾';

  @override
  String get twoAxisTilt => '两轴倾转';

  @override
  String get singleEngineFixedWing => '单发固定翼';

  @override
  String get dualEngineFixedWing => '双发固定翼';

  @override
  String get vtolFixedWing => '垂起固定翼';

  @override
  String get singleEngineTailDescription =>
      '单发平尾固定翼：\n\n接口说明：\n- 主翼：2个舵机（副翼控制）\n- 尾翼：2个舵机（升降舵和方向舵）\n- 发动机：1个电机/引擎\n- 适用场景：标准固定翼飞机，适合初学者';

  @override
  String get singleEngineVTailDescription =>
      '单发V尾固定翼：\n\n接口说明：\n- 主翼：2个舵机（副翼控制）\n- V尾：2个舵机（混合控制升降和方向）\n- 发动机：1个电机/引擎\n- 适用场景：V型尾翼设计，结构简洁';

  @override
  String get singleEngineFlyingWingDescription =>
      '单发飞翼固定翼：\n\n接口说明：\n- 飞翼：2-4个舵机（升降副翼混合控制）\n- 发动机：1个电机/引擎\n- 适用场景：无尾翼设计，低阻力，适合高速飞行';

  @override
  String get dualEngineTailDescription =>
      '双发平尾固定翼：\n\n接口说明：\n- 主翼：2个舵机（副翼控制）\n- 尾翼：2个舵机（升降舵和方向舵）\n- 发动机：2个电机/引擎（左右各一）\n- 适用场景：双发设计，推力更大，适合大型固定翼';

  @override
  String get dualEngineVTailDescription =>
      '双发V尾固定翼：\n\n接口说明：\n- 主翼：2个舵机（副翼控制）\n- V尾：2个舵机（混合控制升降和方向）\n- 发动机：2个电机/引擎（左右各一）\n- 适用场景：双发V尾设计，结合双发推力和V尾优势';

  @override
  String get twoAxisTiltDescription =>
      '两轴倾转固定翼：\n\n接口说明：\n- 倾转旋翼：2个可倾转电机（机翼两侧）\n- 主翼：2个舵机（副翼控制）\n- 适用场景：简化倾转设计，垂直起降+固定翼飞行';

  @override
  String get detectedVtolMode => '检测到垂起模式';

  @override
  String fcInVtolMode(String frameType) {
    return '当前飞控处于垂起模式（Q_ENABLE = 1）。\n\n要设置$frameType固定翼参数，请按以下步骤操作：\n';
  }

  @override
  String get step1DisableQEnable => '1. 点击下方按钮设置 Q_ENABLE = 0';

  @override
  String get step2WaitReboot => '2. 等待飞控重启（约10-30秒）';

  @override
  String step3ClickAgain(String frameType) {
    return '3. 重启完成后，请再次点击\"$frameType\"进行参数写入\n\n';
  }

  @override
  String get setQEnableToZero => '是否现在设置 Q_ENABLE = 0？';

  @override
  String settingQEnableFailed(String error) {
    return '设置Q_ENABLE失败: $error';
  }

  @override
  String willSetServoFunctions(String functions) {
    return '将设置以下舵机功能：\n\n$functions';
  }

  @override
  String get cannotGetConfiguration => '无法获取配置';

  @override
  String parametersSetSuccessfully(String frameType, String summary) {
    return '$frameType参数设置成功！\n\n$summary';
  }

  @override
  String parameterSettingFailed(String error) {
    return '参数设置失败: $error';
  }

  @override
  String get notConnectedCannotSetParameters => '未連接，無法設置參數';

  @override
  String get fcRebootComplete => '飞控重启完成，正在自动加载最新参数...';

  @override
  String get rebootTimeout => '等待重启超时，请手动检查连接状态并刷新参数';

  @override
  String servoChannelsSet(int success, int total) {
    return '舵机通道已设置（$success/$total）';
  }

  @override
  String flightModePresetSet(int count) {
    return '飞行模式预设已设置（$count个）';
  }

  @override
  String powerPresetSet(int count) {
    return '电源设置预设已设置（$count个）';
  }

  @override
  String failsafePresetSet(int count) {
    return '失控保护预设已设置（$count个）';
  }

  @override
  String servoChannelsSetCount(int count) {
    return '舵机通道已设置（$count）';
  }

  @override
  String preArmParametersSet(int count) {
    return 'PreArm必需参数已设置（$count/3）';
  }

  @override
  String pidPresetSet(int count) {
    return 'PID参数预设已设置（$count个）';
  }

  @override
  String armingPresetSet(int count) {
    return '解锁安全预设已设置（$count个）';
  }

  @override
  String navigationPresetSet(int count) {
    return '导航参数预设已设置（$count个）';
  }

  @override
  String get needToEnableVtol => '需要先启用垂起功能';

  @override
  String get qEnableNotSetToOne => '检测到Q_ENABLE参数未设置为1。\n\n';

  @override
  String get pleaseFollowSteps => '请按以下步骤操作：\n';

  @override
  String get step1SetQEnableToOne => '1. 将 Q_ENABLE 设置为 1';

  @override
  String step3ClickAgainVtol(String frameType) {
    return '3. 重启完成后，请再次点击\"$frameType\"进行参数写入\n\n';
  }

  @override
  String get setQEnableToOne => '是否现在设置Q_ENABLE = 1？';

  @override
  String get y3VtolTail => 'Y3垂起(平尾)';

  @override
  String get y3VtolVTail => 'Y3垂起(V尾)';

  @override
  String get fourPlusOneVtol => '4+1垂起（平尾）';

  @override
  String get fourPlusTwoTilt => '4+2倾转';

  @override
  String get y3VtolTailDescription =>
      'Y3垂起(平尾)固定翼：\n\n介面說明：\n- 垂直起降：3個電機（Y型佈局）\n- 主翼：2個舵機（副翼控制）\n- 尾翼：2個舵機（升降舵和方向舵）\n- 推進：1個電機/引擎（尾部）\n- 傾轉：2個傾轉舵機\n- 適用場景：垂直起降，無需跑道，適合複雜地形';

  @override
  String get y3VtolVTailDescription =>
      'Y3垂起(V尾)固定翼：\n\n介面說明：\n- 垂直起降：3個電機（Y型佈局）\n- 主翼：2個舵機（副翼控制）\n- V尾：2個舵機（混合控制升降和方向）\n- 適用場景：Y3型垂直起降+V尾固定翼巡航';

  @override
  String get fourPlusOneVtolDescription =>
      '4+1垂起（平尾）固定翼：\n\n介面說明：\n- 垂直起降：4個電機（四旋翼佈局）\n- 主翼：2個舵機（副翼控制）\n- 尾翼：2個舵機（升降舵+方向舵）\n- 推進：1個電機/引擎（尾部推進）\n- 適用場景：四旋翼垂直起降+固定翼巡航，兼顧兩種模式優勢';

  @override
  String get fourPlusTwoTiltDescription =>
      '4+2傾轉（平尾）固定翼：\n\n介面說明：\n- 垂直起降：4個電機（前兩個傾轉，後兩個固定）\n- 主翼：2個舵機（副翼控制）\n- 尾翼：2個舵機（升降舵和方向舵）\n- 適用場景：傾轉旋翼設計，垂直起降+固定翼巡航';

  @override
  String get cannotSendRebootCommand => '无法发送重启命令，请检查连接状态';

  @override
  String frameParameterConfigNotImplemented(String frameType) {
    return '$frameType 參數設定功能待實現';
  }

  @override
  String get notConnectedCannotReboot => '未连接，无法重启飞控';

  @override
  String get cannotRebootDuringCalibration => '校準進行中，請先取消或完成校準後再重啟飛控。';

  @override
  String get rebootCommandFailed => '重启命令发送失败';

  @override
  String fcRebootCompleteReloadParams(String frameType) {
    return '飞控重启完成，正在自动加载参数...\n\n请再次点击\"$frameType\"进行参数写入';
  }

  @override
  String get rebootTimeoutCheckConnection => '等待重启超时，请手动检查连接状态';

  @override
  String get cannotGetPresetConfig => '无法获取该机架类型的预设配置';

  @override
  String get willApplyPresetParameters => '将应用以下预设参数：';

  @override
  String get apply => '应用';

  @override
  String get baseParameters => '基础参数';

  @override
  String get motorParameters => '电机参数';

  @override
  String get filterParameters => '滤波器参数';

  @override
  String get safetyParameters => '安全参数';

  @override
  String get pidParameters => 'PID参数';

  @override
  String get pidNoSuggestedParametersForExport => '沒有可匯出的建議參數';

  @override
  String get pidTemporaryFileCreatedAndOpenAttempted => '已產生暫存檔並嘗試開啟';

  @override
  String pidExportFailed(String error) {
    return '匯出失敗: $error';
  }

  @override
  String get pidNoWritableFinalSuggestions => '沒有可寫入的最終建議參數，或目前正在寫入中';

  @override
  String get pidCrsfNotSupportParameterWrite => 'CRSF 協議不支援參數寫入';

  @override
  String get pidFcNotConnectedConnectMavlinkFirst =>
      '飛控未連線，請先透過 MAVLink 連線後再寫入';

  @override
  String pidTotalItems(int count) {
    return '\n... 共 $count 項';
  }

  @override
  String get pidConfirmWriteToFlightController => '確認寫入飛控';

  @override
  String pidWriteToFcRiskPrompt(int count, String preview) {
    return '將透過 MAVLink 向目前連線的飛控寫入 $count 項最終建議參數（RAM 立即生效）。\n\n請再次確認機型、連線狀態與參數值，錯誤寫入可能帶來飛行風險。\n\n預覽：\n$preview';
  }

  @override
  String get pidConfirmWrite => '確認寫入';

  @override
  String get pidFcNotConnectedCannotWrite => '飛控未連線，無法寫入';

  @override
  String get navigationParameters => '导航参数';

  @override
  String get armingParameters => '解锁参数';

  @override
  String get multirotorLabel => '多旋翼 (Multirotor)';

  @override
  String get fixedWingLabel => '固定翼 (Fixed Wing)';

  @override
  String get helicopterLabel => '直升机 (Helicopter)';

  @override
  String get roverLabel => '无人车 (Rover)';

  @override
  String get boatLabel => '无人船 (Boat)';

  @override
  String get submarineLabel => '潜艇 (Submarine)';

  @override
  String presetParametersAppliedSuccessfully(int count) {
    return '预设参数应用成功（共$count个参数）';
  }

  @override
  String presetParametersPartiallyApplied(int success, int fail) {
    return '预设参数部分应用成功（成功：$success，失败：$fail）';
  }

  @override
  String get mapSource => '地圖源';

  @override
  String get tiandituMap => '天地圖';

  @override
  String get tiandituMapDescription => '使用天地圖作為地圖源';

  @override
  String get googleMapDescription => '使用谷歌地圖作為地圖源';

  @override
  String get gaodeMapDescription => '使用高德地圖作為地圖源';

  @override
  String get layerType => '圖層類型';

  @override
  String get satelliteImage => '影像圖（衛星圖）';

  @override
  String get satelliteImageDescription => '顯示衛星影像';

  @override
  String get vectorMapDescription => '顯示向量地圖';

  @override
  String get cacheSettings => '快取設定';

  @override
  String get enableOfflineMapCache => '啟用離線地圖快取';

  @override
  String get offlineMapCacheEnabled => '已啟用：瀏覽過的地圖區域會自動快取，無網路時可用';

  @override
  String get offlineMapCacheDisabled => '已停用：地圖將直接從網路載入，不儲存快取';

  @override
  String get offlineMapCacheEnabledMessage => '已啟用離線地圖快取';

  @override
  String get offlineMapCacheDisabledMessage => '已停用離線地圖快取';

  @override
  String get feidanGroundStation => 'AGC GCS';

  @override
  String get version => '版本';

  @override
  String get buildNumber => '建構版本';

  @override
  String get loading => '載入中…';

  @override
  String get copyright => '版權所有';

  @override
  String get feidanTechnologyCompany => '蘇州飛蛋科技有限公司';

  @override
  String get contactUs => '聯絡我們';

  @override
  String get officialWebsite => '官方網站';

  @override
  String get view => '查看';

  @override
  String get bluetoothConnection => '藍牙連線';

  @override
  String get linkProtocol => '鏈路協議';

  @override
  String get autoDetect => '自動偵測';

  @override
  String get forceCrsfElrs => '強制 CRSF (ELRS)';

  @override
  String get forceMavlink2 => '強制 MAVLink2';

  @override
  String get searching => '搜尋中...';

  @override
  String get search => '搜尋';

  @override
  String get rename => '重新命名';

  @override
  String get noDevicesFound => '未找到裝置';

  @override
  String get pleaseEnableBluetooth => '請開啟藍牙';

  @override
  String get selectConnectionMethod => '選擇連線方式';

  @override
  String get connectionStatus => '連線狀態';

  @override
  String get disconnecting => '斷開中...';

  @override
  String get connecting => '連線中...';

  @override
  String get deviceNotPaired => '裝置未配對，正在自動配對...';

  @override
  String get classicBluetoothConnectionSuccess => '經典藍牙連線成功';

  @override
  String get classicBluetoothConnectionFailed => '經典藍牙連線失敗';

  @override
  String get bluetoothConnectionSuccess => '藍牙連線成功';

  @override
  String get bluetoothConnectionFailed => '藍牙連線失敗';

  @override
  String get classicBluetoothShort => '經典藍牙';

  @override
  String get bluetoothPermissionRequiredReadPaired =>
      '讀取已配對裝置需要藍牙權限。\n\n請在系統設定中授予藍牙權限後重試。';

  @override
  String get bluetoothPermissionRequiredScanDevices =>
      '掃描裝置需要藍牙權限（Android 12+ 需要藍牙掃描/連線權限）。\n\n請在系統設定中授予藍牙權限後重試。';

  @override
  String get sppBluetoothConnectionFailedDetailed =>
      'SPP 藍牙連線失敗。\n\n可能原因：\n1. 裝置不支援 SPP 服務或連接埠不正確\n2. 裝置距離過遠或存在干擾\n3. 裝置需要特定初始化流程\n4. Windows 藍牙驅動異常\n5. 裝置被其他應用佔用';

  @override
  String sppBluetoothConnectionException(String error) {
    return 'SPP 藍牙連線異常：$error\n\n可能原因：\n1. 裝置已被系統佔用\n2. 裝置不支援 SPP 服務';
  }

  @override
  String get devicePairingFailedRetry => '裝置配對失敗，請檢查裝置是否可配對後重試。';

  @override
  String deviceLabel(String id) {
    return '設備: $id';
  }

  @override
  String get deviceAliasHint => '備註名（留空則使用裝置名稱）';

  @override
  String get devicePairingFailed => '裝置配對失敗，請檢查裝置是否可配對或重新嘗試';

  @override
  String currentFlightControllerSerialConfig(String port) {
    return '當前飛控串口設定 ($port)';
  }

  @override
  String get mismatch => '不匹配';

  @override
  String get shouldBeMavlink2 => '應設為MAVLink2';

  @override
  String get refreshDevices => '重新整理裝置';

  @override
  String get bluetooth => '藍牙';

  @override
  String get usbConnectionShort => 'USB 連線';

  @override
  String get usbSerialConnection => 'USB 串口連線';

  @override
  String get noSerialDevicesFound => '未找到串口裝置。請確保裝置已連線並安裝了正確的驅動程式。';

  @override
  String get refreshSerialDeviceListFailed => '重新整理串口裝置清單失敗';

  @override
  String get hostAddress => '主機位址';

  @override
  String get tcpConnectionTitle => 'TCP 連線';

  @override
  String get udpConnectionTitle => 'UDP 連線';

  @override
  String get udpMode => 'UDP 模式';

  @override
  String get multiDeviceAdditionalTcpConnection => '多設備：附加 TCP/UDP 連線';

  @override
  String get addAsMultiDeviceConnection => '新增為多設備連線';

  @override
  String get multiDeviceAdditionalSerialConnection => '多設備：附加串口連線';

  @override
  String get addAsMultiDeviceSerialConnection => '新增為多設備串口';

  @override
  String get pleaseEnterValidHostAndPort => '請輸入有效的主機位址與連接埠';

  @override
  String addedHostPort(String hostPort) {
    return '已新增 $hostPort';
  }

  @override
  String get addFailed => '新增失敗';

  @override
  String get tcpConnectionSuccess => 'TCP 連線成功';

  @override
  String get tcpConnectionFailed => 'TCP 連線失敗';

  @override
  String get dtuCloudConnectionTitle => '4G 數傳';

  @override
  String get dtuCloudLoginRequired => '請先登入 AGC 帳號後再使用 4G 數傳';

  @override
  String get dtuCloudManageImei => '管理 IMEI 綁定';

  @override
  String get dtuCloudSelectImei => '選擇 IMEI';

  @override
  String get dtuCloudNoBinding => '尚未綁定 IMEI，請先新增';

  @override
  String get dtuCloudConnectionSuccess => '4G 數傳連線成功';

  @override
  String get dtuCloudConnectionFailed => '4G 數傳連線失敗';

  @override
  String get dtuCloudDtuOnline => 'DTU 在線';

  @override
  String get dtuCloudDtuOffline => 'DTU 離線';

  @override
  String get dtu4gSettingsTitle => '4G 數傳 / 定位器';

  @override
  String get dtu4gSettingsSubtitle => '管理 IMEI 與 4G 模組';

  @override
  String get dtu4gConnectionSection => '連線';

  @override
  String get dtu4gConnectMode => '連線模式';

  @override
  String get dtu4gModeTelemetry => '數傳 + 定位';

  @override
  String get dtu4gModeLocatorOnly => '僅定位';

  @override
  String get dtu4gSwitchConnectionTitle => '切換為 4G 連線？';

  @override
  String dtu4gSwitchConnectionMessage(String linkType) {
    return '目前已透過 $linkType 連線飛控，連線 4G 數傳/定位器將中斷該連線。是否繼續？';
  }

  @override
  String get dtu4gAgcSessionInUse => '已有其他用戶端占用 4G 數傳，請先斷開或改用「僅定位」';

  @override
  String get dtu4gAgcSessionInUseTitle => '4G 數傳正在使用中';

  @override
  String get dtu4gAgcSessionInUseMessage =>
      '已有其他用戶端正在使用此設備的 4G 數傳。是否中斷對方連線，並在本設備上連線？';

  @override
  String get dtu4gAgcSessionReplace => '中斷並連線';

  @override
  String get dtu4gSerialBridgeTitle => '序列埠橋接（Windows）';

  @override
  String get dtu4gSerialBridgeEnable => '啟用虛擬序列埠透傳';

  @override
  String get dtu4gSerialBridgeInternalPort => 'AGC 佔用埠（com0com 配對之一）';

  @override
  String get dtu4gSerialBridgeExternalPort => '第三方軟體連接埠（配對另一端）';

  @override
  String get dtu4gSerialBridgePassthroughHint =>
      '開啟後 AGC 暫停飛控數傳解析，請將 Mission Planner / INAV Configurator 連接到上方「第三方埠」。4G 延遲高於 USB。';

  @override
  String get dtu4gSerialBridgeNeedTelemetry => '請先以「數傳 + 定位」模式連接 4G';

  @override
  String get dtu4gSerialBridgeAssistConflict => '遠程協助佔用中，無法開啟序列埠橋接';

  @override
  String get dtu4gSerialBridgeActive => '序列埠橋接已開啟';

  @override
  String get dtu4gSerialBridgeProbeOk => '埠可用';

  @override
  String get dtu4gSerialBridgeProbeFail => '無法打開埠，請安裝 com0com 並配置配對 COM';

  @override
  String get dtu4gSerialBridgeStartFailed => '序列埠橋接啟動失敗';

  @override
  String get dtu4gSerialBridgeTestPort => '檢測埠';

  @override
  String dtu4gSerialBridgePortNotFound(String port) {
    return '無法打開 $port：系統中不存在該 COM 口。請安裝 com0com 並配置 COM10/COM11 配對。';
  }

  @override
  String get dtu4gSerialBridgeCom0comMissing =>
      '未檢測到 com0com 驅動程式。請重新運行 AGC 安裝程序並勾選「4G 序列埠橋接」，或手動安裝 com0com。';

  @override
  String dtu4gSerialBridgePortBusy(String port) {
    return '無法打開 $port：埠被其他程序佔用。';
  }

  @override
  String get dtu4gSerialBridgeCom0comInstallHint =>
      '安裝時勾選「4G 序列埠橋接」，或以管理員運行 scripts\\install_com0com_pair.ps1 配置 COM 配對。';

  @override
  String get dtuRemoteAssistTitle => '遠程協助';

  @override
  String get dtuRemoteAssistHostTab => '被遠程協助';

  @override
  String get dtuRemoteAssistRemoteTab => '遠程協助他人';

  @override
  String get dtuRemoteAssistVerifyCode => '驗證碼';

  @override
  String get dtuRemoteAssistVerifyPolicy => '驗證碼有效期';

  @override
  String get dtuRemoteAssistPolicyOnce => '單次';

  @override
  String get dtuRemoteAssistPolicyToday => '今日';

  @override
  String get dtuRemoteAssistPolicyPermanent => '永久';

  @override
  String get dtuRemoteAssistPolicyPermanentWarning => '永久驗證碼洩露風險較高，建議優先使用「單次」。';

  @override
  String get dtuRemoteAssistEnable => '開啟遠程協助';

  @override
  String get dtuRemoteAssistRevoke => '復原遠程協助';

  @override
  String get dtuRemoteAssistShareHint => '請將 IMEI 與驗證碼告知對方';

  @override
  String get dtuRemoteAssistActive => '遠程協助已開啟';

  @override
  String get dtuRemoteAssistInactive => '未開啟遠程協助';

  @override
  String get dtuRemoteAssistRemoteConnected => '已有遠程方連接';

  @override
  String get dtuRemoteAssistConnectRemote => '連接遠程設備';

  @override
  String get dtuRemoteAssistDisconnectAllTitle => '斷開當前連接？';

  @override
  String get dtuRemoteAssistDisconnectAllMessage =>
      '遠程協助前須斷開本機全部飛控/數傳連接（含藍牙、USB、TCP、UDP、4G）。是否繼續？';

  @override
  String get dtuRemoteAssistDisconnectAndConnect => '斷開全部並連接';

  @override
  String get dtuRemoteAssistConnectionSuccess => '遠程協助連接成功';

  @override
  String get dtuRemoteAssistConnectionFailed => '遠程協助連接失敗';

  @override
  String get dtuRemoteAssistInvalidVerifyCode => '驗證碼錯誤或已失效';

  @override
  String get dtuRemoteAssistNotEnabled => '對方未開啟遠程協助';

  @override
  String get dtuRemoteAssistKickedLocal => '遠程方已連接，本機 4G 數傳已斷開';

  @override
  String get dtuRemoteAssistInProgress => '遠程協助中';

  @override
  String get remoteAssistGuestConnected => '遠程已連接';

  @override
  String get remoteConnectionTitle => '遠程連接';

  @override
  String get dtuRemoteAssistDisconnectRemote => '斷開遠程';

  @override
  String get dtuRemoteAssistDisconnected => '已斷開遠程協助';

  @override
  String get dtuRemoteAssistOpenFrom4g => '遠程協助調參';

  @override
  String get remoteAssistModeMavlink => '通用 MAVLink';

  @override
  String get remoteAssistModeDtu4g => '4G 模塊';

  @override
  String get remoteAssistConnectFcFirst => '請先連接飛控（USB/藍牙/TCP/UDP）後再開啟遠程協助';

  @override
  String get remoteAssistSessionIdLabel => 'Session ID';

  @override
  String get remoteAssistSessionIdInvalid => 'Session ID 無效';

  @override
  String get remoteAssistSessionIdCopied => 'Session ID 已複製';

  @override
  String get remoteAssistShareSessionHint => '請將 Session ID 與驗證碼告知對方';

  @override
  String get remoteAssistWaitingGuest => '遠程協助已開啟，等待協助方連接…';

  @override
  String get remoteAssistStreaming => '協助方已連接，數據傳輸中';

  @override
  String get remoteAssistMenuSubtitle => '通用 MAVLink / 4G 模塊遠程協助';

  @override
  String remoteAssistSessionPrefix(String sessionId) {
    return 'Session: $sessionId';
  }

  @override
  String get dtuRemoteOnline => '遠程在線';

  @override
  String dtuRemoteIdLabel(String id) {
    return '遠程ID $id';
  }

  @override
  String get dtuRemoteAssistHostWarningTitle => '設備正在被遠程協助';

  @override
  String dtuRemoteAssistHostWarningMessage(String guestId) {
    return '您的飛控正由遠程用戶（ID: $guestId）連接調參。若非您本人操作，請立即斷開遠程連接或復原協助驗證碼。';
  }

  @override
  String dtuRemoteAssistHostWarningBanner(String guestId) {
    return '遠程協助中 · 遠程ID $guestId。若非本人操作請立即斷開。';
  }

  @override
  String get dtuRemoteAssistRevokeRemoteSession => '斷開遠程連接';

  @override
  String dtu4gConnectedSummary(String mode) {
    return '已連線 · $mode';
  }

  @override
  String get dtu4gGpsInterval => 'GPS 定位間隔';

  @override
  String dtu4gGpsIntervalCurrent(int seconds) {
    return '目前模組設定：$seconds 秒';
  }

  @override
  String get dtu4gGpsIntervalApply => '套用 GPS 間隔';

  @override
  String get dtu4gGpsIntervalRangeError => 'GPS 間隔須在 1–60 秒之間';

  @override
  String get dtu4gLbsLocate => '基地台定位 LBS';

  @override
  String dtu4gLastRefresh(String time) {
    return '上次刷新：$time';
  }

  @override
  String get dtu4gMgmtRequiredForWrite => '管理通道離線，無法寫參';

  @override
  String get dtu4gRebootConfirm => '確定重啟 4G 模組？連線將短暫中斷。';

  @override
  String get dtu4gTrackHistory => '歷史軌跡';

  @override
  String get dtu4gTrackFrom => '起始時間';

  @override
  String get dtu4gTrackTo => '結束時間';

  @override
  String get dtu4gTrackQuery => '查詢軌跡';

  @override
  String dtu4gTrackPointCount(int count) {
    return '共 $count 個點';
  }

  @override
  String get dtu4gTrackShowOnMap => '在主地圖顯示';

  @override
  String get dtu4gTrackShownOnMap => '軌跡已疊加到主地圖';

  @override
  String get dtu4gTrackEmpty => '暫無軌跡資料';

  @override
  String get dtu4gTrackHideOnMap => '清除地圖軌跡';

  @override
  String get dtu4gNavigate => '導航';

  @override
  String get dtu4gCopyCoordinates => '複製座標';

  @override
  String get dtu4gCoordinatesCopied => '座標已複製到剪貼簿';

  @override
  String get dtu4gNavigateTarget => '4G 定位器';

  @override
  String get dtu4gNavigateFallbackCopied => '未找到地圖 App，座標已複製到剪貼簿';

  @override
  String get dtu4gStatusNoResponse => '在線·無回應';

  @override
  String get dtu4gStatusGpsStale => '在線·GPS 過期';

  @override
  String get dtu4gStatusNoResponseHint => 'TCP 仍連線，但超過 3 分鐘未收到模組資料，可能已死機';

  @override
  String dtu4gLastSeen(String time) {
    return '最近活動：$time';
  }

  @override
  String get dtuModuleStatusTitle => '模組狀態';

  @override
  String get dtuModuleRefresh => '重新整理';

  @override
  String get dtuModuleMgmtOnline => '管理通道在線';

  @override
  String get dtuModuleMgmtOffline => '管理通道離線';

  @override
  String get dtuModuleCsq => '訊號 CSQ';

  @override
  String get dtuModuleVbat => '電池電量';

  @override
  String get dtuModuleIccid => 'ICCID';

  @override
  String get dtuModuleFirmware => '韌體版本';

  @override
  String get dtuModuleRefreshFailed => '模組狀態重新整理失敗';

  @override
  String get dtuModuleSelectImeiFirst => '請先選擇 IMEI';

  @override
  String get dtuModuleAdvancedTitle => '進階參數';

  @override
  String get dtuModuleGetCmd => '查詢命令 (config,get,...)';

  @override
  String get dtuModuleSetCmd => '設定命令 (config,set,...)';

  @override
  String get dtuModuleSendQuery => '查詢';

  @override
  String get dtuModuleSendSet => '設定';

  @override
  String get dtuModuleSetConfirm =>
      '確定向模組下發此設定命令？可能導致網路短暫中斷，MAVLink 需 10–30 秒恢復。';

  @override
  String get dtuModuleSetSuccess => '設定命令已發送';

  @override
  String get dtuModuleSetFailed => '設定失敗';

  @override
  String get dtuModuleCmdResult => '回應';

  @override
  String get dtuModuleNoData => '暫無資料';

  @override
  String dtuModuleVbatValue(String value) {
    return '$value%';
  }

  @override
  String dtuModuleVbatMv(String value) {
    return '$value mV';
  }

  @override
  String get dtuModuleConnectionTitle => '連線狀態';

  @override
  String get dtuModuleDtuChannel => '數傳 DTU';

  @override
  String get dtuModuleAgcChannel => 'AGC 用戶端';

  @override
  String get dtuModuleMgmtChannel => '管理通道';

  @override
  String get dtuModuleAgcOnline => 'AGC 在線';

  @override
  String get dtuModuleAgcOffline => 'AGC 離線';

  @override
  String get dtuModuleGps => 'GPS 位置';

  @override
  String dtuModuleGpsFormat(String lat, String lon) {
    return '$lat, $lon';
  }

  @override
  String get dtuModuleQuickRead => '快捷讀取';

  @override
  String get dtuModuleQuickSet => '快捷設定（點選填入後可編輯）';

  @override
  String get dtuModuleCustomQuery => '自訂查詢';

  @override
  String get dtuModuleCustomSet => '自訂設定';

  @override
  String get dtuModuleReboot => '重啟';

  @override
  String get dtuModuleRebootViaDtuPair => '管理通道無上行時，數傳在線也可嘗試遠程重啟';

  @override
  String get dtuModuleInvalidToken => '登入已失效，請重新登入後再試';

  @override
  String get dtuModuleUpdatedAt => '更新時間';

  @override
  String get dtuModuleTapToExpand => '展開模組設定';

  @override
  String get dtuImeiBindingTitle => 'IMEI 綁定管理';

  @override
  String get dtuImeiAdd => '新增 IMEI';

  @override
  String get dtuImeiAlias => '備註名（可選）';

  @override
  String get dtuImeiInputHint => '15 位 IMEI';

  @override
  String get dtuImeiBindSuccess => 'IMEI 綁定成功';

  @override
  String get dtuImeiBindFailed => 'IMEI 綁定失敗';

  @override
  String get dtuImeiUnbindConfirm => '確定解綁此 IMEI？';

  @override
  String get dtuImeiUnbindSuccess => '已解綁';

  @override
  String get dtuImeiAlreadyBound => '該 IMEI 已被其他帳號綁定';

  @override
  String get dtuImeiMustBe15Digits => 'IMEI 必須為 15 位數字';

  @override
  String get dtuImeiInvalid => 'IMEI 無效';

  @override
  String get dtuImeiBindingNotFound => '未找到該 IMEI 綁定';

  @override
  String get dtuImeiNotBoundToUser => '該 IMEI 未綁定到目前帳號';

  @override
  String get dtuCloudRequestFailed => '請求失敗';

  @override
  String get dtuModuleCmdTimeout => '模組命令逾時，請稍後重試';

  @override
  String get dtuModuleRebootUnverified =>
      '重啟指令已下發，但模組未斷開連線。請確認 Web「基本參數→遠端控制命令=開啟」，且通道2 已連線 :5002';

  @override
  String get dtuCloudApiOutdated => '4G 數傳服務版本過舊，缺少模組管理 API，請聯絡管理員更新雲服';

  @override
  String get dtuModuleMgmtOfflineHint =>
      '管理通道離線，請確認 DTU 通道2 已設定 :5002 且遠端控制命令已開啟';

  @override
  String dtuCloudServiceUnavailable(int status) {
    return '4G 數傳服務暫時不可用（$status），請稍後重試';
  }

  @override
  String get dtuModuleStatusResponseError => '查詢狀態回應異常';

  @override
  String get dtuModuleCmdEmpty => '命令不能為空';

  @override
  String get dtuModuleCmdNotAllowed => '不允許執行該命令';

  @override
  String get dtuModuleCmdResponseError => '命令回應異常';

  @override
  String get dtuModuleTelemetryResponseError => '遙測回應異常';

  @override
  String get dtuCloudTrackStorageNotConfigured => '雲服未設定軌跡儲存';

  @override
  String get dtuCloudRankingsNotConfigured => '雲服未設定極速排行榜';

  @override
  String get dtuSpeedTestUploadTitle => '測速完成';

  @override
  String dtuSpeedTestUploadMessage(String speed, String duration) {
    return '本次極速 $speed km/h$duration，是否上傳到 RC 極速榜？';
  }

  @override
  String get dtuSpeedTestUploadConfirm => '上傳排行';

  @override
  String get dtuSpeedTestSkipUpload => '暫不上傳';

  @override
  String get dtuSpeedMyRecords => '我的測速記錄';

  @override
  String get dtuSpeedRecordUploaded => '已上傳';

  @override
  String get dtuSpeedRecordPending => '未上傳';

  @override
  String get dtuSpeedRecordUpload => '上傳';

  @override
  String get dtuSpeedRecordDelete => '刪除';

  @override
  String get dtuSpeedRecordDeleteConfirm => '確定刪除該條已上傳記錄？將從極速榜移除。';

  @override
  String get dtuSpeedRecordDeleteLocalConfirm => '確定刪除該條本地記錄？';

  @override
  String get dtuSpeedUploadSuccess => '已上傳至極速榜';

  @override
  String get dtuSpeedUploadFailed => '上傳失敗，請稍後重試';

  @override
  String get dtuSpeedNoRecords => '暫無測速記錄，完成一次測速後將顯示在此';

  @override
  String get pleaseEnterValidPort => '請輸入有效連接埠';

  @override
  String get pleaseEnterHostAddress => '請輸入主機位址';

  @override
  String get udpConnectionSuccess => 'UDP 連線成功';

  @override
  String get udpConnectionFailed => 'UDP 連線失敗';

  @override
  String get disconnected => '已斷開連線';

  @override
  String get disconnectErrorRetry => '斷開連線時發生錯誤，請重試。';

  @override
  String get usbResetWithDtrRtsOnConnect => '連線時使用 DTR/RTS 重置飛控（預設：關閉）';

  @override
  String get usbAutoConnectFlightController =>
      'USB 自動連接飛控（插入或啟動時識別 Pixhawk/ArduPilot）';

  @override
  String get usbAutoConnectSikRadio => 'USB 自動連接 SiK 數傳';

  @override
  String get usbLatencyDebugHint => '調試提示：請先斷開目前非USB鏈路，再進行 USB 延遲測試。';

  @override
  String get serverMode => '伺服器模式';

  @override
  String get clientMode => '用戶端模式';

  @override
  String get serverModeDescription => '伺服器模式: 綁定到指定埠接收資料';

  @override
  String get clientModeDescription => '用戶端模式: 發送資料到指定位址';

  @override
  String get flightLogReplay => '飛行日誌回放';

  @override
  String get back => '返回';

  @override
  String get map => '地圖';

  @override
  String get goToStart => '回到開頭';

  @override
  String get play => '播放';

  @override
  String get stop => '停止';

  @override
  String get followAircraft => '跟隨飛機';

  @override
  String get closeFollow => '關閉跟隨';

  @override
  String get fitPath => '適應路徑';

  @override
  String get parameterSelection => '參數選擇';

  @override
  String get viewChart => '查看圖表';

  @override
  String get pleaseSelectParameterToDisplay => '請先選擇要顯示的參數';

  @override
  String get noGps => '未連接';

  @override
  String get noLock => '無鎖定';

  @override
  String get parseTimeout => '解析超時，請檢查檔案是否損壞或過大';

  @override
  String get loadLogFileFailed => '載入日誌檔案失敗';

  @override
  String get unableToOpenUrl => '無法開啟URL\n\n請檢查網路連線或URL是否有效。';

  @override
  String get openSystemBrowserFailed => '開啟系統瀏覽器失敗';

  @override
  String get loadFailed => '載入失敗';

  @override
  String get unknownError => '未知錯誤';

  @override
  String get downloadWebview2Runtime => '下載 WebView2 執行階段';

  @override
  String get solution => '解決方案';

  @override
  String get checkWebviewPlugin =>
      '如果問題持續，請檢查 webview_flutter_windows 外掛程式是否正確安裝。';

  @override
  String get lock2d => '2D鎖定';

  @override
  String get lock3d => '3D鎖定';

  @override
  String get dgps => 'DGPS';

  @override
  String get rtkFloat => 'RTK浮點';

  @override
  String get rtkFixed => 'RTK固定';

  @override
  String get calibrationProgress => '校準進度';

  @override
  String get calibrationFailed => '校準失敗';

  @override
  String get commandDenied => '命令被拒絕（可能原因：飛控已解鎖、飛行模式不允許、正在執行其他校準）';

  @override
  String get levelCalibrationNotSupported =>
      '水平校準不支援\n此韌體版本可能不支援水平校準（param5=2）\n建議：嘗試使用\"6面校準\"功能，或更新飛控韌體到最新版本';

  @override
  String get sixPointCalibrationNotSupported =>
      '6面校準不支援\n此韌體版本可能不支援6面校準（param5=1）\n\n建議：\n1. 嘗試使用\"水平校準\"功能\n2. 檢查飛控韌體版本是否為ArduPilot\n3. 更新飛控韌體到最新版本\n4. 確認飛控硬體支援加速度計校準';

  @override
  String get commandNotSupported => '命令不支援（可能原因：韌體版本不支援、硬體不支援）';

  @override
  String get commandExecutionFailed => '命令執行失敗（可能原因：感測器故障、校準參數錯誤）';

  @override
  String get commandExecutionFailedGeneral => '命令執行失敗';

  @override
  String get placeAircraftLevel => '請將飛行器水平放置（正面朝上），保持靜止，準備好後點擊\"下一步\"';

  @override
  String get levelCalibrationSuccess => '水平校準成功';

  @override
  String get nextStep => '下一步';

  @override
  String get currentStep => '當前步驟';

  @override
  String get calibrationInstructions => '校準說明';

  @override
  String get calibrating => '正在校準...';

  @override
  String get calibrationStatus => '狀態';

  @override
  String get calibrationInProgress => '校準中...';

  @override
  String get pleasePlaceAircraft => '穩定保持當前方向，準備好後點擊左側\"下一步\"按鈕';

  @override
  String get fcPromptClickNext => '飛控提示：點擊左側\"下一步\"按鈕繼續';

  @override
  String get accelCalStatusSucceededSuffix => '已成功';

  @override
  String get accelCalStatusFailedSuffix => '失敗';

  @override
  String get accelCalPlaceLevelPressKey => '請將飛行器水平放置，然後按任意鍵確認。';

  @override
  String get accelCalPlaceLeftPressKey => '請將飛行器左側朝下放置，然後按任意鍵確認。';

  @override
  String get accelCalPlaceRightPressKey => '請將飛行器右側朝下放置，然後按任意鍵確認。';

  @override
  String get accelCalPlaceNoseDownPressKey => '請將飛行器機頭朝下放置，然後按任意鍵確認。';

  @override
  String get accelCalPlaceNoseUpPressKey => '請將飛行器機頭朝上放置，然後按任意鍵確認。';

  @override
  String get accelCalPlaceOnBackPressKey => '請將飛行器背面朝下（倒置）放置，然後按任意鍵確認。';

  @override
  String get calibrationInstructions6Point => '6面校準說明：';

  @override
  String get calibrationInstructions6PointContent =>
      '1. 將飛行器放置在6個不同方向\n2. 點擊右側\"開始校準\"按鈕\n3. 按照飛控提示，依次將飛行器放置在6個位置\n4. 每個位置保持穩定，準備好後點擊\"下一步\"按鈕';

  @override
  String get levelCalibrationInstructions => '水平校準說明：';

  @override
  String get levelCalibrationInstructionsContent =>
      '1. 將飛行器水平放置（正面朝上）\n2. 點擊右側\"開始校準\"按鈕\n3. 保持靜止，準備好後點擊\"下一步\"按鈕';

  @override
  String get compassCalibrationProgress => '校準進度';

  @override
  String get compassCalibrationStep => '步驟';

  @override
  String get compassCalibrationPreparing => '準備中...';

  @override
  String get compassCalibrationInstructions => '校準說明：';

  @override
  String get compassCalibrationInstructionsContent =>
      '1. 將飛行器放置在水平面上\n2. 按照飛控提示旋轉飛行器\n3. 點擊\"開始校準\"按鈕';

  @override
  String get compassCalibrationFailedCommand => '校準失敗：命令發送失敗';

  @override
  String get compassCalibrationFallback => '已回退到標準校準方式（424）...';

  @override
  String get compassCalibrationFallbackFailed => '校準失敗：回退命令失敗';

  @override
  String get compassCalibrationAllFailed => '校準失敗：所有命令都失敗';

  @override
  String get compassCalibrationFallback241 => '已回退到基礎校準方式（241）...';

  @override
  String get compassCalibrationNotSupported =>
      '校準失敗：飛控不支援羅盤校準命令\n\n已嘗試所有回退方式（42424 -> 424 -> 241），但都失敗';

  @override
  String get compassCalFailureHeadlineGeneric => '羅盤校準未能啟動。';

  @override
  String get compassCalFailureHeadlineDenied =>
      '飛控拒絕了羅盤校準請求（常見：需保持已上鎖、安全開關或預檢未通過）。';

  @override
  String get compassCalFailureHeadlineUnsupported =>
      '飛控回報不支援此種啟動校準命令（韌體或機型可能未實作）。';

  @override
  String get compassCalFailureHeadlineFailed => '飛控回傳執行失敗，未能進入羅盤校準流程。';

  @override
  String compassCalFailureCommandsLine(String commands) {
    return '本次已實際傳送的啟動命令：$commands';
  }

  @override
  String get compassCalFailureCommandsUnknown =>
      '未能記錄已傳送的命令序列（除錯日誌標籤：COMPASS_CAL_DIAG）。';

  @override
  String compassCalFailureLastAckLine(
      int commandId, int resultCode, String resultMeaning) {
    return '最後一次飛控回應（COMMAND_ACK）：命令 $commandId，結果碼 $resultCode（$resultMeaning）';
  }

  @override
  String get compassCalMavlinkResultAccepted => '已接受';

  @override
  String get compassCalMavlinkResultTempRejected => '暫時拒絕（可稍後重試）';

  @override
  String get compassCalMavlinkResultDenied => '已拒絕';

  @override
  String get compassCalMavlinkResultUnsupported => '不支援';

  @override
  String get compassCalMavlinkResultFailed => '失敗';

  @override
  String get compassCalMavlinkResultInProgress => '進行中';

  @override
  String get compassCalMavlinkResultCancelled => '已取消';

  @override
  String compassCalMavlinkResultUnknown(int code) {
    return '未列出的結果碼（$code）';
  }

  @override
  String get compassCalibrationAllCommandsFailed => '校準失敗：所有校準命令都失敗';

  @override
  String get compassCalibrationSuccess => '校準成功';

  @override
  String get compassCalibrationFailedStatus => '校準失敗';

  @override
  String get cancelCompassCalibration => '取消校準';

  @override
  String get airspeedCalibrationAccepted => '校準已接受';

  @override
  String get airspeedCalibrationTemporarilyRejected => '校準暫時被拒絕';

  @override
  String get airspeedCalibrationInProgress => '校準進行中';

  @override
  String get airspeedCalibrationDenied => '校準被拒絕';

  @override
  String get airspeedCalibrationUnsupported => '校準不支援';

  @override
  String get airspeedCalibrationFailed => '校準失敗';

  @override
  String get airspeedCalibrationFallbackFailed => '校準失敗：命令發送失敗（回退方式）';

  @override
  String get airspeedCalibrationNotSupported =>
      '校準失敗：飛控不支援空速計校準命令\n\n已嘗試：\n1. param6=2.0（空速計校準）\n2. param3=1.0（氣壓計和空速計校準）\n\n建議：\n1. 檢查飛控韌體版本\n2. 確認空速計已正確連線\n3. 檢查ARSPD_ENABLE參數是否已啟用';

  @override
  String get airspeedCalibrationDeniedMessage => '校準失敗：飛控拒絕了空速計校準命令';

  @override
  String get airspeedCalibrationSuccessBoth => '校準成功（空速計和氣壓計）';

  @override
  String get airspeedCalibrationSuccess => '校準成功';

  @override
  String get flightRecord => '飛行記錄';

  @override
  String get recordingStopped => '已停止記錄';

  @override
  String get recordingStarted => '已開始記錄';

  @override
  String get flightLogAutoRecordByArm => '解鎖開始、上鎖停止記錄';

  @override
  String get flightLogAutoRecordByArmSubtitle => '關閉後僅能手動按「開始／停止」';

  @override
  String get flightLogDisarmStopDelayLabel => '上鎖後延遲停止';

  @override
  String get flightLogSecondUnit => '秒';

  @override
  String get confirmDelete => '確認刪除';

  @override
  String get confirmDeleteFlightRecord => '確定要刪除這條飛行記錄嗎？';

  @override
  String get deleted => '已刪除';

  @override
  String get recording => '正在記錄...';

  @override
  String get notRecording => '未在記錄';

  @override
  String get recordedEntries => '已記錄';

  @override
  String get entries => '條';

  @override
  String get start => '開始';

  @override
  String get loadBinFile => '載入BIN檔案';

  @override
  String get noFlightRecords => '暫無飛行記錄';

  @override
  String get clickStartToRecord => '點擊\"開始\"按鈕開始記錄飛行資料';

  @override
  String get selectMpFormatBinFile => '選擇MP格式BIN檔案';

  @override
  String get fileNotFound => '檔案不存在';

  @override
  String get fileTooLarge => '檔案過大（超過100MB），請選擇較小的檔案';

  @override
  String get cannotParseBinFile => '無法解析BIN檔案，請確認檔案格式是否正確';

  @override
  String get loadBinFileFailed => '載入BIN檔案失敗';

  @override
  String get external => '外部';

  @override
  String get duration => '時長';

  @override
  String get record => '記錄';

  @override
  String get replay => '回放';

  @override
  String get removed => '已移除';

  @override
  String get localRecord => '本地記錄';

  @override
  String get flightControllerLog => '飛控日誌';

  @override
  String get refreshList => '重新整理清單';

  @override
  String get noFlightControllerLogs => '暫無飛控日誌';

  @override
  String get downloadComplete => '下載完成，已切換到本地記錄';

  @override
  String get parametersCount => '個參數';

  @override
  String get servoRollPid => '舵機Roll Pid';

  @override
  String get servoPitchPid => '舵機Pitch Pid';

  @override
  String get servoYaw => '舵機 Yaw';

  @override
  String get stabilizeRoll => '自穩Roll';

  @override
  String get stabilizePitch => '自穩Pitch';

  @override
  String get stabilizeYaw => '自穩Yaw';

  @override
  String get hoverPid => '懸停PID';

  @override
  String get lockPitchAndRoll => '鎖定Pitch和Roll的值';

  @override
  String get maxClimbMs => '最大爬升(m/s)';

  @override
  String get maxPitch => '最大Pitch';

  @override
  String get minPitch => '最小Pitch';

  @override
  String get airspeedMs => '空速 m/s';

  @override
  String get ratio => '比例';

  @override
  String get rcRollPitchSensitivity => '遙控橫滾/俯仰靈敏度';

  @override
  String get rcRollPitchSensitivityDescription => '向左滑動獲得更柔和的控制感，向右則產生更利落的控制感。';

  @override
  String get autoTuningAxis => '需要自動調參的軸:';

  @override
  String get autoTuningSwitchChannel => '自動調參開關通道:';

  @override
  String get channelOption6Tuning => '通道選項6 (調參):';

  @override
  String get waypointNavigationCms => '航點導航(cm/s)';

  @override
  String get parameterSaveFailed => '參數儲存失敗，請檢查連線';

  @override
  String get parameterSaveException => '參數儲存異常';

  @override
  String foundRelatedParameters(String params, String mavType) {
    return '找到相關參數: $params\n但無法讀取FRAME_CLASS值\nmavType: $mavType\n請確保已連線並載入參數';
  }

  @override
  String get safetySettingsDescription =>
      '安全設定, 用於設定返航和著陸功能的觸發器, 同時也用於設定返航和著陸功能本身。';

  @override
  String get battery1FailsafeTrigger => '電池1故障保護觸發器';

  @override
  String get battery2FailsafeTrigger => '電池2故障保護觸發器';

  @override
  String get criticalVoltageAction => '臨界電壓動作';

  @override
  String get lowVoltageThreshold => '低電壓閾值';

  @override
  String get criticalVoltageThreshold => '臨界電壓閾值';

  @override
  String get lowMahThreshold => '低電量閾值';

  @override
  String get criticalMahThreshold => '臨界電量閾值';

  @override
  String get throttlePwmThreshold => '油門PWM閾值';

  @override
  String get enableThrottlePwmFailsafe => '啟用油門PWM閾值故障保護（固定翼：0=停用, 1=啟用）';

  @override
  String get throttlePwmThresholdDescription => '當油門PWM值低於此閾值時觸發故障保護';

  @override
  String get enableGroundStationFailsafe =>
      '啟用地面站連線超時故障保護（固定翼：0=停用, 1=啟用）。啟用後，當GCS心跳遺失時會觸發短失控和長失控';

  @override
  String get shortLossOfControlActionDescription =>
      '短失控觸發時執行的動作：0=無變化/CIRCLE, 1=盤旋(CIRCLE), 2=前飛自穩(FBWA，零油門), 3=停用, 4=飛控輔助B(FBWB)';

  @override
  String get longLossOfControlActionDescription =>
      '長失控觸發時執行的動作：0=繼續, 1=返航(RTL), 2=滑翔(FBWA), 3=開啟降落傘';

  @override
  String get returnToLaunchRtl => '返航(RTL)';

  @override
  String get rtlSettings => '返航設定';

  @override
  String get maintainCurrentAltitudeRtl => '維持當前高度返航';

  @override
  String get climbToSpecificAltitudeRtl => '爬升到特定高度返航';

  @override
  String get rtlOptionsDescription => '設定返航模式：維持當前高度或爬升到特定高度';

  @override
  String get loiterAtRtlPoint => '在返航點上方盤旋:';

  @override
  String get descendAtSpeed => '以下降速度降落:';

  @override
  String get armingCheck => '解鎖檢查';

  @override
  String get armingCheckDescription => '配置飛行前安全檢查項目';

  @override
  String get armingCheckWarning => '警告: 關閉解鎖檢查有可能導致飛機失控';

  @override
  String get warningDisableArmingCheck => '警告: 關閉解鎖檢查有可能導致飛機失控';

  @override
  String get selectParameter => '選擇參數';

  @override
  String get onlyAlarm => '僅報警';

  @override
  String get enableRtl => '啟用返航';

  @override
  String get alwaysRtl => '總是RTL';

  @override
  String get continueMissionInAutoMode => '自動模式下繼續任務';

  @override
  String get alwaysLand => '總是降落';

  @override
  String get batteryFailsafe => '電池故障保護';

  @override
  String get platformNotSupportDfu => '當前平台不支援DFU功能';

  @override
  String get pleaseSelectDfuDevice => '請先選擇DFU設備';

  @override
  String get noDfuDeviceDetected => '未檢測到DFU設備';

  @override
  String get firmwareUpgradeDescription => '透過USB數據線為飛控刷寫韌體';

  @override
  String get size => '大小';

  @override
  String get date => '日期';

  @override
  String get throttleFailsafe => '油門故障保護';

  @override
  String get throttleFailsafeActionLabel => '油門失控動作';

  @override
  String get disabledAlarmOnly => '停用（僅告警）';

  @override
  String get throttlePwmThresholdEnable => '油門PWM閾值啟用';

  @override
  String get enableThrottlePwmFailsafeFixedWing =>
      '啟用油門PWM閾值故障保護（固定翼：0=停用, 1=啟用）';

  @override
  String get enableThrottlePwmFailsafeMultirotor =>
      '啟用油門PWM閾值故障保護（多旋翼：0=停用, 1=僅報警, 2=啟用返航）';

  @override
  String get enableGroundStationFailsafeFixedWing =>
      '啟用地面站連線超時故障保護（固定翼：0=停用, 1=啟用）';

  @override
  String get enableGroundStationFailsafeMultirotor =>
      '啟用地面站連線超時故障保護（多旋翼：0=停用, 1=僅報警, 2=啟用返航）';

  @override
  String get groundStationConnectionTimeoutDescription =>
      '地面站連線超時時間，超過此時間未收到地面站資料時觸發故障保護';

  @override
  String get rtlClimbAltitude => '返航時爬升到的目標高度';

  @override
  String get currentPlatformNotSupportDfu => '當前平台不支援DFU功能';

  @override
  String get scanningDfuDevices => '正在掃描DFU裝置...';

  @override
  String get noDfuDevicesDetected => '未檢測到DFU裝置';

  @override
  String get dfuDevicesDetected => '檢測到';

  @override
  String get dfuDevices => '個DFU裝置';

  @override
  String get scanDevicesFailed => '掃描裝置失敗';

  @override
  String get selectFileFailed => '選擇檔案失敗';

  @override
  String get gettingFirmwareList => '正在獲取韌體清單...';

  @override
  String get getFirmwareDirectoryFailed => '獲取韌體目錄失敗';

  @override
  String get checkNetworkConnection => '請檢查網路連線';

  @override
  String get noFirmwareDirectoryFound => '未找到可用的韌體目錄';

  @override
  String get downloadingFirmware => '正在下載韌體...';

  @override
  String get fileNotFound404 => '檔案未找到（404）\n請檢查網路連線或韌體檔案是否存在';

  @override
  String get noPermissionAccess => '無權限存取';

  @override
  String get networkTimeout => '網路超時\n請檢查網路連線後重試';

  @override
  String get networkConnectionFailed => '網路連線失敗\n請檢查網路設定';

  @override
  String get parseWebpageFailed => '解析網頁失敗\n請稍後重試';

  @override
  String get gettingDirectoryContent => '正在獲取目錄內容...';

  @override
  String get getDirectoryContentFailed => '獲取目錄內容失敗';

  @override
  String get upgradeFirmware => '升級固件';

  @override
  String get flashFirmwareViaUsb => '通過USB刷寫固件';

  @override
  String get refreshDeviceList => '重新整理裝置清單';

  @override
  String get selectDevice => '選擇裝置';

  @override
  String get startFlash => '開始刷寫';

  @override
  String get clearAllData => '清空所有資料';

  @override
  String get eraseEntireFlash => '勾選後將擦除整個Flash儲存器，清除所有設定和資料';

  @override
  String get firmwareFile => '韌體檔案';

  @override
  String get fileNotSelected => '未選擇檔案';

  @override
  String get supportedFormats => '支援格式: .bin, .hex';

  @override
  String get status => '狀態';

  @override
  String get pleaseEnsure => '請確保:';

  @override
  String get selectChannelSwitchOption => '選擇通道開關選項';

  @override
  String get setChannelPositionsFlightModes => '設定通道的6個位置對應的飛行模式';

  @override
  String get setChannelSwitchOptions =>
      '設定通道5~16的開關選項（解鎖、返航等功能，通道1~4為搖桿通道，不提供選擇）';

  @override
  String get rcAuxSwitchHighlightHint =>
      '藍色高亮：該通道已設定 RC 選項且目前遙測 PWM 明顯高於中位 TRIM（不代表功能一定在執行）。「無動作」列不會高亮。';

  @override
  String get noParametersData => '暫無參數資料\n請先載入參數';

  @override
  String get connectingDevice => '正在連線裝置...';

  @override
  String get connectDeviceFailed => '連線裝置失敗，請確保已授予USB權限';

  @override
  String get clickAllowInPermissionDialog => '請在彈出的權限對話框中點擊\"允許\"，然後重試';

  @override
  String get startUploadingFirmware => '開始上傳韌體...';

  @override
  String get firmwareUploadCompleteRestart => '韌體上傳完成，請重啟飛控';

  @override
  String get erasing => '擦除中...';

  @override
  String get flashing => '刷寫中...';

  @override
  String get verifying => '驗證中...';

  @override
  String get completing => '完成中...';

  @override
  String get uploadError => '上傳過程中發生錯誤';

  @override
  String get uploadFailed => '上傳失敗';

  @override
  String get firmwareUploadSuccess => '韌體更新成功\n\n請斷開USB連線，然後重新連線飛控以完成更新。';

  @override
  String get uploadFailedError => '上傳失敗';

  @override
  String get pleaseSelectFirmwareFileFirst => '請先選擇韌體檔案';

  @override
  String get connectingDeviceFailed => '連線裝置失敗，請確保已授予USB權限';

  @override
  String get uploadFirmwareFailed => '上傳失敗';

  @override
  String get uploadingFirmware => '正在升級韌體';

  @override
  String get doNotDisconnect => '請勿斷開連線！';

  @override
  String get connectTo => '是否連線';

  @override
  String get channelSet => '已設定頻道';

  @override
  String get getLocationFailed => '獲取位置失敗';

  @override
  String get overviewDescription => '一眼查看各子系統健康狀態；下方可展開查看設備與配置詳情。';

  @override
  String get overviewSystemStatus => '系統狀態';

  @override
  String get overviewHealthOk => '正常';

  @override
  String get overviewHealthFault => '故障';

  @override
  String get overviewHealthDisabled => '未啟用';

  @override
  String get overviewPrearmBannerOk => '準備解鎖';

  @override
  String get overviewPrearmBannerFail => '未準備解鎖';

  @override
  String get overviewDeviceDetails => '設備與配置詳情';

  @override
  String get overviewHealthGoToSettings => '前往設定';

  @override
  String overviewHealthAndMore(int count) {
    return '等 $count 項';
  }

  @override
  String get overviewHealthMotor => '電機';

  @override
  String get overviewHealthPrearm => '預解鎖';

  @override
  String get overviewHealthLogging => '日誌';

  @override
  String get overviewHealthAhrs => 'AHRS';

  @override
  String get overviewHealthGeofence => '電子圍欄';

  @override
  String get overviewHealthObstacle => '避障';

  @override
  String get overviewHealthRcNotConnected => '遙控未連接';

  @override
  String get overviewHealthBatteryLow => '電池電壓或電量偏低';

  @override
  String get overviewHealthLoggingNotReady => '日誌系統未就緒';

  @override
  String get overviewHealthNotConfigured => '未配置';

  @override
  String get overviewHealthReferenceOnly => '僅供參考';

  @override
  String get overviewHealthCalibrateCompass => '請完成羅盤校準';

  @override
  String get overviewHealthCalibrateAccel => '請完成加速度計校準';

  @override
  String get overviewHealthWaitGps => '請等待 GPS 定位';

  @override
  String get overviewHealthCheckRc => '請檢查遙控接收機連接';

  @override
  String get overviewHealthCheckPower => '請檢查電池與電源監測設定';

  @override
  String get receiver => '遙控器';

  @override
  String get noChangeCircle => '無變化/盤旋';

  @override
  String get circle => '盤旋(CIRCLE)';

  @override
  String get forwardFlightStabilize => '前飛自穩(FBWA，零油門)';

  @override
  String get backwardFlightStabilize => '飛控輔助B(FBWB)';

  @override
  String get continueAction => '繼續';

  @override
  String get glide => '滑翔(FBWA)';

  @override
  String get openParachute => '開啟降落傘';

  @override
  String get allDisabled => '全部停用';

  @override
  String get allEnabled => '全部啟用';

  @override
  String itemsEnabled(int count) {
    return '項已啟用';
  }

  @override
  String get loadCacheInformationFailed => '載入快取資訊失敗';

  @override
  String get clearFailedError => '清理失敗';

  @override
  String get cacheInfoDescription =>
      '• 地圖快取會自動保存您瀏覽過的地圖區域\n• 快取檔案會在30天後自動過期\n• 快取大小限制為500MB，超出會自動清理最舊的快取\n• 清理快取後，已快取區域的地圖需要重新下載';

  @override
  String confirmDeleteDemDataFull(
      String minLat, String maxLat, String minLon, String maxLon, String size) {
    return '確定要刪除該區域的DEM資料嗎？\n\n區域: $minLat, $maxLat\n      $minLon, $maxLon\n\n大小: $size MB';
  }

  @override
  String get confirmClearUnusedDemCacheFull =>
      '確定要清理所有未使用的DEM快取嗎？\n\n（超過90天未使用的資料將被刪除）';

  @override
  String get regionBounds => '區域';

  @override
  String longitudeRangeFull(String minLon, String maxLon) {
    return '經度: $minLon ~ $maxLon';
  }

  @override
  String sizeMB(String size) {
    return '大小: $size MB';
  }

  @override
  String downloadTimeFull(String date) {
    return '下載時間: $date';
  }

  @override
  String cacheUsageFull(String used) {
    return '快取使用: $used MB / 1000 MB';
  }

  @override
  String get setParameterFailed => '設置參數失敗';

  @override
  String get detailPage => '詳情頁';

  @override
  String get projectTitle => '項目標題';

  @override
  String get projectDescription => '這是項目的詳細描述信息。這裡可以展示更多的內容，包括項目的各種屬性和說明。';

  @override
  String get detailInformation => '詳細信息';

  @override
  String get createTime => '創建時間';

  @override
  String get inProgress => '進行中';

  @override
  String get manager => '負責人';

  @override
  String get exampleName => '張三';

  @override
  String get operationSuccess => '操作成功';

  @override
  String get executeOperation => '執行操作';

  @override
  String get homePage => '首頁';

  @override
  String get welcomeToAgcFlutter => '歡迎使用 AGC GCS';

  @override
  String get crossPlatformFramework => '跨平台應用框架';

  @override
  String get functionModule => '功能模塊';

  @override
  String get dataManagement => '數據管理';

  @override
  String get recentActivity => '最近活動';

  @override
  String get activityItem => '活動項目';

  @override
  String get activityDescription => '這是活動描述信息';

  @override
  String get clearAllOsdItems => '確定要清除所有OSD項嗎？此操作將禁用所有OSD顯示項。';

  @override
  String get allOsdItemsCleared => '已清除所有OSD項並保存到EEPROM';

  @override
  String get selectOsdPreset => '選擇OSD預設';

  @override
  String get customPreset => '自定義預設';

  @override
  String get deletePreset => '刪除預設';

  @override
  String confirmDeletePreset(String presetName) {
    return '確定要刪除預設\"$presetName\"嗎？';
  }

  @override
  String get standardLayout => '標準佈局 (30x16)';

  @override
  String get shortLossOfControlTimeoutDescription =>
      '短失控超時時間，超過此時間未收到信號時觸發短失控（通常1.5-2.5秒）';

  @override
  String get longLossOfControlTimeoutDescription =>
      '長失控超時時間，超過此時間未收到信號時觸發長失控（通常5-20秒）';

  @override
  String get refreshDevice => '刷新設備';

  @override
  String get resetParameter => '重置參數';

  @override
  String get confirmReset => '確認重置';

  @override
  String get manageKnowledgeBase => '管理知識庫';

  @override
  String get visitDeepSeekPlatform => '訪問 DeepSeek 平台';

  @override
  String get testConnection => '測試連接';

  @override
  String get clearApiKey => '清除 API Key';

  @override
  String get flightControlArmedCannotCalibrate =>
      '飛控已解鎖，請先鎖定飛控後再進行校準。\n校準需要在未解鎖狀態下進行。';

  @override
  String get notConnectedCannotCalibrate => '未連接到飛控，請先連接後再進行校準。';

  @override
  String confirmAccelerometerCalibration(String calibrationMode) {
    return '確認$calibrationMode';
  }

  @override
  String startAccelerometerCalibration(
      String calibrationMode, String modeText) {
    return '確定要開始加速度計$calibrationMode嗎？\n\n校準模式：$modeText\n\n請確保：\n1. 飛行器水平放置（正面朝上）\n2. 飛行器完全靜止\n3. 遠離電磁干擾源';
  }

  @override
  String get suggestCalibrateAccelerometerFirst => '建議先校準加速度計';

  @override
  String get accelerometerNotCalibratedSuggestion =>
      '檢測到加速度計可能未校準。\n\n建議：\n1. 先進行加速度計校準\n2. 然後再進行羅盤校準\n\n這是QGC推薦的標準校準流程。\n\n是否繼續羅盤校準？';

  @override
  String get confirmCompassCalibration => '確認校準';

  @override
  String get startCompassCalibration =>
      '確定要開始羅盤校準嗎？\n\n請確保：\n1. 已先完成加速度計校準（建議）\n2. 飛行器遠離金屬物體';

  @override
  String get airspeedSensorNotDetected => '未檢測到空速計';

  @override
  String get airspeedSensorNotDetectedMessage =>
      '未檢測到空速計設備（ARSPD_DEVID=0）。\n\n可能原因：\n1. 空速計未連接\n2. 空速計未正確初始化\n3. 飛控固件未檢測到空速計\n\n建議：\n1. 檢查空速計連接\n2. 重啟飛控\n3. 檢查飛控固件版本';

  @override
  String get airspeedSensorNotEnabled => '空速計未啟用';

  @override
  String get airspeedSensorNotEnabledMessage =>
      '空速計當前未啟用（ARSPD_USE=0）。\n\n是否要啟用空速計並繼續校準？';

  @override
  String get startAirspeedCalibration =>
      '確定要開始空速計校準嗎？\n\n請確保：\n1. 空速計已正確連接\n2. 空速計已啟用（ARSPD_USE=1）\n3. 飛行器處於靜止狀態';

  @override
  String get emergencyControlLog => '緊急控制日誌';

  @override
  String get flightSafetyMonitoringSettings => '飛行安全監測設置';

  @override
  String get iUnderstandTheRisk => '我已了解風險';

  @override
  String get overview => '概況';

  @override
  String get flightControlSettingsOverview => '飛控設置概覽';

  @override
  String get flightControlCalibration => '飛控校準';

  @override
  String get accelerometerCompassRcCalibration => '加速度計、羅盤和遙控校準';

  @override
  String get quickSettings => '快速設置';

  @override
  String get frameVideoTransmitterReceiverSettings => '機架、圖傳和接收機設置';

  @override
  String get portDescription => '這裡有一段文字';

  @override
  String get output => '輸出';

  @override
  String get channelOutputAndMotorTest => '通道輸出和電機測試';

  @override
  String get modeDescription => '這裡有一段文字';

  @override
  String get failsafeSettings => '失控設置';

  @override
  String get failsafeSettingsDescription => '這裡有一段文字';

  @override
  String get powerSettings => '電源設置';

  @override
  String get batteryMonitoringAndPowerConfiguration => '電池監控和電源配置';

  @override
  String get pidSettings => 'PID設置';

  @override
  String get basicPidAndVtolPidSettings => '基礎PID和垂起PID設置';

  @override
  String get steeringSpeedBrakeSettings => '轉向、速度、剎車等設置';

  @override
  String get rotorCollectiveSettings => '旋翼、總距等設置';

  @override
  String get allParameters => '全部參數';

  @override
  String get flightControlParameterConfiguration => '飛控參數配置';

  @override
  String get hwidTitle => 'HW ID';

  @override
  String get hwidDescription => '查看飛控感測器硬體設備 ID 與匯流排資訊';

  @override
  String get hwidNotConnected => '未連接飛控，無法讀取硬體資訊';

  @override
  String get hwidLoading => '正在載入參數，請稍候…';

  @override
  String get hwidNoData =>
      '目前參數表中未找到 *_ID / *_DEVID 硬體參數。請確認已連接 ArduPilot 飛控並完成參數同步。';

  @override
  String get hwidColumnParam => '參數名';

  @override
  String get hwidColumnDevId => 'DevID';

  @override
  String get hwidColumnBusType => '匯流排類型';

  @override
  String get hwidColumnBus => '匯流排';

  @override
  String get hwidColumnAddress => '位址';

  @override
  String get hwidColumnDevType => '設備類型';

  @override
  String get droneId => '無人機識別碼';

  @override
  String get droneIdDescription => 'OpenDroneID 遠程識別配置';

  @override
  String get droneCan => 'DroneCAN';

  @override
  String get droneCanDescription => 'CAN 總線與 DroneCAN 節點配置（需 MAVLink 連接）';

  @override
  String get droneCanConnectionMethod => '連接方式';

  @override
  String get droneCanNodeList => '節點列表';

  @override
  String get droneCanNoNodes => '暫無節點，請選擇 CAN 總線並等待節點廣播';

  @override
  String get droneCanNodeId => '節點 ID';

  @override
  String get droneCanNodeName => '名稱';

  @override
  String get droneCanHealth => '健康';

  @override
  String get droneCanMode => '模式';

  @override
  String get droneCanUptime => '運行時間';

  @override
  String get droneCanDetail => '詳情';

  @override
  String get droneCanRequestNodeInfo => '請求節點信息';

  @override
  String get droneCanHealthOk => '正常';

  @override
  String get droneCanHealthWarning => '警告';

  @override
  String get droneCanHealthError => '錯誤';

  @override
  String get droneCanHealthCritical => '嚴重';

  @override
  String get droneCanModeOperational => '運行';

  @override
  String get droneCanModeInit => '初始化';

  @override
  String get droneCanModeMaintenance => '維護';

  @override
  String get droneCanModeSoftwareUpdate => '軟件更新';

  @override
  String get droneCanModeOffline => '離線';

  @override
  String get droneCanHardwareVersion => '硬體版本';

  @override
  String get droneCanSoftwareVersion => '軟體版本';

  @override
  String get droneCanSoftwareCrc => 'SW CRC';

  @override
  String get droneCanQuickParamsTitle => '總線常用參數';

  @override
  String get droneCanQuickParamsDescription =>
      '物理層、協議與位元率、DroneCAN 節點/選項/池、電調與舵機位元圖、速率、KDE/PiccoloCAN、測試項，以及 CAN 全域（日誌、SLCAN）等；僅顯示當前飛控已上報的參數名。';

  @override
  String get droneCanGlobalSection => 'CAN 全域';

  @override
  String droneCanBusSection(int busNumber) {
    return 'CAN$busNumber 總線';
  }

  @override
  String get droneCanQuickParamsEmpty =>
      '目前參數列表中暫無 CAN 總線常用項。請確認已連接飛控並完成參數同步，或到「全部參數」搜尋 CAN_。';

  @override
  String get droneCanPhysicalDriverRebootHint =>
      '已更新物理 CAN 驅動（CAN_Px_DRIVER）。通常需要重啟飛控後，相關子參數才會完整生效。';

  @override
  String get droneCanConnectSlcan => 'SLCAN 直連（USB-CAN）';

  @override
  String get droneCanConnectMulticast => '群播（UDP）';

  @override
  String get droneCanSlcanNotSupported =>
      '目前平台不支援 SLCAN 串口（需 Windows / Linux / macOS 桌面版）。';

  @override
  String get droneCanMulticastNotSupported => '目前平台不支援 UDP 群播。';

  @override
  String get droneCanSlcanSerialPort => '序列埠';

  @override
  String get droneCanSlcanBaudRate => '鮑率';

  @override
  String get droneCanSlcanRefreshPorts => '重新整理序列埠';

  @override
  String get droneCanSlcanStart => '開始監聽';

  @override
  String get droneCanSlcanStop => '停止監聽';

  @override
  String get droneCanMulticastAddress => '群播位址';

  @override
  String get droneCanMulticastPort => '連接埠';

  @override
  String get droneCanMulticastStart => '開始接收';

  @override
  String get droneCanMulticastStop => '停止接收';

  @override
  String get droneCanSlcanSerialConflictHint => '請勿與主連線使用同一序列埠，否則會衝突。';

  @override
  String get droneCanTapStartFirst => '請先按開始接收/監聽，再請求節點資訊。';

  @override
  String get emergencyControlAuthorization => '緊急控制授權';

  @override
  String get anomalyDetectionThreshold => '異常檢測閾值';

  @override
  String get altitudeDescentRateThreshold => '高度下降率閾值';

  @override
  String get attitudeAngleThreshold => '姿態角閾值';

  @override
  String get angularVelocityThreshold => '角速度閾值';

  @override
  String get helloAiAssistant => '您好！我是AI助手，可以幫您解答關於參數設置、飛控狀態等問題。';

  @override
  String sorryErrorOccurred(String error) {
    return '抱歉，處理您的問題時出現錯誤: $error';
  }

  @override
  String get positionedToPhoneLocation => '已定位到手機位置';

  @override
  String get positionedToDefaultLocation => '已定位到默認位置（陽澄湖）';

  @override
  String get enterValidMeasuredVoltage => '請輸入有效的測量電壓值';

  @override
  String get flightControlVoltageInvalid => '飛控電壓無效，無法計算';

  @override
  String get calculatedVoltageMultiplierOutOfRange =>
      '計算的電壓倍數超出有效範圍 (0.001-100)';

  @override
  String voltageMultiplierUpdated(String value) {
    return '電壓倍數已更新為: $value';
  }

  @override
  String get osdLayoutDjiV1V2 => '適用於DJI V1/V2眼鏡的標準OSD佈局（高清60x22）';

  @override
  String get osdLayoutDjiV1RootWtfos => '適用於DJI V1 root WTFOS的OSD佈局（高清60x22）';

  @override
  String get osdLayoutCaddxAvatar => '適用於Caddx阿凡達數字圖傳的OSD佈局（高清60x22）';

  @override
  String get osdLayoutDjiG2 => '適用於DJI G2眼鏡的OSD佈局（高清60x22）';

  @override
  String get osdLayoutAnalog => '適用於模擬圖傳的經典OSD佈局（標準30x16）';

  @override
  String get logCleared => '日誌已清除';

  @override
  String get startRcCalibrationMessage =>
      '確保你的發射機已開啟，接收機已通電並連接\n\n確保電機沒有電源/沒有螺旋槳！！！\n\n點擊確定後，移動所有搖桿和開關到極限位置，使紅色條到達邊界。';

  @override
  String get recordTrimValues => '記錄中位值';

  @override
  String get recordTrimValuesMessage => '確保所有搖桿居中，油門最低，點擊確定繼續';

  @override
  String get rcCalibrationNote => '注意：未連接的通道顯示為 1500 ±2\n正常值約為 1100 | 1900';

  @override
  String get enterValidMeasuredCurrent => '請輸入有效的測量電流值';

  @override
  String get flightControlCurrentInvalid => '飛控電流無效，無法計算';

  @override
  String get calculatedAmpPerVoltOutOfRange => '計算的安培/伏特超出有效範圍 (0.001-100)';

  @override
  String ampPerVoltUpdated(String value) {
    return '安培/伏特已更新為: $value A/V';
  }

  @override
  String get addFromFile => '從檔案添加';

  @override
  String get addFromUrl => '從URL添加';

  @override
  String get addKnowledgeBaseContent => '添加知識庫內容';

  @override
  String get alignToAircraft => '對準飛機';

  @override
  String get alignToNorth => '對準北方';

  @override
  String get alignedToAircraft => '已設定對飛機';

  @override
  String get alignedToNorth => '已設定對正北';

  @override
  String get alreadyLatestVersion => '當前已是最新版本';

  @override
  String get checkUpdateFailed => '檢查更新失敗';

  @override
  String get angleFineTune => '角度微調';

  @override
  String get autoReceiveMavlinkData => '自動接收IPC設備的MAVLink資料（端口14550）';

  @override
  String get mavlinkAutostreamWriteUrl =>
      'MAVLink 自動視訊流（VIDEO_STREAM_INFORMATION 寫入上方地址）';

  @override
  String get mavlinkAutostreamAutoEnableVideo => '收到相機 URL 後自動開啟視訊';

  @override
  String get videoUdpRequiresGstreamer =>
      'UDP/MPEG-TS/TCP 視訊需 GStreamer 後端（ExoPlayer 僅支援 RTSP）';

  @override
  String get videoUdpListenNoTcpTest =>
      'UDP 監聽模式無需 TCP 連線測試；開啟視訊後 GStreamer 將在本機埠等待 RTP 資料';

  @override
  String videoRtspConnectSuccess(String hostPort) {
    return '連線成功 ($hostPort)，RTSP 服務可達';
  }

  @override
  String videoRtspUnableToConnect(String error) {
    return '無法連線: $error';
  }

  @override
  String videoRtspTestFailed(String error) {
    return '測試失敗: $error';
  }

  @override
  String get videoQgcVendorQuickPresets => 'QGroundControl 廠商快捷位址';

  @override
  String get videoUvcUsbPreferenceHint => 'UVC / USB 攝像頭（偏好，後續版本接入預覽）';

  @override
  String get videoUsbNicReinitSuccess => 'USB 網卡重新初始化成功';

  @override
  String get videoUsbNicReinitFailed => 'USB 網卡重新初始化失敗';

  @override
  String get openIpcVideoSource => 'OpenIPC 視訊源';

  @override
  String get videoBackendLabel => '影片後端';

  @override
  String get videoBackendAutoRecommended => '自動（推薦）';

  @override
  String get videoBackendVlcCompatible => 'VLC（相容）';

  @override
  String get videoBackendExoPlayer => 'ExoPlayer';

  @override
  String get videoBackendGstreamerNative => 'GStreamer 原生';

  @override
  String get videoBackendVlcLatencyHint =>
      '提示：VLC 延遲較高（約 2-3 秒）。同設備下 QGC 幾乎無延遲，因其使用 GStreamer。Android 建議選「自動」或「ExoPlayer」以獲得與 QGC 接近的低延遲。';

  @override
  String get videoLowLatencyModeHint => '低延遲模式（約減少 200ms，參考 QGC）';

  @override
  String get videoForceRtspOverTcpHint => '強制 RTSP over TCP（若連線中斷可嘗試開啟）';

  @override
  String get backgroundImportStarted => '已開始後台導入，可在AI設定介面查看進度';

  @override
  String get bandwidthSettings => '頻寬設定';

  @override
  String get batchImportFailed => '批量導入失敗';

  @override
  String get batchImportFullDescription =>
      '批量導入網站內容可能需要較長時間（幾分鐘到幾十分鐘），並且會消耗網路流量。\n\n建議：\n• 確保網路連線穩定\n• 在WiFi環境下進行\n• 可以隨時取消操作\n\n是否繼續？';

  @override
  String get batchImportInProgress => '正在批量導入網站內容，請稍候...';

  @override
  String get batchImportSuggestions =>
      '建議：\n- 選擇較小的網站進行測試\n- 在WiFi環境下進行批量導入\n- 確保設備有足夠的儲存空間';

  @override
  String get batchImportTip =>
      '提示：批量導入會自動抓取網站的所有子連結內容，可能需要較長時間。建議在WiFi環境下進行。\n最大頁面數範圍：1-10000（預設500）';

  @override
  String get batchImportWebsite => '批量導入網站';

  @override
  String get cacheCleared => '快取清理完成';

  @override
  String cacheFileCount(int count) {
    return '$count 個';
  }

  @override
  String get cacheInformation => '快取資訊';

  @override
  String get cacheOperations => '快取操作';

  @override
  String get cachePath => '快取路徑';

  @override
  String get cacheSize => '快取大小';

  @override
  String get cacheUsage => '快取使用';

  @override
  String get channelSelection => '頻道選擇';

  @override
  String get characters => '字元';

  @override
  String get clearCache => '清理快取';

  @override
  String get clearExpiredCache30Days => '清理過期快取（30天以上）';

  @override
  String get codec => '編解碼器';

  @override
  String get confirmClearApiKey => '確認清除';

  @override
  String get confirmClearUnusedDemCache =>
      '確定要清理所有未使用的DEM快取嗎？\n\n此操作將刪除所有未關聯到已下載區域的DEM快取檔案。';

  @override
  String get confirmDeleteDemData => '確定要刪除該區域的DEM資料嗎？';

  @override
  String get confirmDeleteKnowledgeBaseEntry => '確定要刪除這個知識庫條目嗎？';

  @override
  String get confirmSetHomeLocation => '是否設定家位置？';

  @override
  String get confirmUpgrade => '確認升級';

  @override
  String confirmUpgradeFirmware(String type) {
    return '確認升級$type韌體';
  }

  @override
  String confirmWriteOsdPositions(int count) {
    return '確定要將$count個OSD項的位置變更寫入飛控並儲存到EEPROM嗎？';
  }

  @override
  String get contentLength => '內容長度';

  @override
  String get custom => '自定義';

  @override
  String get deleteDemData => '刪除DEM資料';

  @override
  String get deleteFailed => '刪除失敗';

  @override
  String get description => '說明';

  @override
  String get document => '文檔';

  @override
  String get downloadTime => '下載時間';

  @override
  String get enableVideoDisplay => '啟用影片顯示';

  @override
  String get enterRtspStreamUrl =>
      '請輸入RTSP推流地址（如：rtsp://192.168.1.1:8554/stream）';

  @override
  String get rtspUrlEmptyHint => '請填寫 RTSP 推流地址';

  @override
  String get rtspUsageHint => '使用前請先開啟「啟用影片顯示」並填寫正確的 RTSP 地址';

  @override
  String get rtspTimeoutSeconds => 'RTSP 連接超時（秒）';

  @override
  String get videoStatusStarting => '啟動中...';

  @override
  String get videoStreamConnectFailed => '影片串流連線失敗';

  @override
  String get videoRtspTimeoutCheckAddress => '連線逾時，請檢查 RTSP 位址與網路';

  @override
  String get videoRtspCannotPlayCheckAddress => '無法播放，請檢查 RTSP 位址是否正確';

  @override
  String get videoRtspNetworkConnectFailed =>
      '網路連線失敗，請檢查位址/連接埠或嘗試 RTSP over TCP';

  @override
  String get videoRtspNetworkUnreachable => '網路不可達，請檢查裝置網路連線';

  @override
  String get videoRtspAddressInvalid => 'RTSP 位址格式錯誤，請檢查輸入格式';

  @override
  String get videoRtspConnectionResetHint =>
      'RTSP 連線被伺服器中斷。建議：1) 嘗試 H.264 編碼 2) 在設定中開啟「強制 RTSP over TCP」3) 確認與推流裝置在同一網路';

  @override
  String get videoRtspConnectionFailedQgcHint =>
      'RTSP 連線失敗。若 QGC 可播放而本應用不可播放，可嘗試 H.264 或開啟「強制 RTSP over TCP」';

  @override
  String get videoStreamInitTimeout => '影片串流初始化逾時，請檢查 RTSP 位址/網路';

  @override
  String videoPlaybackError(Object error) {
    return '影片播放錯誤: $error';
  }

  @override
  String get enterStandbyMode => '是否進入待機模式？';

  @override
  String get fileNotExists => '檔案不存在';

  @override
  String get homeCommandSent => '已發送設定家命令';

  @override
  String get horizontalMotorUnlocked => '水平電機已解鎖,請選擇鎖定方式';

  @override
  String get knowledgeBaseEntries => '知識庫條目';

  @override
  String get knowledgeBaseEntryDeleted => '已刪除知識庫條目';

  @override
  String get knowledgeBaseManagement => '知識庫管理';

  @override
  String get knowledgeBaseTip =>
      '提示：\n• 支援從網頁URL自動抓取內容\n• 支援從本地Markdown/Text檔案添加\n• 知識庫內容會用於AI問答，無需API Key也能回答常見問題\n• 建議先使用快速導入按鈕導入常用文檔';

  @override
  String get leftLarge => '左大';

  @override
  String get leftSmall => '左小';

  @override
  String get loadFromFileFailed => '從檔案載入失敗';

  @override
  String get loadingContentFromFile => '正在從檔案載入內容...';

  @override
  String get longitudeRange => '經度';

  @override
  String get maxPages => '最大頁面數：';

  @override
  String get motorTestInstructions =>
      '設定測試時長和油門百分比後，點擊\"測試\"按鈕開始電機測試。請先確保你已經卸下所有的螺旋槳。';

  @override
  String motorsDetected(int count, String channels) {
    return '檢測到 $count 個電機：$channels';
  }

  @override
  String get noAvailableFrequencyScanned => '未掃描到可用頻率';

  @override
  String get noAvailableOsdItems => '沒有可用的OSD項';

  @override
  String get noDownloadedDemData => '暫無已下載的DEM資料\n點擊「下載全部」開始下載';

  @override
  String get noKnowledgeBaseEntries => '暫無知識庫條目\n點擊上方\"從URL添加\"或\"從檔案添加\"來添加內容';

  @override
  String get noMotorConfigurationDetected =>
      '未檢測到可測試的電機配置。請將 SERVO*_FUNCTION 設定為 Motor1–8（33–40）。本功能僅支援多旋翼或垂起機型的垂起電機測試，不支援固定翼平飛油門（Throttle）電機。';

  @override
  String get motorTestScopeNote =>
      '電機測試僅支援多旋翼或垂起（QuadPlane）的垂起電機（SERVO*_FUNCTION=Motor1–8），不支援固定翼平飛油門輸出測試。';

  @override
  String get notConnectedCannotUpgrade => '未連線設備，無法升級韌體';

  @override
  String get osdLayoutChangesCancelled => '已取消OSD佈局變更';

  @override
  String get parameter => '參數';

  @override
  String get pleaseEnterApiKey => '請輸入 API Key';

  @override
  String get preparingUpgrade => '準備升級...';

  @override
  String get privacyPolicyText =>
      '歡迎使用 AGC 地面站（以下簡稱「本 App」）。本政策說明我們如何收集、使用、儲存和保護您的個人資訊，以及您享有的權利。開始使用本 App 即表示您已閱讀並同意本政策。\n\n一、我們收集的資訊\n1. 帳號資訊：註冊時提供的電子郵件、手機號碼、暱稱與密碼（密碼加密儲存，我們無法查看明文）；您可自願上傳頭像。\n2. 位置資訊：經您授權後，在本 App 使用期間取得裝置精確位置，用於地圖定位、航點規劃與附近裝置掃描。本 App 不會在背景持續取得您的位置。\n3. 飛行與裝置資料：您主動匯入或上傳的飛行日誌、參數配置檔、韌體檔，以及連接無人機時產生的裝置識別碼與遙測資料。\n4. 社群內容：您在社群發布的文字、圖片、配置分享與留言。\n5. 售後資訊：提交售後工單時填寫的訂單號、聯絡人、電話、收貨地址與照片。\n6. 診斷資訊：App 當機時在本機產生的當機日誌，僅在您主動匯出或回報時上傳。\n\n二、我們如何使用這些資訊\n- 提供帳號登入、裝置連接、飛行控制、參數調校、韌體升級等核心功能；\n- 在社群展示您發布的內容，並提供檢舉與封鎖機制；\n- 處理售後工單、積分兌換與訂單查詢；\n- 排查當機與故障，改進產品穩定性。\n\n三、第三方服務與資料分享\n為實現功能，以下情形會向第三方傳送必要資料。我們不會出售您的個人資訊：\n- 騰訊元啟（AI 助理）：您傳送的提問文字及相關上下文，用於產生回答；請勿在對話中填寫敏感個人資訊。\n- 天地圖 / Google 地圖：地圖圖磚請求會攜帶目前地圖視野範圍。\n- 中國民航局 UOM 系統：僅在您主動啟用「UOM 報送」並填寫自有資質資訊後，依您設定的頻率上報飛行識別與位置資料；報送主體與合規責任為您本人或本單位。\n- 地形高程服務（open-elevation / SRTM）：在航點規劃與地形分析時傳送座標點以查詢海拔，請求可能傳輸至境外伺服器；本機已有離線 DEM 資料時不會發起請求。\n- 我們的自有伺服器：用於登入、社群、售後與配置分享。\n- 系統服務：當您使用系統分享、地圖導航等功能時。\n\n四、儲存與保留期限\n- 帳號資訊保留至您註銷帳號，註銷後 30 天內刪除或匿名化；\n- 社群內容保留至您刪除內容或註銷帳號；\n- 售後工單、訂單與兌換紀錄依法律法規要求的期限保留；\n- 當機日誌預設僅儲存在您的裝置本機。\n\n五、您的權利\n- 存取與更正：帳號設定中可查看和修改暱稱、頭像、手機號碼、密碼。\n- 刪除：帳號設定 → 刪除帳號，可永久刪除帳號及關聯個人資料（法律法規要求保留的交易紀錄除外）。\n- 撤回授權：可在系統設定中關閉位置、相簿、麥克風、藍牙等權限；關閉後對應功能不可用，但不影響其他功能。\n- 社群內容管理：可刪除自己發布的貼文與留言，可封鎖其他使用者。\n\n六、未成年人\n本 App 面向具備無人機操控能力的成年使用者。未滿 18 歲的使用者應在監護人指導下使用，並遵守當地關於未成年人操控無人機的規定。\n\n七、資料安全\n我們採取存取控制、密碼加密儲存等措施保護您的資訊。請注意，無人機圖傳與區域網路裝置通訊可能依賴裝置自身的安全機制。\n\n八、聯絡我們\n如對本政策有疑問、需要行使上述權利，或想了解資料刪除進度，請聯絡 contact@example.com，我們將在 15 個工作日內回覆。\n\n九、政策更新\n本政策更新後會在 App 內公布，重大變更會以彈窗提示。繼續使用即表示接受更新後的政策。';

  @override
  String get prompt => '提示';

  @override
  String get quickImportArduPilot => '快速導入：ArduPilot';

  @override
  String get quickImportFeidan => '快速導入：飛蛋科技';

  @override
  String get recommendedVersion => '推薦版本';

  @override
  String get refresh => '重新整理';

  @override
  String get refreshCacheInformation => '重新整理快取資訊';

  @override
  String get relayBoard => '轉發板';

  @override
  String get returnToZero => '歸0';

  @override
  String get rightLarge => '右大';

  @override
  String get rightSmall => '右小';

  @override
  String get saveFailedPleaseRetry => '儲存失敗，請重試';

  @override
  String get scan => '掃描';

  @override
  String get scanTimeoutPleaseRetry => '掃描超時，請重試';

  @override
  String get scanning => '掃描中....';

  @override
  String get scanningPleaseWait => '正在掃描中，請稍候...';

  @override
  String get screenUi => '螢幕UI';

  @override
  String get selectDemDownloadRegion => '選擇DEM下載區域';

  @override
  String selectFirmwareFileFor(String type) {
    return '選擇$type韌體檔案';
  }

  @override
  String get selectFrequency => '選擇頻率';

  @override
  String get selectRegionToDownload => '選擇區域下載';

  @override
  String get downloadAllDemData => '下載全部';

  @override
  String confirmDownloadAllDemData(String size) {
    return '將下載全國範圍DEM地形資料（約 $size MB），用於 3D 飛行日誌地形顯示。\n\n是否繼續？';
  }

  @override
  String get sendFailedPleaseCheckConnection => '發送失敗，請檢查連線';

  @override
  String get setHome => '設定家';

  @override
  String get setHomeLocation => '設定家';

  @override
  String get signal => '信號';

  @override
  String get standby => '待機';

  @override
  String get standbyCommandSent => '已發送待機命令';

  @override
  String get standbyMode => '待機模式';

  @override
  String get startBatchImport => '開始批量導入';

  @override
  String get successfullyAddedFromFile => '已成功從檔案添加知識庫條目';

  @override
  String get systemStatus => '系統狀態';

  @override
  String get tagsHint => '參數,設定,校準';

  @override
  String get tagsOptional => '標籤（可選，用逗號分隔）';

  @override
  String get titleOptional => '標題（可選，自動從網頁提取）';

  @override
  String get unableToOpenWebPage => '無法開啟網頁';

  @override
  String get unlockFailed => '解鎖失敗';

  @override
  String get upgradeComplete => '升級完成';

  @override
  String get upgradeFailed => '升級失敗';

  @override
  String get upgradeInProgressDoNotRepeat => '升級正在進行中，請勿重複操作';

  @override
  String upgrading(int progress) {
    return '升級中: $progress%';
  }

  @override
  String upgradingFirmware(String type) {
    return '正在升級$type韌體';
  }

  @override
  String get verificationError => '驗證過程出錯';

  @override
  String get videoSourceType => '影片來源類型';

  @override
  String get warningDoNotDisconnectDuringUpgrade => '警告: 升級過程中請勿斷開連線！';

  @override
  String get webUrl => '網頁URL';

  @override
  String get webpage => '網頁';

  @override
  String get websiteUrl => '網站URL（將自動抓取所有子連結）';

  @override
  String get success => '成功';

  @override
  String get failed => '失敗';

  @override
  String get disarm => '解鎖';

  @override
  String get noEmergencyControlRecords => '暫無緊急控制記錄';

  @override
  String get reason => '原因';

  @override
  String daysAgo(int days) {
    return '$days天前';
  }

  @override
  String hoursAgo(int hours) {
    return '$hours小時前';
  }

  @override
  String minutesAgo(int minutes) {
    return '$minutes分鐘前';
  }

  @override
  String get justNow => '剛剛';

  @override
  String get flightControllerCalibrationComplete => '飛控校準完成';

  @override
  String get xCoordinate => 'X座標';

  @override
  String get yCoordinate => 'Y座標';

  @override
  String get parameterRange => '範圍';

  @override
  String get setButton => '設定';

  @override
  String get dfuDevice => 'DFU設備';

  @override
  String get rtspStream => 'RTSP推流';

  @override
  String get openIpcSettings => 'OpenIpc設定';

  @override
  String get mavlinkData => 'MAVLink資料';

  @override
  String get aiSettings => 'AI 設定';

  @override
  String get afterSales => '售後';

  @override
  String get afterSalesSubmit => '提交售後';

  @override
  String get afterSalesQuery => '進度查詢';

  @override
  String get afterSalesOrderNo => '訂單號';

  @override
  String get afterSalesOrderNoHint => '請輸入訂單號';

  @override
  String get afterSalesOrderNoRequired => '請填寫訂單號';

  @override
  String get afterSalesProductType => '產品類型';

  @override
  String get afterSalesProductTypeHint => '請輸入產品類型';

  @override
  String get afterSalesProductTypeRequired => '請填寫產品類型';

  @override
  String get afterSalesReturnTrackingNo => '寄回單號';

  @override
  String get afterSalesReturnTrackingHint => '請輸入寄回快遞單號';

  @override
  String get afterSalesReturnTrackingRequired => '請填寫寄回單號';

  @override
  String get afterSalesProductPhotos => '產品照片';

  @override
  String get afterSalesPhotoProductPhysical => '產品實際實物圖（必傳）';

  @override
  String get afterSalesPhotoOrderScreenshot => '訂單截圖（必傳）';

  @override
  String get afterSalesPhotoExtras => '補充圖片（選填，可多張）';

  @override
  String get afterSalesPhotosRequired => '請上傳產品實物圖與訂單截圖';

  @override
  String get afterSalesSelectPhoto => '選擇圖片';

  @override
  String get afterSalesSelectPhotos => '選擇產品照片';

  @override
  String get afterSalesSubmitButton => '提交';

  @override
  String get afterSalesSubmitSuccess => '提交成功';

  @override
  String get afterSalesSubmitFailed => '提交失敗';

  @override
  String get afterSalesQueryButton => '查詢';

  @override
  String get afterSalesMyList => '我的售後';

  @override
  String get afterSalesStatusSubmitted => '售後提交';

  @override
  String get afterSalesStatusReturningToService => '返廠途中';

  @override
  String get afterSalesStatusInspecting => '檢修中';

  @override
  String get afterSalesStatusReturningToCustomer => '寄回途中';

  @override
  String get afterSalesStatusCompleted => '確認完結';

  @override
  String get afterSalesConfirmComplete => '確認完成';

  @override
  String get afterSalesRepairResult => '檢修結果';

  @override
  String get afterSalesContactName => '聯繫人';

  @override
  String get afterSalesContactNameHint => '請輸入聯繫人姓名';

  @override
  String get afterSalesContactPhone => '電話';

  @override
  String get afterSalesContactPhoneHint => '請輸入聯繫電話';

  @override
  String get afterSalesShippingAddress => '收貨地址';

  @override
  String get afterSalesShippingAddressHint => '請輸入收貨地址（寄回產品用）';

  @override
  String get afterSalesDamageDescription => '問題描述';

  @override
  String get afterSalesDamageDescriptionHint => '請描述產品故障現象、損壞部位等，便於我們快速處理';

  @override
  String get afterSalesContactInfoSection => '聯繫與收貨資訊';

  @override
  String get aiServiceType => 'AI 服務類型';

  @override
  String get localKnowledgeBase => '本地知識庫（免費）';

  @override
  String get localKnowledgeBaseTitle => '本地知識庫';

  @override
  String get localKnowledgeBaseDescription => '使用本地知識庫回答問題，無需API Key，完全免費';

  @override
  String get deepSeekAI => 'DeepSeek AI（需要API Key）';

  @override
  String get deepSeekAIDescription => '使用DeepSeek AI增強回答，需要配置API Key';

  @override
  String get localKnowledgeBaseMode =>
      '本地知識庫模式：\n• 完全免費，無需API Key\n• 基於已導入的文檔和網頁內容\n• 建議先批次導入 ArduPilot 和飛蛋科技文檔\n• 可在\"知識庫管理\"中新增更多內容';

  @override
  String get deepSeekAIMode =>
      'DeepSeek AI模式：\n• 需要配置API Key\n• 提供更智慧的回答\n• 可以結合本地知識庫使用';

  @override
  String get rollChannel => '橫滾';

  @override
  String get pitchChannel => '俯仰';

  @override
  String get yawChannel => '偏航';

  @override
  String get throttleChannel => '油門';

  @override
  String get aileronChannel => '副翼';

  @override
  String get elevatorChannel => '升降舵';

  @override
  String get rudderChannel => '方向舵';

  @override
  String get flightModeNotSet => '未設定';

  @override
  String get gyroscope => '陀螺儀';

  @override
  String get gyroscope2 => '陀螺儀2';

  @override
  String get accelerometer => '加速度計';

  @override
  String get accelerometer2 => '加速度計2';

  @override
  String get compass => '羅盤';

  @override
  String get esc => '電調';

  @override
  String get compass2 => '羅盤2';

  @override
  String get barometer => '氣壓計';

  @override
  String get gps => 'GPS';

  @override
  String get calibrated => '已校準';

  @override
  String get notCalibrated => '未校準';

  @override
  String get statusUnknown => '狀態未知';

  @override
  String get detectedStatusUnknown => '已檢測到（狀態未知）';

  @override
  String get detectedNotEnabled => '已檢測到（未啟用）';

  @override
  String get battery1Monitor => '電池1監控器';

  @override
  String get battery2Monitor => '電池2監控器';

  @override
  String get battery1Capacity => '電池1電量';

  @override
  String get battery2Capacity => '電池2電量';

  @override
  String get gcsFailsafe => 'GCS故障保護';

  @override
  String get ekfFailsafe => 'EKF故障保護';

  @override
  String get battery1LowFailsafe => '電池1低電量故障保護';

  @override
  String get battery1CriticalFailsafe => '電池1臨界電量故障保護';

  @override
  String get battery2LowFailsafe => '電池2低電量故障保護';

  @override
  String get battery2CriticalFailsafe => '電池2臨界電量故障保護';

  @override
  String get rtl => 'RTL';

  @override
  String get gpsLocked => '已定位';

  @override
  String get gpsNotLocked => '未定位';

  @override
  String get satellites => '顆衛星';

  @override
  String get compassSelection => '羅盤選擇（可多選）：';

  @override
  String get compassNotDetected => '未檢測到羅盤';

  @override
  String get defaultValue => '預設';

  @override
  String get aircraftOrientation => '飛機方向（AHRS_ORIENTATION）：';

  @override
  String get airspeedInformation => '空速計資訊：';

  @override
  String get model => '型號';

  @override
  String get enableAirspeed => '啟用空速計';

  @override
  String get airspeedCalibrationInstruction1 => '1. 確保空速管未堵塞且連接正常';

  @override
  String get airspeedCalibrationInstruction2 => '2. 飛行器處於靜止狀態';

  @override
  String get airspeedCalibrationInstruction3 => '3. 在無風環境下進行校準（風速 < 3 m/s）';

  @override
  String get airspeedCalibrationInstruction4 => '4. 點擊\"開始校準\"';

  @override
  String get airspeedCalibrationInstruction5 => '5. 重要：空速管必須保持開放，不能被堵塞';

  @override
  String get airspeedCalibrationInstruction6 => '6. 直到校準完成（通常需要5-10秒）';

  @override
  String get rcCalibrationInstructions => '校準說明';

  @override
  String get rcCalibrationInstruction1 => '1. 點擊\"開始校準\"後，移動所有搖桿和開關到極限位置';

  @override
  String get rcCalibrationInstruction2 => '2. 觀察紅色條到達邊界，記錄最大最小值';

  @override
  String get rcCalibrationInstruction3 => '3. 點擊\"儲存校準\"按鈕，系統會自動記錄中位值並儲存結果';

  @override
  String get saving => '儲存中...';

  @override
  String get statusColon => '狀態: ';

  @override
  String voiceRecognized(String text) {
    return '識別: $text';
  }

  @override
  String voiceCommand(String command) {
    return '命令: $command';
  }

  @override
  String voiceError(String error) {
    return '錯誤: $error';
  }

  @override
  String get voiceCommandLeft => '左轉';

  @override
  String get voiceCommandRight => '右轉';

  @override
  String get voiceCommandForward => '前進';

  @override
  String get voiceCommandBackward => '後退';

  @override
  String get voiceCommandAscend => '上升';

  @override
  String get voiceCommandDescend => '下降';

  @override
  String get voiceCommandHoldAltitude => '保持高度';

  @override
  String get voiceCommandRtl => '返航';

  @override
  String get voiceCommandLand => '降落';

  @override
  String get voiceCommandHover => '懸停';

  @override
  String get voiceCommandAltHold => '定高';

  @override
  String get voiceCommandGuided => '引導';

  @override
  String get voiceCommandArm => '解鎖';

  @override
  String get voiceCommandDisarm => '鎖定';

  @override
  String get voiceCommandUnknown => '未知命令';

  @override
  String get voiceCommandValidationFailed => '命令驗證失敗: 當前狀態不允許執行此命令';

  @override
  String get voiceCommandExecutionSuccess => '執行成功';

  @override
  String get voiceCommandExecutionFailed => '執行失敗';

  @override
  String get voiceListening => '正在監聽...';

  @override
  String get voiceNotListening => '未監聽';

  @override
  String get voiceStopListening => '停止監聽';

  @override
  String get voiceStartListening => '開始監聽';

  @override
  String get webviewInitFailed => 'WebView初始化失敗';

  @override
  String get webviewWindowsRequiresWebview2 => 'Windows平台需要WebView2執行階段支援。';

  @override
  String get webviewInstallWebview2Step1 =>
      '1. 確保已安裝Microsoft Edge WebView2執行階段';

  @override
  String get webviewInstallWebview2Step2 => '2. 執行: flutter pub get';

  @override
  String get webviewInstallWebview2Step3 => '3. 重新建置並啟動應用程式';

  @override
  String get setupFailedCheckConnection => '設定失敗，請檢查連線';

  @override
  String get firmwareUpgradeComplete => '韌體升級完成！';

  @override
  String get deviceWillAutoReboot => '裝置將自動重新啟動';

  @override
  String get gpsStatus => 'GPS狀態';

  @override
  String get satellitesUnit => '顆';

  @override
  String get loadingBinFile => '載入BIN檔案';

  @override
  String get loadingBinFileProgress => '載入中...';

  @override
  String get binFileLoadSuccess => 'BIN檔案載入成功';

  @override
  String get demDataDownloadComplete => 'DEM資料下載完成';

  @override
  String get demTerrainDataManagement => 'DEM地形資料管理';

  @override
  String get terrainDataManagement => '地形資料管理';

  @override
  String get demTerrainTab => 'DEM（3D回放）';

  @override
  String get srtmTerrainTab => 'SRTM（飛控地形）';

  @override
  String get terrainLoadProgress => '地形負載進度';

  @override
  String get terrainLoadComplete => '完成';

  @override
  String get terrainLoadFailed => '地形載入失敗';

  @override
  String get srtmPrefetchChina => '預下載中國區域';

  @override
  String get srtmPrefetchChinaTitle => '預下載 SRTM 瓦片';

  @override
  String get srtmPrefetchChinaMessage =>
      '將按需下載中國陸地區域所需的 SRTM3 高程瓦片（約 1°×1°/塊），用於 MAVLink 地形協定向飛控提供地形資料。下載量較大，建議在 Wi-Fi 下進行。是否繼續？';

  @override
  String get srtmDownloading => '正在下載 SRTM 瓦片…';

  @override
  String get srtmDownloadComplete => 'SRTM 瓦片下載完成';

  @override
  String get srtmNoTilesCached => '暫無已快取 SRTM 瓦片';

  @override
  String get srtmConfirmClearCache => '確定清除所有 SRTM 瓦片快取？';

  @override
  String srtmCacheSummary(int count, String sizeMb) {
    return '已快取 $count 個瓦片，共 $sizeMb MB';
  }

  @override
  String daysAgoUsed(int days) {
    return '$days天前使用';
  }

  @override
  String get urlFormatIncorrect => 'URL格式不正確，請以http://或https://開頭';

  @override
  String get aiAssistant => 'AI 助手';

  @override
  String get aiTutorial => 'AI調參教程';

  @override
  String get aiTuning => 'AI 調參';

  @override
  String get openInSystemBrowser => '在系統瀏覽器中打開';

  @override
  String get inputYourQuestion => '輸入您的問題...';

  @override
  String get send => '發送';

  @override
  String get view3d => '3D視圖';

  @override
  String channelConfigNotImplemented(String modelName) {
    return '$modelName 的通道配置待實現';
  }

  @override
  String get quad4Plus1Tail => '4+1垂起（平尾）';

  @override
  String get quad4Plus2Tilt => '4+2傾轉（平尾）';

  @override
  String get apiKeyValidationSuccess => 'API Key 驗證成功！';

  @override
  String get apiKeyValidationFailed => 'API Key 驗證失敗，請檢查是否正確';

  @override
  String apiKeyValidationError(String error) {
    return '驗證過程出錯: $error';
  }

  @override
  String get apiKeySaved => 'API Key 已儲存';

  @override
  String get apiKeyCleared => 'API Key 已清除';

  @override
  String get confirmClearApiKeyMessage => '確定要清除 API Key 嗎？清除後 AI 功能將無法使用。';

  @override
  String get featureSwitches => '功能開關';

  @override
  String get enableAIFeature => '啟用 AI 功能';

  @override
  String get enableAIFeatureDescription => '開啟後，將顯示 AI 助手懸浮按鈕和相關功能';

  @override
  String get aiParameterValidation => 'AI 參數驗證';

  @override
  String get aiParameterValidationDescription => '啟用後，參數檢測將使用 AI 進行深度分析';

  @override
  String get aiParameterValidationNotSupported => '當前頁面不支援AI參數驗證';

  @override
  String get aiSmartQA => 'AI 智能問答';

  @override
  String get aiSmartQADescription => '啟用後，智能問答將使用 AI 增強回答';

  @override
  String get aiReplySpeech => '朗讀 AI 回覆';

  @override
  String get aiReplySpeechDescription =>
      'AI 回答完成後自動語音播報。需開啟系統/應用程式內的「語音播報」，且裝置支援 TTS。';

  @override
  String get aiVoiceInput => '語音輸入';

  @override
  String get aiVoiceInputStop => '停止聆聽';

  @override
  String get aiVoiceInputUnavailable => '目前平台不支援語音輸入';

  @override
  String get aiVoiceInputInitFailed => '語音辨識不可用，請檢查麥克風與系統權限';

  @override
  String get aiRequiresLogin => '請先登入';

  @override
  String get aiRequiresLoginDescription => '登入後可開啟並使用 AI 智能問答、參數驗證、調參建議等功能。';

  @override
  String get aiRequiresLoginToUse => '請先登入後再使用 AI 功能。';

  @override
  String get knowledgeBaseSupportedContent =>
      '支援內容：\n• 從網頁URL自動抓取內容\n• 從本機Markdown/Text檔案新增\n• 手動新增自訂內容';

  @override
  String get deepSeekProvidesPowerfulAI => 'DeepSeek 提供強大的 AI 能力，可以：';

  @override
  String get enhancedParameterValidation => '增強參數驗證，提供更準確的建議';

  @override
  String get smartQA => '智能問答，回答飛控相關問題';

  @override
  String get sufficientFreeQuota => '免費額度充足，適合日常使用';

  @override
  String get apiKeyConfiguration => 'API Key 設定';

  @override
  String get configured => '已設定';

  @override
  String get notConfigured => '未設定';

  @override
  String get pleaseEnterDeepSeekApiKey => '請輸入 DeepSeek API Key';

  @override
  String get knowledgeBaseImportProgress => '知識庫匯入進度';

  @override
  String get importing => '正在匯入...';

  @override
  String get instructions => '使用說明';

  @override
  String get instructionStep1 => '造訪 DeepSeek 平台註冊帳號';

  @override
  String get instructionStep2 => '在 API Keys 頁面建立 API Key';

  @override
  String get instructionStep3 => '複製 API Key 並貼上到上方輸入框';

  @override
  String get instructionStep4 => '點擊\"測試連線\"驗證 API Key';

  @override
  String get instructionStep5 => '驗證成功後點擊\"儲存\"';

  @override
  String get apiKeySecurityNotice =>
      'API Key 將安全儲存在裝置本機，不會上傳到伺服器。請妥善保管您的 API Key，不要洩露給他人。';

  @override
  String get apiProvider => 'API 服務商';

  @override
  String apiProviderSwitchedTo(String name) {
    return 'API 服務商已切換為: $name';
  }

  @override
  String get takeoffSettings => '拋飛設定';

  @override
  String get landingSettings => '降落設定';

  @override
  String get otherSettings => '其他設定';

  @override
  String get tiltSettings => '傾轉設定';

  @override
  String get transitionSettings => '轉換設定';

  @override
  String get assistSettings => '輔助設定';

  @override
  String get motorSettings => '電機設定';

  @override
  String get rateLimitSettings => '速率限制';

  @override
  String get speedAndAngleSettings => '速度和角度設定';

  @override
  String get loiterSettings => '懸停設定';

  @override
  String get verticalSpeedSettings => '垂直速度設定';

  @override
  String get waypointNavigationSettings => '航點導航設定';

  @override
  String get copterPilotModeSettings => '手控模式速度';

  @override
  String get copterPilotSpeedHorizontal => '手控最大水平速度';

  @override
  String get copterPilotSpeedHorizontalDescription =>
      'PILOT_SPEED：自穩/定高/懸停下搖桿最大水平速度（cm/s，ArduCopter）。';

  @override
  String get copterPilotClimbSpeed => '手控最大上升速度';

  @override
  String get copterPilotClimbSpeedDescription =>
      'PILOT_SPEED_UP：手控最大上升速度（cm/s）。';

  @override
  String get copterPilotDescentSpeed => '手控最大下降速度';

  @override
  String get copterPilotDescentSpeedDescription =>
      'PILOT_SPEED_DN：手控最大下降速度（cm/s）。';

  @override
  String get copterPilotAccelVertical => '手控最大垂直加速度';

  @override
  String get copterPilotAccelVerticalDescription =>
      'PILOT_ACCEL_Z：手控垂直油門最大加速度（cm/s²）。';

  @override
  String get copterRtlReturnSpeed => '返航水平速度';

  @override
  String get copterRtlReturnSpeedDescription =>
      'RTL_SPEED：返航時水平速度（cm/s）。0 表示使用 WPNAV 速度。';

  @override
  String get copterLandSettings => '降落設定';

  @override
  String get copterLandSpeed => '降落速度';

  @override
  String get copterLandSpeedDescription =>
      'LAND/RTL 降落最後階段的垂直下降速度（LAND_SPD_MS 為 m/s，舊版 LAND_SPEED 為 cm/s）';

  @override
  String get copterLandSpeedHigh => '降落高速階段速度';

  @override
  String get copterLandSpeedHighDescription =>
      '降落第一階段下降速度；為 0 時使用航點下降速度（WPNAV_SPEED_DN）';

  @override
  String get copterAcroRateSettings => '特技模式角速率限制';

  @override
  String get copterAcroRollRate => '特技最大橫滾角速率';

  @override
  String get copterAcroRollRateDescription =>
      'MC_ACRO_R_RATE：特技模式最大橫滾角速率（deg/s）。';

  @override
  String get copterAcroPitchRate => '特技最大俯仰角速率';

  @override
  String get copterAcroPitchRateDescription =>
      'MC_ACRO_P_RATE：特技模式最大俯仰角速率（deg/s）。';

  @override
  String get copterAcroYawRate => '特技最大偏航角速率';

  @override
  String get copterAcroYawRateDescription =>
      'MC_ACRO_Y_RATE：特技模式最大偏航角速率（deg/s）。';

  @override
  String get inavTabSetup => '設定';

  @override
  String get inavTabCalibration => '校準';

  @override
  String get inavTabMixer => '混控';

  @override
  String get inavTabOutputs => '輸出';

  @override
  String get inavTabPorts => '端口';

  @override
  String get inavTabConfiguration => '設定';

  @override
  String get inavTabFailsafe => '失控保護';

  @override
  String get inavTabPidTuning => 'PID 調整';

  @override
  String get inavTabAdvancedTuning => '進階調整';

  @override
  String get inavTabProgramming => '程式設計';

  @override
  String get inavTabReceiver => '接收機';

  @override
  String get inavTabModes => '模式';

  @override
  String get inavTabAdjustments => '調整';

  @override
  String get inavTabGps => 'GPS';

  @override
  String get inavTabMagnetometer => '羅盤';

  @override
  String get inavMagHelp =>
      '羅盤板對齊與校準。航向/俯仰/橫滾為已儲存設定下的值；北=0°，東=90°，南=180°，西=270°。校準時請在空中緩慢旋轉飛行器各軸。';

  @override
  String get inavMagCalibrate => '羅盤校準';

  @override
  String get inavMagBoardAlignment => '板對齊 (align_board_*)';

  @override
  String get inavMagBoardInfo =>
      '板級感測器安裝方向，與 align_board_roll / align_board_pitch / align_board_yaw 對應。';

  @override
  String get inavMagRoll => 'Roll';

  @override
  String get inavMagPitch => 'Pitch';

  @override
  String get inavMagYaw => 'Yaw';

  @override
  String get inavTabMissionControl => '任務控制';

  @override
  String get inavTabOsd => 'OSD';

  @override
  String get inavTabLedStrip => 'LED 燈帶';

  @override
  String get inavTabSensors => '感測器';

  @override
  String get inavTabLogging => '日誌';

  @override
  String get inavLoggingNote =>
      '資料<span style=\"color: red\">僅會</span>在此頁面記錄，關閉此頁面將會 <span style=\"color: red\">取消</span> 資料記錄，並且應用將會返回<strong>\"一般設定\"</strong>狀態。<br />你可以選擇合適的全域刷新率，飛控出於效能考量，只會每<strong>1</strong>秒寫入一次日誌。';

  @override
  String get inavLoggingSamplesSaved => '採樣已儲存';

  @override
  String get inavLoggingLogSize => '記錄大小：';

  @override
  String get inavLoggingSpeed => '採樣間隔';

  @override
  String get inavLoggingStart => '開始記錄';

  @override
  String get inavLoggingStop => '停止記錄';

  @override
  String get inavLoggingButtonLogFile => '選擇記錄檔案';

  @override
  String get inavLoggingErrorOneProperty => '至少需要選擇一個資料集來記錄';

  @override
  String get inavLoggingErrorLogFile => '請選擇記錄檔案';

  @override
  String get inavLoggingErrorNotConnected => '請先<strong>連線</strong>';

  @override
  String get inavTabOnboardLogging => '黑匣子';

  @override
  String get inavTabCli => 'CLI 命令列';

  @override
  String get inavRefresh => '重新整理';

  @override
  String get inavSave => '儲存';

  @override
  String get inavSaving => '儲存中…';

  @override
  String get inavReadOnly => '唯讀';

  @override
  String get inavCapabilities => '能力';

  @override
  String get inavConfiguratorVersion => '配置程式版本';

  @override
  String get inavFcFirmwareVersion => '飛控韌體版本';

  @override
  String get inavSensorStatusGyro => '陀螺儀';

  @override
  String get inavSensorStatusGyroShort => '陀螺';

  @override
  String get inavSensorStatusAccel => '加速度計';

  @override
  String get inavSensorStatusAccelShort => '加速';

  @override
  String get inavSensorStatusBaro => '氣壓計';

  @override
  String get inavSensorStatusBaroShort => '氣壓';

  @override
  String get inavSensorStatusMag => '磁力計';

  @override
  String get inavSensorStatusMagShort => '磁';

  @override
  String get inavSensorStatusGps => 'GPS';

  @override
  String get inavSensorStatusGpsShort => 'GPS';

  @override
  String get inavSensorStatusSonar => '超聲波/測距';

  @override
  String get inavSensorStatusSonarShort => '聲納';

  @override
  String get inavSensorAirspeed => '空速';

  @override
  String get inavSensorAirspeedShort => '速度';

  @override
  String get inavSensorOpticalFlow => '光流';

  @override
  String get inavSensorOpticalFlowShort => '光流';

  @override
  String get inavSensorDataFlashNotFound => '未找到資料快閃記憶體';

  @override
  String get inavSensorDataFlashFreeSpace => '資料快閃記憶體: 剩餘 ';

  @override
  String get inavGpsStatus => 'GPS 狀態';

  @override
  String get inavSensorsTitle => '感測器';

  @override
  String get inavBlackboxTitle => '黑匣子';

  @override
  String get inavPortsTitle => '端口';

  @override
  String get inavFailsafeTitle => '失控保護';

  @override
  String get inavOsdTitle => 'OSD';

  @override
  String get inavAdjustmentsTitle => '調整';

  @override
  String get inavAdjustmentsNoDataHint => '無調整資料，請檢查連線或重新整理';

  @override
  String get inavProgrammingPlaceholder =>
      'INAV 程式設計：JavaScript 腳本編輯與上傳功能尚未實作。';

  @override
  String get inavTabSearch => '搜尋';

  @override
  String get inavSearchHint => '搜尋設定…';

  @override
  String get inavSearchNoResults => '未找到符合的參數';

  @override
  String get inavProgrammingLogicConditions => '邏輯條件';

  @override
  String get inavProgrammingPidControllers => 'PID 控制器';

  @override
  String get inavNoLogicConditions => '無邏輯條件';

  @override
  String get inavNoProgrammablePids => '無可編程 PID';

  @override
  String get inavLogicId => '#';

  @override
  String get inavLogicEnabled => '啟用';

  @override
  String get inavLogicOp => '操作';

  @override
  String get inavLogicAType => 'A 類型';

  @override
  String get inavLogicAVal => 'A 值';

  @override
  String get inavLogicBType => 'B 類型';

  @override
  String get inavLogicBVal => 'B 值';

  @override
  String get inavLogicActivator => '啟動';

  @override
  String get inavLogicFlags => '標誌';

  @override
  String get inavPidId => '#';

  @override
  String get inavPidEnabled => '啟用';

  @override
  String get inavPidSetpoint => '設定點';

  @override
  String get inavPidMeasurement => '測量';

  @override
  String get inavPidP => 'P';

  @override
  String get inavPidI => 'I';

  @override
  String get inavPidD => 'D';

  @override
  String get inavPidFF => 'FF';

  @override
  String get inavPidOutput => '輸出';

  @override
  String get inavPidTabMain => '主PID增益';

  @override
  String get inavPidTabOther => '附加PID增益';

  @override
  String get inavPidTabRates => 'Rates & Expo';

  @override
  String get inavPidTabFilters => '濾波器';

  @override
  String get inavPidTabMechanics => '機械特性';

  @override
  String get inavPidSelectDefaults => '選擇預設值';

  @override
  String get inavPidResetController => '重置 PID';

  @override
  String get inavPidAxisRoll => '橫滾';

  @override
  String get inavPidAxisPitch => '俯仰';

  @override
  String get inavPidAxisYaw => '偏航';

  @override
  String get inavPidProportional => '比例(P)';

  @override
  String get inavPidIntegral => '積分(I)';

  @override
  String get inavPidDerivative => '微分(D)';

  @override
  String get inavPidFeedForward => '前饋';

  @override
  String get inavPidNoData => '未載入 PID 資料';

  @override
  String get inavPidOtherTitle => '其它 PID';

  @override
  String get inavPidFiltersTitle => '濾波器';

  @override
  String get inavPidMechanicsTitle => '機械特性';

  @override
  String get inavPidRatesTitle => 'Rates & Expo';

  @override
  String get inavEzTuneTitle => 'EZ Tune';

  @override
  String get inavEzTuneEnabledTips =>
      '啟用時，Ez Tune 將覆蓋多個 INAV 設定以簡化調整，僅需 7 個滑桿即可自動調整其它設定。適合新用戶與快速調新機。高級建構不建議使用，會覆蓋所有設定；啟用後本頁 PID 設定將由 Ez Tune 覆蓋。';

  @override
  String get inavEzTuneEnable => '啟用';

  @override
  String get inavPreview => '預覽';

  @override
  String get inavConfiguration => '設定';

  @override
  String get inavEscProtocol => '電調協議';

  @override
  String get inavServoRate => '舵機速率';

  @override
  String get inav3dDeadbandLow => '3D 死區下限';

  @override
  String get inav3dDeadbandHigh => '3D 死區上限';

  @override
  String get inav3dNeutral => '3D 中位';

  @override
  String get inavMotors => '電機';

  @override
  String get inavMaster => '總控';

  @override
  String get inavName => '名稱';

  @override
  String get inavMiddle => '中位';

  @override
  String get inavMin => '最小';

  @override
  String get inavMax => '最大';

  @override
  String get inavRate => '速率';

  @override
  String get inavReverse => '反向';

  @override
  String get inavMotor => '電機';

  @override
  String get inavServo => '舵機';

  @override
  String get inavServos => '舵機';

  @override
  String get inavLiveMode => '即時模式';

  @override
  String get inavUpdate => '更新';

  @override
  String get inavAccelerationNoiseRms => '加速度雜訊 RMS';

  @override
  String get inavCurrentA => '電流 [A]';

  @override
  String get inavVoltageV => '電壓 [V]';

  @override
  String get inavMappingTable => '映射表';

  @override
  String get inavOutputMappingNotLoaded => '輸出映射未載入';

  @override
  String get inavFunction => '功能';

  @override
  String get inavMotorMixer => '電機混控';

  @override
  String get inavThrottle => '油門';

  @override
  String get inavRoll => '橫滾';

  @override
  String get inavPitch => '俯仰';

  @override
  String get inavYaw => '偏航';

  @override
  String get inavAdd => '新增';

  @override
  String get inavInput => '輸入';

  @override
  String get inavFixedValue => '固定值';

  @override
  String get inavWeight => '權重';

  @override
  String get inavSpeed => '速度';

  @override
  String get inavActive => '啟用';

  @override
  String get inavServoMixer => '舵機混控';

  @override
  String get inavPwmOutputDisabledWarning =>
      'PWM 輸出已停用，電機與舵機輸出將無法運作。請在下方啟用 PWM_OUTPUT_ENABLE。';

  @override
  String get inavPwmOutputEnableDetailed => '啟用 PWM 輸出（PWM_OUTPUT_ENABLE）';

  @override
  String get inavMotorStopConfigMismatchWarning =>
      '電機停止設定與目前平台類型不匹配，請檢查 MOTOR_STOP（motorstop_on_low）。';

  @override
  String get inavMotorStopDetailed => '電機停止（MOTOR_STOP / motorstop_on_low）';

  @override
  String get inavIdleThrottleDetailed => '怠速油門（throttle_idle）';

  @override
  String get inavThrottleScaleDetailed => '油門比例（throttle_scale）';

  @override
  String get inavMotorPolesDetailed => '電機極數（motor_poles）';

  @override
  String inavIdleThrottleDigitalTip(Object currentPercent) {
    return '提示：數位協議（如 DShot）建議怠速油門 > 7%（目前 $currentPercent%）。';
  }

  @override
  String inavIdleThrottleAnalogTip(Object currentPercent) {
    return '提示：類比協議建議怠速油門 > 10%（目前 $currentPercent%）。';
  }

  @override
  String get inavReversibleMotorsDetailed => '可逆電機（REVERSIBLE_MOTORS）';

  @override
  String get inavReversibleMotorsTip => '提示：啟用可逆電機需要電調支援 3D/可逆模式，並正確設定死區與中位。';

  @override
  String inavMotorIndexShort(Object index) {
    return '電機$index';
  }

  @override
  String get inavMotorTestModeNotes =>
      '電機測試模式提示：\n請先拆下槳葉並保持安全距離。\n解鎖狀態下不允許進入測試模式。';

  @override
  String get inavTestModeDisabledWhileArmed => '測試模式（解鎖時停用）';

  @override
  String get inavEnableMotorOutputControlTestMode => '啟用電機輸出控制（開啟測試模式）';

  @override
  String inavOutputTimerLabel(
      Object ledSuffix, Object outputIndex, Object timerIndex) {
    return 'S$outputIndex$ledSuffix（計時器 $timerIndex）';
  }

  @override
  String get inavThrottleRangeWarning => '油門值應在 [0..1] 範圍內';

  @override
  String get inavWizardAssignMotorIndexHint => '為每個電機位置指派電機編號。\n每個編號必須唯一。';

  @override
  String inavMotorPosition(Object index) {
    return '電機位置 $index';
  }

  @override
  String get inavInvalidMotorMappingDuplicate => '映射無效（存在重複電機編號）。';

  @override
  String get inavApply => '套用';

  @override
  String inavMotorHash(Object index) {
    return '電機 #$index';
  }

  @override
  String get inavEzTunePreview => 'PID 預覽';

  @override
  String get inavEzTuneRatePreview => '速率預覽';

  @override
  String get inavPidStabilizedRates => '自穩速率';

  @override
  String get inavPidStabilizedExpo => '自穩曲線';

  @override
  String get inavPidManualRates => '手動速率';

  @override
  String get inavPidManualExpo => '手動曲線';

  @override
  String get inavPidLimits => '限制';

  @override
  String get inavPidRateDynamics => '速率動態';

  @override
  String get inavPidMainFilters => '主濾波器';

  @override
  String get inavPidAdvancedFilters => '高級濾波器';

  @override
  String get inavPidDtermFilters => 'D-term 濾波器';

  @override
  String get inavPidRpmFilters => 'RPM 濾波器';

  @override
  String get inavPidITermMechanics => 'I-term 機械特性';

  @override
  String get inavPidDTermMechanics => 'D-term 機械特性';

  @override
  String get inavPidTpaMechanics => '推力PID衰減';

  @override
  String get inavPidFwLevelTrim => '固定翼水平調整';

  @override
  String get inavPidNoRates => '未載入 Rates 資料';

  @override
  String get inavPidNoRateProfile => '未載入 Rate Profile。';

  @override
  String get inavPidNoRateDynamics => '韌體未回傳 Rate Dynamics。';

  @override
  String get inavAdvTuningSectionLaunch => '固定翼發射設定';

  @override
  String get inavAdvTuningSectionFixedWingLanding => '固定翼著陸設定';

  @override
  String get inavAdvTuningSectionPower => '電池估算設定';

  @override
  String get inavAdvTuningSectionFixedWingNav => '固定翼導航設定';

  @override
  String get inavAdvTuningSectionMultiRotorNav => '多旋翼導航設定';

  @override
  String get inavAdvTuningSectionMultirotorBraking => '多旋翼煞車模式設定';

  @override
  String get inavAdvTuningSectionRth => '返航設定';

  @override
  String get inavAdvTuningSectionGeozone => '地理圍欄設定';

  @override
  String get inavAdvTuningSectionGeneralNav => '通用導航設定';

  @override
  String get inavAdvTuningSectionWaypoint => '航點飛行設定';

  @override
  String get inavAdvTuningSectionAutoLanding => '自動降落設定';

  @override
  String get inavAdvTuningLaunchIdleThr => '怠速油門';

  @override
  String get inavAdvTuningLaunchIdleDelay => '怠速油門延遲';

  @override
  String get inavAdvTuningWiggleWakeIdle => '擺動喚醒怠速';

  @override
  String get inavAdvTuningLaunchMaxAngle => '最大拋出角度';

  @override
  String get inavAdvTuningLaunchMotorDelay => '油門延遲';

  @override
  String get inavAdvTuningLaunchMinTime => '最小發射啟動時間';

  @override
  String get inavAdvTuningLaunchSpinupTime => '電機加速時間';

  @override
  String get inavAdvTuningLaunchThr => '發射油門';

  @override
  String get inavAdvTuningLaunchClimbAngle => '爬升角度';

  @override
  String get inavAdvTuningLaunchTimeout => '發射超時';

  @override
  String get inavAdvTuningLaunchMaxAltitude => '最大高度';

  @override
  String get inavAdvTuningLaunchEndTime => '結束過渡時間';

  @override
  String get inavAdvTuningFwLandApproachLength => '最終進場長度';

  @override
  String get inavAdvTuningFwLandFinalApproachPitch2throttle => '最終進場俯仰到油門比率修改器';

  @override
  String get inavAdvTuningFwLandGlideAlt => '滑行階段初始高度';

  @override
  String get inavAdvTuningFwLandFlareAlt => '停滯階段初始高度';

  @override
  String get inavAdvTuningFwLandGlidePitch => '滑行階段俯仰值';

  @override
  String get inavAdvTuningFwLandFlarePitch => '停滯階段俯仰值';

  @override
  String get inavAdvTuningFwLandMaxTailwind => '最大順風';

  @override
  String get inavAdvTuningIdlePower => '怠速功率';

  @override
  String get inavAdvTuningCruisePower => '巡航功率';

  @override
  String get inavAdvTuningCruiseSpeed => '巡航速度';

  @override
  String get inavAdvTuningRthEnergyMargin => '返航所需能量';

  @override
  String get inavAdvTuningMinThrottle => '最小油門';

  @override
  String get inavAdvTuningMaxThrottle => '最大油門';

  @override
  String get inavAdvTuningCruiseThrottle => '巡航油門';

  @override
  String get inavAdvTuningAllowManualThrIncrease => '允許手動增加油門';

  @override
  String get inavAdvTuningMinThrottleDownPitch => '最小油門俯衝俯仰';

  @override
  String get inavAdvTuningPitchToThrottle => '俯仰到油門';

  @override
  String get inavAdvTuningPitch2thrSmoothing => '俯仰到油門平滑';

  @override
  String get inavAdvTuningPitch2thrThreshold => '俯仰到油門閾值';

  @override
  String get inavAdvTuningMaxBankAngle => '最大橫滾角';

  @override
  String get inavAdvTuningNavManualClimbRate => '手動爬升率';

  @override
  String get inavAdvTuningMaxClimbAngle => '最大爬升角';

  @override
  String get inavAdvTuningMaxDiveAngle => '最大俯衝角';

  @override
  String get inavAdvTuningCruiseYawRate => '巡航偏航率';

  @override
  String get inavAdvTuningLoiterRadius => '繞圈半徑';

  @override
  String get inavAdvTuningLoiterDirection => '繞圈方向';

  @override
  String get inavAdvTuningControlSmoothness => '控制平滑度';

  @override
  String get inavAdvTuningSoaringMotorStop => '滑翔電機停止';

  @override
  String get inavAdvTuningSoaringPitchDeadband => '滑翔俯仰死區';

  @override
  String get inavAdvTuningAltControlResponse => '高度控制響應';

  @override
  String get inavAdvTuningUserControlMode => '用戶控制模式';

  @override
  String get inavAdvTuningDefaultAutoSpeed => '預設自動速度';

  @override
  String get inavAdvTuningMaxAutoSpeed => '最大自動速度';

  @override
  String get inavAdvTuningMaxManualSpeed => '最大手動速度';

  @override
  String get inavAdvTuningNavAutoClimbRate => '自動爬升率';

  @override
  String get inavAdvTuningAltholdThrottle => '高度保持油門';

  @override
  String get inavAdvTuningHoverThrottle => '懸停油門';

  @override
  String get inavAdvTuningWpSlowdown => '航點減速';

  @override
  String get inavAdvTuningBrakingSpeedThreshold => '煞車速度閾值';

  @override
  String get inavAdvTuningBrakingDisengageSpeed => '煞車解除速度';

  @override
  String get inavAdvTuningBrakingTimeout => '煞車超時';

  @override
  String get inavAdvTuningBrakingBoostFactor => '煞車增強係數';

  @override
  String get inavAdvTuningBrakingBoostTimeout => '煞車增強超時';

  @override
  String get inavAdvTuningBoostSpeedThreshold => '增強速度閾值';

  @override
  String get inavAdvTuningBoostDisengageSpeed => '增強解除速度';

  @override
  String get inavAdvTuningBrakingBankAngle => '煞車橫滾角';

  @override
  String get inavAdvTuningRthAltMode => '返航高度模式';

  @override
  String get inavAdvTuningRthAltitude => '返航高度';

  @override
  String get inavAdvTuningRthHomeAltitude => '返航到家高度';

  @override
  String get inavAdvTuningClimbFirst => '返航前爬升';

  @override
  String get inavAdvTuningTwoStageClimbMode => '兩階段爬升模式';

  @override
  String get inavAdvTuningTwoStageAltitude => '兩階段高度';

  @override
  String get inavAdvTuningUseLinearDescent => '使用線性下降';

  @override
  String get inavAdvTuningLinearDescentStartDistance => '線性下降起始距離';

  @override
  String get inavAdvTuningClimbIgnoreEmerg => '爬升忽略緊急';

  @override
  String get inavAdvTuningAltControlOverride => '高度控制覆蓋';

  @override
  String get inavAdvTuningTrackbackMode => '軌跡返回模式';

  @override
  String get inavAdvTuningTrackbackDistance => '軌跡返回距離';

  @override
  String get inavAdvTuningSafehomeUsageMode => '安全著陸點模式';

  @override
  String get inavAdvTuningSafehomeMaxDistance => '安全著陸點最大距離';

  @override
  String get inavAdvTuningTailFirst => '機尾優先';

  @override
  String get inavAdvTuningAllowLanding => '返航之後降落';

  @override
  String get inavAdvTuningMinRthDistance => '最小返航距離';

  @override
  String get inavAdvTuningAbortThreshold => '返航終止閾值';

  @override
  String get inavAdvTuningFailsafeMissionDelay => '失控保護任務延遲';

  @override
  String get inavAdvTuningDetectionDistance => '檢測距離';

  @override
  String get inavAdvTuningAvoidAltitudeRange => '避障高度範圍';

  @override
  String get inavAdvTuningSafeAltitudeDistance => '安全高度距離';

  @override
  String get inavAdvTuningSafehomeAsInclusive => '安全點視為包含區';

  @override
  String get inavAdvTuningSafehomeZoneAction => '安全點區域動作';

  @override
  String get inavAdvTuningMrStopDistance => '多旋翼停止距離';

  @override
  String get inavAdvTuningNoWayHomeAction => '無法返航動作';

  @override
  String get inavAdvTuningMaxAltitude => '最大航行高度';

  @override
  String get inavAdvTuningOverridesMotorStop => '覆蓋電機停止';

  @override
  String get inavAdvTuningWaypointRadius => '航點半徑';

  @override
  String get inavAdvTuningWaypointSafeDistance => '航點安全距離';

  @override
  String get inavAdvTuningLoadOnBoot => '啟動時載入';

  @override
  String get inavAdvTuningEnforceAltitude => '強制高度';

  @override
  String get inavAdvTuningFwTrackingAccuracy => '固定翼跟蹤精度';

  @override
  String get inavAdvTuningFwTrackingMaxAngle => '固定翼跟蹤最大角';

  @override
  String get inavAdvTuningFwTurnSmoothing => '固定翼轉彎平滑';

  @override
  String get inavAdvTuningMissionRestart => '任務重啟';

  @override
  String get inavAdvTuningMaxAltVspd => '最大高度垂直速度';

  @override
  String get inavAdvTuningSlowdownMaxAlt => '減速最大高度';

  @override
  String get inavAdvTuningSlowdownMinAlt => '減速最小高度';

  @override
  String get inavAdvTuningMinAltVspd => '最小高度垂直速度';

  @override
  String get inavAdvTuningEmergencyDescentRate => '緊急下降率';

  @override
  String get inavAdvTuningHeadingHoldRateLimit => '航向保持速率限制';

  @override
  String inavGvarLabel(String index) {
    return 'GVAR $index';
  }

  @override
  String get inavMixerWizard => '電機混控精靈';

  @override
  String get inavApplyPresetTitle => '套用預設規則';

  @override
  String get inavApplyPresetContent => '這將載入預設混控規則並套用到飛控。儲存後飛控將重新啟動。';

  @override
  String get inavSaveAndReboot => '儲存並重新啟動';

  @override
  String get inavPlatformConfig => '平台設定';

  @override
  String get inavPlatformType => '平台類型';

  @override
  String get inavMotorDirection => '電機方向';

  @override
  String get inavNormal => '正向';

  @override
  String get inavReversed => '反向';

  @override
  String get inavMixerControlProfileLinking => '混控控制設定聯動';

  @override
  String get inavTimerOutputs => '計時器輸出';

  @override
  String get inavTimerAuto => 'AUTO';

  @override
  String get inavTimerMotors => 'MOTORS';

  @override
  String get inavTimerServos => 'SERVOS';

  @override
  String get inavMixerPreset => '混控預設';

  @override
  String get inavPreset => '預設';

  @override
  String get inavMixerNotLoaded => '混控未載入';

  @override
  String get inavLogicConditions => '邏輯條件';

  @override
  String get inavLogicConditionsNotSupported => '韌體未回傳 Logic conditions（或不支援）。';

  @override
  String get inavLogicConditionsSimplifiedNote =>
      '簡化版編輯器：Enabled / Activator / Operation / OperandA/B type+value / Flags。（後續可繼續依 INAV 的 operand 類型 UI 細化。）';

  @override
  String get inavLoadAndApply => '載入並套用';

  @override
  String get inavLoad => '載入';

  @override
  String get inavTimerOutputsNotRead => '未讀取輸出映射（或韌體未回傳可用 timer）';

  @override
  String inavTimerLabel(String n) {
    return '計時器 $n';
  }

  @override
  String get inavCopy => '複製';

  @override
  String get inavPaste => '貼上';

  @override
  String get inavClear => '清空';

  @override
  String get inavSend => '發送';

  @override
  String get inavSearch => '搜尋';

  @override
  String get inavCliPlaceholder => '在此輸入命令';

  @override
  String get inavMissionSafehomeGeozone => '返航點 / 地理圍欄';

  @override
  String get inavPageNotAvailable => '該頁面在目前韌體下不可用';

  @override
  String get inavSensorConnected => '已連線';

  @override
  String get inavSensorDisconnected => '未連線';

  @override
  String get inavSaveEeprom => '儲存EEPROM';

  @override
  String get inavLoadOsdData => '載入 OSD 資料';

  @override
  String get inavOsdLoading => 'OSD 資料載入中（需要韌體支援 MSP2 OSD API）…';

  @override
  String get inavGpsNavigateToPorts => '前往端口設定';

  @override
  String get inavGpsStatusHint =>
      'GPS 狀態與定位資訊。端口與通訊協定設定請在「端口」頁面為相應串口啟用 GPS 功能。';

  @override
  String get inavGpsStatusHintWithPorts =>
      'GPS 狀態與定位資訊。端口與通訊協定設定請點擊「前往端口設定」或左側「端口」選單。';

  @override
  String get inavUnsavedChanges => '未儲存變更';

  @override
  String get inavSynchronized => '已同步';

  @override
  String get inavError => '錯誤';

  @override
  String get inavReadOnlyPrefix => '唯讀';

  @override
  String get inavPortsIdentifier => '識別碼';

  @override
  String get inavPortsConfiguration => '設定';

  @override
  String get inavPortsTelemetry => '遙測';

  @override
  String get inavPortsSerialRx => '串口接收';

  @override
  String get inavPortsSensors => '感測器';

  @override
  String get inavPortsPeripherals => '外設';

  @override
  String get inavPortsFunction => '功能';

  @override
  String get inavDisabled => '禁用';

  @override
  String get inavMspBaud => 'MSP 鮑率';

  @override
  String get inavTelemetryBaud => '遙測鮑率';

  @override
  String get inavBaud => '鮑率';

  @override
  String get inavAuto => '自動';

  @override
  String get inavPortsHelpLead => '注意:';

  @override
  String get inavPortsHelpBody => '並非所有組合功能都有效，當飛控偵測到端口衝突時便會重置這個端口的設定';

  @override
  String get inavPortsHelpDanger => '一個UART端口只能設定一個功能,同時設定兩個功能，儲存後會重置所有端口設定';

  @override
  String get inavPortsNoConfig => '未讀取到端口設定。';

  @override
  String get inavMspPortWarning => 'MSP 端口警告';

  @override
  String get inavMspPortWarningLead => '注意：';

  @override
  String get inavMspPortWarningText =>
      '在超過兩個 UART 端口上啟用 MSP 可能干擾 USB 通訊。建議在不需要 MSP 的端口上關閉它。';

  @override
  String get inavLedStripLoading =>
      'LED Strip 資料載入中（需要韌體支援 MSP2 LED_STRIP_CONFIG_EX）…';

  @override
  String get inavLoadLedStrip => '載入 LED Strip 設定';

  @override
  String get inavLedStripNoData => '韌體未傳回 LED strip 資料。';

  @override
  String get inavLedGrid => 'LED 網格 (16×16)';

  @override
  String get inavProperties => '屬性';

  @override
  String get inavLedStripHint => '網格編輯、功能選擇、方向/顏色/修飾；儲存寫入 EEPROM，可選重新啟動。';

  @override
  String get inavBaseFunction => '基礎功能';

  @override
  String get inavOverlays => '疊加';

  @override
  String get inavDirections => '方向';

  @override
  String get inavColorIndex => '顏色索引';

  @override
  String get inavParams => '參數 (0..63)';

  @override
  String get inavBlackboxHint =>
      '儲存狀態、Blackbox 設定；儲存寫入 EEPROM。擦除 Dataflash 前請確認。下載日誌功能後續補齊。';

  @override
  String get inavEraseDataflash => '擦除 Dataflash';

  @override
  String get inavDataflash => 'Dataflash';

  @override
  String get inavSdcard => 'SD 卡';

  @override
  String get inavBlackboxNotSupported => '韌體不支援或未讀取';

  @override
  String get inavDevice => '裝置';

  @override
  String get inavRateNum => '速率分子';

  @override
  String get inavRateDen => '速率分母';

  @override
  String get inavIncludeFlagsHex => '包含標誌 (十六進位)';

  @override
  String get inavResetSettings => '恢復預設設定';

  @override
  String get inavSoftSerialWarning => 'SoftSerial 可能對時序敏感';

  @override
  String get inavMsp => 'MSP';

  @override
  String get inavSetupHint =>
      '此頁面用於檢查姿態/感測器狀態與電池/GPS 資訊，並可一鍵「重置設定」。與 INAV 原版一致：重置會觸發飛控重新啟動，應用將自動重連。';

  @override
  String get inavCalibMagTitle => '羅盤校準';

  @override
  String get inavCalibOpflowTitle => '光流校準';

  @override
  String get inavProcessing => '處理中…';

  @override
  String get inavCalibAccStartTitle => '開始加速度計校準';

  @override
  String get inavCalibAccStartContent =>
      '將飛控板依照圖示擺放，然後按下「校準」按鍵。重複 6 個方位動作並且盡量保持穩定。';

  @override
  String get inavCalibAccDoneTitle => '加速度計校準完成';

  @override
  String get inavCalibAccDoneContent => '加速度計校準完成，檢查數值並儲存。';

  @override
  String get inavCalibAccTitle => '加速度計校準';

  @override
  String get inavCalibAccNote =>
      '注意 : 如果陀螺儀以不同角度安裝或安裝在飛控下方，請依照圖示中陀螺儀指向的步驟進行校準，否則將無法完成校準';

  @override
  String get inavCalibAccValues => '加速度計數值';

  @override
  String get inavCalibAccCalibrate => '校準加速度計';

  @override
  String get inavCalibAccReset => '重置校準';

  @override
  String get inavCalibMagStart => '開始羅盤校準';

  @override
  String get inavCalibOpflowStart => '開始光流校準';

  @override
  String get inavCalibMagButton => '校準羅盤';

  @override
  String get inavCalibOpflowButton => '校準光流';

  @override
  String get inavCalibMagHint => '開始校準之後，您有 30 秒的時間將飛行器旋轉到各個方向(前後左右上下)';

  @override
  String get inavCalibOpflowHint => '開始校準後，你有 30 秒的時間推動飛機沿前進方向移動。';

  @override
  String get inavModesHint =>
      '為每個模式 (Box) 設定 AUX 通道與 PWM 範圍；儲存後寫入 EEPROM，無需重新啟動。';

  @override
  String get inavAddRange => '新增範圍';

  @override
  String get inavModeId => '模式 ID';

  @override
  String get inavAuxChannel => 'AUX 通道';

  @override
  String get inavRange => '範圍';

  @override
  String get inavFailsafeStage2Title => 'Stage 2 失控設定';

  @override
  String get inavNoData => '暫無資料';

  @override
  String get inavFailsafeStage2Action => 'Stage 2 失控動作';

  @override
  String get inavFailsafeDelay => '失控延時 (0.1s)';

  @override
  String get inavFailsafeThrottle => '失控油門 (us)';

  @override
  String get inavFailsafeOffDelay => '失控關斷延時 (0.1s)';

  @override
  String get inavMinDistanceLimit => '啟用最小距離限制';

  @override
  String get inavMinDistanceCm => '最小距離 (cm)';

  @override
  String get inavMinDistanceProc => '最小距離動作';

  @override
  String get inavUseStage2 => '沿用 Stage 2';

  @override
  String get inavResetAndReboot => '重置並重新啟動';

  @override
  String get inavConfirmReset => '確認重置設定';

  @override
  String get inavConfirmResetContent => '此操作會恢復預設設定並重新啟動飛控，可能導致飛控設定遺失。確定繼續？';

  @override
  String get inavCancel => '取消';

  @override
  String get inavClose => '關閉';

  @override
  String get inavArmingChecks => '解鎖前檢查';

  @override
  String get inavBlockedUavNotLevel => '飛行器處於水平狀態';

  @override
  String get inavBlockedSensorsCalibrating => '即時校準';

  @override
  String get inavBlockedSystemOverloaded => 'CPU 負載';

  @override
  String get inavBlockedNavigationSafety => '導航處於安全狀態';

  @override
  String get inavBlockedCompassNotCalibrated => '羅盤已校準';

  @override
  String get inavBlockedAccelerometerNotCalibrated => '加速度計已校準';

  @override
  String get inavBlockedInvalidSetting => '設定已驗證';

  @override
  String get inavBlockedHardwareFailure => '硬體處於正常狀態';

  @override
  String get inavItem => '項目';

  @override
  String get inavValue => '值';

  @override
  String get inavCellCount => '電芯數';

  @override
  String get inavBatteryVoltage => '電池電壓';

  @override
  String get inavBatteryPercent => '電量統計';

  @override
  String get inavBatteryRemaining => '電池剩餘容量';

  @override
  String get inavBatteryFullWhenPlugged => '電池充滿時插入';

  @override
  String get inavUseCapacityThresholds => '電池使用上限閾值';

  @override
  String get inavPowerW => '功率';

  @override
  String get inavMahDrawn => '已用容量';

  @override
  String get inavWhDrawn => '已用容量';

  @override
  String get inavGpsFixType => '定位類型';

  @override
  String get inavGpsSatCount => '衛星數';

  @override
  String get inavGpsLat => '緯度';

  @override
  String get inavGpsLon => '經度';

  @override
  String get inavGpsFixNone => '無定位';

  @override
  String get inavGpsFix2d => '2D';

  @override
  String get inavGpsFix3d => '3D';

  @override
  String get inavGpsStats => 'GPS 統計';

  @override
  String get inavMap => '地圖';

  @override
  String get inavGpsWaiting => '等待 GPS 資料…';

  @override
  String get inavGpsAlt => '海拔';

  @override
  String get inavGpsSpeed => '速度';

  @override
  String get inavGpsDistanceToHome => '距返航點';

  @override
  String get inavGpsHdop => 'HDOP';

  @override
  String get inavGpsEph => 'EPH';

  @override
  String get inavGpsEpv => 'EPV';

  @override
  String inavGpsUnknown(String n) {
    return '未知($n)';
  }

  @override
  String get inavGpsNotFound => '未偵測到 GPS（或未啟用）';

  @override
  String get inavGpsNotRead => 'GPS 資料未讀取';

  @override
  String get inavWebView2Required => '3D 需要 WebView2 Runtime（Windows）';

  @override
  String get inavWebView2Hint => '請安裝 Microsoft Edge WebView2 Runtime。';

  @override
  String get inavSwitchTo2d => '切換到 2D';

  @override
  String get inav3dLoadFailed => '3D 載入失敗';

  @override
  String get inavRetry => '重試';

  @override
  String get inavInfo => '資訊';

  @override
  String get inavInstruments => '儀表';

  @override
  String get inavSwitchTo3d => '切換到 3D';

  @override
  String get inavAttitudeNotLoaded => '姿態資料未載入（需要 MSP_ATTITUDE）';

  @override
  String get inavAttitudeModel => '姿態 / 模型 (Attitude)';

  @override
  String get inavSetupItem => '項目';

  @override
  String get inavSetupX => 'X';

  @override
  String get inavSetupY => 'Y';

  @override
  String get inavSetupZ => 'Z';

  @override
  String get inavConfigHelpNote =>
      '設定樹來自 INAV Setting API。點擊群組展開。儲存寫入 EEPROM 並重新啟動。';

  @override
  String get inavConfigPageHelp =>
      '此頁面用於設定感測器硬體、功能開關、電壓/電流計、VTX、雲台、頭追等。儲存會寫入 EEPROM 並重新啟動飛控，隨後將自動重連。';

  @override
  String get inavReceiverHint =>
      '設定接收機類型、通道對應與 RC 平滑；儲存後寫入 EEPROM 並重新啟動。虛擬搖桿僅在接收機類型為 MSP 時可用。';

  @override
  String get inavRcChannels => 'RC 通道';

  @override
  String get inavChannelMap => '通道對應 (RC Map)';

  @override
  String get inavVirtualJoystick => '虛擬搖桿';

  @override
  String get inavVirtualJoystickTitle => '虛擬搖桿';

  @override
  String get inavVirtualJoystickHint =>
      'INAV 原版在瀏覽器中透過新視窗開啟虛擬搖桿，用於無遙控器時測試。本應用暫不提供獨立搖桿視窗；連接時請使用真實接收機或模擬器。';

  @override
  String get inavOk => '確定';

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
  String get inavNotRead => '未讀取';

  @override
  String get inavStep => '步驟';

  @override
  String inavStepNumber(Object number) {
    return 'Step $number';
  }

  @override
  String get inavProject => '項目';

  @override
  String get inavMagCalibrated => '羅盤已校準';

  @override
  String get inavCfgSensors => '感測器';

  @override
  String get inavCfgAccelerometer => '加速度計';

  @override
  String get inavCfgMagnetometer => '磁力計';

  @override
  String get inavCfgBarometer => '氣壓計';

  @override
  String get inavCfgPitot => '空速管';

  @override
  String get inavCfgRangefinder => '測距';

  @override
  String get inavCfgOpticalFlow => '光流';

  @override
  String get inavCfgI2cSpeed => 'I2C 速度';

  @override
  String get inavCfgI2c400Warning => '建議使用 800KHZ（部分硬體在 400KHZ 下可能出現 I2C 錯誤）。';

  @override
  String get inavCfgI2cLowWarning => 'I2C 速度過低，可能導致感測器通訊異常。';

  @override
  String get inavCfgFeatures => '功能';

  @override
  String get inavCfgVoltageCurrent => '電壓 / 電流感測器';

  @override
  String get inavCfgVoltageMeterType => '電壓表類型';

  @override
  String get inavCfgBatteryScale => '電池刻度 (vbatscale)';

  @override
  String get inavCfgBatteryVoltage => '電池電壓';

  @override
  String get inavCfgBatteryCurrent => '電池電流';

  @override
  String get inavCfgVoltageSource => '電壓源';

  @override
  String get inavCfgRaw => '原始';

  @override
  String get inavCfgSagCompensated => '壓降補償';

  @override
  String get inavCfgCurrentMeterType => '電流表類型';

  @override
  String get inavCfgCurrentScale => '電流刻度';

  @override
  String get inavCfgCurrentOffset => '電流偏移';

  @override
  String get inavCfgCurrentMeterNotRead => '韌體未傳回 CURRENT_METER_CONFIG。';

  @override
  String get inavCfgBatterySettings => '電池設定';

  @override
  String get inavCfgMiscNotRead => '未讀取到 MISC 設定。';

  @override
  String get inavCfgCells => '電芯數 (bat_cells)';

  @override
  String get inavCfgCellDetectVoltage => '電芯檢測電壓';

  @override
  String get inavCfgMinCellVoltage => '最低電芯電壓';

  @override
  String get inavCfgMaxCellVoltage => '最高電芯電壓';

  @override
  String get inavCfgWarningCellVoltage => '電芯警告電壓';

  @override
  String get inavCfgCapacityUnit => '容量單位';

  @override
  String get inavCfgMah => 'mAh';

  @override
  String get inavCfgMwh => 'mWh';

  @override
  String get inavCfgCapacity => '容量';

  @override
  String get inavCfgCapacityWarning => '容量警告 (%)';

  @override
  String get inavCfgCapacityCritical => '容量危急 (%)';

  @override
  String get inavCfgVtx => '圖傳 (VTX)';

  @override
  String get inavCfgVtxNote => '僅在合法的地方使用圖傳飛行，請始終參考VTX使用手冊和當地法規!';

  @override
  String get inavCfgVtxBand => '頻段';

  @override
  String get inavCfgVtxChannel => '頻道';

  @override
  String get inavCfgVtxPower => '功率等級';

  @override
  String get inavCfgVtxLowPowerDisarm => '當飛行器上鎖時切換為低功率';

  @override
  String get inavCfgGimbal => '雲台';

  @override
  String get inavCfgSensitivity => '靈敏度';

  @override
  String get inavCfgPanChannel => '水平通道';

  @override
  String get inavCfgTiltChannel => '俯仰通道';

  @override
  String get inavCfgRollChannel => '橫滾通道';

  @override
  String get inavCfgHeadtracker => '頭追';

  @override
  String get inavCfgType => '類型';

  @override
  String get inavCfgPanRatio => '水平比例';

  @override
  String get inavCfgTiltRatio => '俯仰比例';

  @override
  String get inavCfgRollRatio => '橫滾比例';

  @override
  String get inavCfgNotSupported => '不支援';

  @override
  String inavCfgLabelNotRead(Object label) {
    return '$label 未讀取';
  }

  @override
  String get inavRcReceiverType => '接收機類型';

  @override
  String get inavRcSerialRx => 'Serial RX';

  @override
  String get inavRcSerialRxInverted => 'Serial RX 反相';

  @override
  String get inavRcSerialRxHalfduplex => 'Serial RX 半雙工';

  @override
  String get inavRcFrSkyOptions => 'FrSky 選項';

  @override
  String get inavRcFrskyPitchRoll => 'FrSky 俯仰/橫滾';

  @override
  String get inavRcSmartportFuelUnit => 'SmartPort 燃油單位';

  @override
  String get inavRcMapNote =>
      '設定 ROLL/PITCH/YAW/THROTTLE 對應的 RC 通道。儲存寫入 MSP_RX_MAP 並重新啟動。';

  @override
  String get inavRcConfigNotRead => '未讀取到接收機設定';

  @override
  String get inavRcNoData => '暫無 RC 資料';

  @override
  String get inavRcMapTo => '對應至';

  @override
  String get inavRcDeadband => 'RC 死區';

  @override
  String get inavRcDeadbandLabel => '遙控器死區';

  @override
  String get inavRcYawDeadband => '偏航死區';

  @override
  String get inavRcRssiSmooth => 'RSSI 與 RC 平滑';

  @override
  String get inavRcRssiChannel => 'RSSI 通道';

  @override
  String get inavRcRssiSource => 'RSSI 來源';

  @override
  String get inavRcSmoothing => 'RC 平滑';

  @override
  String get inavRcThrottle => '油門';

  @override
  String get inavRcThrottleMid => '油門中位';

  @override
  String get inavRcThrottleExpo => '油門曲線';

  @override
  String get inavModesHideUnused => '隱藏未使用的模式';

  @override
  String get inavModesConfig => '模式設定';

  @override
  String get inavModesOther => '手動模式';

  @override
  String get inavModesNoData => '暫無模式資料';

  @override
  String get inavModesNoDataHint => '請點擊重新整理或新增模式範圍';

  @override
  String get inavCfgFeatureGeozone => '地理圍欄';

  @override
  String get inavCfgFeatureFwAutotrim => '固定翼自動配平';

  @override
  String get inavCfgFeatureBatProfileAutoswitch => '電池配置自動切換';

  @override
  String get inavCfgFeatureThrVbatComp => '油門電壓補償';

  @override
  String get inavCfgFeatureTxProfSel => '發射機配置選擇';

  @override
  String get inavCfgFeatureFwLaunch => '固定翼發射';

  @override
  String get inavCfgFeatureAirmode => '空中模式';

  @override
  String get inavCfgFeatureOsd => 'OSD';

  @override
  String get inavCfgFeatureSoftspi => '軟SPI';

  @override
  String get inavCfgFeaturePwmOutputEnable => 'PWM輸出使能';

  @override
  String get inavCfgFeatureBlackbox => '黑匣子';

  @override
  String get inavCfgFeatureDashboard => '儀表盤';

  @override
  String get inavCfgFeatureLedStrip => 'LED燈帶';

  @override
  String get inavCfgFeatureRssiAdc => 'RSSI ADC';

  @override
  String get inavCfgFeatureReversibleMotors => '反轉電機';

  @override
  String get inavCfgFeatureTelemetry => '遙測';

  @override
  String get inavCfgFeatureGps => 'GPS';

  @override
  String get inavCfgFeatureSoftserial => '軟串口';

  @override
  String get inavCfgFeatureVbat => '電池電壓';

  @override
  String get inavCfgFeatureCurrentMeter => '電流計';

  @override
  String get inavAdvTuningTitle => '進階調整';

  @override
  String get inavAdvTuningRefresh => '重新整理';

  @override
  String get inavAdvTuningRefreshBusy => '重新整理中…';

  @override
  String get inavAdvTuningSaveReboot => '儲存並重新啟動';

  @override
  String get inavAdvTuningSaveBusy => '儲存中…';

  @override
  String get inavAdvTuningSubtitleFw => '固定翼調整';

  @override
  String get inavAdvTuningSubtitleMr => '多旋翼調整';

  @override
  String get inavAdvTuningSubtitleGeneric => '通用調整';

  @override
  String get inavAdvTuningHeaderAirplane => '固定翼進階調整';

  @override
  String get inavAdvTuningHeaderMultirotor => '多旋翼進階調整';

  @override
  String get inavAdvTuningHeaderGeneric => '進階調整：通用設定';

  @override
  String get inavConfigurationFeatureEnabled => '啟用';

  @override
  String get speedNavigationSettings => '速度和導航設定';

  @override
  String get cruiseSpeed => '巡航速度';

  @override
  String get cruiseSpeedDescription => '自動模式下的目標速度';

  @override
  String get waypointOvershoot => '航點過沖';

  @override
  String get waypointOvershootDescription => '允許越過航點的最大距離';

  @override
  String get navl1Period => 'L1導航週期';

  @override
  String get navl1PeriodDescription => 'L1控制器週期，影響轉彎平滑度';

  @override
  String get navl1Damping => 'L1導航阻尼';

  @override
  String get navl1DampingDescription => 'L1控制器阻尼係數';

  @override
  String get turnRadius => '轉彎半徑';

  @override
  String get turnRadiusDescription => '車輛最小轉彎半徑，0表示使用預設值';

  @override
  String get turnMaxG => '最大轉彎G力';

  @override
  String get turnMaxGDescription => '轉彎時的最大橫向加速度';

  @override
  String get throttleSettings => '油門設定';

  @override
  String get cruiseThrottle => '巡航油門';

  @override
  String get cruiseThrottleDescription => '自動模式下的巡航油門';

  @override
  String get throttleMin => '最小油門';

  @override
  String get throttleMinDescription => '油門輸出的最小值';

  @override
  String get throttleMax => '最大油門';

  @override
  String get throttleMaxDescription => '油門輸出的最大值';

  @override
  String get auxChannelSettings => '輔助通道設定';

  @override
  String get ch7Option => '通道7功能';

  @override
  String get ch7OptionDescription => 'RC7/AUX1通道功能選項';

  @override
  String get ch8Option => '通道8功能';

  @override
  String get ch8OptionDescription => 'RC8/AUX2通道功能選項';

  @override
  String get ch9Option => '通道9功能';

  @override
  String get ch9OptionDescription => 'RC9/AUX3通道功能選項';

  @override
  String get ch10Option => '通道10功能';

  @override
  String get ch10OptionDescription => 'RC10/AUX4通道功能選項';

  @override
  String get roverPresetTitle => '車船機型預設';

  @override
  String get roverPresetSubtitle => '選擇車型類型和尺寸，一鍵應用優化參數';

  @override
  String get roverPresetSelectType => '1. 選擇車型類型';

  @override
  String get roverPresetSelectSteering => '2. 選擇轉向方式';

  @override
  String get roverPresetSelectDrive => '3. 選擇驅動方式';

  @override
  String get roverPresetSelectSize => '4. 選擇尺寸';

  @override
  String get roverPresetPreview => '參數預覽';

  @override
  String get roverPresetWiring => '接線說明';

  @override
  String get roverPresetApply => '應用參數';

  @override
  String get roverPresetApplying => '應用中...';

  @override
  String get roverPresetCancel => '取消';

  @override
  String get roverPresetServo1 => 'SERVO1';

  @override
  String get roverPresetServo2 => 'SERVO2';

  @override
  String get roverPresetServo3 => 'SERVO3';

  @override
  String get roverPresetServo4 => 'SERVO4';

  @override
  String get roverPresetWiringDiagram => '舵機接線布局圖';

  @override
  String get roverPresetServoConfig => 'SERVO通道配置';

  @override
  String roverPresetParamCount(Object count) {
    return '$count項參數將被應用';
  }

  @override
  String get missionTemplate => '模板';

  @override
  String get missionTemplateEditorTitle => '模板編輯器';

  @override
  String get missionTemplateEditorSubtitle => '預設幾何航線並按參數生成航點';

  @override
  String get missionTemplateShapeType => '圖形類型';

  @override
  String get missionTemplateShapeParams => '圖形參數';

  @override
  String get missionTemplateReferencePoint => '基準點';

  @override
  String get missionTemplateReferenceHome => 'HOME點';

  @override
  String get missionTemplateReferenceMapCenter => '地圖中心';

  @override
  String get missionTemplateReferenceSelectedWaypoint => '當前選中航點';

  @override
  String get missionTemplateBasicSettings => '基礎設定';

  @override
  String get missionTemplateWaypointAltitude => '航點高度';

  @override
  String get missionTemplateHorizontalSpeed => '水平速度';

  @override
  String get missionTemplateVerticalSpeed => '垂直速度';

  @override
  String get missionTemplateShapeCircle => '圓形';

  @override
  String get missionTemplateShapeHexagon => '六邊形';

  @override
  String get missionTemplateShapeBow => '弓形';

  @override
  String get missionTemplateShapeStar => '星形';

  @override
  String get missionTemplateDiameter => '圓的直徑';

  @override
  String get missionTemplateSideLength => '邊長';

  @override
  String get missionTemplateLength => '長';

  @override
  String get missionTemplateWidth => '寬';

  @override
  String get missionTemplateWaypointCount => '航點數量';

  @override
  String get missionTemplateDirection => '生成方向';

  @override
  String get missionTemplateClockwise => '順時針';

  @override
  String get missionTemplateCounterClockwise => '逆時針';

  @override
  String get missionTemplateStartPoint => '起始點';

  @override
  String get missionTemplateTop => '頂部';

  @override
  String get missionTemplateRight => '右側';

  @override
  String get missionTemplateBottom => '底部';

  @override
  String get missionTemplateLeft => '左側';

  @override
  String get missionTemplateType => '類型';

  @override
  String get missionTemplateHexFlatTop => '橫邊置頂';

  @override
  String get missionTemplateHexPointyTop => '尖角置頂';

  @override
  String get missionTemplateTopLeft => '左上';

  @override
  String get missionTemplateTopRight => '右上';

  @override
  String get missionTemplateBottomLeft => '左下';

  @override
  String get missionTemplateBottomRight => '右下';

  @override
  String get missionTemplateGenerateWaypoints => '生成航點';

  @override
  String get missionTemplateNeedFinishDrawingArea => '請先完成或取消區域繪製';

  @override
  String get missionTemplateInvalidParams => '模板參數無效，請先調整';

  @override
  String missionTemplateGeneratedCount(int count) {
    return '已生成 $count 個模板航點';
  }

  @override
  String get compassCalibrationWarning => '校準提示';

  @override
  String get compassCalibrationWarningContent => '請在開闊區域，確保附近沒有強磁設備，避免干擾校準過程。';

  @override
  String get magneticDeclinationSettings => '磁偏角設定';

  @override
  String get autoMagneticDeclination => '自動磁偏角';

  @override
  String get autoMagneticDeclinationDescription => '根據GPS位置自動計算磁偏角';

  @override
  String get manualMagneticDeclination => '手動磁偏角';

  @override
  String get manualMagneticDeclinationDescription => '手動設定磁偏角（度）';

  @override
  String get compassConfiguration => '指南針設定';

  @override
  String get compassLearningMode => '指南針學習模式';

  @override
  String get compassLearningModeDescription => '開啟後飛行中自動學習磁力計校準';

  @override
  String get primaryCompass => '主指南針';

  @override
  String get primaryCompassDescription => '選擇主要使用的指南針';

  @override
  String get compass3 => '指南針3';

  @override
  String get calibrationFitness => '校準適應度';

  @override
  String get calibrationFitnessDescription => '校準品質要求，值越小要求越嚴格';

  @override
  String get fitnessNormal => '普通';

  @override
  String get fitnessStrict => '嚴格';

  @override
  String get fitnessRelaxed => '寬鬆';

  @override
  String get compassList => '指南針列表';

  @override
  String compassDetectedCount(int count) {
    return '檢測到：$count 個';
  }

  @override
  String get compassTypeInternal => '內置';

  @override
  String get compassTypeExternal => '外置';

  @override
  String get compassStatusActive => '工作中';

  @override
  String get compassStatusInactive => '未激活';

  @override
  String get compassCalibrationTitle => '指南針校準';

  @override
  String get compassCalibrationDescription => '校準指南針感測器以獲得準確的方向資料';

  @override
  String get enableKeyboardControl => '啟用鍵盤控制';

  @override
  String get keyMappingDescription => '鍵位說明';

  @override
  String get keyUp => '上升';

  @override
  String get keyDown => '下降';

  @override
  String get keyLeft => '左旋';

  @override
  String get keyRight => '右旋';

  @override
  String get keyForward => '前進';

  @override
  String get keyBackward => '後退';

  @override
  String get keyMoveLeft => '左移';

  @override
  String get keyMoveRight => '右移';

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
  String get remoteId => '遠程 ID';

  @override
  String get remoteIdScreenSubtitle =>
      'OpenDroneID：經 MAVLink 向飛控傳送操控員位置與航空器識別（需機載遠程 ID 支援）。';

  @override
  String get remoteIdSendWhenConnected => '連線飛機時傳送遠程 ID 資料';

  @override
  String get remoteIdRequireArmStatus =>
      '僅在收到 OPEN_DRONE_ID_ARM_STATUS 後傳送（建議）';

  @override
  String get remoteIdUaGrade => 'UA 類型';

  @override
  String get remoteIdUasId => '航空器 / UAS ID';

  @override
  String get remoteIdSendOperatorId => '傳送操控員 ID';

  @override
  String get remoteIdOperatorId => '操控員 ID';

  @override
  String get remoteIdSendSelfId => '傳送自描述（飛行目的）';

  @override
  String get remoteIdSelfId => '自描述文字';

  @override
  String get remoteIdGroundStationPosition => '地面站位置';

  @override
  String get remoteIdLatitude => '緯度';

  @override
  String get remoteIdLongitude => '經度';

  @override
  String get remoteIdAltitude => '高度 (m)';

  @override
  String get remoteIdHeading => '航向';

  @override
  String get remoteIdHorizontalAccuracy => '水平精度 (m)';

  @override
  String get remoteIdHeadingNA => '無';

  @override
  String get remoteIdLocationLiveGnss => '即時 GNSS（本裝置）';

  @override
  String get remoteIdLocationFixed => '固定位置';

  @override
  String get remoteIdFixedLat => '固定緯度';

  @override
  String get remoteIdFixedLon => '固定經度';

  @override
  String get remoteIdFixedAlt => '固定高度 (m, WGS84)';

  @override
  String get remoteIdArmStatusTitle => '遠程 ID 解鎖狀態';

  @override
  String get remoteIdArmGood => '遠程 ID 正常，可解鎖';

  @override
  String get remoteIdArmBlocked => '遠程 ID 預解鎖失敗';

  @override
  String get remoteIdArmTooltipOk => '遠程 ID：就緒';

  @override
  String get remoteIdArmTooltipPreArm => '遠程 ID：預解鎖未通過 / 未就緒';

  @override
  String get remoteIdArmErrorHintPrefix => '提示：';

  @override
  String get remoteIdArmErrorHintGeneric =>
      '請參考機載遠程 ID 模組說明。常見處理：為本機開啟定位並取得穩定 GNSS；在「遠程 ID」中開啟連線後傳送並保持數傳暢通；確認飛機 GPS 已 3D 定位。';

  @override
  String get remoteIdArmErrorTokenLqc =>
      '位置品質等級（LQC）可能不符合模組或標準要求，請改善 GNSS 環境與精度。';

  @override
  String get remoteIdArmErrorTokenLoc =>
      '航空器位置（OPEN_DRONE_ID_LOCATION）缺失、過期或未通過校驗。';

  @override
  String get remoteIdArmErrorTokenOpLoc =>
      '地面站傳送的操縱員位置（OPEN_DRONE_ID_SYSTEM）無效、過期、精度不足或未持續更新。';

  @override
  String get remoteIdArmErrBadLocData =>
      '航空器位置訊息編碼/校驗失敗，請檢查經緯高、速度、時間戳及飛控是否持續傳送 LOCATION。';

  @override
  String get remoteIdArmErrBadSysData =>
      '系統/操縱員區域訊息編碼/校驗失敗，請檢查 OPEN_DRONE_ID_SYSTEM 各欄位與時間戳。';

  @override
  String get remoteIdArmErrBadId => 'Basic ID 訊息編碼/校驗失敗，請檢查 UAS ID 長度與可列印字元。';

  @override
  String get remoteIdArmErrBadSelfId => '自描述訊息編碼/校驗失敗，請檢查字數與字元。';

  @override
  String get remoteIdArmErrBadOpId => '操縱員 ID 訊息編碼/校驗失敗，請檢查長度與字元。';

  @override
  String get remoteIdArmErrArmStatusNotAvailable =>
      '長時間未收到機載遠程 ID 模組的 ARM_STATUS。請檢查模組接線、供電、序列埠/CAN 鮑率及 DID_* 參數。';

  @override
  String get remoteIdArmErrSystemNotAvailable =>
      '模組側未收到有效的 SYSTEM（操縱員位置）資料。請確認連線飛機後地面站約 1Hz 傳送 OPEN_DRONE_ID_SYSTEM。';

  @override
  String get remoteIdArmErrOperatorLocation =>
      '需要操縱員位置但未就緒。請為本機開啟定位或於「遠程 ID」中使用固定操縱員位置。';

  @override
  String get remoteIdArmErrUaTypeBasicId =>
      'Basic ID 中需要有效的 UA 類型。請在地面站或飛控 DID_* 中設定機型/識別資訊。';

  @override
  String get remoteIdArmErrLostTransmitter => '與遠程 ID 發射端心跳中斷數秒。請檢查模組連線與韌體。';

  @override
  String get remoteIdWaitingArmStatus => '等待飛控上報 OPEN_DRONE_ID_ARM_STATUS…';

  @override
  String get remoteIdLocationPermissionHint => '即時位置需要定位權限。';

  @override
  String get remoteIdDroneIdBanner =>
      '本頁為機載 DID_* 參數。地面站遠程 ID 廣播請使用：主選單 → 遠程 ID。';

  @override
  String get remoteIdOpenFullPage => '開啟遠程 ID 頁面';

  @override
  String get remoteIdUaTypeNone => '未宣告';

  @override
  String get remoteIdUaTypeAeroplane => '固定翼';

  @override
  String get remoteIdUaTypeMultirotor => '直升機/多旋翼';

  @override
  String get remoteIdUaTypeOther => '其他';

  @override
  String get ridScannerTitle => '附近遠程 ID';

  @override
  String get uomRegistrationTitle => 'UOM 實名登記';

  @override
  String get uomRegistrationFcSerialTitle => '飛控序號';

  @override
  String get uomRegistrationConnectFcToView => '請連接飛控後查看';

  @override
  String get uomRegistrationCopySerial => '複製序號';

  @override
  String get uomRegistrationSerialCopied => '飛控序號已複製到剪貼簿';

  @override
  String get uomRegistrationSerialCopyNeedConnection => '請先連接飛控並等待飛控 ID 上報後再複製';

  @override
  String get uomRegistrationUomOfficialTitle => 'UOM 官網';

  @override
  String get uomRegistrationOpenOfficial => '打開官網';

  @override
  String get uomRegistrationTutorialTitle => '實名登記教學';

  @override
  String get uomRegistrationWatchTutorial => '觀看教學';

  @override
  String get uomRegistrationCannotOpenLink => '無法打開連結，請檢查網路或瀏覽器';

  @override
  String get ridScannerSubtitle => '經由藍牙與 Wi‑Fi 接收 OpenDroneID 廣播（Android）。';

  @override
  String get ridScannerStartSearch => '開始搜尋';

  @override
  String get ridScannerStopSearch => '停止搜尋';

  @override
  String get ridScannerNoAircraft => '尚未偵測到航空器。';

  @override
  String get ridScannerSourceBle => '藍牙';

  @override
  String get ridScannerSourceWifi => 'Wi‑Fi';

  @override
  String get ridScannerSourceWifiNan => 'Wi‑Fi NaN';

  @override
  String get ridScannerSetAsMine => '設為我的';

  @override
  String get ridScannerDroneId => '無人機 ID';

  @override
  String get ridScannerDroneLocation => '無人機位置';

  @override
  String get ridScannerOperatorLocation => '操作員位置';

  @override
  String get ridScannerStatus => '狀態';

  @override
  String get ridScannerHeading => '航向';

  @override
  String get ridScannerRelativeAlt => '相對高度';

  @override
  String get ridScannerSeaAlt => '海拔高度';

  @override
  String get ridScannerOpLocType => '位置類型';

  @override
  String get ridScannerUnknown => '未知';

  @override
  String get ridScannerNone => '無';

  @override
  String get ridScannerPermissionHint => '需要定位權限；Android 12 及以上亦需要藍牙掃描與連線權限。';

  @override
  String get ridScannerNearbyWifiOptional =>
      '未授予「附近 Wi‑Fi 裝置」權限，Wi‑Fi 路徑可能無資料；藍牙掃描仍會進行。';

  @override
  String get ridScannerLegacyAndroidBleOnlyNote =>
      'Android 13 以下無法從系統 Wi‑Fi 掃描結果讀取 Beacon 中的 Remote ID。本頁使用藍牙 + Wi‑Fi NaN（Aware，需手機硬體支援）；航空器須透過 NaN 廣播方可在舊系統上走 Wi‑Fi 路徑。';

  @override
  String get ridScannerMapOverlayTitle => '主介面地圖顯示';

  @override
  String get ridScannerMapOverlaySubtitle =>
      '開啟後自動開始搜尋；在背景持續執行，並在地面站主地圖以獨立圖示標出附近航空器（與已連線飛機區分）。不需要時請關閉以省電。';

  @override
  String get ridScannerHelpTitle => '附近遠程 ID 說明';

  @override
  String get ridScannerHelpBody =>
      'Android：藍牙 + Wi‑Fi（Beacon / NaN）接收附近航空器 OpenDroneID 廣播。\n\niPhone / iPad：可透過藍牙掃描附近廣播（系統對可解析的廣告資料有限制，發現率因裝置而異）。\n\nWindows / macOS / Linux 電腦端：目前版本不支援附近 Remote ID 硬體掃描，請使用 Android 手機或平板。\n\nAndroid 13 以下無法從系統 Wi‑Fi 掃描讀取 Beacon 中的 Remote ID；本應用在 Android 上會使用藍牙並在支援時使用 Wi‑Fi NaN（Aware）。\n\n「主介面地圖顯示」開啟後，即使離開本頁也會保持掃描。';

  @override
  String get ridScannerHelpClose => '關閉';

  @override
  String get ridScannerDeviceAddress => '裝置位址';

  @override
  String get ridScannerDetailTitle => '詳細資訊';

  @override
  String get ridScannerEmptyWhenSwitchOff =>
      '請開啟上方「主介面地圖顯示」開關，將自動開始搜尋並在主地圖標出附近航空器。';

  @override
  String get ridScannerNonAndroidBleNote =>
      '本機為藍牙掃描；Wi‑Fi（Beacon / NaN）被動接收僅在 Android 上提供。';

  @override
  String get ridScannerIosBleOnlyNote =>
      'iPhone / iPad：可透過藍牙掃描附近 Remote ID；Wi‑Fi（Beacon / NaN）僅在 Android 上提供。';

  @override
  String get ridScannerDesktopNoScanNote =>
      '電腦端（Windows / macOS / Linux）目前版本不支援以藍牙或 Wi‑Fi 硬體掃描附近 Remote ID。請在 Android 手機或平板上使用此功能。';

  @override
  String get ridScannerScanModeTitle => '掃描來源';

  @override
  String get ridScannerScanModeSubtitle =>
      'Wi‑Fi 路徑在 Android 13+ 需「附近 Wi‑Fi 裝置」權限；切換模式會清空下列清單。';

  @override
  String get ridScannerScanModeBle => '藍牙';

  @override
  String get ridScannerScanModeWifi => 'Wi‑Fi';

  @override
  String get ridScannerScanModeBoth => '藍牙+Wi‑Fi';

  @override
  String get ridScannerProximityAlertTitle => '近距離報警';

  @override
  String get ridScannerProximityAlertSubtitle =>
      '掃描開啟時，若任一已解碼且具備有效廣播位置的航空器與本機 GNSS 水平距離小於下方設定值，將循環播放系統提示音，直至離開該距離。';

  @override
  String get ridScannerProximityDistanceLabel => '報警距離（公尺）';

  @override
  String get ridScannerProximityDistanceHint => '10～10000 公尺';

  @override
  String get ardupilotPidTuneAnalysisTitle => 'PID 日誌分析';

  @override
  String get ardupilotPidTuneMenuEntry => 'PID 調參分析';

  @override
  String get ardupilotPidTuneDisclaimer =>
      '本功能僅為離線輔助：結果不保證最優，不能替代機上 AUTOTUNE。試飛前請在安全環境驗證。';

  @override
  String get ardupilotPidTuneExportParam => '匯出 .param';

  @override
  String get ardupilotPidTuneUseAi => '使用 AI';

  @override
  String get ardupilotPidTuneAiPrivacyHint =>
      '開啟後，將發送摘要化指標及 PID 參數名與數值。需在系統設定中開啟 AI 總開關。';

  @override
  String get ardupilotPidTuneReanalyze => '重新分析';

  @override
  String get ardupilotPidTuneCurrentValue => '目前值';

  @override
  String get ardupilotPidTuneSuggestedValue => '建議值';

  @override
  String get ardupilotPidTuneChangePercent => '變化率';

  @override
  String get ardupilotPidTuneStartAnalysis => '開始分析';

  @override
  String get ardupilotPidTuneSendFullParms => '全量 PARM 供 AI';

  @override
  String get ardupilotPidTuneSendExtendedLog => '擴展日誌摘要供 AI';

  @override
  String get ardupilotPidTuneAdvancedAiTitle => 'AI 與上傳內容';

  @override
  String get ardupilotPidTuneFullParmsSubtitle =>
      '上傳末態參數（鍵數過多時會截斷並標記），需按「開始分析」後才送往雲端。';

  @override
  String get ardupilotPidTuneExtendedLogSubtitle =>
      '聚合 MODE/VIBE/CTUN 摘要；需重新掃描日誌，僅在按「開始分析」時執行。';

  @override
  String get ardupilotPidTuneResultsTab => '分析結果';

  @override
  String get ardupilotPidTuneLogEvalTitle => '日誌與跟蹤評估';

  @override
  String get ardupilotPidTuneEvalFootnote =>
      '以上為基於本機指標的啟發式結論，請搭配本段日誌的飛行模式與實際狀況理解。';

  @override
  String get ardupilotPidTunePidCompareSection => 'PID 建議參數對照';

  @override
  String get ardupilotPidTuneParseWarningsTitle => '解析與資料說明';

  @override
  String get ardupilotPidTuneEvalVehicleMulticopter => '多旋翼（角速率日誌）';

  @override
  String get ardupilotPidTuneEvalVehicleQuadplane => '垂起（固定翼 + Q 模式雙套角速率 PID）';

  @override
  String get ardupilotPidTuneEvalVehiclePlane => '固定翼或其他（非多旋翼角速率日誌）';

  @override
  String ardupilotPidTuneEvalVehicleLine(String vehicle) {
    return '機型推斷：$vehicle';
  }

  @override
  String ardupilotPidTuneEvalRateSamples(String count, String hz) {
    return 'RATE 有效採樣：$count 點（約 $hz Hz）。';
  }

  @override
  String ardupilotPidTuneEvalParmCount(String count) {
    return '日誌中解析到的參數條目：$count。';
  }

  @override
  String get ardupilotPidTuneEvalLowData => 'RATE 採樣很少，圖表與指標可能不穩定，請謹慎參考。';

  @override
  String ardupilotPidTuneEvalAxisWorst(String axis, String rms) {
    return '三軸中「$axis」RMS 跟蹤誤差最大（$rms °/s），可優先檢查該軸阻尼、濾波與機械鬆動。';
  }

  @override
  String ardupilotPidTuneEvalHighFreq(String axis, String pct) {
    return '「$axis」15Hz 以上誤差能量佔比偏高（$pct%），需留意機械共振、陀螺雜訊或 D 項/濾波設定。';
  }

  @override
  String ardupilotPidTuneEvalLargeRms(String axis, String rms) {
    return '「$axis」角速率跟蹤 RMS 偏大（$rms °/s），可能存在欠阻尼、積分飽和或外擾。';
  }

  @override
  String ardupilotPidTuneEvalVeryLargeRms(String axis, String rms) {
    return '「$axis」RMS 誤差很高（$rms °/s），請確認該段日誌處於角速率控制下，並檢查增益與振動。';
  }

  @override
  String ardupilotPidTuneEvalPeakSpike(String axis, String peak, String ratio) {
    return '「$axis」尖峰誤差達 $peak °/s（約 $ratio 倍 RMS），可能與模式切換、飽和或短時衝擊有關。';
  }

  @override
  String ardupilotPidTuneEvalDominant(String axis, String hz) {
    return '「$axis」誤差主頻約 $hz Hz，可與功率譜中槳葉/馬達/機體相關峰對照。';
  }

  @override
  String ardupilotPidTuneEvalAiConfidence(String value) {
    return 'AI 置信度：$value';
  }

  @override
  String get ardupilotPidTuneEvalAiWarningsTitle => 'AI 提示';

  @override
  String get ardupilotPidTuneDataNotes => '資料說明';

  @override
  String ardupilotPidTuneDataNotesCountTap(int count) {
    return '資料說明（$count 條）· 點擊查看詳情';
  }

  @override
  String pidWriteSuccessAndSavedToFcStorage(int count) {
    return '已寫入 $count 項參數，並已嘗試保存到飛控儲存';
  }

  @override
  String pidWritePartialFailure(
      int okCount, int failedCount, String failedNames) {
    return '成功 $okCount 項，失敗 $failedCount 項：$failedNames';
  }

  @override
  String get pidNoData => '暫無資料';

  @override
  String get pidWriteToFc => '寫入飛控';

  @override
  String get pidMore => '更多';

  @override
  String get pidAiEnableRequiredHint => '請先登入，並在「系統設定 -> AI 設定」中開啟 AI';

  @override
  String get pidAiPreviewHint =>
      '需先登入並在「系統設定 -> AI 設定」中開啟 AI 總開關，才能使用雲端分析；此處可先查看開關與說明。';

  @override
  String pidAxisSummary(String rms, String hz, String ratio) {
    return 'RMS 誤差 $rms 度/秒 | 主頻 $hz Hz | 高頻能量占比 $ratio%';
  }

  @override
  String get pidCurveApproximationHint =>
      '曲線由 ATT/CTUN 角速度近似生成（未含 RATE），不等同於角速度閉環日誌。';

  @override
  String get pidNoTimeDomainData => '無時域資料';

  @override
  String get pidErrorPowerSpectrumRelative => '誤差功率譜（相對值）';

  @override
  String get pidNoFrequencyDomainData => '無頻域資料';

  @override
  String get pidHertzUnit => '赫茲';

  @override
  String get pidAiNotes => 'AI 說明';

  @override
  String get pidLegendText => '圖例：藍=目標 橙=實際 綠=誤差';

  @override
  String get pidFixedWingRateLoopTitle =>
      '固定翼（速率環：RLL_RATE / PTCH_RATE / YAW_RATE）';

  @override
  String get pidVtolQModeTitle => '垂起 / Q 模式（Q_A_RAT）';

  @override
  String get pidNoParametersToDisplay => '暫無參數可顯示';

  @override
  String pidNoParametersToDisplayInSection(String title) {
    return '$title：暫無參數可顯示';
  }

  @override
  String get pidRuleSuggestion => '規則建議';

  @override
  String get pidFinalSuggestion => '最終建議';

  @override
  String get authLogin => '登入';

  @override
  String get authRegister => '註冊';

  @override
  String get authSkipLogin => '暫不登入';

  @override
  String get authSnackEnterEmailPhonePassword => '請輸入信箱／手機號與密碼';

  @override
  String get authLoginFailed => '登入失敗';

  @override
  String get authEnterEmail => '請輸入信箱';

  @override
  String get authInvalidEmailFormat => '信箱格式不正確';

  @override
  String get authEnterValidPhone => '請輸入正確的手機號';

  @override
  String get authEnterNickname => '請輸入暱稱';

  @override
  String get authPasswordMinLength6 => '密碼至少 6 位';

  @override
  String get authPasswordMismatch => '兩次密碼不一致';

  @override
  String get authEnterVerificationCode => '請輸入驗證碼';

  @override
  String get authRegisterFailed => '註冊失敗';

  @override
  String get authLabelEmailOrPhone => '信箱或手機號';

  @override
  String get authHintPhoneDigitsOnly => '手機號僅限數字';

  @override
  String get authLabelPassword => '密碼';

  @override
  String get authForgotPasswordLink => '忘記密碼？';

  @override
  String get authNoAccountGoRegister => '還沒有帳號？去註冊';

  @override
  String get authLabelEmail => '信箱';

  @override
  String get authHintEmailForLogin => '用於登入';

  @override
  String get authLabelVerificationCode => '驗證碼';

  @override
  String get authHintVerificationCode6Digits => '6 位數字';

  @override
  String get authPleaseEnterEmailFirst => '請先輸入信箱';

  @override
  String get authVerificationSentCheckEmail => '驗證碼已寄出，請查收郵件';

  @override
  String get authSendFailed => '傳送失敗';

  @override
  String get authGetVerificationCode => '取得驗證碼';

  @override
  String get authLabelPhone => '手機號';

  @override
  String get authHintPhoneInputDigitsOnly => '僅輸入數字';

  @override
  String get authLabelNickname => '暱稱';

  @override
  String get authHintPasswordAtLeast6 => '至少 6 位';

  @override
  String get authLabelConfirmPassword => '確認密碼';

  @override
  String get authRecoverPasswordTitle => '找回密碼';

  @override
  String get authRecoverPasswordIntro => '請輸入註冊信箱，我們將寄送驗證碼到您的信箱。';

  @override
  String get authHintEmailReceiveCode => '用於接收驗證碼';

  @override
  String get authLabelNewPassword => '新密碼';

  @override
  String get authLabelConfirmNewPassword => '確認新密碼';

  @override
  String get authButtonResetPassword => '重設密碼';

  @override
  String get authEnterValidEmail => '請輸入正確的信箱';

  @override
  String get authPasswordResetSuccess => '密碼已重設，請登入';

  @override
  String get authResetFailed => '重設失敗';

  @override
  String get authWrongCredentials => '信箱／手機號或密碼錯誤';

  @override
  String get authProvideEmailPhonePassword => '請提供信箱／手機號與密碼';

  @override
  String get authEmailAlreadyRegistered => '該信箱已註冊';

  @override
  String get authPhoneAlreadyRegistered => '該手機號已註冊';

  @override
  String get authUsernameAlreadyRegistered => '該使用者名稱已註冊';

  @override
  String get authNicknameTaken => '該暱稱已被使用';

  @override
  String get authVerificationWrongOrExpired => '驗證碼錯誤或已過期';

  @override
  String get authVerificationExpired => '驗證碼已過期';

  @override
  String get authSendVerificationFailed => '傳送驗證碼失敗';

  @override
  String get authSendCodeTooFrequent => '傳送過於頻繁，請 60 秒後再試';

  @override
  String get authProvidePhoneAndCode => '請提供手機號與驗證碼';

  @override
  String get authPhoneInvalid => '手機號無效';

  @override
  String get authEmailNotRegistered => '該信箱未註冊';

  @override
  String get authInvalidScene => '無效的請求參數';

  @override
  String get authSessionExpired => '登入已過期，請重新登入';

  @override
  String get authProvideCurrentAndNewPassword => '請提供目前密碼與新密碼';

  @override
  String get authCurrentPasswordWrong => '目前密碼錯誤';

  @override
  String get authNewPasswordMinLength6 => '新密碼至少 6 位';

  @override
  String get authProvidePasswordAndNewPhone => '請提供目前密碼與新手機號';

  @override
  String get authWrongPassword => '密碼錯誤';

  @override
  String get authEnter11DigitPhone => '請輸入 11 位手機號';

  @override
  String get authPhoneUsedByOtherAccount => '該手機號已被其他帳號使用';

  @override
  String get pointsRedeemScreenTitle => '積分兌換';

  @override
  String get pointsRedeemRewardCoupon50 => '50 無門檻券';

  @override
  String get pointsRedeemRewardAet405aWing => 'AET-405A-WING';

  @override
  String get pointsRedeemRewardAetH743Basic => 'AET-H743-BASIC';

  @override
  String get pointsRedeemRewardAetU7 => 'AET-U7 飛控';

  @override
  String get pointsRedeemConfirmTitle => '確認兌換';

  @override
  String pointsRedeemConfirmMessage(int points, String title) {
    return '確定使用 $points 積分兌換「$title」？\n兌換後將扣減 $points 積分，並產生兌換碼。';
  }

  @override
  String get pointsRedeemConfirmSubmit => '確定兌換';

  @override
  String get pointsRedeemSuccessSnack => '兌換成功，請複製兌換碼聯絡客服';

  @override
  String pointsRedeemFailed(String error) {
    return '兌換失敗：$error';
  }

  @override
  String get pointsRedeemCopied => '已複製到剪貼簿';

  @override
  String pointsRedeemCurrentPoints(int total) {
    return '目前積分：$total';
  }

  @override
  String get pointsRedeemCodeUsageHint => '兌換碼可複製給客服使用。';

  @override
  String pointsRedeemPointsCost(int points) {
    return '$points 積分';
  }

  @override
  String get pointsRedeemAction => '兌換';

  @override
  String get pointsRedeemInsufficient => '積分不足';

  @override
  String pointsRedeemLastRedemption(String title) {
    return '本次兌換：$title';
  }

  @override
  String pointsRedeemRedeemedAt(String time) {
    return '兌換時間：$time';
  }

  @override
  String get pointsRedeemCopy => '複製';

  @override
  String get pointsRedeemHistoryTitle => '兌換紀錄';

  @override
  String get pointsRedeemEmptyHistory => '尚無兌換紀錄';

  @override
  String get pointsRedeemStatusVerified => '已核銷';

  @override
  String pointsRedeemVerifiedAt(String time) {
    return '核銷時間：$time';
  }

  @override
  String get pointsRedeemUnknownReward => '兌換';

  @override
  String get fcRouterNotConnectedCannotOpen => '未連線，無法進入飛控設定';

  @override
  String get fcRouterProbingMsp => '正在偵測 MSP…';

  @override
  String get fcRouterDetectingProtocol => '正在辨識協定…';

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
      'Betaflight 設定器（MSP 接入）—— 本頁為占位，後續依 betaflight-configurator 原始碼移植。';

  @override
  String get bfPlaceholderNotMspBody => '目前未連線 MSP 飛控，或協定非 Betaflight。';

  @override
  String get bfPlaceholderRefNote =>
      '參考：將 betaflight-configurator 複製到本機後，可對照其 src 下的 MSP 與各 Tab 實作對應功能。';

  @override
  String get bfPlaceholderCliNote =>
      'CLI：可複用 INAV 的 CLI 頁邏輯（MSP 透傳或 EEPROM 寫入），需適配 BF 的 CLI 指令集。';

  @override
  String get bfPlaceholderRefButtonLabel => '參考 D:\\betaflight-configurator 移植';

  @override
  String get inavSettingsLoadCatalog => '載入參數';

  @override
  String get inavSettingsSaveEeprom => '儲存 EEPROM';

  @override
  String get inavSettingsReboot => '重新啟動';

  @override
  String get inavSettingsSearchHint => '搜尋 setting 名稱…';

  @override
  String get inavSettingsLoading => '載入中…';

  @override
  String get inavSettingsEmptyList => '尚無參數（點「載入參數」）';

  @override
  String get inavSettingsNoSearchMatch => '找不到符合項（請先點「載入參數」）';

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
  String get inavSettingsEditorWrite => '寫入';

  @override
  String get inavSettingsEditorSelect => '選擇';

  @override
  String get inavSettingsEditorValue => '值';

  @override
  String get inavSettingsEnterValidDecimal => '請輸入合法小數';

  @override
  String get inavSettingsEnterValidInteger => '請輸入合法整數';

  @override
  String get roverConfigTitle => '车船机型配置';

  @override
  String get roverConfigSubtitle => '选择车型和尺寸，一键应用优化参数';

  @override
  String get roverConfigApplyParams => '应用参数';

  @override
  String get roverConfigTabPreview => '参数预览';

  @override
  String get roverConfigTabWiring => '接线说明';

  @override
  String get roverConfigStep1ChooseType => '1. 选择车型类型';

  @override
  String get roverConfigStep2SteeringDrive => '2. 选择转向与驱动';

  @override
  String get roverConfigStep2OmniType => '2. 选择全向轮类型';

  @override
  String get roverConfigChooseBoatSize => '选择船型尺寸';

  @override
  String roverConfigChooseSizeNumbered(String step) {
    return '$step. 选择尺寸';
  }

  @override
  String get roverConfigSelectVehicleFirst => '请选择车型配置';

  @override
  String roverConfigParamsToApply(int count) {
    return '共 $count 项参数将被应用';
  }

  @override
  String roverConfigParamsCountItems(int count) {
    return '$count项';
  }

  @override
  String get roverParamCategoryBase => '基础设置';

  @override
  String get roverParamCategorySteeringPid => '转向PID';

  @override
  String get roverParamCategoryFilter => '滤波器';

  @override
  String get roverParamCategoryNavigation => '导航参数';

  @override
  String get roverParamCategoryThrottle => '油门设置';

  @override
  String get roverParamCategorySpeed => '速度限制';

  @override
  String get roverParamCategoryTurn => '转向参数';

  @override
  String get roverParamCategoryServo => '舵机配置';

  @override
  String get roverParamCategoryFailsafe => '失控保护';

  @override
  String get roverParamCategoryBrake => '刹车设置';

  @override
  String get roverParamCategoryOther => '其他参数';

  @override
  String get roverConfigServoLayoutTitle => '舵机接线布局图';

  @override
  String get roverConfigWiringCaption => '接线说明';

  @override
  String get roverConfigServoChannelTitle => 'SERVO通道配置';

  @override
  String get roverConfigServoUnconfigured => '未配置';

  @override
  String roverConfigServoFunctionN(int n) {
    return '功能$n';
  }

  @override
  String roverConfigSetParamFailed(String name) {
    return '设置参数 $name 失败';
  }

  @override
  String get heliConfigTitle => '直升机机型配置';

  @override
  String get heliConfigSubtitle => '选择机型类型和尺寸，一键应用优化参数';

  @override
  String get heliConfigApplyParams => '应用参数';

  @override
  String get heliConfigStep1MainType => '1. 选择主类型';

  @override
  String get heliConfigTraditionalMobileTitle => '传统单旋翼';

  @override
  String get heliConfigTraditionalMobileSubtitle => '带尾桨控制';

  @override
  String get heliConfigDualMobileTitle => '双旋翼无尾桨';

  @override
  String get heliConfigDualMobileSubtitle => '共轴/纵列/横列';

  @override
  String get heliConfigStep2Size => '2. 选择尺寸';

  @override
  String get heliSizeSmall => '小';

  @override
  String get heliSizeMedium => '中';

  @override
  String get heliSizeLarge => '大';

  @override
  String get heliDualModeCoaxial => '共轴';

  @override
  String get heliDualModeTandem => '纵列';

  @override
  String get heliDualModeTransverse => '横列';

  @override
  String get heliConfigTraditionalDesktopTitle => '传统单旋翼带尾桨';

  @override
  String get heliConfigTraditionalDesktopDesc => '最常见的直升机布局，通过尾桨抵消主旋翼扭矩';

  @override
  String get heliConfigDualDesktopTitle => '双旋翼无尾桨';

  @override
  String get heliConfigDualDesktopDesc => '共轴、纵列式或横列式布局，无需尾桨';

  @override
  String get heliConfigStep2SizeDesktop => '2. 选择尺寸';

  @override
  String get heliSizeCardSmallTitle => '小型电动';

  @override
  String get heliSizeCardSmallSub => '450-500级 | 1-2kg';

  @override
  String get heliSizeCardMediumTitle => '中型电/油动';

  @override
  String get heliSizeCardMediumSub => '600-700级 | 3-6kg';

  @override
  String get heliSizeCardLargeTitle => '大型油动/涡轴';

  @override
  String get heliSizeCardLargeSub => '800+级 | 8kg+';

  @override
  String get heliConfigStep2DualMode => '2. 选择双旋翼模式';

  @override
  String get heliDualModeCardCoaxDesc => '上下旋翼共轴反转';

  @override
  String get heliDualModeCardTandemDesc => '前后双旋翼，如Chinook';

  @override
  String get heliDualModeCardTransverseDesc => '左右双旋翼，如V-22';

  @override
  String get heliConfigStep3DualSize => '3. 选择尺寸';

  @override
  String get heliConfigSelectTypeHint => '选择机型类型和尺寸查看参数';

  @override
  String heliConfigParamsToApply(int count) {
    return '共 $count 项参数将被应用';
  }

  @override
  String heliConfigParamsCountItems(int count) {
    return '$count项';
  }

  @override
  String get heliConfigWiringHint => '选择机型类型和尺寸查看接线说明';

  @override
  String get heliConfigServoOutputWiring => '舵机/输出通道接线';

  @override
  String heliConfigPhysicalConnection(String detail) {
    return '物理连接: $detail';
  }

  @override
  String get heliConfigServoUnused => '未使用';

  @override
  String get heliConfigWiringTipTraditional =>
      '传统单旋翼接线提示：\n• 主电机接 SERVO1\n• 斜盘舵机接 SERVO3-5（3个舵机）\n• 尾桨舵机接 SERVO6\n• 确保电调信号线与飞控输出通道正确对应\n• 检查舵机行程和方向，必要时使用 SERVOx_REVERSED 参数调整';

  @override
  String get heliConfigWiringTipDual =>
      '双旋翼接线提示：\n• 主旋翼电机接 SERVO1\n• 副旋翼电机接 SERVO2\n• 主斜盘舵机接 SERVO3-5\n• 副斜盘舵机接 SERVO6-8\n• 共轴机型两个电机同轴反转，差速控制偏航\n• 确保主副旋翼转向相反以抵消扭矩';

  @override
  String get heliParamCategoryBase => '基础设置';

  @override
  String get heliParamCategoryPid => 'PID控制';

  @override
  String get heliParamCategoryFilter => '滤波器';

  @override
  String get heliParamCategoryAccel => '加速度限制';

  @override
  String get heliParamCategorySwash => '斜盘/总距';

  @override
  String get heliParamCategoryRsc => 'RSC转速控制';

  @override
  String get heliParamCategoryThrottleCurve => '油门曲线';

  @override
  String get heliParamCategoryGovernor => '调速器';

  @override
  String get heliParamCategoryTail => '尾桨设置';

  @override
  String get heliParamCategoryDdfp => 'DDFP尾桨';

  @override
  String get heliParamCategoryDualRotor => '双旋翼专用';

  @override
  String get heliParamCategoryHover => '悬停设置';

  @override
  String get heliParamCategoryOther => '其他参数';

  @override
  String get heliParamCategoryVibration => '振动抑制';

  @override
  String heliConfigSetParamFailed(String name) {
    return '设置参数 $name 失败';
  }

  @override
  String get rtkNtripTitle => 'RTK / NTRIP 校正注入';

  @override
  String get rtkNtripTargetPrefix => 'MAVLink 目標 (sys/comp)';

  @override
  String get rtkNtripCasterUrl => 'Caster 位址';

  @override
  String get rtkNtripUrlHint => 'http://使用者:密碼@主機:埠號/掛載點';

  @override
  String get rtkNtripV1 => 'NTRIP 1.0（HTTP/1.0 GET）';

  @override
  String get rtkNtripGgaSource => 'GGA 近似位置';

  @override
  String get rtkNtripGgaMissionHome => '任務規劃家點';

  @override
  String get rtkNtripGgaTelemetryHome => '飛控 HOME_POSITION';

  @override
  String get rtkNtripGgaManual => '手動經緯度 / 高度 (m)';

  @override
  String get rtkNtripLat => '緯度 (°)';

  @override
  String get rtkNtripLon => '經度 (°)';

  @override
  String get rtkNtripAltM => '高度 (m)';

  @override
  String get rtkNtripStatCaster => 'Caster 下行：';

  @override
  String get rtkNtripStatVehicle => '發往飛控 RTCM：';

  @override
  String get rtkNtripError => '錯誤';

  @override
  String get rtkNtripStart => '開始注入';

  @override
  String get rtkNtripStop => '停止';

  @override
  String get rtkNtripMenu => 'RTK';

  @override
  String get rtkTopBarRtk1 => 'RTK1';

  @override
  String get rtkTopBarRtk2 => 'RTK2';

  @override
  String get rtkUnifiedInjectTitle => 'RTK 全功能注入';

  @override
  String get rtkSectionSourceInject => '資料源與注入';

  @override
  String get rtkSectionAutoConfig => '自動配置';

  @override
  String get rtkSectionStatusMonitor => '狀態監控';

  @override
  String get rtkSectionBaseManagement => '基站管理';

  @override
  String get rtkSectionExecutionFeedback => '執行回饋';

  @override
  String rtkPlatformTarget(String platform, String system, String component) {
    return '平臺: $platform · 目標: $system/$component';
  }

  @override
  String rtkCapabilitySummary(String serial, String autoConfig, String ntrip) {
    return '能力限制: 序列埠=$serial 自動配置=$autoConfig NTRIP=$ntrip';
  }

  @override
  String get rtkCapabilityAvailable => '可用';

  @override
  String get rtkCapabilityUnavailable => '不可用';

  @override
  String get rtkFeedbackHasFailures => '存在部分失敗項';

  @override
  String get rtkFeedbackAutoConfigSuccess => '自動配置執行成功';

  @override
  String rtkFeedbackSummary(String summary) {
    return '摘要: $summary';
  }

  @override
  String get rtkFailureCopied => '失敗明細已複製到剪貼板';

  @override
  String get rtkCopyFailureDetail => '複製失敗明細';

  @override
  String rtkFailureDetailTitle(String count) {
    return '失敗命令明細 ($count)';
  }

  @override
  String get rtkLabelDataSource => '資料源';

  @override
  String get rtkLabelInjectMode => '注入模式';

  @override
  String get rtkInjectGpsRtcmData => 'GPS_RTCM_DATA';

  @override
  String get rtkInjectGpsInjectData => 'GPS_INJECT_DATA';

  @override
  String rtkSerialPortsAvailable(String ports) {
    return '可用: $ports';
  }

  @override
  String get rtkSerialPortsUnavailable => '未枚舉到序列埠';

  @override
  String get rtkEnableReceiverAutoConfig => '啟用接收機自動配置';

  @override
  String get rtkSurveyDurationSec => 'Survey時長';

  @override
  String get rtkSurveyAccuracyM => 'Survey精度';

  @override
  String get rtkAckRetry => 'ACK重試';

  @override
  String get rtkAckTimeoutMs => 'ACK超時';

  @override
  String get rtkApplySurveyInMode => '執行 Survey-In 模式';

  @override
  String get rtkApplyFixedBaseMode => '執行固定基站模式';

  @override
  String get rtkMetricInput => '輸入';

  @override
  String get rtkMetricOutput => '輸出';

  @override
  String get rtkMetricTotalIn => '總入';

  @override
  String get rtkMetricTotalOut => '總出';

  @override
  String rtkRtcmTypes(String types) {
    return 'RTCM類型: $types';
  }

  @override
  String get rtkFailureAckTimeout => 'ACK超時';

  @override
  String get rtkFailureAckNack => '設備返回NACK';

  @override
  String get rtkFailureWriteError => '寫入失敗';

  @override
  String get rtkCurrentBaseNotSet => '當前基站: 未設定';

  @override
  String rtkCurrentBaseValue(String name, String lat, String lon, String alt) {
    return '當前基站: $name ($lat, $lon, ${alt}m)';
  }

  @override
  String get rtkSaveCurrentBase => '儲存當前基站';

  @override
  String rtkExportedCount(String count) {
    return '已導出 $count 條到剪貼板區域日誌';
  }

  @override
  String get rtkExportListDebug => '導出列表(調試日誌)';

  @override
  String get rtkSearchBaseLabel => '搜尋基站（名稱/座標）';

  @override
  String get rtkActionUse => '使用';

  @override
  String get unableToAccessFilePath => '無法存取檔案路徑';

  @override
  String get pleaseSelectParamFormatFile => '請選擇 .param 格式檔案';

  @override
  String get rcCalibrationNotConnectedStart => '目前未連線，無法開始校準';

  @override
  String get rcCalibrationChannelInputAbnormalCancelled => '通道 1 輸入異常，已取消校準';

  @override
  String get rcCalibrationNotConnectedSave => '未連線飛控，無法保存校準';

  @override
  String rcCalibrationSaveChannelFailed(String channelNum) {
    return '保存通道 $channelNum 失敗';
  }

  @override
  String rcCalibrationPartialSaveFailed(int successCount, int failCount) {
    return '部分通道保存失敗（成功：$successCount，失敗：$failCount）';
  }

  @override
  String rcCalibrationSaveFailed(String error) {
    return '保存校準失敗：$error';
  }

  @override
  String get rcCalibrationSaveReverseSettingFailed => '保存反向設定失敗';

  @override
  String motorTestPercentBelowSpinArmWarning(
      int percent, int motSpinArmPercent) {
    return '百分比（$percent%）低於 MOT_SPIN_ARM（$motSpinArmPercent%），電機可能無法啟動。建議提高到至少 $motSpinArmPercent%。';
  }

  @override
  String waypointInputError(String error) {
    return '輸入錯誤：$error';
  }

  @override
  String get editWaypoint => '編輯航點';

  @override
  String get commandType => '命令類型';

  @override
  String get waypointEditNonNavHint =>
      '說明：此類命令在任務執行到上一項並進入該項後觸發，觸發時機由任務順序決定，而非本條儲存的經緯度（座標通常僅用於地圖顯示）。若需在特定位置觸發，請在此命令前於該位置插入航點。';

  @override
  String get waypointCoordFallbackError =>
      '無法確定備用座標：請從地圖新增航點，或確保任務中已有帶座標的航點/家點位置。';

  @override
  String get statusTextPrefixPreArm => '預解鎖：';

  @override
  String get statusTextPrefixArm => '解鎖：';

  @override
  String statusTextTrimOkRollPitchYaw(String roll, String pitch, String yaw) {
    return '遙控器水平微調(Trim)完成：橫滾 $roll，俯仰 $pitch，航向 $yaw';
  }

  @override
  String get statusTextAccelerometerCalibrationCompleted => '加速度計校準已完成';

  @override
  String get statusTextBeginningInsCalibrationDoNotMovePlane =>
      '開始 INS 校準，請勿移動飛機';

  @override
  String get statusText3dAccelCalibrationNeeded => '需要進行 3D 加速度計校準';

  @override
  String get statusTextAccelsCalibratedRequiresReboot => '加速度計已校準，需重啟飛控';

  @override
  String get statusTextAccelsInconsistent => '加速度計資料不一致';

  @override
  String get statusTextAccelsNotHealthy => '加速度計狀態異常';

  @override
  String get statusTextAdsbThreatDetected => '檢測到 ADS-B 威脅目標';

  @override
  String get statusTextAhrsNotUsingConfiguredType => 'AHRS：未使用已配置的 AHRS 類型';

  @override
  String get statusTextAhrsWaitingForHome => 'AHRS：等待 HOME 點建立';

  @override
  String get statusTextAhrsNotHealthy => 'AHRS 狀態異常';

  @override
  String get statusTextAhrsDcmActive => 'AHRS：DCM 已啟用';

  @override
  String get statusTextAhrsEkf2Active => 'AHRS：EKF2 已啟用';

  @override
  String get statusTextAhrsEkf3Active => 'AHRS：EKF3 已啟用';

  @override
  String get statusTextMustBeDisarmedForMotorTest => '電機測試需要先解除解鎖';

  @override
  String statusTextEkf3ImuTiltAlignmentComplete(String imu) {
    return 'EKF3 IMU$imu 傾角對準完成';
  }

  @override
  String statusTextEkf3ImuInitialised(String imu) {
    return 'EKF3 IMU$imu 已初始化';
  }

  @override
  String statusTextEkf3ImuInitialYawAlignmentComplete(String imu) {
    return 'EKF3 IMU$imu 初始偏航對準完成';
  }

  @override
  String statusTextEkf3ImuOriginSet(String imu) {
    return 'EKF3 IMU$imu 原點已設置';
  }

  @override
  String statusTextEkf3ImuMagInitialYawAlignmentComplete(
      String imu, String mag) {
    return 'EKF3 IMU$imu MAG$mag 初始偏航對準完成';
  }

  @override
  String statusTextEkf3ImuMagInFlightYawAlignmentComplete(
      String imu, String mag) {
    return 'EKF3 IMU$imu MAG$mag 空中偏航對準完成';
  }

  @override
  String statusTextEkf2ImuTiltAlignmentComplete(String imu) {
    return 'EKF2 IMU$imu 傾角對準完成';
  }

  @override
  String statusTextEkf2ImuInitialised(String imu) {
    return 'EKF2 IMU$imu 已初始化';
  }

  @override
  String statusTextEkf2ImuInitialYawAlignmentComplete(String imu) {
    return 'EKF2 IMU$imu 初始偏航對準完成';
  }

  @override
  String statusTextEkf2ImuOriginSet(String imu) {
    return 'EKF2 IMU$imu 原點已設置';
  }

  @override
  String statusTextSensorNotFound(String sensor, String index) {
    return '$sensor[$index]：未找到感測器';
  }

  @override
  String statusTextEscBlheliInstalledOnPort(String port) {
    return 'ESC：BLHeli 已安裝於埠 $port';
  }

  @override
  String statusTextEscMotorsMask(String count, String mask) {
    return 'ESC：$count 個電機，遮罩 $mask';
  }

  @override
  String statusTextAirspeedInitFailed(String index) {
    return '空速計 $index 初始化失敗';
  }

  @override
  String statusTextAirspeedNotInitializedCannotCal(String index) {
    return '空速計 $index 未初始化，無法校準';
  }

  @override
  String statusTextRcoutOutputBanner(
      String pwmRange, String dshotRange, String neopRange) {
    return ' PWM $pwmRange，DShot300 $dshotRange，NeoPixel $neopRange';
  }

  @override
  String get statusTextArdupilotReady => 'ArduPilot 就緒';

  @override
  String get statusTextInitialisingArdupilot => '正在初始化 ArduPilot';

  @override
  String get statusTextCalibratingBarometer => '正在校準氣壓計';

  @override
  String get statusTextBaroNoSensorsSkippingCalibration => '氣壓計：未找到感測器，跳過校準';

  @override
  String get statusTextBaroSkippingCalibrationAfterWdgReset => '氣壓計：看門狗復位後跳過校準';

  @override
  String get statusTextNoAirspeedSensor => '未檢測到空速計';

  @override
  String get statusTextAirspeedSkippingCal => '空速計：跳過校準';

  @override
  String get statusTextWarningArmingChecksDisabled => '警告：解鎖檢查已禁用';

  @override
  String get statusTextConfigErrorFixProblemThenReboot => '配置錯誤：請修復問題後重啟';

  @override
  String get statusTextClearingMission => '正在清除任務';

  @override
  String get statusTextMissionContinue => '任務繼續';

  @override
  String get statusTextMissionReturnedToInterruptedWp => '任務：已返回中斷的航點';

  @override
  String get statusTextFailedToAllocateWindowForIns => 'INS 記憶體視窗分配失敗';

  @override
  String get statusTextInsUnableToInitialiseDriver => 'INS：無法初始化驅動';

  @override
  String get statusTextSkippingInsCalibration => '跳過 INS 校準';

  @override
  String get statusTextTcalFinishedAllImus => '溫度校準已完成（全部 IMU）';

  @override
  String get statusTextBeginningInsCalibrationDoNotMoveVehicle =>
      '開始 INS 校準，請勿移動載具';

  @override
  String get statusTextFlightModeChangeFailed => '飛行模式切換失敗';

  @override
  String get statusTextMustBeArmedForTakeoff => '起飛需要先解鎖';

  @override
  String get statusTextLandComplete => '降落完成';

  @override
  String get statusTextParachuteReleased => '降落傘：已釋放';

  @override
  String get statusTextOdidLostOperatorLocation => 'OpenDroneID：遺失操控者位置';

  @override
  String get statusTextOdidLostTransmitter => 'OpenDroneID：遺失發射器';

  @override
  String get statusTextOdidTransmitterOk => 'OpenDroneID：發射器正常';

  @override
  String get statusTextLandingSequenceStart => '降落流程開始';

  @override
  String get statusTextLandingSequenceActive => '降落流程進行中';

  @override
  String get statusTextTerrainAllocationFailed => '地形：記憶體分配失敗';

  @override
  String get statusTextStartingEscCalibration => '開始 ESC 校準';

  @override
  String get statusTextTakeoffWaitingForRudderRelease => '起飛等待方向舵回中';

  @override
  String get statusTextDisarmRudderDisarmDisabled => '解除解鎖：方向舵解鎖已禁用';

  @override
  String get statusTextRudderDisarmDisabled => '方向舵解鎖：已禁用';

  @override
  String get statusTextFailedToSetFieldElevationArmed => '無法設置場高：已解鎖';

  @override
  String get statusTextCannotCalibrateWithQTrimPitchSet =>
      '已設置 Q_TRIM_PITCH，無法校準';

  @override
  String get statusTextGroundStart => '地面啟動';

  @override
  String get statusTextGroundStartWithDelay => '地面啟動（延時）';

  @override
  String get statusTextAlreadyFlyingNoTakeoff => '已在飛行中，無法再次起飛';

  @override
  String statusTextAhrsFilterActive(String filter) {
    return 'AHRS：$filter 已啟用';
  }

  @override
  String statusTextBarometerCalibrationComplete(String index) {
    return '氣壓計 $index 校準完成';
  }

  @override
  String statusTextAirspeedCalibrated(String index) {
    return '空速計 $index 校準完成';
  }

  @override
  String statusTextAirspeedCalibratedWithOffset(String index, String offset) {
    return '空速計 $index 校準完成，偏移 = $offset';
  }

  @override
  String statusTextAirspeedCalibrationStarted(String index) {
    return '空速計 $index 開始校準';
  }

  @override
  String statusTextAirspeedUnhealthy(String index) {
    return '空速計 $index 狀態異常';
  }

  @override
  String statusTextEkf3ImuForcedReset(String imu) {
    return 'EKF3 IMU$imu 強制復位';
  }

  @override
  String statusTextEkf3ImuYawAligned(String imu) {
    return 'EKF3 IMU$imu 偏航對準完成';
  }

  @override
  String statusTextEkf3ImuStoppedAiding(String imu) {
    return 'EKF3 IMU$imu 已停止輔助導航';
  }

  @override
  String statusTextEkf3ImuStartedRelativeAiding(String imu) {
    return 'EKF3 IMU$imu 已開始相對導航輔助';
  }

  @override
  String statusTextEkf3ImuIsUsingGps(String imu) {
    return 'EKF3 IMU$imu 正在使用 GPS';
  }

  @override
  String statusTextGpsDetected(String index, String type) {
    return 'GPS $index：檢測到 $type';
  }

  @override
  String statusTextEscBadChannel(String channel) {
    return 'ESC：通道 $channel 無效';
  }

  @override
  String statusTextEscRunningTestOnChannel(String channel) {
    return 'ESC：正在測試通道 $channel';
  }

  @override
  String statusTextEscTestResult(String result) {
    return 'ESC：測試$result';
  }

  @override
  String statusTextFieldElevationSet(String meters) {
    return '場高已設置：$meters m';
  }

  @override
  String get statusTextEnteredVtolMode => '已進入 VTOL 模式';

  @override
  String get statusTextExitedVtolMode => '已退出 VTOL 模式';

  @override
  String get statusTextInvalidVtolMode => 'VTOL 模式無效';

  @override
  String get statusTextVtolNotAvailable => 'VTOL 不可用';

  @override
  String get statusTextVtolTransitionOnlyInAuto => 'VTOL 轉換僅在 AUTO 模式下可用';

  @override
  String get statusTextTransitionAirspeedWait => '等待轉換空速';

  @override
  String get statusTextTransitionDone => '模式轉換完成';

  @override
  String get statusTextTransitionFailedExceededTimeLimit => '模式轉換失敗：超時';

  @override
  String get statusTextTransitionFwDone => '固定翼模式轉換完成';

  @override
  String get statusTextFailedCompleteTakeoffWithinTimeLimit => '未能在限時內完成起飛';

  @override
  String get statusTextFailedCompleteTakeoffExcessiveWind => '起飛失敗：風速過大';

  @override
  String get statusTextUserTakeoffOnlyInGuidedMode => '用戶起飛僅在 GUIDED 模式下可用';

  @override
  String get statusTextEngineRunning => '發動機運行中';

  @override
  String get statusTextStartingEngine => '正在啟動發動機';

  @override
  String get statusTextStoppedEngine => '發動機已停止';

  @override
  String get statusTextEngineAlreadyRunning => '發動機：已在運行';

  @override
  String get statusTextEngineAboveRedlineRpm => '發動機：超過紅線轉速';

  @override
  String get statusTextEngineMaxCrankAttemptsReached => '發動機起動次數已達上限';

  @override
  String get statusTextEngineStartControlDisabledByAux => '發動機：輔助功能已禁用啟動控制';

  @override
  String get statusTextUncommandedEngineStop => '發動機意外停轉';

  @override
  String get statusTextUnknownEfiType => '未知 EFI 類型';

  @override
  String get statusTextSmartRtlDeactivatedInitFailed => 'SmartRTL 已停用：初始化失敗';

  @override
  String get statusTextSmartRtlLowOnSpace => 'SmartRTL 儲存空間不足';

  @override
  String get statusTextTerminatingDueToDualLoss => '雙重失效保護：正在終止';

  @override
  String get statusTextTerminatingDueToFenceBreach => '電子圍欄越界：正在終止';

  @override
  String get statusTextTerminatingDueToRcFailure => '遙控失效：正在終止';

  @override
  String get statusTextUnableToTerminateNotConfigured => '無法終止：未配置終止功能';

  @override
  String get statusTextAfsNotEnabledCantTerminate => 'AFS 未啟用，無法終止飛行器';

  @override
  String get statusTextAfsStateAfsAuto => 'AFS 狀態：AFS_AUTO';

  @override
  String get statusTextAfsStateAfsAutoGcsOk => 'AFS 狀態：AFS_AUTO，地面站已恢復';

  @override
  String get statusTextAfsStateAfsAutoGpsOk => 'AFS 狀態：AFS_AUTO，GPS 已恢復';

  @override
  String get statusTextAfsStateDataLinkLoss => 'AFS 狀態：資料鏈路遺失';

  @override
  String get statusTextAfsStateGpsLoss => 'AFS 狀態：GPS 遺失';

  @override
  String get statusTextAdsbIdent => 'ADS-B：識別信號已觸發';

  @override
  String get statusTextAdsbUnableInitializeDriver => 'ADS-B：無法初始化驅動';

  @override
  String get statusTextAdsbUnableInitializeVehicleList => 'ADS-B：無法初始化飛行器列表';

  @override
  String get statusTextLandingAbortSequenceStart => '中止降落流程開始';

  @override
  String get statusTextLandDescendStarted => '降落下降階段開始';

  @override
  String get statusTextLandFinalStarted => '最終進近階段開始';

  @override
  String get statusTextLandingConfigErrorInvalidLandType =>
      '降落配置錯誤：LAND_TYPE 無效';

  @override
  String get statusTextInLandingSequenceMissionReset => '降落流程中：任務已重置';

  @override
  String get statusTextUnableRestartLandingSequence => '無法重新開始降落流程';

  @override
  String get statusTextUnableStartLandingSequence => '無法開始降落流程';

  @override
  String get statusTextLandingGearDeploy => '起落架：放下';

  @override
  String get statusTextLandingGearRetract => '起落架：收起';

  @override
  String get statusTextManualRecoveryStarted => '手動恢復已開始';

  @override
  String get statusTextReturnPathActive => '返航路徑已啟用';

  @override
  String get statusTextReturnPathStarted => '返航路徑已開始';

  @override
  String get statusTextRejectingRtlCloserLand => '拒絕 RTL：若任務繼續可使用更近降落點';

  @override
  String get statusTextMinAltFenceEnabledAuto => '最低高度圍欄已啟用（自動）';

  @override
  String get statusTextPayloadPlaceAborted => '載荷投放已中止';

  @override
  String get statusTextOutOfMemoryForUpload => '上傳記憶體不足';

  @override
  String get statusTextRestoredWatchdogHome => '已恢復看門狗 HOME 點';

  @override
  String get statusTextSoaringDisabled => '滑翔：已禁用';

  @override
  String get statusTextSoaringEnabledAutomaticModeChanges => '滑翔：已啟用，自動切換模式';

  @override
  String get statusTextSoaringEnabledManualModeChanges => '滑翔：已啟用，手動切換模式';

  @override
  String get statusTextNetInitialized => '網路：已初始化';

  @override
  String get statusTextNetBackendFailed => '網路：後端失敗';

  @override
  String get statusTextNetBackendInitFailed => '網路：後端初始化失敗';

  @override
  String get statusTextFlowCalFailedToStart => '光流校準：啟動失敗';

  @override
  String get statusTextFailedToInitializeMavftp => 'MAVFTP 初始化失敗';

  @override
  String get statusTextFtpDisabled => 'FTP 已禁用';

  @override
  String statusTextUnsupportedFtpOpcode(String opcode) {
    return '不支援的 FTP 操作：$opcode';
  }

  @override
  String get statusTextCompassCalRequiresRebootAfterPriorityChange =>
      '羅盤優先順序變更後需重啟才能校準';

  @override
  String get statusTextCompassCalObjectNotInitialised => '羅盤校準物件未初始化';

  @override
  String get statusTextCompassCalRequiresGpsLock => '羅盤校準需要 GPS 定位';

  @override
  String get statusTextCompassCalibratorCannotStartThread => '羅盤校準：無法啟動校準執行緒';

  @override
  String get statusTextCompassCalibrationFailedToStart => '羅盤校準啟動失敗';

  @override
  String get statusTextDisarmToAllowCompassCalibration => '請先鎖定再執行羅盤校準';

  @override
  String get statusTextMagNoPositionAvailable => '羅盤：無可用位置資訊';

  @override
  String get statusTextMagWmmTableError => '羅盤：地磁模型表錯誤';

  @override
  String statusTextAllocationErrorUnableToAllocate(String resource) {
    return '無法分配 $resource';
  }

  @override
  String get statusTextTrimOverMaximumTenDegrees => '微調超過最大 10 度';

  @override
  String get statusTextUnsupportedTrimRotation => '不支援的微調旋轉';

  @override
  String statusTextMissionTwoItems(String index, String item) {
    return '任務：$index $item';
  }

  @override
  String statusTextMissionThreeItems(String index, String item, String value) {
    return '任務：$index $item $value';
  }

  @override
  String statusTextMissionJump(String index, String current, String total) {
    return '任務：$index 跳轉 $current/$total';
  }

  @override
  String get statusTextFlightPlanReceived => '飛行計劃已接收';

  @override
  String get statusTextFlightPlanUpdateRejected => '飛行計劃更新被拒絕';

  @override
  String get statusTextMissionUploadTimeout => '任務上傳逾時';

  @override
  String get statusTextMissionCompleteChangingModeToRtl => '任務完成，切換為 RTL 模式';

  @override
  String get statusTextAutoMissionChangedRestartedCommand => '自動任務已變更，已重新開始執行';

  @override
  String get statusTextAutoMissionChangedFailedRestartCommand =>
      '自動任務已變更，但重新開始執行失敗';

  @override
  String get statusTextAutoMissingTakeoffCmd => '自動模式：缺少起飛指令';

  @override
  String get statusTextAircraftInAutoWithoutRunningMission => '自動模式下無正在執行的任務';

  @override
  String get statusTextTakeoffWaypointRequired => '需要起飛航點';

  @override
  String get statusTextModeChangeAutoRtlFailedNoLandingSequence =>
      '切換 AUTO RTL 失敗：未找到降落序列';

  @override
  String get statusTextModeChangeAutoRtlFailedNoReturnPath =>
      '切換 AUTO RTL 失敗：未找到返航路徑';

  @override
  String get statusTextModeChangeAutoRtlFailedNoReturnPathOrLanding =>
      '切換 AUTO RTL 失敗：未找到返航路徑或降落序列';

  @override
  String statusTextModeChangeDeniedInFenceRecovery(Object mode) {
    return '切換至 $mode 被拒絕：電子圍欄恢復中';
  }

  @override
  String statusTextModeChangeDeniedGcsEntryDisabled(Object mode) {
    return '切換至 $mode 被拒絕：地面站切換已禁用 (FLTMODE_GCSBLOCK)';
  }

  @override
  String statusTextModeChangeDeniedWhileInBreach(Object mode) {
    return '切換至 $mode 被拒絕：圍欄越界中';
  }

  @override
  String statusTextModeChangeDeniedWithReason(Object mode, Object reason) {
    return '切換至 $mode 被拒絕：$reason';
  }

  @override
  String get statusTextLoiterOrbitsComplete => '盤旋圈數已完成';

  @override
  String get statusTextLoiterTimeComplete => '盤旋時間已完成';

  @override
  String get statusTextLoiterToAltComplete => '盤旋至高度已完成';

  @override
  String get statusTextReachedAltitude => '已到達目標高度';

  @override
  String get statusTextNeedMavlink2ForItemTransfer => '任務項傳輸需要 MAVLink2';

  @override
  String get statusTextGotMissionItemUseMissionItemInt =>
      '收到 MISSION_ITEM，地面站應發送 MISSION_ITEM_INT';

  @override
  String get statusTextGotMissionRequestUseMissionRequestInt =>
      '收到 MISSION_REQUEST，應使用 MISSION_REQUEST_INT';

  @override
  String get statusTextStartingVtolLandApproachPath => '開始 VTOL 降落進近路徑';

  @override
  String get statusTextUnableToStartFindLandingAbortSequence => '無法找到/啟動降落中止序列';

  @override
  String get statusTextNavScriptTimeOut => '導航腳本逾時';

  @override
  String get statusTextNavScriptTimeTimedOut => 'NavScriptTime 逾時';

  @override
  String statusTextReachedWaypoint(String index, String distance) {
    return '已到達航點 #$index，距離 ${distance}m';
  }

  @override
  String statusTextPassedWaypoint(String index, String distance) {
    return '已通過航點 #$index，距離 ${distance}m';
  }

  @override
  String statusTextReachedCommand(String index) {
    return '已到達指令 #$index';
  }

  @override
  String statusTextDelayingSeconds(String seconds) {
    return '延時 $seconds 秒';
  }

  @override
  String statusTextTakeoffCompleteAt(String altitude) {
    return '起飛完成，高度 ${altitude}m';
  }

  @override
  String statusTextTakeoffLevelOffStartingAt(String altitude) {
    return '起飛平飛開始，高度 ${altitude}m';
  }

  @override
  String get statusTextClimbingToTkoffAltThenLoitering => '正在爬升至起飛高度，隨後盤旋';

  @override
  String get statusTextAboveTkoffAltLoitering => '已超過起飛高度，正在盤旋';

  @override
  String statusTextTakeoffToAltDistHeading(
      String alt, String dist, String heading) {
    return '起飛至 ${alt}m，盤旋距離 ${dist}m，航向 $heading°';
  }

  @override
  String get statusTextThrottleArmed => '油門已解鎖';

  @override
  String get statusTextThrottleDisarmed => '油門已鎖定';

  @override
  String statusTextAutolandDirection(String direction) {
    return '自動降落方向= $direction';
  }

  @override
  String statusTextTriggeredAutoGpsSpeed(String speed) {
    return 'AUTO 已觸發，GPS 速度 = $speed';
  }

  @override
  String statusTextArmedAutoXaccelWaiting(String accel, String seconds) {
    return 'AUTO 已解鎖，縱向加速度 = $accel m/s²，等待 $seconds 秒';
  }

  @override
  String get statusTextTimeoutAuto => 'AUTO 逾時';

  @override
  String get statusTextBadLaunchAuto => 'AUTO 起飛姿態異常';

  @override
  String statusTextTakeoffTimeoutLowSpeed(String speed) {
    return '起飛逾時：速度 $speed m/s，低於 4 m/s';
  }

  @override
  String statusTextMissionStartingCircle(String current, String total) {
    return '任務：開始盤旋 $current/$total';
  }

  @override
  String statusTextWatchdogResumeWp(String index) {
    return '看門狗：恢復航點 $index';
  }

  @override
  String statusTextLoiterToAltStuckAt(String altitude) {
    return '盤旋至高度卡住在 $altitude';
  }

  @override
  String statusTextSkippingInvalidCmd(String index) {
    return '跳過無效指令 #$index';
  }

  @override
  String statusTextOnlyItemsSupported(String count) {
    return '最多僅支援 $count 個任務項';
  }

  @override
  String statusTextHoldingCourse(
      String course, String speed, String remaining) {
    return '保持航向 $course，速度 ${speed}m/s（$remaining）';
  }

  @override
  String statusTextReachedDescentRate(String rate) {
    return '已到達下降率 $rate m/s';
  }

  @override
  String statusTextSetAirspeed(String speed) {
    return '設定空速 $speed m/s';
  }

  @override
  String statusTextSetGroundspeed(String speed) {
    return '設定地速 $speed';
  }

  @override
  String statusTextSetInverted(String value) {
    return '設定倒飛 $value';
  }

  @override
  String statusTextSetThrottle(String value) {
    return '設定油門 $value';
  }

  @override
  String statusTextSelectedApproachPath(String distance) {
    return '選擇進近路徑 $distance';
  }

  @override
  String statusTextEkf2ImuForcedReset(String imu) {
    return 'EKF2 IMU$imu 強制復位';
  }

  @override
  String statusTextEkf2ImuStoppedAiding(String imu) {
    return 'EKF2 IMU$imu 已停止輔助導航';
  }

  @override
  String statusTextEkf2ImuIsUsingGps(String imu) {
    return 'EKF2 IMU$imu 正在使用 GPS';
  }

  @override
  String statusTextEkf2ImuIsUsingExternalNav(String imu) {
    return 'EKF2 IMU$imu 正在使用外部導航資料';
  }

  @override
  String statusTextEkf3ImuEmergencyYawReset(String imu) {
    return 'EKF3 IMU$imu 緊急偏航復位';
  }

  @override
  String statusTextEkf3ImuGsfNotEnoughMemory(String imu) {
    return 'EKF3 IMU$imu GSF：記憶體不足';
  }

  @override
  String statusTextEkf3ImuIsUsingExternalNav(String imu) {
    return 'EKF3 IMU$imu 正在使用外部導航資料';
  }

  @override
  String statusTextEkf3ImuIsUsingRangeBeacons(String imu) {
    return 'EKF3 IMU$imu 正在使用信標測距';
  }

  @override
  String statusTextEkf3ImuMagGroundMagAnomaly(String imu, String mag) {
    return 'EKF3 IMU$imu MAG$mag 地磁異常，偏航已重新對準';
  }

  @override
  String statusTextBatteryStatus(
      String index, String state, String voltage, String mah) {
    return '電池 $index：$state ${voltage}V，已用 $mah mAh';
  }

  @override
  String statusTextAdsbFoundTransceiverOnChannel(String channel) {
    return 'ADS-B：在通道 $channel 檢測到收發器';
  }

  @override
  String statusTextAbortingTerminationDueTo(String reason) {
    return '中止終止：$reason';
  }

  @override
  String statusTextMagCompassDevidRemoved(String index, String devid) {
    return '羅盤：#$index（DEVID $devid）已移除';
  }

  @override
  String statusTextMagCompassDevidReplaced(String index, String devid) {
    return '羅盤：#$index（DEVID $devid）已更換';
  }

  @override
  String statusTextCanBusMessage(String bus, String message) {
    return 'CAN[$bus] $message';
  }

  @override
  String get statusTextAirspeed1NotHealthy => '空速計 1 狀態異常';

  @override
  String get statusTextAltDisparity => '高度差異過大';

  @override
  String get statusTextAltitudeDisparity => '高度差異過大';

  @override
  String get statusTextAutoModeNotArmable => 'AUTO 模式下不可解鎖';

  @override
  String get statusTextBatteryBelowMinArmingCapacity => '電池容量低於最小解鎖閾值';

  @override
  String get statusTextBatteryBelowMinArmingVoltage => '電池電壓低於最小解鎖閾值';

  @override
  String get statusTextBatteryUnhealthy => '電池狀態異常';

  @override
  String get statusTextBatteryFailsafe => '電池失效保護觸發';

  @override
  String get statusTextBatteryLowVoltageFailsafe => '電池低壓失效保護觸發';

  @override
  String get statusTextBatteryCriticalVoltageFailsafe => '電池嚴重低壓失效保護觸發';

  @override
  String get statusTextBatteryLowCapacityFailsafe => '電池低容量失效保護觸發';

  @override
  String get statusTextBatteryCriticalCapacityFailsafe => '電池嚴重低容量失效保護觸發';

  @override
  String get statusTextBatteryFailsafeMisconfiguration => '電池失效保護參數配置錯誤';

  @override
  String get statusTextBatteryCapacityFailsafeCriticalGteLow =>
      '電池容量失效保護配置錯誤（嚴重閾值>=低閾值）';

  @override
  String get statusTextBatteryVoltageFailsafeCriticalGteLow =>
      '電池電壓失效保護配置錯誤（嚴重閾值>=低閾值）';

  @override
  String get statusTextCompassNotCalibrated => '羅盤未校準';

  @override
  String get statusTextCompassCalibratedRequiresReboot => '羅盤已校準，需重啟飛控';

  @override
  String get statusTextCompassCalibrationRunning => '羅盤校準進行中';

  @override
  String get statusTextCompassOffsetsTooHigh => '羅盤偏移量過高';

  @override
  String get statusTextCompassesInconsistent => '多羅盤資料不一致';

  @override
  String get statusTextCheckMagField => '磁場強度異常';

  @override
  String get statusTextEkfAttitudeBad => 'EKF 姿態估計異常';

  @override
  String get statusTextEkfPositionVariance => 'EKF 位置估計方差過大';

  @override
  String get statusTextEkfVelocityVariance => 'EKF 速度估計方差過大';

  @override
  String get statusTextEkfCompassVariance => 'EKF 羅盤估計方差過大';

  @override
  String get statusTextEkfHeightVariance => 'EKF 高度估計方差過大';

  @override
  String get statusTextFenceRequiresPosition => '電子圍欄需要有效定位';

  @override
  String get statusTextFenceEnabledNeedPositionEstimate => '電子圍欄已啟用，需要位置估計';

  @override
  String get statusTextGpsGlitch => 'GPS 資料異常抖動';

  @override
  String get statusTextGpsBlendingUnhealthy => 'GPS 融合狀態異常';

  @override
  String get statusTextGpsGlitching => 'GPS 資料抖動異常';

  @override
  String get statusTextHighGpsHdop => 'GPS HDOP 過高';

  @override
  String get statusTextHomeTooFarFromEkfOrigin => 'HOME 點距離 EKF 原點過遠';

  @override
  String get statusTextGyrosInconsistent => '陀螺儀資料不一致';

  @override
  String get statusTextGyrosNotCalibrated => '陀螺儀未校準';

  @override
  String get statusTextGyrosNotHealthy => '陀螺儀狀態異常';

  @override
  String get statusTextNeedAltEstimate => '需要高度估計';

  @override
  String get statusTextNeedPositionEstimate => '需要位置估計';

  @override
  String get statusTextNeed3dFix => '需要 3D 定位';

  @override
  String get statusTextRcNotCalibrated => '遙控器未校準';

  @override
  String get statusTextRcNotFound => '未檢測到遙控器訊號';

  @override
  String get statusTextRcCalibrating => '遙控器校準進行中';

  @override
  String get statusTextRtlModeNotArmable => 'RTL 模式下不可解鎖';

  @override
  String get statusTextSafetySwitch => '安全開關未解除';

  @override
  String get statusTextWaitingForRc => '等待遙控器訊號';

  @override
  String get statusTextThrottleFailsafe => '油門失效保護觸發';

  @override
  String get statusTextThrottleBelowFailsafe => '油門低於失效保護閾值';

  @override
  String get statusTextVehicleTooFarFromEkfOrigin => '飛行器距離 EKF 原點過遠';

  @override
  String get statusTextWinchUnhealthy => '絞盤狀態異常';

  @override
  String get statusTextCheckBoardVoltage => '請檢查飛控板電壓';

  @override
  String statusTextModeNotArmable(String mode) {
    return '$mode 模式下不可解鎖';
  }

  @override
  String statusTextGpsBadFix(String index) {
    return 'GPS $index：定位狀態差';
  }

  @override
  String statusTextGpsNoFix(String index) {
    return 'GPS $index：未定位';
  }

  @override
  String statusTextGpsNotHealthy(String index) {
    return 'GPS $index：狀態異常';
  }

  @override
  String statusTextGpsNotFound(String index) {
    return 'GPS $index：未檢測到裝置';
  }

  @override
  String statusTextCompassNotHealthy(String index) {
    return '羅盤 $index 狀態異常';
  }

  @override
  String statusTextGpsAltError(String meters) {
    return 'GPS 高度誤差 $meters m';
  }

  @override
  String statusTextGpsAhrsDifferBy(String meters) {
    return 'GPS 與 AHRS 位置相差 $meters m';
  }

  @override
  String statusTextGpsPositionsDifferBy(String meters) {
    return '雙 GPS 位置相差 $meters m';
  }

  @override
  String statusTextEkf3YawInconsistentBy(String deg) {
    return 'EKF3 偏航不一致（相差 $deg°）';
  }

  @override
  String statusTextEkf3RollPitchInconsistentBy(String deg) {
    return 'EKF3 橫滾/俯仰不一致（相差 $deg°）';
  }

  @override
  String statusTextGyroRateBelowLoopRate(
      String index, String rateHz, String loopRateHz) {
    return '陀螺儀 $index 速率 ${rateHz}Hz 低於循環頻率 ${loopRateHz}Hz';
  }

  @override
  String statusTextRcChannelMaxBelow(String axis, String value) {
    return '遙控 $axis 通道最大值低於 $value';
  }

  @override
  String statusTextRcChannelMinAbove(String axis, String value) {
    return '遙控 $axis 通道最小值高於 $value';
  }

  @override
  String statusTextRcStickNotNeutral(String axis) {
    return '$axis杆未回中';
  }

  @override
  String get statusTextRcxMaxLessThanTrim => 'RCx_MAX 小於 RCx_TRIM';

  @override
  String get statusTextRcxMinGreaterThanTrim => 'RCx_MIN 大於 RCx_TRIM';

  @override
  String statusTextSameNodeIdForMultipleGps(String nodeId) {
    return '多個 GPS 使用了相同 Node ID $nodeId';
  }

  @override
  String get statusTextTokenFailsafe => '失效保護';

  @override
  String get statusTextTokenMisconfiguration => '配置錯誤';

  @override
  String get statusTextTokenNotHealthy => '狀態異常';

  @override
  String get statusTextTokenNotCalibrated => '未校準';

  @override
  String get statusTextTokenCalibrationRunning => '校準進行中';

  @override
  String get statusTextTokenRequiresReboot => '需要重啟';

  @override
  String get statusTextTokenInconsistent => '資料不一致';

  @override
  String get statusTextTokenCritical => '嚴重';

  @override
  String get statusTextTokenLow => '低';

  @override
  String get statusTextTokenBattery => '電池';

  @override
  String get statusTextTokenCompass => '羅盤';

  @override
  String get statusTextTokenAirspeed => '空速計';

  @override
  String get statusTextTokenBarometer => '氣壓計';

  @override
  String get statusTextTokenGyro => '陀螺儀';

  @override
  String get statusTextTokenAccel => '加速度計';

  @override
  String get statusTextTokenFence => '電子圍欄';

  @override
  String get statusTextTokenPositionEstimate => '位置估計';

  @override
  String get statusTextTokenNotFound => '未檢測到';

  @override
  String get statusTextTokenWaitingForHome => '等待 HOME 點';

  @override
  String get statusTextTokenNotUsingConfigured => '未使用已配置的';

  @override
  String statusTextImuPrefix(String index) {
    return 'IMU$index：';
  }

  @override
  String get statusTextNormalSampling => '正常取樣';

  @override
  String get statusTextFastSampling => '快速取樣';

  @override
  String get statusTextRcoutPrefix => 'RC輸出：';

  @override
  String get statusTextChibiosPrefix => 'ChibiOS 版本：';

  @override
  String get statusTextAxisRoll => '橫滾';

  @override
  String get statusTextAxisPitch => '俯仰';

  @override
  String get statusTextAxisYaw => '偏航';

  @override
  String get statusTextAxisThrottle => '油門';

  @override
  String get statusTextHardwareSafetySwitch => '硬體安全開關未解除';

  @override
  String get statusTextSystemNotInitialized => '系統未初始化';

  @override
  String get statusTextNoSdCard => '未檢測到 SD 卡';

  @override
  String get statusTextLoggingFailed => '日誌記錄失敗';

  @override
  String get statusTextLoggingNotStarted => '日誌未啟動';

  @override
  String get statusTextCheckFence => '請檢查電子圍欄配置';

  @override
  String get statusTextFencesInvalid => '電子圍欄配置無效';

  @override
  String get statusTextFencesEnabledButNoneSelected => '電子圍欄已啟用但未選擇任何圍欄';

  @override
  String get statusTextTerrainDisabled => '地形功能已停用';

  @override
  String get statusTextTerrainRequiredButDisabled => '需要地形功能但目前已停用';

  @override
  String get statusTextTerrainDataExpiredPossibleErrors => '地形資料已過期，可能導致錯誤';

  @override
  String get statusTextWaitingForTerrainData => '等待地形資料';

  @override
  String get statusTextModeRequiresMission => '目前模式需要任務航點';

  @override
  String get statusTextModeNotQmode => '目前模式不是 QMODE';

  @override
  String get statusTextInLandingSequence => '處於降落流程中';

  @override
  String get statusTextQAssistSpeedNotSet => 'Q_ASSIST_SPEED 未設定';

  @override
  String get statusTextQuadplaneEnabledButNotRunning => '已啟用 QuadPlane 但未運行';

  @override
  String statusTextQuadplaneInitialisedFrame(String frame) {
    return 'QuadPlane 已初始化，$frame';
  }

  @override
  String get statusTextQEnableZero => 'Q_ENABLE 為 0（垂起未啟用）';

  @override
  String get statusTextHalQuadplaneEnabledZero =>
      '韌體未編譯垂起支援（HAL_QUADPLANE_ENABLED=0）';

  @override
  String get statusTextNotEnoughMemoryForQuadplane => '記憶體不足，無法啟用 QuadPlane';

  @override
  String statusTextUnsupportedQFrameClass(String classId) {
    return '不支援的 Q_FRAME_CLASS：$classId';
  }

  @override
  String get statusTextQuadplaneNeedsSchedLoopRate =>
      'QuadPlane 需要 SCHED_LOOP_RATE >= 100';

  @override
  String get statusTextSetQFwdThrUseToZero => '請將 Q_FWD_THR_USE 設為 0';

  @override
  String get statusTextSetTailsitOrTiltEnableZero =>
      '請將 TAILSIT_ENABLE 或 TILT_ENABLE 其中之一設為 0';

  @override
  String get statusTextTailsitterSetupNotCompleteReboot => '尾座機設定未完成，請重啟';

  @override
  String get statusTextTiltrotorSetupNotCompleteReboot => '傾轉旋翼設定未完成，請重啟';

  @override
  String get statusTextUnsetRtlAutolandOrQRtlMode =>
      '請在 RTL_AUTOLAND 與 Q_RTL_MODE 中關閉其中一個';

  @override
  String get statusTextFsGcsEnableRemovedSeeFsOptions =>
      'FS_GCS_ENABLE=2 已移除，請檢查 FS_OPTIONS';

  @override
  String get statusTextGcsFailsafeOn => '地面站失效保護觸發';

  @override
  String get statusTextRadioFailsafeOn => '遙控失效保護觸發';

  @override
  String get statusTextMotorsEmergencyStopped => '電機已緊急停止';

  @override
  String get statusTextMotorInterlockEnabled => '電機聯鎖處於啟用狀態';

  @override
  String get statusTextMotorInterlockNotConfigured => '未配置電機聯鎖';

  @override
  String get statusTextMotorsCheckFrameClassAndType => '電機配置異常：請檢查機架類型與布局';

  @override
  String get statusTextMotorsCheckMotPwmRange =>
      '電機 PWM 範圍配置異常，請檢查 MOT_PWM_MIN/MAX';

  @override
  String get statusTextMotorsSpinArmGreaterThanSpinMin =>
      'MOT_SPIN_ARM 大於 MOT_SPIN_MIN';

  @override
  String get statusTextMotorsNoServoFunctionSetToMotor =>
      '存在電機輸出未配置 SERVOx_FUNCTION=MotorX';

  @override
  String get statusTextInvalidMulticopterFrameClass => '多旋翼 FRAME_CLASS 配置無效';

  @override
  String get statusTextInvertedFlightOptionNotSupported => '不支援倒飛選項';

  @override
  String get statusTextLeaning => '機體傾斜角過大';

  @override
  String get statusTextInterlockEstopConflictTradHeliOnly =>
      '聯鎖與急停功能衝突（僅傳統直升機）';

  @override
  String get statusTextCollectiveBelowFailsafeTradHeliOnly =>
      '總距低於失效保護閾值（僅傳統直升機）';

  @override
  String get statusTextOpenDroneIdArmStatusNotAvailable =>
      'OpenDroneID：ARM_STATUS 不可用';

  @override
  String get statusTextOpenDroneIdSystemNotAvailable =>
      'OpenDroneID：SYSTEM 不可用';

  @override
  String get statusTextOpenDroneIdOperatorLocationMustBeSet =>
      'OpenDroneID：必須設定操作者位置';

  @override
  String get statusTextOpenDroneIdUaTypeRequiredInBasicId =>
      'OpenDroneID：BasicID 需要設定 UA_TYPE';

  @override
  String get statusTextRtlAltTypeAboveTerrainNoRangefinder =>
      'RTL_ALT_TYPE 為地形高度，但無可用測距儀';

  @override
  String get statusTextRtlAltTypeAboveTerrainNoTerrainData =>
      'RTL_ALT_TYPE 為地形高度，但無可用地形資料';

  @override
  String get statusTextRtlAltTypeAboveTerrainAltExceedsRangefinder =>
      'RTL_ALT_TYPE 為地形高度，但 RTL_ALT 超出測距儀量程';

  @override
  String get statusTextCheckAcroBalRollPitch => '請檢查 ACRO_BAL_ROLL/PITCH 參數';

  @override
  String get statusTextCheckAngleMax => '請檢查 ANGLE_MAX 參數';

  @override
  String get statusTextCheckFsThrValue => '請檢查 FS_THR_VALUE 參數';

  @override
  String get statusTextCheckPilotSpeedUp => '請檢查 PILOT_SPEED_UP 參數';

  @override
  String get statusTextCheckQAngleMax => '請檢查 Q_ANGLE_MAX 參數';

  @override
  String get statusTextModeNotArmableGeneric => '目前模式不可解鎖';

  @override
  String get statusTextInvalidThrFsValueForReversedThrottle =>
      '反向油門輸入下 THR_FS_VALUE 配置無效';

  @override
  String get statusTextVtolFwdThrottleIsNotZero => 'VTOL 前進油門不為 0';

  @override
  String get statusTextOaRequiresReboot => '避障配置變更後需要重啟';

  @override
  String get statusTextApRelayNotAvailable => 'AP_Relay 不可用';

  @override
  String get statusTextAuxiliaryAuthorisationRefused => '輔助授權被拒絕';

  @override
  String get statusTextTooManyAuxiliaryAuthorisers => '輔助授權器數量過多';

  @override
  String get statusTextMemoryLowForAuxiliaryAuthorisation => '輔助授權記憶體不足';

  @override
  String get statusTextDisarmSwitchOn => '上鎖開關處於開啟狀態';

  @override
  String get statusTextDownloadingLogs => '正在下載日誌';

  @override
  String get statusTextMountCheckType => '雲台配置異常，請檢查 TYPE';

  @override
  String get statusTextMountNotHealthy => '雲台狀態異常';

  @override
  String get statusTextParamStorageFailed => '參數儲存失敗';

  @override
  String get statusTextParameterStorageFull => '參數儲存空間已滿';

  @override
  String get statusTextTerrainOutOfMemory => '地形模組記憶體不足';

  @override
  String get statusTextVehicleOutsideFence => '飛行器在電子圍欄外';

  @override
  String get statusTextFenceBreachCleared => '電子圍欄越界已解除';

  @override
  String get statusTextFenceTypeMaxAlt => '最大高度';

  @override
  String get statusTextFenceTypeCircle => '圓形';

  @override
  String get statusTextFenceTypePolygon => '多邊形';

  @override
  String get statusTextFenceTypeMinAlt => '最低高度';

  @override
  String statusTextFenceBreachedDynamic(Object types, Object fenceWord) {
    return '$types圍欄越界';
  }

  @override
  String statusTextFenceActiveDynamic(Object types, Object fenceWord) {
    return '$types圍欄已啟用';
  }

  @override
  String statusTextFenceAutoEnabledDynamic(Object types, Object fenceWord) {
    return '$types圍欄已自動啟用';
  }

  @override
  String statusTextFenceAutoDisabledDynamic(Object types, Object fenceWord) {
    return '$types圍欄已自動禁用';
  }

  @override
  String statusTextFenceClearedMarginBreachDynamic(
      Object types, Object fenceWord) {
    return '$types圍欄邊距越界已解除';
  }

  @override
  String statusTextFenceMarginNearDynamic(
      Object types, Object fenceWord, Object distance) {
    return '$types圍欄距邊距 ${distance}m';
  }

  @override
  String get statusTextVisOdomNotHealthy => '視覺里程計狀態異常';

  @override
  String get statusTextVisOdomOutOfMemory => '視覺里程計記憶體不足';

  @override
  String get statusTextNoCloseRallyPointLocated => '未找到足夠近的備降點';

  @override
  String get statusTextNoMissionLibraryPresent => '任務庫不存在';

  @override
  String get statusTextNoRallyLibraryPresent => '備降點庫不存在';

  @override
  String get statusTextChuteHasNoChannel => '降落傘未配置通道';

  @override
  String get statusTextChuteHasNoRelay => '降落傘未配置繼電器';

  @override
  String get statusTextChuteIsReleased => '降落傘已釋放';

  @override
  String get statusTextCannotCheckRallyWithoutPosition => '無定位資訊，無法檢查備降點';

  @override
  String get statusTextAdsbOutOfMemory => 'ADSB 記憶體不足';

  @override
  String get statusTextBatchSamplingRequiresReboot => '批次取樣配置變更後需重啟';

  @override
  String get statusTextBendyRulerOaRequiresReboot => 'BendyRuler 避障配置變更後需重啟';

  @override
  String get statusTextCrashDumpDataDetected => '檢測到崩潰轉儲資料';

  @override
  String get statusTextDijkstraOaRequiresReboot => 'Dijkstra 避障配置變更後需重啟';

  @override
  String get statusTextDroneCanFailedAccessStorage => 'DroneCAN：存取儲存失敗';

  @override
  String get statusTextDuplicateAuxSwitchOptions => '輔助開關功能配置重複';

  @override
  String get statusTextEkf3WaitingForGpsConfigData => 'EKF3 正在等待 GPS 配置資料';

  @override
  String get statusTextFailedToOpenMissionStg => '無法開啟 mission.stg';

  @override
  String get statusTextFenceMarginLessThanFenceRadius =>
      'FENCE_MARGIN 小於 FENCE_RADIUS';

  @override
  String get statusTextFenceMarginTooBig => 'FENCE_MARGIN 過大';

  @override
  String get statusTextEscChangeToMspMode => 'ESC：切換至 MSP 模式';

  @override
  String get statusTextEscChangeToBlheliMode => 'ESC：切換至 BLHeli 模式';

  @override
  String get statusTextFettecInvalidMotorMask => 'FETtec：電機遮罩無效';

  @override
  String get statusTextFettecNoUart => 'FETtec：未配置 UART';

  @override
  String get statusTextFettecNotInitialised => 'FETtec：未初始化';

  @override
  String get statusTextFftCalibratingNoise => 'FFT 正在進行噪聲校準';

  @override
  String get statusTextFftSelfTestFailedMaxErrorHz => 'FFT 自檢失敗，最大誤差超限';

  @override
  String get statusTextFftStillAnalyzing => 'FFT 仍在分析中';

  @override
  String get statusTextGeneratorNotHealthy => '發電機狀態異常';

  @override
  String get statusTextGeneratorNoBackendDriver => '發電機後端驅動不可用';

  @override
  String get statusTextInOsdMenu => '目前處於 OSD 選單';

  @override
  String get statusTextMarginLessThanInclusionCircleRadius => '邊界距離小於包含圓半徑';

  @override
  String get statusTextMultipleSerialPortsForRcInput => '多個串口同時被配置為 RC 輸入';

  @override
  String get statusTextSameRangefinderOnDifferentCanPorts =>
      '不同 CAN 埠上出現相同測距儀實例';

  @override
  String get statusTextTemperatureCalRunning => '溫度校準進行中';

  @override
  String statusTextFlightModeRestored(String mode) {
    return '飛行模式 $mode 已恢復';
  }

  @override
  String statusTextBoardVoltageOutOfRange(
      String voltageText, String minV, String maxV) {
    return '飛控板電壓（$voltageText）超出範圍 $minV-${maxV}V';
  }

  @override
  String statusTextServoVoltageTooLow(String voltageText, String minV) {
    return '舵機電壓過低（$voltageText < ${minV}V）';
  }

  @override
  String statusTextScriptingFailedToStart(String name) {
    return '腳本：$name 啟動失敗';
  }

  @override
  String statusTextScriptingOutOfMemory(String name) {
    return '腳本：$name 記憶體不足';
  }

  @override
  String statusTextFailedCreateLogDirectory(String path, String errorCode) {
    return '建立日誌目錄失敗 $path：$errorCode';
  }

  @override
  String statusTextInvalidFenceValue(String fenceParam) {
    return '$fenceParam 參數值無效';
  }

  @override
  String statusTextFenceValueLessThan(String left, String right) {
    return '$left 小於 $right';
  }

  @override
  String statusTextDronecanDuplicateNode(String nodeA, String nodeB) {
    return 'DroneCAN：節點 ID 衝突 $nodeA/$nodeB';
  }

  @override
  String statusTextDronecanFailedAddNode(String node) {
    return 'DroneCAN：新增節點 $node 失敗';
  }

  @override
  String statusTextDronecanNodeUnhealthy(String node) {
    return 'DroneCAN：節點 $node 狀態異常';
  }

  @override
  String statusTextEkf3VelError(String ekfIndex, String errorValue) {
    return 'EKF$ekfIndex 速度誤差 $errorValue';
  }

  @override
  String statusTextScriptingCrcIncorrect(String phase, String crc) {
    return '腳本：$phase CRC 不匹配，期望 $crc';
  }

  @override
  String statusTextPinAssignmentInvalid(
      String module, String pin, String value) {
    return '${module}_PIN$pin=$value 配置無效';
  }

  @override
  String statusTextPinConflictSetServoFunction(
      String module, String pin, String value, String servo) {
    return '${module}_PIN$pin=$value 與 SERVO${servo}_FUNCTION 衝突，請設為 -1';
  }

  @override
  String statusTextRangefinderPinNotSet(String index) {
    return 'RNGFND${index}_PIN 未設定';
  }

  @override
  String statusTextRpmPinNotSet(String index) {
    return 'RPM${index}_PIN 未設定';
  }

  @override
  String statusTextGpsStillConfiguring(String index) {
    return 'GPS $index 仍在配置中';
  }

  @override
  String statusTextGpsPrimaryButTypeZero(String index) {
    return 'GPS $index：被設為主 GPS 但 TYPE=0';
  }

  @override
  String statusTextGpsYawNotAvailable(String index) {
    return 'GPS$index 偏航不可用';
  }

  @override
  String statusTextGpsNodeNotSetAsInstance(String node, String instance) {
    return 'GPS Node $node 未設定為實例 $instance';
  }

  @override
  String statusTextGpsAltErrorSeeBaroAlterrMax(String meters) {
    return 'GPS 高度誤差 ${meters}m（參考 BARO_ALTERR_MAX）';
  }

  @override
  String statusTextHeaterTempLow(String temp, String threshold) {
    return '加熱溫度過低（$temp < $threshold）';
  }

  @override
  String statusTextInternalErrors(String code, String line, String extra) {
    return '內部錯誤 $code 行:$line $extra';
  }

  @override
  String statusTextMainLoopSlow(String currentHz, String targetHz) {
    return '主循環過慢（${currentHz}Hz < ${targetHz}Hz）';
  }

  @override
  String statusTextRequestedRateForMessageTooFastIncreaseSchedLoopRate(
      String messageId) {
    return '訊息 ID $messageId 請求速率過高。請提高 SCHED_LOOP_RATE';
  }

  @override
  String get statusTextRequestedRateTooFastIncreaseSchedLoopRate =>
      '請求速率過高。請提高 SCHED_LOOP_RATE';

  @override
  String get statusTextIncreaseSchedLoopRate => '請提高 SCHED_LOOP_RATE';

  @override
  String statusTextNoApMessageForMavlinkId(String messageId) {
    return '未找到 mavlink 訊息 ID $messageId 的 ap_message 對應';
  }

  @override
  String statusTextUnknownApMessageForMavlinkId(String messageId) {
    return '未知的 mavlink 訊息 ID $messageId 的 ap_message 對應';
  }

  @override
  String get statusTextModeChannelAndRcxOptionConflict => '模式通道與 RCx_OPTION 衝突';

  @override
  String get statusTextOsdType2NotCompatibleWithFirstOsd =>
      'OSD_TYPE2 與主 OSD 不相容';

  @override
  String statusTextPiccoloCanServoNotDetected(String servo) {
    return 'PiccoloCAN：舵機 $servo 未檢測到';
  }

  @override
  String statusTextPinDisabledIsrFlood(String pin) {
    return '引腳 $pin 已停用（ISR 過載）';
  }

  @override
  String statusTextPrxNoData(String index) {
    return 'PRX$index：無資料';
  }

  @override
  String statusTextPrxNotConnected(String index) {
    return 'PRX$index：未連線';
  }

  @override
  String statusTextRangefinderNotConnected(String index) {
    return '測距儀 $index：未連線';
  }

  @override
  String statusTextServoxFunctionOnDisabledChannel(String value) {
    return 'SERVOx_FUNCTION=$value 配置在停用通道上';
  }

  @override
  String get statusTextServoxMaxLessThanTrim => 'SERVOx_MAX 小於 SERVOx_TRIM';

  @override
  String get statusTextServoxMinGreaterThanTrim => 'SERVOx_MIN 大於 SERVOx_TRIM';

  @override
  String statusTextAirspeedMinTooLow(String value) {
    return 'AIRSPEED_MIN 過低（$value m/s）';
  }

  @override
  String statusTextRollLimitDegTooSmall(String value) {
    return 'ROLL_LIMIT_DEG 過小（$value）';
  }

  @override
  String statusTextPtchLimMaxDegTooSmall(String value) {
    return 'PTCH_LIM_MAX_DEG 過小（$value）';
  }

  @override
  String statusTextPtchLimMinDegTooLarge(String value) {
    return 'PTCH_LIM_MIN_DEG 過大（$value）';
  }

  @override
  String statusTextThrottleTrimNotNearCenterStick(String value) {
    return '油門微調未接近中位（$value）';
  }

  @override
  String get alertSeverityEmergency => '緊急';

  @override
  String get alertSeverityAlert => '警報';

  @override
  String get alertSeverityCritical => '嚴重';

  @override
  String get alertSeverityError => '錯誤';

  @override
  String get alertSeverityWarning => '警告';

  @override
  String get alertSeverityNotice => '通知';

  @override
  String get alertSeverityInfo => '資訊';

  @override
  String get alertHistoryTitle => '歷史警報';

  @override
  String get alertHistoryEmpty => '暫無歷史警報';

  @override
  String get alertHistoryClearTooltip => '清空歷史警報';

  @override
  String get alertHistoryTooltip => '歷史警報';

  @override
  String get telemetryHudMetricModeLabel => '模式';

  @override
  String get telemetryHudMetricAutoMission => '自動航線';

  @override
  String statusTextFettecInvalidPoleCount(String value) {
    return 'FETtec：極對數無效（$value）';
  }

  @override
  String statusTextFettecEscNotRunning(String running, String total) {
    return 'FETtec：$running/$total 個 ESC 未運行';
  }

  @override
  String statusTextFettecEscNotSendingTelem(String count, String total) {
    return 'FETtec：$count/$total 個 ESC 未發送遙測';
  }

  @override
  String statusTextFftConfigMaxHz(String maxHz, String limitHz) {
    return 'FFT 配置異常：MAXHZ ${maxHz}Hz > ${limitHz}Hz';
  }

  @override
  String statusTextFftCalibratedTriple(String hz1, String hz2, String hz3) {
    return 'FFT 已校準：${hz1}Hz/${hz2}Hz/${hz3}Hz';
  }

  @override
  String statusTextFftResolutionIncreaseLength(String hz) {
    return 'FFT 解析度為 ${hz}Hz，建議增加長度';
  }

  @override
  String statusTextBadParameterMustBeGreaterThanZero(String param) {
    return '參數錯誤：$param 必須大於 0';
  }

  @override
  String statusTextRadioMaxTooLow(String axis) {
    return '$axis 通道最大值過低';
  }

  @override
  String statusTextRadioMinTooHigh(String axis) {
    return '$axis 通道最小值過高';
  }

  @override
  String statusTextMissingMissionItem(String item) {
    return '任務缺少項目：$item';
  }

  @override
  String get statusTextMotorsSpinMinTooHigh => 'MOT_SPIN_MIN 過高';

  @override
  String statusTextProximityTooClose(
      String deg, String meters, String wantMeters) {
    return '近距障礙告警：方位 $deg°，距離 ${meters}m（需大於 ${wantMeters}m）';
  }

  @override
  String get analyzeToolsTitle => '分析工具';

  @override
  String get analyzeToolsDescription => 'MAVLink 訊息檢測與振動監測。';

  @override
  String get analyzeToolsRequiresConnection => '請先連接飛行器後再使用分析工具。';

  @override
  String get mavlinkInspectorTitle => 'MAVLink 檢測';

  @override
  String get vibrationAnalyzeTitle => '振動';

  @override
  String get vibrationNoData => '尚未收到振動數據。';

  @override
  String get vibrationClipCount => 'Clip count';

  @override
  String get vibrationAccel1 => 'Accel 1';

  @override
  String get vibrationAccel2 => 'Accel 2';

  @override
  String get vibrationAccel3 => 'Accel 3';

  @override
  String get mavlinkInspectorChart1 => '圖表 1';

  @override
  String get mavlinkInspectorChart2 => '圖表 2';

  @override
  String get mavlinkInspectorMessages => '訊息';

  @override
  String get mavlinkInspectorFields => '欄位';

  @override
  String get mavlinkInspectorCharts => '圖表';

  @override
  String get mavlinkInspectorNoMessages => '尚未收到 MAVLink 訊息。';

  @override
  String get mavlinkInspectorSelectMessage => '請從列表中選擇一條訊息。';

  @override
  String get mavlinkInspectorMessage => '訊息';

  @override
  String get mavlinkInspectorCount => '計數';

  @override
  String get mavlinkInspectorActualRate => '實際頻率';

  @override
  String get mavlinkInspectorSetRate => '設定頻率';

  @override
  String get mavlinkInspectorRateDefault => '預設';

  @override
  String get mavlinkInspectorFieldName => '名稱';

  @override
  String get mavlinkInspectorFieldValue => '值';

  @override
  String get mavlinkInspectorFieldType => '類型';

  @override
  String get mavlinkInspectorPlot1 => '繪製1';

  @override
  String get mavlinkInspectorPlot2 => '繪製2';

  @override
  String get fcPx4ArmingSubtitle =>
      'PX4 起飛前檢查與斷路器（非 ArduPilot ARMING_CHECK 位元遮罩）。';

  @override
  String get fcPx4PreflightChecks => '起飛前檢查';

  @override
  String get fcPx4CircuitBreakers => '斷路器';

  @override
  String get fcPx4ParamsNotLoaded => '參數未載入，請從工具列重新整理參數。';

  @override
  String get fcPx4FailsafeSubtitle => 'PX4 失控保護、返航與地理圍欄參數。';

  @override
  String get fcPx4FailsafeActions => '失控動作';

  @override
  String get fcPx4RtlSettings => '返航';

  @override
  String get fcPx4Geofence => '地理圍欄';

  @override
  String get fcPx4AirframeSelection => '機架（SYS_AUTOSTART）';

  @override
  String get fcPx4AutostartDescription => '選擇機架自動啟動 ID，修改後可能需要重新啟動飛控。';

  @override
  String get fcPx4Airframe4001 => '通用四旋翼';

  @override
  String get fcPx4Airframe4011 => '通用六旋翼';

  @override
  String get fcPx4Airframe4500 => '通用固定翼';

  @override
  String get fcPx4Airframe4600 => '通用 VTOL 四旋翼';

  @override
  String get fcPx4Airframe4901 => '通用地面車';

  @override
  String get fcPx4Airframe5001 => '通用船';

  @override
  String get fcPx4Airframe6001 => '通用水下 ROV';

  @override
  String get fcPx4Airframe6002 => '通用潛艇';

  @override
  String get fcPx4Airframe7001 => '通用直升機';

  @override
  String get fcPx4Airframe8001 => '通用飛艇';

  @override
  String fcPx4AirframeGeneric(int id) {
    return '機架 $id';
  }

  @override
  String get fcPx4SafetyLowBattery => '低電量';

  @override
  String get fcPx4SafetyRcLoss => '遙控遺失';

  @override
  String get fcPx4SafetyDataLink => '資料鏈遺失';

  @override
  String get fcPx4SerialSubtitle => '實體串列埠鮑率與 MAVLink 實例（MAV_0/1/2）路由。';

  @override
  String get fcPx4SerialPhysical => '實體埠（SER_*）';

  @override
  String get fcPx4SerialMav0 => 'MAVLink 實例 0';

  @override
  String get fcPx4SerialMav1 => 'MAVLink 實例 1';

  @override
  String get fcPx4SerialMav2 => 'MAVLink 實例 2';

  @override
  String get fcPx4CbrkCheckEnabled => '啟用檢查';

  @override
  String get fcPx4CbrkCheckDisabled => '斷路（停用檢查）';

  @override
  String get fcPx4CbrkCurrentValue => '目前值';

  @override
  String get fcPx4RcMapTitle => '遙控通道對應';

  @override
  String get fcPx4ModeRcMapHint =>
      'PX4 使用 RC_MAP_* 而非 RCn_OPTION。請在遙控器設定中配置，此處僅唯讀顯示。';

  @override
  String get parameterNoLocalDocumentationPx4 =>
      '本機 PX4 元資料中無說明，請參閱 PX4 使用手冊或 QGroundControl 參數編輯器。';

  @override
  String get fcPx4CalibrationTitle => 'PX4 感測器校準';

  @override
  String get fcPx4CalibrationHint => '請依飛控 STATUSTEXT [cal] 提示操作，必要時重新啟動。';

  @override
  String get fcPx4CalGyro => '陀螺儀';

  @override
  String get fcPx4CalAccel => '加速度計';

  @override
  String get fcPx4CalMag => '磁羅盤';

  @override
  String get fcPx4CalLevel => '水平校準';

  @override
  String get statusTextHighLatencyEnabled => '高延遲鏈路已啟用';

  @override
  String get statusTextHighLatencyDisabled => '高延遲鏈路已關閉';

  @override
  String statusTextHlFailurePrefix(String flags) {
    return '高延遲鏈路故障：$flags';
  }

  @override
  String get hlFailureFlagGps => 'GPS';

  @override
  String get hlFailureFlagDiffPress => '差壓';

  @override
  String get hlFailureFlagAbsPress => '絕壓';

  @override
  String get hlFailureFlag3dAccel => '三軸加速度計';

  @override
  String get hlFailureFlag3dGyro => '三軸陀螺儀';

  @override
  String get hlFailureFlag3dMag => '三軸磁力計';

  @override
  String get hlFailureFlagTerrain => '地形';

  @override
  String get hlFailureFlagBattery => '電池';

  @override
  String get hlFailureFlagRc => '遙控接收機';

  @override
  String get hlFailureFlagOffboard => '機載鏈路';

  @override
  String get hlFailureFlagEngine => '發動機';

  @override
  String get hlFailureFlagGeofence => '地理圍欄';

  @override
  String get hlFailureFlagEstimator => '狀態估計器';

  @override
  String get hlFailureFlagMission => '任務';

  @override
  String get navForum => '論壇';

  @override
  String get forumSearch => '搜尋';

  @override
  String get forumSearchHint => '搜尋帖子…';

  @override
  String get forumCreatePost => '發帖';

  @override
  String get forumPublish => '發布';

  @override
  String get forumCategory => '分區';

  @override
  String get forumPostTitle => '標題';

  @override
  String get forumPostBody => '正文';

  @override
  String get forumAddImages => '添加圖片';

  @override
  String get forumSelectCategory => '請選擇分區';

  @override
  String get forumTitleBodyRequired => '請填寫標題和正文';

  @override
  String get forumPostCreated => '發帖成功';

  @override
  String get forumPostFailed => '發帖失敗';

  @override
  String get forumLoginToPost => '登入後即可發帖';

  @override
  String get forumLoginToReply => '登入後即可回覆';

  @override
  String get forumLoginToLike => '登入後即可點讚';

  @override
  String get forumLoginToReport => '登入後即可舉報';

  @override
  String get forumLoadFailed => '載入失敗';

  @override
  String get forumEmpty => '暫無帖子';

  @override
  String get forumEmptyHint => '成為第一個發帖的人吧';

  @override
  String get forumAllCategories => '全部';

  @override
  String get forumPostDetail => '帖子詳情';

  @override
  String get forumNotFound => '帖子不存在';

  @override
  String get forumComments => '評論';

  @override
  String get forumReplyHint => '寫下你的回覆…';

  @override
  String get forumReplyFailed => '回覆失敗';

  @override
  String get forumReport => '舉報';

  @override
  String get forumReportReason => '舉報原因（可選）';

  @override
  String get forumReportSubmitted => '舉報已提交';

  @override
  String get forumNoResults => '未找到相關帖子';

  @override
  String get forumConfigShare => '配置分享';

  @override
  String get forumConfigImport => '導入配置';

  @override
  String get forumConfigEmpty => '暫無共享配置';

  @override
  String get forumConfigLoadFailed => '載入配置失敗';

  @override
  String get forumDelete => '刪除';

  @override
  String get forumDeleteConfirm => '確定刪除這條帖子？刪除後無法恢復。';

  @override
  String get forumDeleteSuccess => '帖子已刪除';

  @override
  String get forumDeleteFailed => '刪除失敗';

  @override
  String get hubCommonTools => '常用工具';

  @override
  String get hubDevicesSection => '設備與配件';

  @override
  String get hubComplianceSection => '合規';

  @override
  String get hubMissionPrepSection => '任務準備';

  @override
  String get hubSupportSection => '工程與售後';

  @override
  String get hubFindAircraft => '找飛機';

  @override
  String get hubFindAircraftSubtitle => '選擇定位來源並導航到飛機位置';

  @override
  String get hubAm32Configurator => 'AM32 調參';

  @override
  String get hubAm32ConfiguratorSubtitle => 'USB 直連或經飛控藍牙透傳';

  @override
  String get am32LogErrorPrefix => '錯誤：';

  @override
  String get am32ConnectionApPassthroughUsb => 'USB · ArduPilot 透傳';

  @override
  String get am32ConnectionApPassthroughBluetooth => '藍牙 · ArduPilot 透傳';

  @override
  String get am32ConnectionDirectUsb => 'USB · 直連 ESC';

  @override
  String get am32ConnectionModeLabel => '連接方式';

  @override
  String get am32PreflightTitle => '連接預檢';

  @override
  String get am32PreflightAcknowledgeRisk => '已知風險，仍繼續';

  @override
  String get am32ReadFromEsc => '從 ESC 讀取';

  @override
  String get am32Reading => '讀取中…';

  @override
  String get am32WriteToEsc => '寫入 ESC';

  @override
  String get am32Saving => '保存中…';

  @override
  String get am32EscSectionTitle => '電調';

  @override
  String get am32TabBase => '基礎 Base';

  @override
  String get am32TabTune => 'Tune';

  @override
  String get am32LogTitle => '日誌';

  @override
  String get am32EmptyTitle => '尚未讀取電調參數';

  @override
  String get am32EmptyMessageCanRead => '點擊上方「從 ESC 讀取」載入 EEPROM，再選擇電調進行編輯。';

  @override
  String get am32EmptyMessageBlocked => '請先解決預檢提示，或勾選「已知風險」後再讀取。';

  @override
  String get am32SyncSectionTitle => '同步';

  @override
  String get am32SyncAllEscsTitle => '修改同步到全部 ESC';

  @override
  String get am32SyncAllEscsSubtitle => 'Tune 頁參數可一鍵對齊多路電調';

  @override
  String am32FirmwareSubtitle(String version) {
    return '韌體 $version';
  }

  @override
  String get am32ErrSerialWriteFailed => '串口寫入失敗';

  @override
  String get am32ErrSerialTimeout => '等待電調響應逾時';

  @override
  String get am32ErrNotConnected => '未連接設備';

  @override
  String get am32ErrNoDataStream => '無數據流';

  @override
  String am32ErrInitFlashFailed(int esc) {
    return 'ESC #$esc：InitFlash 失敗';
  }

  @override
  String get am32ErrReadEepromFailed => '讀取 EEPROM 失敗';

  @override
  String get am32ErrSettingsLengthMismatch => '參數長度與 EEPROM 佈局不一致';

  @override
  String am32ErrWriteFailed(int esc) {
    return '寫入 ESC #$esc 失敗';
  }

  @override
  String am32ErrFourWayAck(int ack, int cmd) {
    return 'Four-way 協議錯誤（ack=$ack, cmd=$cmd）';
  }

  @override
  String get am32ErrDirectInitWriteFailed => '直連初始化寫入失敗';

  @override
  String get am32ErrDirectInitNoResponse => '直連初始化無響應';

  @override
  String get am32ErrDirectInitShortResponse => '直連初始化響應過短';

  @override
  String get am32ErrDirectSetAddressFailed => '直連讀：設置地址失敗';

  @override
  String get am32ErrDirectReadFailed => '直連讀數據失敗';

  @override
  String get am32ErrDirectSetAddressWriteFailed => '直連寫：設置地址失敗';

  @override
  String get am32ErrDirectSendBufferFailed => '直連寫：發送數據失敗';

  @override
  String am32ErrUnknownMcu(String signature) {
    return '未知 MCU 簽名 $signature';
  }

  @override
  String am32ErrEscSlot(int esc, String detail) {
    return 'ESC #$esc：$detail';
  }

  @override
  String am32ErrGeneric(String detail) {
    return '$detail';
  }

  @override
  String am32LogExpectedEscCount(int count) {
    return '預期電調數量：$count';
  }

  @override
  String am32LogMspPassthroughEscCount(int count) {
    return 'MSP 透傳：檢測到 $count 路 ESC';
  }

  @override
  String am32LogNoChanges(int esc) {
    return 'ESC #$esc 無變更';
  }

  @override
  String am32LogWroteSettings(int esc) {
    return '已寫入 ESC #$esc 參數';
  }

  @override
  String get am32PreflightNotConnected => '未連接設備';

  @override
  String get am32PreflightDirectNeedsUsb => '直連 ESC 需 USB 串口連接';

  @override
  String get am32PreflightDirectHint => '直連模式：請確認已接 ESC 編程口而非飛控 MAVLink 口';

  @override
  String get am32PreflightUsbPassthroughNeedsUsb => 'USB 飛控透傳需 USB 連接';

  @override
  String get am32PreflightBtNeedsBluetooth => '藍牙透傳需藍牙連接飛控';

  @override
  String get am32PreflightBtUnstable => '藍牙透傳可能不穩定，失敗時請改用 USB';

  @override
  String get am32PreflightNotArdupilot => '當前非 ArduPilot 韌體，透傳可能不可用';

  @override
  String get am32PreflightSuggestDshot =>
      '建議將電機/油門輸出設為 DShot 後再透傳（MOT_PWM_TYPE 或 SERVO_BLH_OTYPE）';

  @override
  String get am32PreflightBlhOtype => 'SERVO_BLH_OTYPE 未配置 AM32/BLHeli 類型';

  @override
  String am32PreflightBlhMask(String channels) {
    return '固定翼請設置 SERVO_BLH_MASK 包含油門通道 S$channels';
  }

  @override
  String get am32PreflightSafety => '拆槳、電調上電、USB 保持連接';

  @override
  String get am32PreflightBlhAuto =>
      '請開啟 SERVO_BLH_AUTO，或設置 SERVO_BLH_MASK 包含電機/油門通道';

  @override
  String get am32PrepTitle => 'AM32 / BLHeli 透傳準備';

  @override
  String get am32PrepSubtitle => '配置 DShot 與透傳通道後重啟飛控，即可在樞紐「AM32 調參」中調試電調';

  @override
  String get am32PrepReady => '已就緒';

  @override
  String get am32PrepNotReady => '未就緒';

  @override
  String get am32PrepCheckDshot => '輸出協議為 DShot';

  @override
  String get am32PrepCheckMask => 'SERVO_BLH_MASK 已覆蓋電機/油門通道';

  @override
  String get am32PrepCheckAutoOn => 'SERVO_BLH_AUTO 已開啟';

  @override
  String get am32PrepDetectedChannels => '檢測到通道';

  @override
  String get am32PrepDshotTarget => '目標 DShot';

  @override
  String get am32PrepOneClick => '一鍵配置並提示重啟';

  @override
  String get am32PrepBlhAuto => 'SERVO_BLH_AUTO（自動透傳電機通道）';

  @override
  String get am32PrepBlhAutoHint => '多旋翼 / 車船推薦開啟；固定翼請用下方 MASK 勾選通道';

  @override
  String get am32PrepMaskChannels => 'SERVO_BLH_MASK 通道';

  @override
  String get am32PrepAppliedNeedReboot => '參數已寫入，請重啟飛控後再打開 AM32 調參';

  @override
  String get hubFlightSimulation => '模擬飛行';

  @override
  String get hubFlightSimulationSubtitle => '航點規劃與 SITL 仿真';

  @override
  String get hubTrackerFirmwareSubtitle => '跟蹤天線與固件';

  @override
  String get hubDtu4gSubtitle => '雲追蹤與遠程協助';

  @override
  String get hubRtkSubtitle => 'RTK / NTRIP 注入';

  @override
  String get hubRemoteIdSubtitle => 'GCS 遠程 ID 廣播';

  @override
  String get hubRidScannerSubtitle => '藍牙 / Wi‑Fi 接收';

  @override
  String get hubUomSubtitle => '實名登記與報送';

  @override
  String get hubOfflineMapSubtitle => '預下載任務區域';

  @override
  String get hubFcManualSubtitle => '按型號查看說明文檔';

  @override
  String get hubWiringDiagram => '接線圖';

  @override
  String get hubWiringDiagramSubtitle => '按飛控型號查閱';

  @override
  String get hubFeedback => '問題反饋';

  @override
  String get hubFeedbackSubtitle => 'BUG、產品與客服反饋';

  @override
  String get hubAfterSalesSubtitle => '提交售後與進度查詢';

  @override
  String get hubSelectFcModel => '選擇飛控型號';

  @override
  String get hubConnectQuick => '連接設備';

  @override
  String get hubImportConfig => '導入配置';

  @override
  String get hubAiLogAnalysis => 'AI日誌分析';

  @override
  String get hubMissionControl => '任務控制台';

  @override
  String get hubEnterMissionConsole => '進入地圖任務控制台';

  @override
  String get hubAgcGroundControl => 'AGC · MISSION CONTROL';

  @override
  String get hubMissionTagline => '地圖航線 · 即時影像 · 一鍵起飛';

  @override
  String get hubWelcomeTitle => '歡迎使用 AGC';

  @override
  String get hubWelcomeBody => '連接飛控，開始調試或飛行';

  @override
  String get hubOpenMap => '進入地圖';

  @override
  String get hubConnectFlightController => '連接飛控';

  @override
  String get tutorialInAppSection => '應用內教程';

  @override
  String get tutorialArdupilotWingTitle => 'AGC + ArduPilot 固定翼教程';

  @override
  String get tutorialArdupilotWingSubtitle => '應用內圖文教程';

  @override
  String get tutorialUomAuthTitle => '實名認證教程';

  @override
  String get tutorialUomAuthSubtitle => 'UOM 無人機實名登記';

  @override
  String tutorialChapterCount(int count) {
    return '$count 章節';
  }

  @override
  String get tutorialOpenFullBook => '打開全書';

  @override
  String get tutorialCategoryAgcFc => 'AGC 飛控說明書';

  @override
  String get tutorialCategoryFcHardware => '飛控硬件文檔';

  @override
  String get tutorialCategorySensorAccessory => '傳感器與配件';

  @override
  String get tutorialCategoryOther => '其他';

  @override
  String get broadcastLabelUrgent => '緊急';

  @override
  String get broadcastLabelWarning => '提醒';

  @override
  String get broadcastLabelInfo => '公告';

  @override
  String get wiringDiagramTitle => '接線圖';

  @override
  String get wiringDiagramPx4Message =>
      'PX4 接線圖請參考固件文檔或 QGC；本入口為 ArduPilot 專用。';

  @override
  String get fcManualSelectHint => '選擇飛控型號查看詳細說明';

  @override
  String get fcManual405Description => '固定翼入門飛控';

  @override
  String get fcManual743BasicDescription => 'H7高性能飛控基礎版';

  @override
  String get fcManualU7Description => '旗艦級U7飛控';

  @override
  String get fcManual743AirDescription => 'H7高性能飛控航空版';

  @override
  String get docTranslating => '正在翻譯文檔…';

  @override
  String get docTranslationFailed => '翻譯不可用，已顯示中文原文。';

  @override
  String get telemetryHudRemainingDistance => '剩餘距離';

  @override
  String get telemetryHudEstimatedTime => '預計時間';

  @override
  String get telemetryHudTotalDistance => '總里程';

  @override
  String get telemetryHudMaxAltitude => '最大高度';

  @override
  String get telemetryHudMaxSpeed => '最大速度';

  @override
  String get telemetryHudVideoSignal => '圖傳信號';

  @override
  String get telemetryHudRcSignal => '遙控信號';

  @override
  String get telemetryHudLinkQuality => '鏈路質量';

  @override
  String get telemetryHudGpsEph => 'GPS EPH';

  @override
  String get telemetryHudArmLabel => 'ARM';

  @override
  String get telemetryHudDisarmLabel => 'DISARM';

  @override
  String get telemetryHudDtuTrackingTab => '4G追蹤';

  @override
  String get telemetryHudCollapse => '收回';

  @override
  String get telemetryHudExpandFlightPanel => '展開飛行狀態';

  @override
  String get telemetryHudMetricAirSpeed => '空速';

  @override
  String get telemetryHudMetricHeading => '航向';

  @override
  String get telemetryHudMetricGpsSatellite => '衛星定位';

  @override
  String get telemetryHudCurrent => '電流';

  @override
  String get findAircraftSignInFor4g => '請先登入帳號以使用 4G 模組定位';

  @override
  String get findAircraftNoBinding => '尚未綁定 4G 模組，請先綁定 IMEI';

  @override
  String get findAircraftBindSelectFirst => '請先綁定並選擇 4G 模組';

  @override
  String get findAircraftFromSessionCache => '來自當前 4G 會話緩存';

  @override
  String get findAircraftCloudPosition => '4G 模組雲端定位';

  @override
  String get findAircraftLbsPosition => '基站（LBS）近似定位';

  @override
  String get findAircraftConnectFirst => '請先連接飛控';

  @override
  String get findAircraftNoGpsData => '當前無有效飛行 GPS 數據';

  @override
  String get findAircraftTelemetryPosition => '當前飛行遙測定位';

  @override
  String get findAircraftWeakGpsPosition => '飛行定位（GPS 定位較弱）';

  @override
  String get findAircraftInvalidCoords => '請輸入有效的經緯度';

  @override
  String get findAircraftInvalidCoordsWgs84 => '請輸入有效的緯度與經度（WGS84）';

  @override
  String get findAircraftNoCloudGps => '雲端暫無該模組的有效 GPS，請確認模組在線';

  @override
  String get findAircraftOfflineStale => '4G 模組定位（設備離線，數據可能過期）';

  @override
  String get findAircraftManualCoords => '手動輸入坐標';

  @override
  String get findAircraftLocationLabel => '飛機位置';

  @override
  String get findAircraftRefreshFirst => '請先刷新定位';

  @override
  String get findAircraftCoordsCopied => '坐標已複製';

  @override
  String get findAircraftPositionSource => '定位來源';

  @override
  String get findAircraft4gModule => '4G 模組定位';

  @override
  String get findAircraft4gModuleSubtitle => '使用已綁定 4G 數傳/定位器的雲端 GPS';

  @override
  String get findAircraftCurrentFlight => '當前飛行定位';

  @override
  String get findAircraftCurrentFlightSubtitle => '使用已連接飛控的實時遙測 GPS';

  @override
  String get findAircraftManualInput => '手動輸入';

  @override
  String get findAircraftManualInputSubtitle => '輸入 WGS84 經緯度（度）';

  @override
  String get findAircraft4gModuleSection => '4G 模組';

  @override
  String get findAircraftBindImei => '去綁定 IMEI';

  @override
  String get findAircraftBoundModule => '已綁定模組';

  @override
  String get findAircraftManageBindings => '管理綁定';

  @override
  String get findAircraftCoordsSection => '坐標輸入';

  @override
  String get findAircraftLatitudeWgs84 => '緯度 (WGS84)';

  @override
  String get findAircraftLongitudeWgs84 => '經度 (WGS84)';

  @override
  String get findAircraftResolvedPosition => '定位結果';

  @override
  String get findAircraftRefreshPosition => '刷新定位';

  @override
  String get findAircraftRefreshPositionTooltip => '從所選來源獲取最新位置';

  @override
  String get findAircraftNoCoordsYet => '尚未獲取坐標。點右上角刷新，或直接一鍵導航（將自動解析）。';

  @override
  String get findAircraftCopyCoords => '複製坐標';

  @override
  String get findAircraftNavigate => '一鍵導航';

  @override
  String get findAircraftLatitudeShort => '緯度';

  @override
  String get findAircraftLongitudeShort => '經度';

  @override
  String get findAircraftUpdatedAt => '更新時間';

  @override
  String get feedbackTitle => '問題反饋';

  @override
  String get feedbackSubmitTab => '提交反饋';

  @override
  String get feedbackMyTab => '我的反饋';

  @override
  String get feedbackSignInToSubmit => '登入後可提交問題反饋';

  @override
  String get feedbackCategory => '反饋類別';

  @override
  String get feedbackDescription => '問題描述';

  @override
  String get feedbackDescriptionHint => '請描述問題、復現步驟與期望結果…';

  @override
  String get feedbackScreenshotsOptional => '截圖（選填，最多 4 張）';

  @override
  String get feedbackAddScreenshot => '添加截圖';

  @override
  String get feedbackSubmit => '提交';

  @override
  String get feedbackSignInToView => '登入後查看我的反饋';

  @override
  String get feedbackEmpty => '暫無反饋記錄';

  @override
  String get feedbackMaxImages => '最多 4 張圖片';

  @override
  String get feedbackDescribeRequired => '請填寫問題描述';

  @override
  String get feedbackSubmitSuccess => '提交成功';

  @override
  String get feedbackSubmitFailed => '提交失敗';

  @override
  String get feedbackCategorySoftwareBug => '軟件 BUG';

  @override
  String get feedbackCategoryProductIssue => '產品問題';

  @override
  String get feedbackCategoryServiceAttitude => '客服態度';

  @override
  String get feedbackCategoryOther => '其他';

  @override
  String get feedbackStatusOpen => '待處理';

  @override
  String get feedbackStatusReplied => '已回復';

  @override
  String get feedbackStatusClosed => '已關閉';

  @override
  String get feedbackDetailTitle => '反饋詳情';

  @override
  String get feedbackStaffLabel => '客服';

  @override
  String get feedbackSendFailed => '發送失敗';

  @override
  String get feedbackAddDetailsHint => '追加說明…';

  @override
  String get forumCategoryGeneral => '綜合討論';

  @override
  String get forumCategoryHardware => '硬件與裝機';

  @override
  String get forumCategoryFirmware => '固件與調參';

  @override
  String get forumCategoryHelp => '求助與反饋';

  @override
  String get forumDeleteComment => '刪除評論';

  @override
  String get forumReply => '回覆';

  @override
  String get forumDefaultUser => '用戶';

  @override
  String get videoThermalRtspUrlHint => '熱成像 RTSP 位址（可選）';

  @override
  String get videoThermalPipEnable => '啟用熱成像畫中畫（PIP）';

  @override
  String get videoRtspAutoTelemetry => '自動連接 UDP 數傳（聚合 V4）';

  @override
  String get videoRtspAutoTelemetryOffHint =>
      '關閉後，RTSP 只顯示影片，不會自動連接 8888 UDP 數傳。';

  @override
  String get videoThermalPip => '熱成像畫中畫';

  @override
  String get videoSwapMainThermal => '主/熱成像切換';

  @override
  String get paramConfigCategoryServo => '舵機參數';

  @override
  String get paramConfigCategorySerial => '串口設定';

  @override
  String get paramConfigCategoryNavigation => '導航參數';

  @override
  String get paramConfigCategoryBattery => '電池管理';

  @override
  String get paramConfigCategoryRc => '遙控器';

  @override
  String get paramConfigCategoryOther => '其他參數';

  @override
  String get hubAetDatalinkSubtitle => '地面 USB：狀態、對頻、LoRa 檔與組網';

  @override
  String get aetDatalinkTabTitle => '飛蛋數傳';

  @override
  String get aetDatalinkRequiresConnection => '請先連接地面數傳 USB（或 WiFi）。';

  @override
  String get aetDatalinkFooterBrand => 'AET-DL数传';

  @override
  String get aetDatalinkConnection => '連接';

  @override
  String get aetDatalinkConnected => '已連接';

  @override
  String get aetDatalinkNotConnected => '未連接';

  @override
  String get aetDatalinkWifiSsid => '無線網路名稱';

  @override
  String get aetDatalinkStatus => '本機狀態';

  @override
  String get aetDatalinkNoStatus => '尚未收到狀態，請點「刷新狀態」或檢查 USB 鏈路。';

  @override
  String get aetDatalinkFieldVersion => '韌體版本';

  @override
  String get aetDatalinkFieldLora => '射頻檔位';

  @override
  String get aetDatalinkFieldMode => '工作模式';

  @override
  String get aetDatalinkFieldNid => '網路編號';

  @override
  String get aetDatalinkFieldFreq => '工作頻點';

  @override
  String get aetDatalinkFieldSlot => '時隙鏈路';

  @override
  String get aetDatalinkFieldFrames => '空口幀統計';

  @override
  String get aetDatalinkFieldUsb => 'USB 橋接';

  @override
  String get aetDatalinkUsbDisconnected => 'USB 未連接';

  @override
  String get aetDatalinkSlotActive => '時隙已啟用';

  @override
  String get aetDatalinkSlotIdle => '時隙未啟用';

  @override
  String get aetDatalinkRoleLabel => '角色';

  @override
  String aetDatalinkFramesTxRx(String tx, String rx) {
    return '發送 $tx · 接收 $rx';
  }

  @override
  String aetDatalinkUsbStats(String ok, String drop) {
    return '正常 $ok 位元組 · 丟棄 $drop';
  }

  @override
  String aetDatalinkFreqMhz(String freq) {
    return '$freq 兆赫';
  }

  @override
  String get aetDatalinkPairing => '對頻與清網';

  @override
  String get aetDatalinkPairingHint => '請按撥碼說明操作；一對多（P2M）主機對頻完成後點「完成組網」。';

  @override
  String get aetDatalinkPairStart => '開始對頻';

  @override
  String get aetDatalinkClearNet => '清除組網';

  @override
  String get aetDatalinkWork => '完成組網';

  @override
  String get aetDatalinkLoraTitle => 'LoRa 射頻檔';

  @override
  String get aetDatalinkLoraFast => '高速';

  @override
  String get aetDatalinkLoraBalanced => '均衡';

  @override
  String get aetDatalinkLoraLong => '遠距';

  @override
  String get aetDatalinkLoraLongWarning => '「遠距」檔通信距離更遠，但資料速率明顯下降，兩端須協商為同一檔位。';

  @override
  String get aetDatalinkPeers => '組網成員';

  @override
  String get aetDatalinkPeersEmpty => '點擊「刷新成員」查看已入網設備。';

  @override
  String get aetDatalinkRefreshPeers => '刷新成員';

  @override
  String get aetDatalinkAdvanced => '進階調試';

  @override
  String get aetDatalinkMute => '暫停遙測透傳';

  @override
  String get aetDatalinkUnmute => '恢復遙測透傳';

  @override
  String get aetDatalinkPing => '空口測試';

  @override
  String get aetDatalinkRefreshStatus => '刷新狀態';

  @override
  String get aetDatalinkErrorTimeout => '命令逾時或發送失敗，請重試。';

  @override
  String get aetDatalinkMsgPairStarted => '對頻流程已啟動';

  @override
  String get aetDatalinkMsgClrOk => '已清除組網資訊';

  @override
  String get aetDatalinkMsgMuteOk => '已暫停飛控遙測透傳';

  @override
  String get aetDatalinkMsgUnmuteOk => '已恢復飛控遙測透傳';

  @override
  String get aetDatalinkMsgWorkIgnored => '當前狀態無法完成組網';

  @override
  String get aetDatalinkPeersKindP2p => '點對點組網';

  @override
  String get aetDatalinkPeersKindP2m => '一對多組網';

  @override
  String get aetDatalinkPeersKindNone => '未組網';

  @override
  String aetDatalinkLoraSwitchFailed(String detail) {
    return '射頻檔位切換失敗：$detail';
  }

  @override
  String get inavLoggingErrorWebUnsupported => 'Web 版本不支援儲存到本機檔案';

  @override
  String get inavLoggingErrorWriteFailed => '寫入日誌檔案失敗，請檢查路徑與權限';

  @override
  String get inavSearchPlaceholder => '搜尋設定…';

  @override
  String get inavSearchTypeHint => '輸入至少 3 個字元，搜尋頁面與設定項';

  @override
  String get inavSearchResultsEmpty => '沒有符合的頁面或設定項';

  @override
  String get inavTabLanding => '歡迎';

  @override
  String get inavTabOptions => '選項';

  @override
  String get inavTabSitl => 'SITL';

  @override
  String get inavTabJavaScriptProgramming => 'JS 程式設計';

  @override
  String get inavTabFirmwareFlasher => '韌體燒錄';

  @override
  String get inavGpsMessageRate => '更新時間';

  @override
  String get inavGpsTotalMessages => '所有訊息';

  @override
  String get inavGpsErrors => '錯誤';

  @override
  String get inavGpsTimeouts => '逾時';

  @override
  String get inavRcSerialRxHelp => '串列接收機：使用前請先在「連接埠」頁設定對應串列埠。';

  @override
  String get inavSticksWarning1 =>
      '此搖桿可讓 INAV 在沒有遙控器或接收機的情況下解鎖與測試。但該功能並非用於飛行，測試時嚴禁安裝螺旋槳。';

  @override
  String get inavSticksWarning2 => '此功能不保證對飛行器的可靠控制。若未拆除螺旋槳，極可能造成嚴重的身體傷害。';

  @override
  String get inavSticksEnable => '啟用搖桿';

  @override
  String get inavSticksActive => '搖桿已啟用 —— 請務必拆除螺旋槳';

  @override
  String get inavSticksLinkLost => 'MSP 連線已中斷，搖桿已停用。';

  @override
  String get inavAlways => '總是';

  @override
  String get inavNoServoConfigured =>
      '混控規則裡還沒有設定任何舵機。請先在舵機混控新增一條規則，之後才能在這裡調它的輸出。';

  @override
  String inavLogicConditionLabel(int n) {
    return '邏輯條件 $n';
  }

  @override
  String get inavRcSmoothingFactor => '自動平滑係數';

  @override
  String get inavCfgVtxNoBand => 'None';

  @override
  String get inavCfgVtxNoBandHelp => '已手動設定VTX頻率。選擇一個頻段將覆蓋目前設定的頻率。';

  @override
  String get inavCfgVtxLowPower0 => '停用';

  @override
  String get inavCfgVtxLowPower1 => '永遠';

  @override
  String get inavCfgVtxLowPower2 => '直到第一次解鎖';

  @override
  String get inavLogicOperandA => '操作對象 A';

  @override
  String get inavLogicOperandB => '操作對象 B';

  @override
  String get inavLogicStatus => '狀態';

  @override
  String get inavProgPidEnabled => '已啟動';

  @override
  String get inavProgPidMeasurement => '測量方式';

  @override
  String get inavProgGainP => 'P-gain';

  @override
  String get inavProgGainI => 'I-gain';

  @override
  String get inavProgGainD => 'D-gain';

  @override
  String get inavProgGainFF => 'FF-gain';

  @override
  String get inavSetupPwmDisabled => 'PWM 輸出已停用。馬達和舵機無法工作，請到「輸出」頁開啟 PWM 輸出。';

  @override
  String get inavSetupMixerNotConfigured => '混控沒有配置，請到「混控」頁設定。';

  @override
  String inavSetupResetZaxis(String value) {
    return '重置 Z 軸, 補償: $value 度';
  }
}
