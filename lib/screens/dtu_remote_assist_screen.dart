import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:agc_flutter/l10n/app_localizations.dart';

import '../providers/auth_provider.dart';
import '../providers/dtu_tracking_provider.dart';
import '../services/connection_service.dart';
import '../services/dtu_cloud_api_service.dart';
import '../services/storage_service.dart';
import '../utils/dtu_cloud_error_localization.dart';
import '../widgets/dtu/dtu_serial_bridge_panel.dart';
import '../theme/agc_tokens.dart';
import '../widgets/agc/agc.dart';

enum RemoteAssistMode { mavlink, dtu4g }

Future<void> _yieldToUi() => Future<void>.delayed(Duration.zero);

typedef RemoteAssistConnectedCallback = void Function(
  String displayName,
  String deviceId,
);

/// 远程协助：通用 MAVLink（优先 :5003 复用）或 4G 模块（:5003）。
class DtuRemoteAssistScreen extends StatefulWidget {
  final VoidCallback? onBack;
  final RemoteAssistConnectedCallback? onRemoteConnected;

  /// 嵌入 4G Shell 时为 true，隐藏 AppBar，由 Shell 提供导航。
  final bool embedded;

  /// 从连接设置「远程连接」进入时默认打开协助方 Tab。
  final bool preferRemoteTab;
  final String? initialHostImei;
  final RemoteAssistMode initialMode;

  const DtuRemoteAssistScreen({
    super.key,
    this.onBack,
    this.onRemoteConnected,
    this.embedded = false,
    this.preferRemoteTab = false,
    this.initialHostImei,
    this.initialMode = RemoteAssistMode.mavlink,
  });

  @override
  State<DtuRemoteAssistScreen> createState() => _DtuRemoteAssistScreenState();
}

