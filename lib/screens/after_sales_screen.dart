import 'dart:async';
import 'dart:io';
import 'package:device_info_plus/device_info_plus.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:image_picker_android/image_picker_android.dart';
import 'package:image_picker_platform_interface/image_picker_platform_interface.dart';
import 'package:provider/provider.dart';
import 'package:agc_flutter/l10n/app_localizations.dart';
import '../services/api_service.dart';
import '../services/crash_log_service.dart';
import '../services/image_cache_service.dart';
import '../providers/auth_provider.dart';
import '../utils/mobile_orientation_helper.dart';
import '../theme/agc_tokens.dart';
import '../widgets/agc/agc.dart';
import '../widgets/cached_network_image.dart';
import '../widgets/forum/forum_login_gate.dart';
import '../utils/app_text.dart';

/// 售后寄回公司地址（Copy用）
String _kAfterSalesReturnAddress = AppText.ui('请填写售后寄回地址与联系电话');

/// 售后主界面：提交售后 + 我的售后
class AfterSalesScreen extends StatefulWidget {
  final VoidCallback? onBack;
  final bool fullWidth;

  /// Hub 全屏：隐藏内嵌返回按钮（外层壳提供）。
  final bool standalone;

  const AfterSalesScreen({
    super.key,
    this.onBack,
    this.fullWidth = false,
    this.standalone = false,
  });

  @override
  State<AfterSalesScreen> createState() => _AfterSalesScreenState();
}