class _DtuRemoteAssistScreenState extends State<DtuRemoteAssistScreen>
    with SingleTickerProviderStateMixin {
  final ConnectionService _connectionService = ConnectionService();
  final DtuCloudApiService _dtuApi = DtuCloudApiService();
  final StorageService _storage = StorageService();

  late TabController _tabController;

  List<DtuImeiBinding> _bindings = [];
  String? _hostImei;
  bool _loadingBindings = false;

  final _hostVerifyController = TextEditingController();
  String _hostPolicy = 'once';
  DtuAssistStatus? _hostStatus;
  bool _hostBusy = false;

  final _remoteImeiController = TextEditingController();
  final _remoteSessionController = TextEditingController();
  final _remoteVerifyController = TextEditingController();
  final ValueNotifier<bool> _remoteBusyNotifier = ValueNotifier(false);
  final ValueNotifier<bool> _remoteGuestConnectedNotifier =
      ValueNotifier(false);

  final _hostVerifyFocus = FocusNode();
  final _remotePrimaryFocus = FocusNode();
  final _remoteVerifyFocus = FocusNode();

  late RemoteAssistMode _assistMode;
  late final ValueNotifier<RemoteAssistMode> _assistModeNotifier;
  String? _hostSessionId;
  bool _preparingMavlinkSession = false;
  Timer? _persistDebounce;
  bool _hostTabEverActivated = false;
  bool _disposed = false;
  Widget? _guestTabShell;

  bool get _remoteOnlyEmbedded => widget.embedded && widget.preferRemoteTab;
  bool get _alive => mounted && !_disposed;

  void _setStateIfAlive(VoidCallback fn) {
    if (!_alive) return;
    setState(fn);
  }

  @override
  void initState() {
    super.initState();
    _assistMode =
        widget.initialHostImei != null && widget.initialHostImei!.length == 15
            ? RemoteAssistMode.dtu4g
            : widget.initialMode;
    _assistModeNotifier = ValueNotifier(_assistMode);
    _applySavedRemoteAssistPrefs();
    _tabController = TabController(
      length: 2,
      vsync: this,
      initialIndex: widget.preferRemoteTab ? 1 : _savedTabIndex.clamp(0, 1),
    );
    _tabController.addListener(_onTabChanged);
    _hostVerifyFocus.addListener(_onHostVerifyFocusChanged);
    _remotePrimaryFocus.addListener(_onRemotePrimaryFocusChanged);
    _remoteVerifyFocus.addListener(_onRemoteVerifyFocusChanged);
    _dtuApi.init();
    final seed = widget.initialHostImei?.trim();
    if (seed != null && seed.length == 15) {
      _hostImei = seed;
      if (_remoteImeiController.text.trim().isEmpty) {
        _remoteImeiController.text = seed;
      }
    }
    if (!_remoteOnlyEmbedded) {
      _loadBindings();
    }
    _connectionService.connectionUiEpoch
        .addListener(_syncRemoteGuestConnectedFlag);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_alive) return;
      _syncRemoteGuestConnectedFlag();
      if (!_alive) return;
      if (_isRemoteAssistConnected && _tabController.index != 1) {
        _tabController.animateTo(1);
      }
      if (!_alive) return;
      if (!_remoteOnlyEmbedded && _tabController.index == 0) {
        _activateHostTabIfNeeded();
      }
    });
  }

  void _syncRemoteGuestConnectedFlag() {
    if (!_alive) return;
    final next = _isRemoteAssistConnected;
    if (_remoteGuestConnectedNotifier.value != next) {
      _remoteGuestConnectedNotifier.value = next;
    }
  }

  int _savedTabIndex = 0;

  void _applySavedRemoteAssistPrefs() {
    final prefs = _storage.loadDtuRemoteAssistPrefs();
    _savedTabIndex = prefs['tabIndex'] as int? ?? 0;
    final savedHost = (prefs['hostImei'] as String?)?.trim() ?? '';
    if (savedHost.length == 15 && widget.initialHostImei == null) {
      _hostImei = savedHost;
    }
    final policy = prefs['hostPolicy'] as String? ?? 'once';
    if (policy == 'once' || policy == 'today' || policy == 'permanent') {
      _hostPolicy = policy;
    }
    final hostVerify = (prefs['hostVerify'] as String?)?.trim() ?? '';
    if (hostVerify.isNotEmpty) {
      _hostVerifyController.text = hostVerify;
    }
    final remoteImei = (prefs['remoteImei'] as String?)?.trim() ?? '';
    if (remoteImei.length == 15) {
      _remoteImeiController.text = remoteImei;
    }
    final remoteSession = (prefs['remoteSession'] as String?)?.trim() ?? '';
    if (remoteSession.isNotEmpty &&
        DtuCloudApiService.isValidMavlinkRemoteSessionId(remoteSession)) {
      _remoteSessionController.text = remoteSession;
    }
    final remoteVerify = (prefs['remoteVerify'] as String?)?.trim() ?? '';
    if (remoteVerify.isNotEmpty) {
      _remoteVerifyController.text = remoteVerify;
    }
    final savedSession = (prefs['hostSessionId'] as String?)?.trim() ?? '';
    if (savedSession.isNotEmpty &&
        DtuCloudApiService.isValidMavlinkRemoteSessionId(savedSession)) {
      _hostSessionId = savedSession;
    }
  }

  void _onTabChanged() {
    if (_tabController.indexIsChanging) return;
    if (_tabController.index == 0) {
      _activateHostTabIfNeeded();
    }
    _schedulePersistRemoteAssistPrefs();
  }

  void _activateHostTabIfNeeded() {
    if (_hostTabEverActivated) return;
    _hostTabEverActivated = true;
    if (_bindings.isEmpty && !_loadingBindings) {
      unawaited(_loadBindings());
    }
    if (_assistMode == RemoteAssistMode.mavlink) {
      unawaited(_prepareMavlinkHostSession());
    }
  }

  void _onHostVerifyFocusChanged() {
    if (!_hostVerifyFocus.hasFocus) _schedulePersistRemoteAssistPrefs();
  }

  void _onRemotePrimaryFocusChanged() {
    if (!_remotePrimaryFocus.hasFocus) _schedulePersistRemoteAssistPrefs();
  }

  void _onRemoteVerifyFocusChanged() {
    if (!_remoteVerifyFocus.hasFocus) _schedulePersistRemoteAssistPrefs();
  }

  void _schedulePersistRemoteAssistPrefs() {
    if (_disposed) return;
    _persistDebounce?.cancel();
    _persistDebounce = Timer(const Duration(milliseconds: 450), () {
      if (_disposed) return;
      unawaited(_persistRemoteAssistPrefs());
    });
  }

  Future<void> _persistRemoteAssistPrefs({
    int? tabIndex,
    String? hostImei,
    String? hostSessionId,
    String? hostPolicy,
    String? hostVerify,
    String? remoteImei,
    String? remoteSession,
    String? remoteVerify,
  }) async {
    await _storage.saveDtuRemoteAssistPrefs(
      tabIndex: tabIndex ?? (_remoteOnlyEmbedded ? 1 : _tabController.index),
      hostImei: hostImei ?? _hostImei ?? '',
      hostSessionId: hostSessionId ?? _hostSessionId ?? '',
      hostPolicy: hostPolicy ?? _hostPolicy,
      hostVerify: hostVerify ?? _hostVerifyController.text.trim(),
      remoteImei: remoteImei ?? _remoteImeiController.text.trim(),
      remoteSession: remoteSession ?? _remoteSessionController.text.trim(),
      remoteVerify: remoteVerify ?? _remoteVerifyController.text.trim(),
    );
  }

  @override
  void dispose() {
    _persistDebounce?.cancel();
    _disposed = true;
    final tabIndex = _remoteOnlyEmbedded ? 1 : _tabController.index;
    final hostImei = _hostImei ?? '';
    final hostSessionId = _hostSessionId ?? '';
    final hostPolicy = _hostPolicy;
    final hostVerify = _hostVerifyController.text.trim();
    final remoteImei = _remoteImeiController.text.trim();
    final remoteSession = _remoteSessionController.text.trim();
    final remoteVerify = _remoteVerifyController.text.trim();
    unawaited(_persistRemoteAssistPrefs(
      tabIndex: tabIndex,
      hostImei: hostImei,
      hostSessionId: hostSessionId,
      hostPolicy: hostPolicy,
      hostVerify: hostVerify,
      remoteImei: remoteImei,
      remoteSession: remoteSession,
      remoteVerify: remoteVerify,
    ));
    _tabController.removeListener(_onTabChanged);
    _hostVerifyFocus.removeListener(_onHostVerifyFocusChanged);
    _remotePrimaryFocus.removeListener(_onRemotePrimaryFocusChanged);
    _remoteVerifyFocus.removeListener(_onRemoteVerifyFocusChanged);
    _tabController.dispose();
    _hostVerifyFocus.dispose();
    _remotePrimaryFocus.dispose();
    _remoteVerifyFocus.dispose();
    _connectionService.connectionUiEpoch
        .removeListener(_syncRemoteGuestConnectedFlag);
    _remoteBusyNotifier.dispose();
    _remoteGuestConnectedNotifier.dispose();
    _assistModeNotifier.dispose();
    _hostVerifyController.dispose();
    _remoteImeiController.dispose();
    _remoteSessionController.dispose();
    _remoteVerifyController.dispose();
    super.dispose();
  }

  Future<void> _loadBindings() async {
    if (!_alive) return;
    final auth = context.read<AuthProvider>();
    if (!auth.isLoggedIn) {
      _setStateIfAlive(() => _bindings = []);
      return;
    }
    _setStateIfAlive(() => _loadingBindings = true);
    try {
      final list = await _dtuApi.listBindings();
      if (!_alive) return;
      String? selected = _hostImei;
      if (selected == null || !list.any((b) => b.imei == selected)) {
        selected = list.isNotEmpty ? list.first.imei : null;
      }
      _setStateIfAlive(() {
        _bindings = list;
        _hostImei = selected;
        _loadingBindings = false;
      });
      if (selected != null && _alive) {
        await _refreshHostStatus();
      }
    } catch (_) {
      _setStateIfAlive(() => _loadingBindings = false);
    }
  }

  Future<void> _refreshHostStatus() async {
    if (!_alive) return;
    final imei = _hostImei;
    if (imei == null || imei.length != 15) return;
    try {
      final st = await _dtuApi.getAssistStatus(imei);
      _setStateIfAlive(() => _hostStatus = st);
    } catch (_) {
      _setStateIfAlive(() => _hostStatus = null);
    }
  }

  String _generateVerifyCode() {
    final r = Random.secure();
    return List.generate(4, (_) => r.nextInt(10).toString()).join();
  }

  Future<void> _enableHostAssist() async {
    if (_assistMode == RemoteAssistMode.mavlink) {
      await _enableMavlinkHostAssist();
      return;
    }
    final l10n = AppLocalizations.of(context)!;
    final imei = _hostImei;
    if (imei == null || imei.length != 15) {
      _snack(l10n.dtuImeiMustBe15Digits);
      return;
    }
    var code = _hostVerifyController.text.trim();
    if (code.length != 4) {
      code = _generateVerifyCode();
      _hostVerifyController.text = code;
    }
    _setStateIfAlive(() => _hostBusy = true);
    try {
      await _dtuApi.createAssist(
        imei: imei,
        verifyCode: code,
        verifyPolicy: _hostPolicy,
      );
      await _refreshHostStatus();
      if (!_alive) return;
      _snack(l10n.dtuRemoteAssistActive);
      unawaited(_persistRemoteAssistPrefs());
    } catch (e) {
      if (!_alive) return;
      _snack(localizeDtuCloudError(l10n, e));
    } finally {
      _setStateIfAlive(() => _hostBusy = false);
    }
  }

  Future<void> _revokeHostAssist() async {
    if (_assistMode == RemoteAssistMode.mavlink) {
      await _revokeMavlinkHostAssist();
      return;
    }
    final l10n = AppLocalizations.of(context)!;
    final imei = _hostImei;
    if (imei == null) return;
    _setStateIfAlive(() => _hostBusy = true);
    try {
      await _dtuApi.revokeAssist(imei);
      await _refreshHostStatus();
      if (!_alive) return;
      _snack(l10n.dtuRemoteAssistInactive);
    } catch (e) {
      if (!_alive) return;
      _snack(localizeDtuCloudError(l10n, e));
    } finally {
      _setStateIfAlive(() => _hostBusy = false);
    }
  }

  Future<void> _copyHostShare() async {
    if (_assistMode == RemoteAssistMode.mavlink) {
      await _copyMavlinkHostShare();
      return;
    }
    final l10n = AppLocalizations.of(context)!;
    final imei = _hostImei ?? '';
    final code = _hostVerifyController.text.trim();
    if (imei.length != 15 || code.isEmpty) {
      _snack(l10n.dtuRemoteAssistShareHint);
      return;
    }
    await Clipboard.setData(
      ClipboardData(
        text: 'IMEI: $imei\n${l10n.dtuRemoteAssistVerifyCode}: $code',
      ),
    );
    _snack(l10n.dtuRemoteAssistShareHint);
  }

  Future<bool> _confirmDisconnectAllForRemote() async {
    final l10n = AppLocalizations.of(context)!;
    if (!_connectionService.hasBlockingLinkForRemoteAssist) {
      return true;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.dtuRemoteAssistDisconnectAllTitle),
        content: Text(l10n.dtuRemoteAssistDisconnectAllMessage),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(l10n.cancel),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(l10n.dtuRemoteAssistDisconnectAndConnect),
          ),
        ],
      ),
    );
    return confirmed == true;
  }

  bool get _isRemoteAssistConnected {
    if (_assistMode == RemoteAssistMode.mavlink) {
      return _connectionService.isMavlinkRemoteGuestActive &&
          _connectionService.isConnected;
    }
    return _connectionService.isDtuCloudAssistActive &&
        _connectionService.isConnected;
  }

  Future<void> _disconnectRemote() async {
    final l10n = AppLocalizations.of(context)!;
    if (!_isRemoteAssistConnected || _remoteBusyNotifier.value) return;
    _remoteBusyNotifier.value = true;
    await _yieldToUi();
    try {
      if (_assistMode == RemoteAssistMode.mavlink) {
        await _connectionService.disconnectMavlinkRemoteAssist();
      } else {
        await _connectionService.disconnectDtuCloudAssist();
      }
      if (!_alive) return;
      _snack(l10n.dtuRemoteAssistDisconnected);
    } finally {
      if (_alive) {
        _remoteBusyNotifier.value = false;
        _syncRemoteGuestConnectedFlag();
      }
    }
  }

  Future<void> _connectRemote() async {
    if (_assistMode == RemoteAssistMode.mavlink) {
      await _connectMavlinkRemote();
      return;
    }
    final l10n = AppLocalizations.of(context)!;
    final imei = _remoteImeiController.text.trim();
    final code = _remoteVerifyController.text.trim();
    if (imei.length != 15) {
      _snack(l10n.dtuImeiMustBe15Digits);
      return;
    }
    if (code.length != 4) {
      _snack(l10n.dtuRemoteAssistInvalidVerifyCode);
      return;
    }
    if (_remoteBusyNotifier.value) return;
    FocusManager.instance.primaryFocus?.unfocus();
    if (_connectionService.hasBlockingLinkForRemoteAssist) {
      if (!await _confirmDisconnectAllForRemote()) return;
    }

    _remoteBusyNotifier.value = true;
    await _yieldToUi();
    _connectionService.beginSuppressConnectionUiNotify();
    AppLocalizations? notifyL10n;
    try {
      if (_connectionService.hasBlockingLinkForRemoteAssist) {
        await _connectionService.disconnectAllForRemoteAssist();
        await _yieldToUi();
      }
      final redeem = await _dtuApi.redeemAssist(imei: imei, verifyCode: code);
      if (redeem.assistToken.isEmpty) {
        _snack(l10n.dtuRemoteAssistConnectionFailed);
        return;
      }
      await _yieldToUi();
      final ok = await _connectionService.connectDtuCloudAssist(
        imei,
        redeem.assistToken,
      );
      if (!_alive) return;
      if (ok) {
        _remoteVerifyController.clear();
        unawaited(_persistRemoteAssistPrefs());
        if (!_alive || !mounted) return;
        context.read<DtuTrackingProvider>().notifyConnectionUiChanged();
        notifyL10n = l10n;
      } else {
        final err = _connectionService.lastDtuCloudConnectErrorCode;
        if (err == ConnectionService.dtuCloudErrorAssistForbidden) {
          _snack(l10n.dtuRemoteAssistInvalidVerifyCode);
        } else {
          _snack(l10n.dtuRemoteAssistConnectionFailed);
        }
      }
    } catch (e) {
      if (!_alive) return;
      final msg = localizeDtuCloudError(l10n, e);
      if (e is DtuCloudApiException &&
          (e.code == 'FORBIDDEN' || e.code == 'NOT_FOUND')) {
        _snack(
          e.code == 'NOT_FOUND'
              ? l10n.dtuRemoteAssistNotEnabled
              : l10n.dtuRemoteAssistInvalidVerifyCode,
        );
      } else {
        _snack(msg);
      }
    } finally {
      _connectionService.endSuppressConnectionUiNotify();
      if (_alive) {
        _remoteBusyNotifier.value = false;
        _syncRemoteGuestConnectedFlag();
      }
    }
    if (notifyL10n != null && _alive) {
      await _yieldToUi();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!_alive) return;
        _notifyRemoteConnected(notifyL10n!);
      });
    }
  }

  Future<String> _ensureMavlinkSessionId() async {
    if (_hostSessionId != null &&
        DtuCloudApiService.isValidMavlinkRemoteSessionId(_hostSessionId!)) {
      return _hostSessionId!;
    }
    final id = await _dtuApi.createMavlinkRemoteSession();
    if (!_alive) return id;
    _setStateIfAlive(() => _hostSessionId = id);
    unawaited(_persistRemoteAssistPrefs());
    return id;
  }

  Future<void> _prepareMavlinkHostSession() async {
    if (!_alive || _preparingMavlinkSession) return;
    if (_hostSessionId != null &&
        DtuCloudApiService.isValidMavlinkRemoteSessionId(_hostSessionId!)) {
      await _refreshMavlinkHostStatus();
      return;
    }
    if (!_connectionService.canActAsMavlinkRemoteHost) return;
    _preparingMavlinkSession = true;
    try {
      final id = await _dtuApi.createMavlinkRemoteSession();
      if (!_alive) return;
      var code = _hostVerifyController.text.trim();
      if (code.length != 4) {
        code = _generateVerifyCode();
        _hostVerifyController.text = code;
      }
      _setStateIfAlive(() => _hostSessionId = id);
      unawaited(_persistRemoteAssistPrefs());
      await _refreshMavlinkHostStatus();
    } catch (_) {
      // 网络异常时保留已有 session，不阻断界面
    } finally {
      _preparingMavlinkSession = false;
    }
  }

  Future<void> _refreshMavlinkHostStatus() async {
    if (!_alive || _assistMode != RemoteAssistMode.mavlink) return;
    await _connectionService.refreshMavlinkRemoteHostStatus();
    _setStateIfAlive(() {});
  }

  Future<void> _enableMavlinkHostAssist() async {
    final l10n = AppLocalizations.of(context)!;
    if (!_connectionService.canActAsMavlinkRemoteHost) {
      _snack(l10n.remoteAssistConnectFcFirst);
      return;
    }
    _setStateIfAlive(() => _hostBusy = true);
    try {
      final sessionId = await _ensureMavlinkSessionId();
      var code = _hostVerifyController.text.trim();
      if (code.length != 4) {
        code = _generateVerifyCode();
        _hostVerifyController.text = code;
      }
      await _dtuApi.createMavlinkRemoteAssist(
        sessionId: sessionId,
        verifyCode: code,
        verifyPolicy: _hostPolicy,
      );
      _connectionService.armMavlinkRemoteAssist(sessionId);
      await _refreshMavlinkHostStatus();
      if (!_alive) return;
      _snack(l10n.remoteAssistWaitingGuest);
      unawaited(_persistRemoteAssistPrefs());
    } catch (e) {
      if (!_alive) return;
      _snack(localizeDtuCloudError(l10n, e));
    } finally {
      _setStateIfAlive(() => _hostBusy = false);
    }
  }

  Future<void> _revokeMavlinkHostAssist() async {
    final l10n = AppLocalizations.of(context)!;
    final sid = _hostSessionId;
    if (sid == null) return;
    _setStateIfAlive(() => _hostBusy = true);
    try {
      _connectionService.disarmMavlinkRemoteAssist();
      await _dtuApi.revokeMavlinkRemoteAssist(sid);
      await _refreshMavlinkHostStatus();
      if (!_alive) return;
      _snack(l10n.dtuRemoteAssistInactive);
    } catch (e) {
      if (!_alive) return;
      _snack(localizeDtuCloudError(l10n, e));
    } finally {
      _setStateIfAlive(() => _hostBusy = false);
    }
  }

  Future<void> _copyMavlinkHostShare() async {
    final l10n = AppLocalizations.of(context)!;
    final sid = _hostSessionId ?? '';
    final code = _hostVerifyController.text.trim();
    if (!DtuCloudApiService.isValidMavlinkRemoteSessionId(sid) ||
        code.isEmpty) {
      _snack(l10n.remoteAssistShareSessionHint);
      return;
    }
    await Clipboard.setData(
      ClipboardData(
        text:
            '${l10n.remoteAssistSessionPrefix(sid)}\n${l10n.dtuRemoteAssistVerifyCode}: $code',
      ),
    );
    _snack(l10n.remoteAssistShareSessionHint);
  }

  Future<void> _connectMavlinkRemote() async {
    final l10n = AppLocalizations.of(context)!;
    final sessionId = _remoteSessionController.text.trim();
    final code = _remoteVerifyController.text.trim();
    if (!DtuCloudApiService.isValidMavlinkRemoteSessionId(sessionId)) {
      _snack(l10n.remoteAssistSessionIdInvalid);
      return;
    }
    if (code.length != 4) {
      _snack(l10n.dtuRemoteAssistInvalidVerifyCode);
      return;
    }
    if (_remoteBusyNotifier.value) return;
    FocusManager.instance.primaryFocus?.unfocus();
    if (_connectionService.hasBlockingLinkForRemoteAssist) {
      if (!await _confirmDisconnectAllForRemote()) return;
    }

    _remoteBusyNotifier.value = true;
    await _yieldToUi();
    _connectionService.beginSuppressConnectionUiNotify();
    AppLocalizations? notifyL10n;
    try {
      if (_connectionService.hasBlockingLinkForRemoteAssist) {
        await _connectionService.disconnectAllForRemoteAssist();
        await _yieldToUi();
      }
      final redeem = await _dtuApi.redeemMavlinkRemoteAssist(
        sessionId: sessionId,
        verifyCode: code,
      );
      if (redeem.assistToken.isEmpty) {
        _snack(l10n.dtuRemoteAssistConnectionFailed);
        return;
      }
      await _yieldToUi();
      final ok = await _connectionService.connectMavlinkRemoteAssist(
        sessionId,
        redeem.assistToken,
      );
      if (!_alive) return;
      if (ok) {
        _remoteVerifyController.clear();
        unawaited(_persistRemoteAssistPrefs());
        notifyL10n = l10n;
      } else {
        final err = _connectionService.lastMavlinkRemoteConnectErrorCode;
        if (err == ConnectionService.mavlinkRemoteErrorAssistForbidden) {
          _snack(l10n.dtuRemoteAssistInvalidVerifyCode);
        } else {
          _snack(l10n.dtuRemoteAssistConnectionFailed);
        }
      }
    } catch (e) {
      if (!_alive) return;
      _snack(localizeDtuCloudError(l10n, e));
    } finally {
      _connectionService.endSuppressConnectionUiNotify();
      if (_alive) {
        _remoteBusyNotifier.value = false;
        _syncRemoteGuestConnectedFlag();
      }
    }
    if (notifyL10n != null && _alive) {
      await _yieldToUi();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!_alive) return;
        _notifyRemoteConnected(notifyL10n!);
      });
    }
  }

  ({String displayName, String deviceId}) _connectedDeviceIdentity(
    AppLocalizations l10n,
  ) {
    if (_assistMode == RemoteAssistMode.mavlink) {
      final sid = (_connectionService.mavlinkRemoteGuestSessionId ??
              _remoteSessionController.text)
          .trim();
      final isZh = l10n.localeName.startsWith('zh');
      return (
        displayName: isZh ? '远程协助 · $sid' : 'Remote · $sid',
        deviceId: 'REMOTE:$sid',
      );
    }
    final imei =
        (_connectionService.dtuCloudAssistImei ?? _remoteImeiController.text)
            .trim();
    final tail = imei.length >= 4 ? imei.substring(imei.length - 4) : imei;
    final isZh = l10n.localeName.startsWith('zh');
    return (
      displayName: isZh ? '4G 数传 · $tail' : '4G · $tail',
      deviceId: 'DTU:$imei',
    );
  }

  void _notifyRemoteConnected(AppLocalizations l10n) {
    final cb = widget.onRemoteConnected;
    if (cb == null) {
      _snack(l10n.dtuRemoteAssistConnectionSuccess);
      return;
    }
    final identity = _connectedDeviceIdentity(l10n);
    cb(identity.displayName, identity.deviceId);
  }

  void _snack(String text) {
    if (!_alive) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final auth = context.read<AuthProvider>();

    if (_remoteOnlyEmbedded) {
      final scheme = Theme.of(context).colorScheme;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildModeSelector(context, compact: true),
          Expanded(
            child: _buildRemoteTab(context, l10n, scheme, auth, compact: true),
          ),
        ],
      );
    }

    if (widget.embedded) {
      final scheme = Theme.of(context).colorScheme;
      return Column(
        children: [
          _buildModeSelector(context, compact: true),
          TabBar(
            controller: _tabController,
            labelColor: scheme.primary,
            unselectedLabelColor: scheme.onSurfaceVariant,
            indicatorColor: scheme.primary,
            labelStyle: const TextStyle(fontSize: 11),
            tabs: [
              Tab(text: l10n.dtuRemoteAssistHostTab),
              Tab(text: l10n.dtuRemoteAssistRemoteTab),
            ],
          ),
          Expanded(
            child: AnimatedBuilder(
              animation: _tabController,
              builder: (context, _) {
                final index = _tabController.index;
                if (index == 0) {
                  return _buildHostTab(
                    context,
                    l10n,
                    null,
                    auth,
                    compact: true,
                  );
                }
                return _buildRemoteTab(
                  context,
                  l10n,
                  null,
                  auth,
                  compact: true,
                );
              },
            ),
          ),
        ],
      );
    }

    final ColorScheme glass = Theme.of(context).colorScheme;
    return SizedBox(
      width: 360,
      child: AgcFlatPanel(
        radius: AgcRadius.md,
        child: Column(
          children: [
            _buildHeader(context, l10n, glass),
            _buildModeSelector(context),
            TabBar(
              controller: _tabController,
              labelColor: glass.onSurface,
              unselectedLabelColor: glass.onSurfaceVariant,
              indicatorColor: const Color(0xFF2196F3),
              tabs: [
                Tab(text: l10n.dtuRemoteAssistHostTab),
                Tab(text: l10n.dtuRemoteAssistRemoteTab),
              ],
            ),
            Expanded(
              child: AnimatedBuilder(
                animation: _tabController,
                builder: (context, _) {
                  final index = _tabController.index;
                  if (index == 0) {
                    return _buildHostTab(context, l10n, glass, auth);
                  }
                  return _buildRemoteTab(context, l10n, glass, auth);
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildModeSelector(BuildContext context, {bool compact = false}) {
    final l10n = AppLocalizations.of(context)!;
    return Padding(
      padding: EdgeInsets.fromLTRB(
          compact ? 8 : 12, compact ? 4 : 8, compact ? 8 : 12, 0),
      child: ListenableBuilder(
        listenable: _assistModeNotifier,
        builder: (context, _) {
          return SegmentedButton<RemoteAssistMode>(
            segments: [
              ButtonSegment(
                value: RemoteAssistMode.mavlink,
                label: Text(l10n.remoteAssistModeMavlink),
                icon: const Icon(Icons.public, size: 16),
              ),
              ButtonSegment(
                value: RemoteAssistMode.dtu4g,
                label: Text(l10n.remoteAssistModeDtu4g),
                icon: const Icon(Icons.cell_tower, size: 16),
              ),
            ],
            selected: {_assistModeNotifier.value},
            onSelectionChanged: (s) {
              final mode = s.first;
              _assistMode = mode;
              _assistModeNotifier.value = mode;
              if (mode == RemoteAssistMode.mavlink &&
                  !_remoteOnlyEmbedded &&
                  _tabController.index == 0) {
                unawaited(_prepareMavlinkHostSession());
              }
              if (_tabController.index == 0) {
                setState(() {});
              }
            },
            style: ButtonStyle(
              visualDensity:
                  compact ? VisualDensity.compact : VisualDensity.standard,
              textStyle: WidgetStatePropertyAll(
                TextStyle(fontSize: compact ? 10 : 12),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildHeader(
    BuildContext context,
    AppLocalizations l10n,
    ColorScheme glass,
  ) {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Row(
        children: [
          IconButton(
            icon: Icon(Icons.arrow_back, color: glass.onSurface),
            onPressed: widget.onBack,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              l10n.dtuRemoteAssistTitle,
              style: TextStyle(
                color: glass.onSurface,
                fontSize: 18,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHostTab(
    BuildContext context,
    AppLocalizations l10n,
    ColorScheme? glass,
    AuthProvider auth, {
    bool compact = false,
  }) {
    final scheme = Theme.of(context).colorScheme;
    final fillColor =
        glass?.surfaceContainerHighest ?? scheme.surfaceContainerHighest;
    final textSecondary = glass?.onSurfaceVariant ?? scheme.onSurfaceVariant;
    final pad = compact ? 8.0 : 16.0;

    if (!auth.isLoggedIn) {
      return Center(
        child: Padding(
          padding: EdgeInsets.all(pad),
          child: Text(
            l10n.dtuCloudLoginRequired,
            style: TextStyle(color: textSecondary, fontSize: compact ? 11 : 14),
            textAlign: TextAlign.center,
          ),
        ),
      );
    }

    if (_assistMode == RemoteAssistMode.mavlink) {
      return _buildMavlinkHostTab(
        context,
        l10n,
        glass,
        compact: compact,
        fillColor: fillColor,
        textSecondary: textSecondary,
        pad: pad,
        scheme: scheme,
      );
    }

    final status = _hostStatus;
    return SingleChildScrollView(
      padding: EdgeInsets.all(pad),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_loadingBindings)
            const LinearProgressIndicator(minHeight: 2)
          else if (_bindings.isEmpty)
            Text(
              l10n.dtuCloudNoBinding,
              style: TextStyle(color: textSecondary, fontSize: AgcType.bodySmall),
            )
          else
            DropdownButtonFormField<String>(
              value:
                  _bindings.any((b) => b.imei == _hostImei) ? _hostImei : null,
              isExpanded: true,
              decoration: InputDecoration(
                labelText: l10n.dtuCloudSelectImei,
                filled: true,
                fillColor: fillColor,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(AgcRadius.sm),
                  borderSide: BorderSide.none,
                ),
              ),
              dropdownColor: glass?.surface ?? scheme.surface,
              style: TextStyle(
                color: glass?.onSurface ?? scheme.onSurface,
                fontSize: compact ? 12 : 14,
              ),
              items: _bindings
                  .map(
                    (b) => DropdownMenuItem(
                      value: b.imei,
                      child: Text(b.displayName),
                    ),
                  )
                  .toList(),
              onChanged: (v) async {
                setState(() => _hostImei = v);
                _persistRemoteAssistPrefs();
                await _refreshHostStatus();
              },
            ),
          SizedBox(height: compact ? 8 : 12),
          if (status != null)
            Text(
              status.active
                  ? (status.remoteConnected
                      ? l10n.dtuRemoteAssistRemoteConnected
                      : l10n.dtuRemoteAssistActive)
                  : l10n.dtuRemoteAssistInactive,
              style: TextStyle(
                color: status.active ? AgcStatus.success : textSecondary,
                fontSize: compact ? 11 : 13,
              ),
            ),
          SizedBox(height: compact ? 8 : 12),
          DropdownButtonFormField<String>(
            value: _hostPolicy,
            decoration: InputDecoration(
              labelText: l10n.dtuRemoteAssistVerifyPolicy,
              filled: true,
              fillColor: fillColor,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(AgcRadius.sm),
                borderSide: BorderSide.none,
              ),
            ),
            dropdownColor: glass?.surface ?? scheme.surface,
            items: [
              DropdownMenuItem(
                value: 'once',
                child: Text(l10n.dtuRemoteAssistPolicyOnce),
              ),
              DropdownMenuItem(
                value: 'today',
                child: Text(l10n.dtuRemoteAssistPolicyToday),
              ),
              DropdownMenuItem(
                value: 'permanent',
                child: Text(l10n.dtuRemoteAssistPolicyPermanent),
              ),
            ],
            onChanged: (v) {
              if (v != null) {
                setState(() => _hostPolicy = v);
                _persistRemoteAssistPrefs();
              }
            },
          ),
          if (_hostPolicy == 'permanent') ...[
            SizedBox(height: compact ? 4 : 8),
            Text(
              l10n.dtuRemoteAssistPolicyPermanentWarning,
              style: TextStyle(
                color: Colors.orange.shade200,
                fontSize: compact ? 10 : 12,
              ),
            ),
          ],
          SizedBox(height: compact ? 8 : 12),
          TextField(
            controller: _hostVerifyController,
            focusNode: _hostVerifyFocus,
            decoration: InputDecoration(
              labelText: l10n.dtuRemoteAssistVerifyCode,
              filled: true,
              fillColor: fillColor,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(AgcRadius.sm),
                borderSide: BorderSide.none,
              ),
              suffixIcon: IconButton(
                icon: const Icon(Icons.autorenew),
                onPressed: () {
                  _hostVerifyController.text = _generateVerifyCode();
                },
              ),
            ),
            keyboardType: TextInputType.number,
            maxLength: 4,
            buildCounter: (
              _, {
              required currentLength,
              required isFocused,
              maxLength,
            }) =>
                null,
            style: TextStyle(fontSize: compact ? 12 : 14),
          ),
          if (_hostImei != null) ...[
            SizedBox(height: compact ? 4 : 8),
            SelectableText(
              'IMEI: $_hostImei',
              style: TextStyle(color: textSecondary, fontSize: 11),
            ),
          ],
          SizedBox(height: compact ? 10 : 16),
          Row(
            children: [
              Expanded(
                child: ElevatedButton(
                  onPressed: _hostBusy ? null : _enableHostAssist,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF2196F3),
                    visualDensity: compact
                        ? VisualDensity.compact
                        : VisualDensity.standard,
                  ),
                  child: Text(
                    l10n.dtuRemoteAssistEnable,
                    style: TextStyle(fontSize: compact ? 11 : 14),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              OutlinedButton(
                onPressed: _hostBusy ? null : _copyHostShare,
                style: OutlinedButton.styleFrom(
                  visualDensity:
                      compact ? VisualDensity.compact : VisualDensity.standard,
                ),
                child: const Icon(Icons.copy, size: 18),
              ),
            ],
          ),
          SizedBox(height: compact ? 4 : 8),
          TextButton(
            onPressed: _hostBusy ? null : _revokeHostAssist,
            child: Text(
              l10n.dtuRemoteAssistRevoke,
              style: TextStyle(fontSize: compact ? 11 : 14),
            ),
          ),
          SizedBox(height: compact ? 4 : 8),
          Text(
            l10n.dtuRemoteAssistShareHint,
            style: TextStyle(color: textSecondary, fontSize: compact ? 10 : 12),
          ),
        ],
      ),
    );
  }

  Widget _buildMavlinkHostTab(
    BuildContext context,
    AppLocalizations l10n,
    ColorScheme? glass, {
    required bool compact,
    required Color fillColor,
    required Color textSecondary,
    required double pad,
    required ColorScheme scheme,
  }) {
    return SingleChildScrollView(
      padding: EdgeInsets.all(pad),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ValueListenableBuilder<MavlinkRemoteAssistStatus?>(
            valueListenable: _connectionService.mavlinkRemoteHostStatusNotifier,
            builder: (context, status, _) {
              final assistActive = status?.active == true;
              final guestOnline = status?.remoteConnected == true;
              final streaming = _connectionService.isMavlinkRemoteHostStreaming;
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (!_connectionService.canActAsMavlinkRemoteHost)
                    Text(
                      l10n.remoteAssistConnectFcFirst,
                      style: TextStyle(
                          color: Colors.orange.shade200, fontSize: 11),
                    ),
                  if (_preparingMavlinkSession) ...[
                    SizedBox(height: compact ? 8 : 12),
                    const LinearProgressIndicator(minHeight: 2),
                  ],
                  if (_hostSessionId != null && assistActive) ...[
                    SizedBox(height: compact ? 8 : 12),
                    _buildMavlinkHostShareCard(
                      context,
                      l10n,
                      compact: compact,
                      textSecondary: textSecondary,
                      scheme: scheme,
                      streaming: streaming,
                    ),
                  ],
                  SizedBox(height: compact ? 8 : 12),
                  Text(
                    streaming && guestOnline
                        ? l10n.remoteAssistStreaming
                        : (assistActive
                            ? l10n.remoteAssistWaitingGuest
                            : l10n.dtuRemoteAssistInactive),
                    style: TextStyle(
                      color: (streaming && guestOnline) || assistActive
                          ? AgcStatus.success
                          : textSecondary,
                      fontSize: compact ? 11 : 13,
                    ),
                  ),
                  if (guestOnline && !streaming) ...[
                    SizedBox(height: compact ? 4 : 6),
                    Text(
                      l10n.dtuRemoteAssistRemoteConnected,
                      style:
                          TextStyle(color: Colors.amber.shade200, fontSize: 11),
                    ),
                  ],
                ],
              );
            },
          ),
          SizedBox(height: compact ? 8 : 12),
          DropdownButtonFormField<String>(
            value: _hostPolicy,
            decoration: InputDecoration(
              labelText: l10n.dtuRemoteAssistVerifyPolicy,
              filled: true,
              fillColor: fillColor,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(AgcRadius.sm),
                borderSide: BorderSide.none,
              ),
            ),
            dropdownColor: glass?.surface ?? scheme.surface,
            items: [
              DropdownMenuItem(
                value: 'once',
                child: Text(l10n.dtuRemoteAssistPolicyOnce),
              ),
              DropdownMenuItem(
                value: 'today',
                child: Text(l10n.dtuRemoteAssistPolicyToday),
              ),
              DropdownMenuItem(
                value: 'permanent',
                child: Text(l10n.dtuRemoteAssistPolicyPermanent),
              ),
            ],
            onChanged: (v) {
              if (v != null) setState(() => _hostPolicy = v);
            },
          ),
          SizedBox(height: compact ? 8 : 12),
          RepaintBoundary(
            child: TextField(
              controller: _hostVerifyController,
              focusNode: _hostVerifyFocus,
              decoration: InputDecoration(
                labelText: l10n.dtuRemoteAssistVerifyCode,
                filled: true,
                fillColor: fillColor,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(AgcRadius.sm),
                  borderSide: BorderSide.none,
                ),
                suffixIcon: IconButton(
                  icon: const Icon(Icons.autorenew),
                  onPressed: () {
                    _hostVerifyController.text = _generateVerifyCode();
                  },
                ),
              ),
              keyboardType: TextInputType.number,
              maxLength: 4,
              buildCounter: (
                _, {
                required currentLength,
                required isFocused,
                maxLength,
              }) =>
                  null,
            ),
          ),
          SizedBox(height: compact ? 10 : 16),
          Row(
            children: [
              Expanded(
                child: ElevatedButton(
                  onPressed: (_hostBusy ||
                          !_connectionService.canActAsMavlinkRemoteHost)
                      ? null
                      : _enableHostAssist,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF2196F3),
                  ),
                  child: Text(l10n.dtuRemoteAssistEnable),
                ),
              ),
              const SizedBox(width: 8),
              OutlinedButton(
                onPressed: _hostBusy ? null : _copyHostShare,
                child: const Icon(Icons.copy, size: 18),
              ),
            ],
          ),
          TextButton(
            onPressed: _hostBusy ? null : _revokeHostAssist,
            child: Text(l10n.dtuRemoteAssistRevoke),
          ),
        ],
      ),
    );
  }

  Widget _buildMavlinkHostShareCard(
    BuildContext context,
    AppLocalizations l10n, {
    required bool compact,
    required Color textSecondary,
    required ColorScheme scheme,
    bool streaming = false,
  }) {
    final sessionId = _hostSessionId!;
    final verifyCode = _hostVerifyController.text.trim();
    return Container(
      padding: EdgeInsets.all(compact ? 10 : 12),
      decoration: BoxDecoration(
        color: streaming
            ? AgcStatus.success.withValues(alpha: 0.12)
            : scheme.primaryContainer.withValues(alpha: 0.35),
        borderRadius: BorderRadius.circular(AgcRadius.sm),
        border: Border.all(
          color: streaming
              ? AgcStatus.success.withValues(alpha: 0.5)
              : scheme.outline.withValues(alpha: 0.35),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            l10n.remoteAssistShareSessionHint,
            style: TextStyle(
              color: streaming ? AgcStatus.success : scheme.onSurface,
              fontSize: compact ? 11 : 13,
              fontWeight: FontWeight.w600,
            ),
          ),
          SizedBox(height: compact ? 8 : 10),
          _buildShareInfoRow(
            label: l10n.remoteAssistSessionIdLabel,
            value: sessionId,
            compact: compact,
            textSecondary: textSecondary,
            onCopy: () async {
              await Clipboard.setData(ClipboardData(text: sessionId));
              _snack(l10n.remoteAssistSessionIdCopied);
            },
          ),
          SizedBox(height: compact ? 6 : 8),
          _buildShareInfoRow(
            label: l10n.dtuRemoteAssistVerifyCode,
            value: verifyCode.isNotEmpty ? verifyCode : '—',
            compact: compact,
            textSecondary: textSecondary,
            onCopy: verifyCode.isEmpty
                ? null
                : () async {
                    await Clipboard.setData(ClipboardData(text: verifyCode));
                    _snack(l10n.dtuRemoteAssistShareHint);
                  },
          ),
        ],
      ),
    );
  }

  Widget _buildShareInfoRow({
    required String label,
    required String value,
    required bool compact,
    required Color textSecondary,
    VoidCallback? onCopy,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: TextStyle(
                  color: textSecondary,
                  fontSize: compact ? 10 : 11,
                ),
              ),
              const SizedBox(height: 2),
              SelectableText(
                value,
                style: TextStyle(
                  fontSize: compact ? 11 : 13,
                  fontWeight: FontWeight.w500,
                  fontFamily: 'monospace',
                ),
              ),
            ],
          ),
        ),
        if (onCopy != null)
          IconButton(
            tooltip: label,
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.copy, size: 18),
            onPressed: onCopy,
          ),
      ],
    );
  }

  Widget _ensureGuestTabShell(
    AppLocalizations l10n,
    bool compact,
    ColorScheme? glass,
  ) {
    return _guestTabShell ??= _RemoteAssistGuestTabShell(
      key: const PageStorageKey<String>('remote_assist_guest_tab'),
      sessionController: _remoteSessionController,
      imeiController: _remoteImeiController,
      verifyController: _remoteVerifyController,
      primaryFocus: _remotePrimaryFocus,
      verifyFocus: _remoteVerifyFocus,
      assistModeListenable: _assistModeNotifier,
      remoteBusyListenable: _remoteBusyNotifier,
      remoteGuestConnectedListenable: _remoteGuestConnectedNotifier,
      connectionService: _connectionService,
      onConnect: _connectRemote,
      onDisconnect: _disconnectRemote,
      compact: compact,
      glass: glass,
      sessionLabel: l10n.remoteAssistSessionIdLabel,
      imeiLabel: l10n.dtuCloudSelectImei,
      verifyLabel: l10n.dtuRemoteAssistVerifyCode,
      inProgressLabel: l10n.dtuRemoteAssistInProgress,
      disconnectLabel: l10n.dtuRemoteAssistDisconnectRemote,
      connectLabel: l10n.dtuRemoteAssistConnectRemote,
      connectingLabel: l10n.connecting,
    );
  }

  Widget _buildRemoteTab(
    BuildContext context,
    AppLocalizations l10n,
    ColorScheme? glass,
    AuthProvider auth, {
    bool compact = false,
  }) {
    final scheme = Theme.of(context).colorScheme;
    final textSecondary = glass?.onSurfaceVariant ?? scheme.onSurfaceVariant;
    final pad = compact ? 8.0 : 16.0;

    if (!auth.isLoggedIn) {
      return Center(
        child: Padding(
          padding: EdgeInsets.all(pad),
          child: Text(
            l10n.dtuCloudLoginRequired,
            style: TextStyle(color: textSecondary, fontSize: compact ? 11 : 14),
            textAlign: TextAlign.center,
          ),
        ),
      );
    }

    return _ensureGuestTabShell(l10n, compact, glass);
  }
}