class _AfterSalesScreenState extends State<AfterSalesScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  final ApiService _api = ApiService();

  // 提交表单
  final _orderNoController = TextEditingController();
  final _productTypeController = TextEditingController();
  final _returnTrackingNoController = TextEditingController();
  final _contactNameController = TextEditingController();
  final _contactPhoneController = TextEditingController();
  final _shippingAddressController = TextEditingController();
  final _damageDescriptionController = TextEditingController();
  final _userShippedAtController = TextEditingController();
  File? _photoProductPhysical;
  File? _photoOrderScreenshot;
  List<File> _photoExtras = [];
  bool _isSubmitting = false;

  // 我的售后列表与详情
  Map<String, dynamic>? _queryResult;
  bool _isConfirming = false;
  String? _queryError;
  List<Map<String, dynamic>> _myList = [];
  bool _myListLoaded = false;
  bool _myListLoading = false;
  bool _myListRequested = false;
  bool _lockedPortrait = false;

  String _t({required String zh, required String en}) =>
      AppText.pick(context, zh: zh, en: en);

  static String _formatShippedDate(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  Future<void> _pickShippedDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: now,
      firstDate: DateTime(now.year - 2),
      lastDate: DateTime(now.year + 1),
    );
    if (picked == null || !mounted) return;
    setState(() => _userShippedAtController.text = _formatShippedDate(picked));
  }

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _tabController.addListener(_onTabChanged);
    // Android 在相册打开期间可能被系统回收，回来后 picker 结果只能靠 retrieveLostData 取回。
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(_recoverLostPickedImages());
    });
  }

  void _onTabChanged() {
    if (_tabController.index == 1 && !_myListRequested) {
      unawaited(_loadMyList());
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_lockedPortrait && MobileOrientationHelper.isMobilePhone(context)) {
      _lockedPortrait = true;
      MobileOrientationHelper.lockPortraitOnMobilePhone(context);
    }
  }

  Future<void> _relockPortraitIfNeeded() async {
    if (!_lockedPortrait || !mounted) return;
    await MobileOrientationHelper.lockPortraitOnMobilePhone(context);
  }

  @override
  void dispose() {
    if (_lockedPortrait) {
      MobileOrientationHelper.restoreAppLandscape();
    }
    _tabController.removeListener(_onTabChanged);
    _tabController.dispose();
    _orderNoController.dispose();
    _productTypeController.dispose();
    _returnTrackingNoController.dispose();
    _contactNameController.dispose();
    _contactPhoneController.dispose();
    _shippingAddressController.dispose();
    _damageDescriptionController.dispose();
    _userShippedAtController.dispose();
    super.dispose();
  }

  // ===== 相册选图 =====
  // 2026-11-26 用户反馈「售后图片无法提交」：系统相册返回后拿不到图片，
  // 而原实现把 null 当作用户取消直接 return、异常也没有 catch，
  // 界面完全没有提示，用户只会看到「请上传产品实物图与订单截图」的校验。
  // 这里统一收口：失败可见 + 记录 crash.log + Android 13+ 走系统 Photo Picker。

  bool _isPickingPhoto = false;
  bool? _systemPhotoPickerUsable;

  /// Android 端可用的原生实现（用于切换 Photo Picker / 厂商相册）。
  ImagePickerAndroid? get _androidImagePicker {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return null;
    final platform = ImagePickerPlatform.instance;
    return platform is ImagePickerAndroid ? platform : null;
  }

  /// Android 13(API 33)+ 才有系统 Photo Picker；更低版本继续走厂商相册，避免 UI 突变。
  Future<bool> _canUseSystemPhotoPicker() async {
    final cached = _systemPhotoPickerUsable;
    if (cached != null) return cached;
    var usable = false;
    if (_androidImagePicker != null) {
      try {
        final info = await DeviceInfoPlugin().androidInfo;
        usable = info.version.sdkInt >= 33;
      } catch (_) {
        usable = false;
      }
    }
    _systemPhotoPickerUsable = usable;
    return usable;
  }

  void _logPickFailure(String stage, Object error, StackTrace? stack) {
    final detail = error is PlatformException
        ? '${error.code}: ${error.message ?? ''}'
        : error.toString();
    CrashLogService.instance.recordError(
      error,
      stack,
      type: 'after_sales_pick:$stage',
    );
    CrashLogService.instance.recordEvent('after_sales_pick', '$stage -> $detail');
    if (kDebugMode) debugPrint('❌ [售后选图] $stage -> $detail');
  }

  Future<List<XFile>> _runImagePicker({
    required bool multiple,
    required int limit,
  }) async {
    final picker = ImagePicker();
    if (multiple) {
      return picker
          .pickMultiImage(imageQuality: 85, limit: limit)
          .timeout(const Duration(minutes: 3));
    }
    final picked = await picker
        .pickImage(source: ImageSource.gallery, imageQuality: 85)
        .timeout(const Duration(minutes: 3));
    return picked == null ? const <XFile>[] : <XFile>[picked];
  }

  /// 统一的相册入口。`failed=true` 表示真的出错（已提示用户），否则就是用户取消。
  Future<({List<XFile> files, bool failed})> _pickFromGallery({
    required bool multiple,
    int limit = 8,
    required String stage,
  }) async {
    if (_isPickingPhoto) return (files: const <XFile>[], failed: false);
    _isPickingPhoto = true;
    final android = _androidImagePicker;
    final preferSystemPicker = await _canUseSystemPhotoPicker();
    try {
      if (android != null) {
        android.useAndroidPhotoPicker = preferSystemPicker;
      }
      final files = await _runImagePicker(multiple: multiple, limit: limit);
      return (files: files, failed: false);
    } on TimeoutException catch (e, st) {
      _logPickFailure(stage, e, st);
      if (mounted) {
        _showSnack(_t(
          zh: '相册长时间没有返回，请重试',
          en: 'The gallery did not return. Please try again.',
        ));
      }
      return (files: const <XFile>[], failed: true);
    } on PlatformException catch (e, st) {
      _logPickFailure(stage, e, st);
      // 系统 Photo Picker 失败时，回退到厂商相册再试一次（部分 ROM 未实现 PickVisualMedia）。
      if (android != null && preferSystemPicker) {
        try {
          android.useAndroidPhotoPicker = false;
          final files = await _runImagePicker(multiple: multiple, limit: limit);
          if (files.isNotEmpty) return (files: files, failed: false);
        } catch (e2, st2) {
          _logPickFailure('$stage-fallback', e2, st2);
        }
      }
      if (mounted) {
        _showSnack(_t(
          zh: '打开相册失败（${e.code}），请重试',
          en: 'Failed to open the gallery (${e.code}). Please try again.',
        ));
      }
      return (files: const <XFile>[], failed: true);
    } catch (e, st) {
      _logPickFailure(stage, e, st);
      if (mounted) {
        _showSnack(_t(
          zh: '打开相册失败，请重试',
          en: 'Failed to open the gallery. Please try again.',
        ));
      }
      return (files: const <XFile>[], failed: true);
    } finally {
      if (android != null) {
        android.useAndroidPhotoPicker = preferSystemPicker;
      }
      _isPickingPhoto = false;
    }
  }

  Future<bool> _isUsablePhotoFile(File file) async {
    try {
      return await file.exists() && await file.length() > 0;
    } catch (_) {
      return false;
    }
  }

  Future<void> _relockPortraitQuietly() async {
    try {
      await _relockPortraitIfNeeded();
    } catch (_) {
      // 方向锁定失败不影响选图结果
    }
  }

  Future<void> _pickSingleImage(void Function(File) onPicked,
      {String stage = 'single'}) async {
    final result = await _pickFromGallery(multiple: false, stage: stage);
    await _relockPortraitQuietly();
    if (!mounted) return;
    if (result.files.isEmpty) {
      if (!result.failed) {
        _showSnack(_t(zh: '未选择图片', en: 'No image selected'));
      }
      return;
    }
    final file = File(result.files.first.path);
    if (!await _isUsablePhotoFile(file)) {
      _logPickFailure(
        '$stage-unreadable',
        StateError('picked file unreadable: ${file.path}'),
        null,
      );
      if (!mounted) return;
      _showSnack(_t(
        zh: '图片读取失败，请重新选择',
        en: 'Could not read the image. Please pick another one.',
      ));
      return;
    }
    if (!mounted) return;
    setState(() => onPicked(file));
  }

  Future<void> _pickExtraPhotos() async {
    final result =
        await _pickFromGallery(multiple: true, limit: 8, stage: 'multi');
    await _relockPortraitQuietly();
    if (!mounted) return;
    final files = result.files;
    if (files.isEmpty) {
      if (!result.failed) {
        _showSnack(_t(zh: '未选择图片', en: 'No image selected'));
      }
      return;
    }
    final usable = <File>[];
    for (final x in files) {
      final f = File(x.path);
      if (await _isUsablePhotoFile(f)) usable.add(f);
    }
    if (usable.isEmpty) {
      _logPickFailure(
        'multi-unreadable',
        StateError('picked ${files.length} files but none readable'),
        null,
      );
      if (!mounted) return;
      _showSnack(_t(
        zh: '图片读取失败，请重新选择',
        en: 'Could not read the images. Please pick again.',
      ));
      return;
    }
    if (!mounted) return;
    setState(() {
      for (final f in usable) {
        if (_photoExtras.length < 8) _photoExtras.add(f);
      }
    });
    final skipped = files.length - usable.length;
    if (skipped > 0) {
      _showSnack(_t(
        zh: '有 $skipped 张图片读取失败，已跳过',
        en: '$skipped image(s) could not be read and were skipped',
      ));
    }
  }

  /// Android 在相册期间被回收时，结果会在下次启动通过 retrieveLostData 取回。
  Future<void> _recoverLostPickedImages() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    try {
      final lost = await ImagePicker().retrieveLostData();
      final picked = <XFile>[
        ...?lost.files,
        if (lost.file != null) lost.file!,
      ];
      if (picked.isEmpty) return;
      final usable = <File>[];
      for (final x in picked) {
        final f = File(x.path);
        if (await _isUsablePhotoFile(f)) usable.add(f);
      }
      if (usable.isEmpty || !mounted) return;
      setState(() {
        for (final f in usable) {
          if (_photoProductPhysical == null) {
            _photoProductPhysical = f;
          } else if (_photoOrderScreenshot == null) {
            _photoOrderScreenshot = f;
          } else if (_photoExtras.length < 8) {
            _photoExtras.add(f);
          }
        }
      });
      _showSnack(_t(
        zh: '已恢复上次选择的图片',
        en: 'Restored the images you picked last time',
      ));
    } catch (e, st) {
      _logPickFailure('retrieve-lost', e, st);
    }
  }

  void _removeExtraPhoto(int index) {
    setState(() => _photoExtras.removeAt(index));
  }

  Widget _buildSinglePhotoSlot(
    ColorScheme glass,
    String selectLabel,
    File? file,
    void Function(File) onPicked,
    VoidCallback onClear, {
    String stage = 'single',
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (file != null)
          Stack(
            clipBehavior: Clip.none,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(AgcRadius.sm),
                child:
                    Image.file(file, width: 72, height: 72, fit: BoxFit.cover),
              ),
              Positioned(
                top: 0,
                right: 0,
                child: GestureDetector(
                  onTap: onClear,
                  child: Container(
                    color: Colors.black54,
                    padding: const EdgeInsets.all(4),
                    child:
                        const Icon(Icons.close, size: 16, color: Colors.white),
                  ),
                ),
              ),
            ],
          ),
        if (file != null) const SizedBox(width: 8),
        OutlinedButton.icon(
          onPressed:
              _isSubmitting ? null : () => _pickSingleImage(onPicked, stage: stage),
          icon: const Icon(Icons.add_photo_alternate, size: 20),
          label: Text(selectLabel),
        ),
      ],
    );
  }

  Future<void> _submit() async {
    if (!context.read<AuthProvider>().isLoggedIn) {
      forumRequireLogin(
        context,
        message: _t(
          zh: AppText.ui('请先登录 AGC 账号后再提交售后'),
          en: 'Sign in to AGC before submitting after-sales',
        ),
        onLoggedIn: () => unawaited(_submit()),
      );
      return;
    }
    final orderNo = _orderNoController.text.trim();
    final returnTrackingNo = _returnTrackingNoController.text.trim();
    if (orderNo.isEmpty) {
      _showSnack(AppLocalizations.of(context)!.afterSalesOrderNoRequired);
      return;
    }
    final productType = _productTypeController.text.trim();
    if (productType.isEmpty) {
      _showSnack(AppLocalizations.of(context)!.afterSalesProductTypeRequired);
      return;
    }
    if (returnTrackingNo.isEmpty) {
      _showSnack(
          AppLocalizations.of(context)!.afterSalesReturnTrackingRequired);
      return;
    }
    final contactName = _contactNameController.text.trim();
    final contactPhone = _contactPhoneController.text.trim();
    final shippingAddress = _shippingAddressController.text.trim();
    final damageDescription = _damageDescriptionController.text.trim();
    if (contactName.isEmpty) {
      _showSnack(AppLocalizations.of(context)!.afterSalesContactNameHint);
      return;
    }
    if (contactPhone.isEmpty) {
      _showSnack(AppLocalizations.of(context)!.afterSalesContactPhoneHint);
      return;
    }
    if (shippingAddress.isEmpty) {
      _showSnack(AppLocalizations.of(context)!.afterSalesShippingAddressHint);
      return;
    }
    if (damageDescription.isEmpty) {
      _showSnack(AppLocalizations.of(context)!.afterSalesDamageDescriptionHint);
      return;
    }
    if (_photoProductPhysical == null || _photoOrderScreenshot == null) {
      _showSnack(AppLocalizations.of(context)!.afterSalesPhotosRequired);
      return;
    }
    final productPhotos = [
      _photoProductPhysical!,
      _photoOrderScreenshot!,
      ..._photoExtras
    ];
    // 选图与提交之间缓存文件可能被系统清理：先确认文件可读、大小不超服务端限制，
    // 否则服务端只会回一个笼统的「上传失败」，用户无从处理。
    for (var i = 0; i < productPhotos.length; i++) {
      final f = productPhotos[i];
      final exists = await f.exists();
      final length = exists ? await f.length() : 0;
      if (!exists || length == 0) {
        if (!mounted) return;
        _showSnack(_t(
          zh: '第 ${i + 1} 张图片已失效，请重新选择',
          en: 'Image ${i + 1} is no longer available. Please pick it again.',
        ));
        return;
      }
      if (length > 5 * 1024 * 1024) {
        if (!mounted) return;
        _showSnack(_t(
          zh: '第 ${i + 1} 张图片 ${(length / 1048576).toStringAsFixed(1)}MB，超过 5MB，请换一张',
          en:
              'Image ${i + 1} is ${(length / 1048576).toStringAsFixed(1)}MB, over the 5MB limit.',
        ));
        return;
      }
    }
    setState(() => _isSubmitting = true);
    try {
      final res = await _api.submitAfterSales(
        orderNo: orderNo,
        productType: productType,
        returnTrackingNo: returnTrackingNo,
        productPhotos: productPhotos,
        contactName: contactName,
        contactPhone: contactPhone,
        shippingAddress: shippingAddress,
        damageDescription: damageDescription,
        userShippedAt: _userShippedAtController.text.trim(),
      );
      if (!mounted) return;
      _showSnack(AppLocalizations.of(context)!.afterSalesSubmitSuccess);
      _orderNoController.clear();
      _productTypeController.clear();
      _returnTrackingNoController.clear();
      _contactNameController.clear();
      _contactPhoneController.clear();
      _shippingAddressController.clear();
      _damageDescriptionController.clear();
      _userShippedAtController.clear();
      setState(() {
        _photoProductPhysical = null;
        _photoOrderScreenshot = null;
        _photoExtras = [];
      });
      final id = res['id'];
      if (id != null && mounted) {
        final detail = await _api.getAfterSalesById(
            id is int ? id : int.tryParse(id.toString()) ?? 0);
        if (!mounted) return;
        setState(() {
          _queryResult = detail;
          _queryError = null;
        });
        _tabController.animateTo(1);
        _loadMyList();
      }
    } catch (e) {
      if (!mounted) return;
      String msg = AppLocalizations.of(context)!.afterSalesSubmitFailed;
      if (e is DioException && e.response?.data is Map) {
        final data = e.response!.data! as Map<String, dynamic>;
        final serverMsg = data['message'] as String?;
        if (serverMsg != null && serverMsg.isNotEmpty) {
          msg = serverMsg;
        } else {
          msg = '$msg: ${e.message ?? e.type.name}';
        }
      } else {
        msg = '$msg: ${e.toString()}';
      }
      _showSnack(msg);
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  Future<void> _loadMyList() async {
    if (_myListLoading) return;
    _myListRequested = true;
    if (!context.read<AuthProvider>().isLoggedIn) {
      setState(() {
        _myList = [];
        _myListLoaded = true;
        _myListLoading = false;
      });
      return;
    }
    setState(() {
      _myListLoaded = false;
      _myListLoading = true;
    });
    try {
      final data = await _api.getMyAfterSales();
      if (!mounted) return;
      final list = data['list'] as List<dynamic>? ?? [];
      setState(() {
        _myList = list.map((e) => Map<String, dynamic>.from(e as Map)).toList();
        _myListLoaded = true;
        _myListLoading = false;
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _myListLoaded = true;
          _myListLoading = false;
        });
      }
    }
  }

  Future<void> _queryById(int id) async {
    setState(() {
      _queryError = null;
      _queryResult = null;
    });
    try {
      // 获取之前的售后数据，用于比较图片是否有变化
      final previousData = _queryResult;
      final previousProductPhotos =
          (previousData?['product_photos'] as List<dynamic>?)?.cast<String>() ??
              [];
      final previousRepairPhotos =
          (previousData?['repair_photos'] as List<dynamic>?)?.cast<String>() ??
              [];

      final data = await _api.getAfterSalesById(id);

      // 检查图片是否有变化，如果有变化则清除缓存
      final currentProductPhotos =
          (data['product_photos'] as List<dynamic>?)?.cast<String>() ?? [];
      final currentRepairPhotos =
          (data['repair_photos'] as List<dynamic>?)?.cast<String>() ?? [];

      // 比较图片列表长度和内容
      final productPhotosChanged = previousProductPhotos.length !=
              currentProductPhotos.length ||
          !previousProductPhotos.every((p) => currentProductPhotos.contains(p));
      final repairPhotosChanged = previousRepairPhotos.length !=
              currentRepairPhotos.length ||
          !previousRepairPhotos.every((p) => currentRepairPhotos.contains(p));

      // 如果图片有变化，清除旧缓存
      if (productPhotosChanged || repairPhotosChanged) {
        final cacheService = ImageCacheService();
        for (final p in previousProductPhotos) {
          await cacheService.removeCache(ApiService.afterSalesPhotoUrl(p));
        }
        for (final p in previousRepairPhotos) {
          await cacheService.removeCache(ApiService.afterSalesPhotoUrl(p));
        }
      }

      if (!mounted) return;
      setState(() {
        _queryResult = data;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _queryError = e.toString();
      });
    }
  }

  void _showSnack(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(msg), duration: const Duration(seconds: 3)),
    );
  }

  Future<void> _confirmComplete(int id) async {
    setState(() => _isConfirming = true);
    try {
      await _api.confirmAfterSalesComplete(id);
      if (!mounted) return;
      _showSnack(AppLocalizations.of(context)!.afterSalesStatusCompleted);
      await _queryById(id);
      _loadMyList();
    } catch (e) {
      if (!mounted) return;
      _showSnack('${AppLocalizations.of(context)!.afterSalesSubmitFailed}: $e');
    } finally {
      if (mounted) setState(() => _isConfirming = false);
    }
  }

  static String _statusText(String status, BuildContext context) {
    final l = AppLocalizations.of(context)!;
    switch (status) {
      case 'submitted':
        return l.afterSalesStatusSubmitted;
      case 'returning_to_service':
        return l.afterSalesStatusReturningToService;
      case 'received':
        return _statusReceivedText(context);
      case 'inspecting':
        return l.afterSalesStatusInspecting;
      case 'returning_to_customer':
        return l.afterSalesStatusReturningToCustomer;
      case 'completed':
        return l.afterSalesStatusCompleted;
      case 'closed':
        return AppText.pick(context, zh: '已关闭', en: 'Closed');
      default:
        return status;
    }
  }

  static String _statusReceivedText(BuildContext context) {
    final isZh = Localizations.localeOf(context)
        .languageCode
        .toLowerCase()
        .startsWith('zh');
    return isZh ? '已收货' : 'Received';
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme glass = Theme.of(context).colorScheme;
    final localizations = AppLocalizations.of(context)!;
    final loggedIn = context.watch<AuthProvider>().isLoggedIn;

    final width =
        widget.fullWidth || widget.standalone ? double.infinity : 360.0;
    return SizedBox(
      width: width,
      child: AgcFlatPanel(
        radius: AgcRadius.md,
        // 整页模式下不要实色面板：浅色下那是一整块白
        fill: !(widget.fullWidth || widget.standalone),
        child: Column(
          children: [
            Row(
              children: [
                if (widget.onBack != null && !widget.standalone)
                  IconButton(
                    icon: Icon(Icons.arrow_back, color: glass.onSurface),
                    onPressed: widget.onBack,
                    tooltip:
                        MaterialLocalizations.of(context).backButtonTooltip,
                  ),
                Expanded(
                  child: TabBar(
                    controller: _tabController,
                    // 选中项用品牌色，指示器同色并只覆盖文字宽度（M3 label）
                    labelColor: glass.primary,
                    unselectedLabelColor: glass.onSurfaceVariant,
                    indicatorColor: glass.primary,
                    indicatorSize: TabBarIndicatorSize.label,
                    tabs: [
                      Tab(text: localizations.afterSalesSubmit),
                      Tab(text: localizations.afterSalesMyList),
                    ],
                  ),
                ),
              ],
            ),
            Expanded(
              child: AnimatedBuilder(
                animation: _tabController,
                builder: (context, _) {
                  return IndexedStack(
                    index: _tabController.index,
                    children: [
                      _buildSubmitTab(glass, localizations, loggedIn),
                      if (_tabController.index == 1 || _myListRequested)
                        _buildMyListTab(glass, localizations, loggedIn)
                      else
                        const SizedBox.shrink(),
                    ],
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _copyReturnAddress() {
    Clipboard.setData(ClipboardData(text: _kAfterSalesReturnAddress));
    _showSnack(_t(zh: '已复制寄回地址', en: 'Return address copied'));
  }

  Widget _buildSubmitTab(
    ColorScheme glass,
    AppLocalizations localizations,
    bool loggedIn,
  ) {
    if (!loggedIn) {
      return ForumLoginGate(
        message: _t(
          zh: AppText.ui('请先登录 AGC 账号后再提交售后'),
          en: 'Sign in to AGC before submitting after-sales',
        ),
      );
    }
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // 寄回公司地址，Copy
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: glass.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(AgcRadius.sm),
              border: Border.all(
                  color: glass.onSurfaceVariant.withValues(alpha: 0.3)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.location_on_outlined,
                        size: 18, color: glass.onSurface),
                    const SizedBox(width: 6),
                    Text(
                      _t(zh: '寄回公司地址', en: 'Return company address'),
                      style: TextStyle(
                        color: glass.onSurface,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  _kAfterSalesReturnAddress,
                  style: TextStyle(color: glass.onSurfaceVariant, fontSize: 13),
                ),
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerRight,
                  child: FilledButton.tonalIcon(
                    onPressed: _copyReturnAddress,
                    icon: const Icon(Icons.copy, size: 18),
                    label: Text(_t(zh: '复制', en: 'Copy')),
                    style: FilledButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 6),
                      minimumSize: Size.zero,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Text(
            localizations.afterSalesOrderNo,
            style: TextStyle(color: glass.onSurfaceVariant, fontSize: AgcType.bodySmall),
          ),
          const SizedBox(height: 4),
          TextField(
            controller: _orderNoController,
            decoration: InputDecoration(
              hintText: localizations.afterSalesOrderNoHint,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(AgcRadius.sm),
              ),
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 12,
                vertical: 10,
              ),
            ),
            style: TextStyle(color: glass.onSurface),
          ),
          const SizedBox(height: 12),
          Text(
            localizations.afterSalesProductType,
            style: TextStyle(color: glass.onSurfaceVariant, fontSize: AgcType.bodySmall),
          ),
          const SizedBox(height: 4),
          TextField(
            controller: _productTypeController,
            decoration: InputDecoration(
              hintText: localizations.afterSalesProductTypeHint,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(AgcRadius.sm),
              ),
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 12,
                vertical: 10,
              ),
            ),
            style: TextStyle(color: glass.onSurface),
          ),
          const SizedBox(height: 12),
          Text(
            localizations.afterSalesReturnTrackingNo,
            style: TextStyle(color: glass.onSurfaceVariant, fontSize: AgcType.bodySmall),
          ),
          const SizedBox(height: 4),
          TextField(
            controller: _returnTrackingNoController,
            decoration: InputDecoration(
              hintText: localizations.afterSalesReturnTrackingHint,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(AgcRadius.sm),
              ),
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 12,
                vertical: 10,
              ),
            ),
            style: TextStyle(color: glass.onSurface),
          ),
          const SizedBox(height: 12),
          Text(
            _t(zh: '寄出日期（选填）', en: 'Ship-out date (optional)'),
            style: TextStyle(color: glass.onSurfaceVariant, fontSize: AgcType.bodySmall),
          ),
          const SizedBox(height: 4),
          TextField(
            controller: _userShippedAtController,
            readOnly: true,
            onTap: _pickShippedDate,
            decoration: InputDecoration(
              hintText: 'YYYY-MM-DD',
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(AgcRadius.sm),
              ),
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 12,
                vertical: 10,
              ),
              suffixIcon: Icon(Icons.calendar_today_outlined,
                  size: 18, color: glass.onSurfaceVariant),
            ),
            style: TextStyle(color: glass.onSurface),
          ),
          const SizedBox(height: 16),
          Text(
            localizations.afterSalesContactInfoSection,
            style: TextStyle(
                color: glass.onSurfaceVariant,
                fontSize: 14,
                fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 8),
          Text(
            localizations.afterSalesContactName,
            style: TextStyle(color: glass.onSurfaceVariant, fontSize: AgcType.bodySmall),
          ),
          const SizedBox(height: 4),
          TextField(
            controller: _contactNameController,
            decoration: InputDecoration(
              hintText: localizations.afterSalesContactNameHint,
              border:
                  OutlineInputBorder(borderRadius: BorderRadius.circular(AgcRadius.sm)),
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            ),
            style: TextStyle(color: glass.onSurface),
          ),
          const SizedBox(height: 12),
          Text(
            localizations.afterSalesContactPhone,
            style: TextStyle(color: glass.onSurfaceVariant, fontSize: AgcType.bodySmall),
          ),
          const SizedBox(height: 4),
          TextField(
            controller: _contactPhoneController,
            keyboardType: TextInputType.phone,
            decoration: InputDecoration(
              hintText: localizations.afterSalesContactPhoneHint,
              border:
                  OutlineInputBorder(borderRadius: BorderRadius.circular(AgcRadius.sm)),
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            ),
            style: TextStyle(color: glass.onSurface),
          ),
          const SizedBox(height: 12),
          Text(
            localizations.afterSalesShippingAddress,
            style: TextStyle(color: glass.onSurfaceVariant, fontSize: AgcType.bodySmall),
          ),
          const SizedBox(height: 4),
          TextField(
            controller: _shippingAddressController,
            maxLines: 2,
            decoration: InputDecoration(
              hintText: localizations.afterSalesShippingAddressHint,
              border:
                  OutlineInputBorder(borderRadius: BorderRadius.circular(AgcRadius.sm)),
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            ),
            style: TextStyle(color: glass.onSurface),
          ),
          const SizedBox(height: 16),
          Text(
            localizations.afterSalesDamageDescription,
            style: TextStyle(
                color: glass.onSurfaceVariant,
                fontSize: 14,
                fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _damageDescriptionController,
            maxLines: 4,
            decoration: InputDecoration(
              hintText: localizations.afterSalesDamageDescriptionHint,
              border:
                  OutlineInputBorder(borderRadius: BorderRadius.circular(AgcRadius.sm)),
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              alignLabelWithHint: true,
            ),
            style: TextStyle(color: glass.onSurface),
          ),
          const SizedBox(height: 16),
          Text(
            localizations.afterSalesProductPhotos,
            style: TextStyle(
                color: glass.onSurfaceVariant,
                fontSize: 14,
                fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 8),
          Text(
            localizations.afterSalesPhotoProductPhysical,
            style: TextStyle(color: glass.onSurfaceVariant, fontSize: AgcType.bodySmall),
          ),
          const SizedBox(height: 4),
          _buildSinglePhotoSlot(
              glass,
              localizations.afterSalesSelectPhoto,
              _photoProductPhysical,
              (f) => setState(() => _photoProductPhysical = f),
              () => setState(() => _photoProductPhysical = null),
              stage: 'product-physical'),
          const SizedBox(height: 12),
          Text(
            localizations.afterSalesPhotoOrderScreenshot,
            style: TextStyle(color: glass.onSurfaceVariant, fontSize: AgcType.bodySmall),
          ),
          const SizedBox(height: 4),
          _buildSinglePhotoSlot(
              glass,
              localizations.afterSalesSelectPhoto,
              _photoOrderScreenshot,
              (f) => setState(() => _photoOrderScreenshot = f),
              () => setState(() => _photoOrderScreenshot = null),
              stage: 'order-screenshot'),
          const SizedBox(height: 12),
          Text(
            localizations.afterSalesPhotoExtras,
            style: TextStyle(color: glass.onSurfaceVariant, fontSize: AgcType.bodySmall),
          ),
          const SizedBox(height: 4),
          OutlinedButton.icon(
            onPressed: _isSubmitting ? null : _pickExtraPhotos,
            icon: const Icon(Icons.add_photo_alternate, size: 20),
            label: Text(localizations.afterSalesSelectPhotos),
          ),
          if (_photoExtras.isNotEmpty) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: List.generate(_photoExtras.length, (i) {
                return Stack(
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(AgcRadius.sm),
                      child: Image.file(
                        _photoExtras[i],
                        width: 72,
                        height: 72,
                        fit: BoxFit.cover,
                      ),
                    ),
                    Positioned(
                      top: 0,
                      right: 0,
                      child: GestureDetector(
                        onTap: () => _removeExtraPhoto(i),
                        child: Container(
                          color: Colors.black54,
                          padding: const EdgeInsets.all(4),
                          child: const Icon(
                            Icons.close,
                            size: 16,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                  ],
                );
              }),
            ),
          ],
          const SizedBox(height: 20),
          FilledButton(
            onPressed: _isSubmitting ? null : _submit,
            child: _isSubmitting
                ? const SizedBox(
                    height: 24,
                    width: 24,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Text(localizations.afterSalesSubmitButton),
          ),
        ],
      ),
    );
  }

  Widget _buildMyListTab(
    ColorScheme glass,
    AppLocalizations localizations,
    bool loggedIn,
  ) {
    if (!loggedIn) {
      return ForumLoginGate(
        message: _t(
          zh: AppText.ui('请先登录后查看我的售后'),
          en: 'Sign in to view your after-sales records',
        ),
      );
    }
    if (!_myListLoaded) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: 32,
              height: 32,
              child: CircularProgressIndicator(
                  strokeWidth: 2, color: glass.onSurface),
            ),
            const SizedBox(height: 12),
            Text(
              localizations.afterSalesMyList,
              style: TextStyle(color: glass.onSurfaceVariant, fontSize: 14),
            ),
          ],
        ),
      );
    }
    return RefreshIndicator(
      onRefresh: _loadMyList,
      color: glass.onSurface,
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_queryError != null) ...[
              Text(
                _queryError!,
                style: const TextStyle(color: AgcStatus.danger, fontSize: AgcType.bodySmall),
              ),
              const SizedBox(height: 8),
            ],
            if (_myList.isEmpty)
              Center(
                child: Padding(
                  padding: const EdgeInsets.only(top: 32),
                  child: Text(
                    _t(zh: '暂无售后记录', en: 'No after-sales records'),
                    style:
                        TextStyle(color: glass.onSurfaceVariant, fontSize: 14),
                  ),
                ),
              )
            else
              ..._myList.map((e) {
                final id = e['id'] as int?;
                final orderNo = e['order_no']?.toString() ?? '';
                final status = e['status']?.toString() ?? '';
                return ListTile(
                  title: Text(
                    orderNo,
                    style: TextStyle(color: glass.onSurface),
                  ),
                  subtitle: Text(
                    _statusText(status, context),
                    style:
                        TextStyle(color: glass.onSurfaceVariant, fontSize: AgcType.bodySmall),
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: id != null ? () => _queryById(id) : null,
                );
              }),
            if (_queryResult != null) ...[
              const SizedBox(height: 16),
              _buildDetailCard(glass, localizations),
            ],
          ],
        ),
      ),
    );
  }

  /// 状态顺序（与后端一致；closed 是管理员审批后的终态）
  static const List<String> _statusOrder = [
    'submitted',
    'returning_to_service',
    'received',
    'inspecting',
    'returning_to_customer',
    'completed',
    'closed',
  ];

  Widget _buildStageProgress(
      ColorScheme glass, AppLocalizations localizations, String status) {
    final currentIndex = _statusOrder.indexOf(status);
    final steps = [
      localizations.afterSalesStatusSubmitted,
      localizations.afterSalesStatusReturningToService,
      _statusReceivedText(context),
      localizations.afterSalesStatusInspecting,
      localizations.afterSalesStatusReturningToCustomer,
      localizations.afterSalesStatusCompleted,
      _t(zh: '已关闭', en: 'Closed'),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          _t(zh: '阶段', en: 'Stage'),
          style: TextStyle(
            color: glass.onSurfaceVariant,
            fontSize: AgcType.bodySmall,
          ),
        ),
        const SizedBox(height: 8),
        ...List.generate(steps.length, (i) {
          final isDone = currentIndex > i ||
              (currentIndex == i &&
                  (status == 'completed' || status == 'closed'));
          final isCurrent = currentIndex == i;
          return Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Icon(
                  isDone
                      ? Icons.check_circle
                      : (isCurrent
                          ? Icons.radio_button_checked
                          : Icons.radio_button_unchecked),
                  size: 20,
                  color: isDone
                      ? AgcStatus.success
                      : (isCurrent ? glass.onSurface : glass.onSurfaceVariant),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    steps[i],
                    style: TextStyle(
                      color:
                          isCurrent ? glass.onSurface : glass.onSurfaceVariant,
                      fontSize: 14,
                      fontWeight:
                          isCurrent ? FontWeight.w600 : FontWeight.normal,
                    ),
                  ),
                ),
              ],
            ),
          );
        }),
      ],
    );
  }

  Widget _buildDetailCard(ColorScheme glass, AppLocalizations localizations) {
    final d = _queryResult!;
    final status = d['status']?.toString() ?? '';
    final productPhotos =
        (d['product_photos'] as List<dynamic>?)?.cast<String>() ?? [];
    final repairPhotos =
        (d['repair_photos'] as List<dynamic>?)?.cast<String>() ?? [];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '${localizations.afterSalesOrderNo}: ${d['order_no']}',
          style: TextStyle(
            color: glass.onSurface,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          '${localizations.afterSalesProductType}: ${d['product_type']}',
          style: TextStyle(color: glass.onSurfaceVariant, fontSize: 13),
        ),
        Text(
          '${localizations.afterSalesReturnTrackingNo}: ${d['return_tracking_no']}',
          style: TextStyle(color: glass.onSurfaceVariant, fontSize: 13),
        ),
        if (d['user_shipped_at'] != null &&
            d['user_shipped_at'].toString().trim().isNotEmpty)
          Text(
            '${_t(zh: '寄出日期', en: 'Ship-out date')}: ${d['user_shipped_at']}',
            style: TextStyle(color: glass.onSurfaceVariant, fontSize: 13),
          ),
        const SizedBox(height: 12),
        _buildStageProgress(glass, localizations, status),
        if (status == 'returning_to_customer') ...[
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: _isConfirming
                  ? null
                  : () {
                      final id = d['id'];
                      if (id != null)
                        _confirmComplete(
                            id is int ? id : int.tryParse(id.toString()) ?? 0);
                    },
              icon: _isConfirming
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.check_circle_outline),
              label: Text(localizations.afterSalesConfirmComplete),
            ),
          ),
        ],
        const SizedBox(height: 12),
        if (d['contact_name'] != null &&
            (d['contact_name'] as String).isNotEmpty) ...[
          Text(
            '${localizations.afterSalesContactName}: ${d['contact_name']}',
            style: TextStyle(color: glass.onSurfaceVariant, fontSize: 13),
          ),
        ],
        if (d['contact_phone'] != null &&
            (d['contact_phone'] as String).isNotEmpty) ...[
          Text(
            '${localizations.afterSalesContactPhone}: ${d['contact_phone']}',
            style: TextStyle(color: glass.onSurfaceVariant, fontSize: 13),
          ),
        ],
        if (d['shipping_address'] != null &&
            (d['shipping_address'] as String).isNotEmpty) ...[
          Text(
            '${localizations.afterSalesShippingAddress}: ${d['shipping_address']}',
            style: TextStyle(color: glass.onSurfaceVariant, fontSize: 13),
          ),
        ],
        if (d['damage_description'] != null &&
            (d['damage_description'] as String).isNotEmpty) ...[
          const SizedBox(height: 8),
          Text(
            localizations.afterSalesDamageDescription,
            style: TextStyle(color: glass.onSurfaceVariant, fontSize: AgcType.bodySmall),
          ),
          const SizedBox(height: 4),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: glass.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(AgcRadius.sm),
            ),
            child: Text(
              d['damage_description'] as String,
              style: TextStyle(color: glass.onSurface, fontSize: 13),
            ),
          ),
        ],
        if (productPhotos.isNotEmpty) ...[
          const SizedBox(height: 12),
          Text(
            localizations.afterSalesProductPhotos,
            style: TextStyle(color: glass.onSurfaceVariant, fontSize: AgcType.bodySmall),
          ),
          const SizedBox(height: 4),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: productPhotos.map((p) {
                final url = ApiService.afterSalesPhotoUrl(p);
                return Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(AgcRadius.sm),
                    child: AppCachedNetworkImage(
                      imageUrl: url,
                      width: 80,
                      height: 80,
                      fit: BoxFit.cover,
                      errorWidget: Container(
                        width: 80,
                        height: 80,
                        color: glass.surfaceContainerHighest,
                        child: Icon(Icons.broken_image,
                            color: glass.onSurfaceVariant),
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
          ),
        ],
        if (d['repair_result'] != null &&
            (d['repair_result'] as String).isNotEmpty) ...[
          const SizedBox(height: 12),
          Text(
            localizations.afterSalesRepairResult,
            style: TextStyle(color: glass.onSurfaceVariant, fontSize: AgcType.bodySmall),
          ),
          const SizedBox(height: 4),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: glass.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(AgcRadius.sm),
            ),
            child: Text(
              d['repair_result'] as String,
              style: TextStyle(color: glass.onSurface, fontSize: 13),
            ),
          ),
        ],
        if (repairPhotos.isNotEmpty) ...[
          const SizedBox(height: 8),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: repairPhotos.map((p) {
                final url = ApiService.afterSalesPhotoUrl(p);
                return Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(AgcRadius.sm),
                    child: AppCachedNetworkImage(
                      imageUrl: url,
                      width: 80,
                      height: 80,
                      fit: BoxFit.cover,
                      errorWidget: Container(
                        width: 80,
                        height: 80,
                        color: glass.surfaceContainerHighest,
                        child: Icon(Icons.broken_image,
                            color: glass.onSurfaceVariant),
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
          ),
        ],
      ],
    );
  }
}