/// 协助方 Tab：输入区与父级 rebuild 隔离，避免验证码输入卡顿。
class _RemoteAssistGuestTabShell extends StatefulWidget {
  const _RemoteAssistGuestTabShell({
    super.key,
    required this.sessionController,
    required this.imeiController,
    required this.verifyController,
    required this.primaryFocus,
    required this.verifyFocus,
    required this.assistModeListenable,
    required this.remoteBusyListenable,
    required this.remoteGuestConnectedListenable,
    required this.connectionService,
    required this.onConnect,
    required this.onDisconnect,
    required this.compact,
    required this.glass,
    required this.sessionLabel,
    required this.imeiLabel,
    required this.verifyLabel,
    required this.inProgressLabel,
    required this.disconnectLabel,
    required this.connectLabel,
    required this.connectingLabel,
  });

  final TextEditingController sessionController;
  final TextEditingController imeiController;
  final TextEditingController verifyController;
  final FocusNode primaryFocus;
  final FocusNode verifyFocus;
  final ValueListenable<RemoteAssistMode> assistModeListenable;
  final ValueListenable<bool> remoteBusyListenable;
  final ValueListenable<bool> remoteGuestConnectedListenable;
  final ConnectionService connectionService;
  final Future<void> Function() onConnect;
  final Future<void> Function() onDisconnect;
  final bool compact;
  final ColorScheme? glass;
  final String sessionLabel;
  final String imeiLabel;
  final String verifyLabel;
  final String inProgressLabel;
  final String disconnectLabel;
  final String connectLabel;
  final String connectingLabel;

  @override
  State<_RemoteAssistGuestTabShell> createState() =>
      _RemoteAssistGuestTabShellState();
}

class _RemoteAssistGuestTabShellState extends State<_RemoteAssistGuestTabShell>
    with AutomaticKeepAliveClientMixin {
  static final _digitOnly = FilteringTextInputFormatter.digitsOnly;

  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final scheme = Theme.of(context).colorScheme;
    final fillColor =
        widget.glass?.surfaceContainerHighest ?? scheme.surfaceContainerHighest;
    final textSecondary =
        widget.glass?.onSurfaceVariant ?? scheme.onSurfaceVariant;
    final pad = widget.compact ? 8.0 : 16.0;
    final fontSize = widget.compact ? 12.0 : 14.0;

    return SingleChildScrollView(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: EdgeInsets.all(pad),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ListenableBuilder(
            listenable: widget.remoteGuestConnectedListenable,
            builder: (context, _) {
              if (!widget.remoteGuestConnectedListenable.value) {
                return const SizedBox.shrink();
              }
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    widget.inProgressLabel,
                    style: TextStyle(
                      color: AgcStatus.success,
                      fontSize: widget.compact ? 11 : 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  SizedBox(height: widget.compact ? 8 : 12),
                  ListenableBuilder(
                    listenable: widget.remoteBusyListenable,
                    builder: (context, _) {
                      return OutlinedButton.icon(
                        onPressed: widget.remoteBusyListenable.value
                            ? null
                            : widget.onDisconnect,
                        icon: const Icon(Icons.link_off, size: 18),
                        label: Text(widget.disconnectLabel),
                      );
                    },
                  ),
                  if (Platform.isWindows &&
                      (widget.connectionService.isDtuCloudAssistActive ||
                          widget.connectionService
                              .isMavlinkRemoteGuestActive)) ...[
                    SizedBox(height: widget.compact ? 10 : 14),
                    const DtuSerialBridgePanel(),
                  ],
                  SizedBox(height: widget.compact ? 10 : 16),
                  Divider(color: textSecondary.withValues(alpha: 0.3)),
                  SizedBox(height: widget.compact ? 6 : 10),
                ],
              );
            },
          ),
          ListenableBuilder(
            listenable: widget.assistModeListenable,
            builder: (context, _) {
              final useSession =
                  widget.assistModeListenable.value == RemoteAssistMode.mavlink;
              final primaryController =
                  useSession ? widget.sessionController : widget.imeiController;
              final primaryMaxLen = useSession
                  ? DtuCloudApiService.mavlinkRemoteSessionIdLength
                  : 15;
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextField(
                    controller: primaryController,
                    focusNode: widget.primaryFocus,
                    decoration: InputDecoration(
                      labelText:
                          useSession ? widget.sessionLabel : widget.imeiLabel,
                      filled: true,
                      fillColor: fillColor,
                      isDense: true,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(AgcRadius.sm),
                        borderSide: BorderSide.none,
                      ),
                    ),
                    keyboardType: TextInputType.number,
                    inputFormatters: [
                      _digitOnly,
                      LengthLimitingTextInputFormatter(primaryMaxLen),
                    ],
                    style: TextStyle(fontSize: fontSize),
                  ),
                  SizedBox(height: widget.compact ? 6 : 8),
                  TextField(
                    controller: widget.verifyController,
                    focusNode: widget.verifyFocus,
                    decoration: InputDecoration(
                      labelText: widget.verifyLabel,
                      filled: true,
                      fillColor: fillColor,
                      isDense: true,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(AgcRadius.sm),
                        borderSide: BorderSide.none,
                      ),
                    ),
                    keyboardType: TextInputType.number,
                    textInputAction: TextInputAction.done,
                    inputFormatters: [
                      _digitOnly,
                      LengthLimitingTextInputFormatter(4),
                    ],
                    style: TextStyle(fontSize: fontSize),
                  ),
                ],
              );
            },
          ),
          SizedBox(height: widget.compact ? 10 : 16),
          ListenableBuilder(
            listenable: Listenable.merge([
              widget.remoteBusyListenable,
              widget.remoteGuestConnectedListenable,
            ]),
            builder: (context, _) {
              final remoteBusy = widget.remoteBusyListenable.value;
              final connected = widget.remoteGuestConnectedListenable.value;
              return ElevatedButton(
                onPressed: (remoteBusy || connected) ? null : widget.onConnect,
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF2196F3),
                  visualDensity: widget.compact
                      ? VisualDensity.compact
                      : VisualDensity.standard,
                ),
                child: remoteBusy
                    ? Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          SizedBox(
                            width: fontSize + 2,
                            height: fontSize + 2,
                            child: const CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          ),
                          SizedBox(width: widget.compact ? 6 : 8),
                          Text(
                            widget.connectingLabel,
                            style: TextStyle(fontSize: fontSize),
                          ),
                        ],
                      )
                    : Text(
                        widget.connectLabel,
                        style: TextStyle(fontSize: fontSize),
                      ),
              );
            },
          ),
        ],
      ),
    );
  }
}
