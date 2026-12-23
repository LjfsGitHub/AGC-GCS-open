import 'dart:async';
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:shimmer/shimmer.dart';
import '../services/image_cache_service.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import '../theme/agc_tokens.dart';

/// 带缓存的网络图片组件
///
/// 支持内存缓存和磁盘缓存双重机制，避免重复下载
/// 支持加载占位图、错误占位图、强制刷新等功能
class AppCachedNetworkImage extends StatefulWidget {
  final String imageUrl;
  final double? width;
  final double? height;
  final BoxFit fit;
  final Widget? placeholder;
  final Widget? errorWidget;
  final Duration fadeDuration;
  final bool forceRefresh;
  final VoidCallback? onLoadComplete;
  final VoidCallback? onLoadError;

  /// 按图片原始宽高比显示（论坛卡片/详情页用）。
  ///
  /// 以前调用方统一套 `AspectRatio(4/3)` + `BoxFit.cover`，竖幅或超宽的照片
  /// 会被裁掉大半，看起来像「被拉伸压缩」。开启后按解码得到的真实比例渲染，
  /// 只对极端比例做区间钳制，避免超长条。
  final bool adaptiveAspectRatio;

  /// 尺寸未知（加载中/失败）时使用的高宽比，默认 4:3，避免布局跳动。
  final double fallbackAspectRatio;

  /// 真实比例的钳制区间
  final double minAspectRatio;
  final double maxAspectRatio;

  const AppCachedNetworkImage({
    super.key,
    required this.imageUrl,
    this.width,
    this.height,
    this.fit = BoxFit.cover,
    this.placeholder,
    this.errorWidget,
    this.fadeDuration = const Duration(milliseconds: 300),
    this.forceRefresh = false,
    this.onLoadComplete,
    this.onLoadError,
    this.adaptiveAspectRatio = false,
    this.fallbackAspectRatio = 4 / 3,
    this.minAspectRatio = 0.55,
    this.maxAspectRatio = 2.0,
  });

  @override
  State<AppCachedNetworkImage> createState() => _AppCachedNetworkImageState();
}

class _AppCachedNetworkImageState extends State<AppCachedNetworkImage> {
  Uint8List? _imageData;
  bool _isLoading = true;
  bool _hasError = false;
  double? _intrinsicRatio;
  final ImageCacheService _cacheService = ImageCacheService();

  @override
  void initState() {
    super.initState();
    _loadImage();
  }

  @override
  void didUpdateWidget(AppCachedNetworkImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.imageUrl != widget.imageUrl ||
        (oldWidget.forceRefresh != widget.forceRefresh &&
            widget.forceRefresh)) {
      _loadImage();
    }
  }

  Future<void> _loadImage() async {
    if (!mounted) return;

    setState(() {
      _isLoading = true;
      _hasError = false;
    });

    try {
      Uint8List? imageData;

      // 如果不是强制刷新，先尝试从缓存获取
      if (!widget.forceRefresh) {
        imageData = await _cacheService.getCachedImage(widget.imageUrl);
      } else {
        // 强制刷新时清除旧缓存
        await _cacheService.removeCache(widget.imageUrl);
      }

      // 如果没有缓存，从网络下载
      if (imageData == null) {
        imageData = await _downloadImage();
        if (imageData != null) {
          // 保存到缓存
          await _cacheService.saveImageToCache(widget.imageUrl, imageData);
        }
      }

      if (!mounted) return;

      if (imageData != null) {
        double? ratio;
        if (widget.adaptiveAspectRatio) {
          ratio = await resolveImageAspectRatio(imageData);
        }
        if (!mounted) return;
        setState(() {
          _imageData = imageData;
          _intrinsicRatio = ratio;
          _isLoading = false;
        });
        widget.onLoadComplete?.call();
      } else {
        setState(() {
          _hasError = true;
          _isLoading = false;
        });
        widget.onLoadError?.call();
      }
    } catch (e) {
      if (kDebugMode) {
        debugPrint('📷 [CachedImage] 加载图片失败: $e');
      }
      if (!mounted) return;
      setState(() {
        _hasError = true;
        _isLoading = false;
      });
      widget.onLoadError?.call();
    }
  }

  Future<Uint8List?> _downloadImage() async {
    try {
      final dio = Dio();
      final response = await dio.get<List<int>>(
        widget.imageUrl,
        options: Options(
          responseType: ResponseType.bytes,
          sendTimeout: const Duration(seconds: 30),
          receiveTimeout: const Duration(seconds: 30),
        ),
      );

      if (response.statusCode == 200 && response.data != null) {
        return Uint8List.fromList(response.data!);
      }
      return null;
    } catch (e) {
      if (kDebugMode) {
        debugPrint('📷 [CachedImage] 下载图片失败: $e');
      }
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final body = _buildBody(context);
    // 未显式指定高度时，按真实比例撑开；加载中/失败用 fallback 比例占位。
    if (!widget.adaptiveAspectRatio || widget.height != null) return body;
    final raw = _intrinsicRatio ?? widget.fallbackAspectRatio;
    final ratio = (raw.isFinite && raw > 0)
        ? raw.clamp(widget.minAspectRatio, widget.maxAspectRatio).toDouble()
        : widget.fallbackAspectRatio;
    return AspectRatio(aspectRatio: ratio, child: body);
  }

  Widget _buildBody(BuildContext context) {
    if (_isLoading) {
      return _buildPlaceholder();
    }

    if (_hasError || _imageData == null) {
      return _buildErrorWidget();
    }

    final fill = widget.adaptiveAspectRatio && widget.height == null;
    return LayoutBuilder(
      builder: (context, constraints) {
        final decode = _resolveDecodeSize(context, constraints);
        return AnimatedSwitcher(
          duration: widget.fadeDuration,
          child: Image.memory(
            _imageData!,
            key: ValueKey(widget.imageUrl),
            width: widget.width ?? (fill ? double.infinity : null),
            height: widget.height ?? (fill ? double.infinity : null),
            fit: widget.fit,
            cacheWidth: decode.width,
            cacheHeight: decode.height,
            errorBuilder: (context, error, stackTrace) {
              return _buildErrorWidget();
            },
          ),
        );
      },
    );
  }

  /// 计算目标解码尺寸（像素）。优先用布局约束的可用空间，其次用显式 width/height，
  /// 无界时回退到屏幕尺寸，最终 clamp 到合理上限，保证位图内存有界。
  ({int? width, int? height}) _resolveDecodeSize(
    BuildContext context,
    BoxConstraints constraints,
  ) {
    final media = MediaQuery.maybeOf(context);
    final dpr = media?.devicePixelRatio ?? 1.0;
    final screen = media?.size;

    double? pickW = constraints.maxWidth.isFinite ? constraints.maxWidth : null;
    pickW ??= (widget.width != null && widget.width!.isFinite)
        ? widget.width
        : screen?.width;

    double? pickH =
        constraints.maxHeight.isFinite ? constraints.maxHeight : null;
    pickH ??= (widget.height != null && widget.height!.isFinite)
        ? widget.height
        : null;

    int? toPx(double? logical) {
      if (logical == null || logical <= 0 || !logical.isFinite) return null;
      return (logical * dpr).round().clamp(1, 4096);
    }

    return (width: toPx(pickW), height: toPx(pickH));
  }

  Widget _buildPlaceholder() {
    if (widget.placeholder != null) {
      return SizedBox(
        width: widget.width,
        height: widget.height,
        child: widget.placeholder,
      );
    }

    // 默认使用Shimmer效果的占位图
    return Shimmer.fromColors(
      baseColor: Colors.grey[300]!,
      highlightColor: Colors.grey[100]!,
      child: Container(
        width: widget.width,
        height: widget.height,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(AgcRadius.xs),
        ),
      ),
    );
  }

  Widget _buildErrorWidget() {
    if (widget.errorWidget != null) {
      return SizedBox(
        width: widget.width,
        height: widget.height,
        child: widget.errorWidget,
      );
    }

    // 默认错误占位图
    return Container(
      width: widget.width,
      height: widget.height,
      color: Colors.grey[200],
      child: const Center(
        child: Icon(
          Icons.broken_image,
          color: Colors.grey,
          size: 32,
        ),
      ),
    );
  }
}

/// 带缓存的网络头像组件
///
/// 专门用于显示用户头像，支持圆形裁剪和边框
class AppCachedNetworkAvatar extends StatelessWidget {
  final String? avatarUrl;
  final String baseUrl;
  final double radius;
  final Widget? fallback;
  final VoidCallback? onTap;
  final bool forceRefresh;

  const AppCachedNetworkAvatar({
    super.key,
    this.avatarUrl,
    required this.baseUrl,
    this.radius = 20,
    this.fallback,
    this.onTap,
    this.forceRefresh = false,
  });

  @override
  Widget build(BuildContext context) {
    final fullUrl = _buildFullUrl();

    if (fullUrl == null || fullUrl.isEmpty) {
      return _buildFallback();
    }

    Widget avatar = ClipOval(
      child: AppCachedNetworkImage(
        imageUrl: fullUrl,
        width: radius * 2,
        height: radius * 2,
        fit: BoxFit.cover,
        forceRefresh: forceRefresh,
        errorWidget: _buildFallback(),
      ),
    );

    if (onTap != null) {
      avatar = GestureDetector(
        onTap: onTap,
        child: avatar,
      );
    }

    return avatar;
  }

  String? _buildFullUrl() {
    if (avatarUrl == null || avatarUrl!.isEmpty) {
      return null;
    }

    if (avatarUrl!.startsWith('http')) {
      return avatarUrl;
    }

    // 拼接基础URL
    return '$baseUrl${avatarUrl!.startsWith('/') ? avatarUrl : '/$avatarUrl'}';
  }

  Widget _buildFallback() {
    if (fallback != null) {
      return fallback!;
    }

    return CircleAvatar(
      radius: radius,
      backgroundColor: Colors.grey[300],
      child: Icon(
        Icons.person,
        size: radius,
        color: Colors.grey[600],
      ),
    );
  }
}

/// 带缓存的网络图片提供者
///
/// 用于需要ImageProvider的场景，如DecorationImage等
class CachedNetworkImageProvider
    extends ImageProvider<CachedNetworkImageProvider> {
  final String imageUrl;
  final double scale;
  final ImageCacheService _cacheService = ImageCacheService();

  CachedNetworkImageProvider(
    this.imageUrl, {
    this.scale = 1.0,
  });

  @override
  Future<CachedNetworkImageProvider> obtainKey(
      ImageConfiguration configuration) {
    return SynchronousFuture<CachedNetworkImageProvider>(this);
  }

  @override
  ImageStreamCompleter loadImage(
    CachedNetworkImageProvider key,
    ImageDecoderCallback decode,
  ) {
    return MultiFrameImageStreamCompleter(
      codec: _loadAsync(key, decode),
      scale: scale,
      debugLabel: imageUrl,
      informationCollector: () => <DiagnosticsNode>[
        DiagnosticsProperty<ImageProvider>('Image provider', this),
        DiagnosticsProperty<String>('URL', imageUrl),
      ],
    );
  }

  Future<Codec> _loadAsync(
    CachedNetworkImageProvider key,
    ImageDecoderCallback decode,
  ) async {
    try {
      Uint8List? data = await _cacheService.getCachedImage(imageUrl);

      if (data == null) {
        final dio = Dio();
        final response = await dio.get<List<int>>(
          imageUrl,
          options: Options(
            responseType: ResponseType.bytes,
            sendTimeout: const Duration(seconds: 30),
            receiveTimeout: const Duration(seconds: 30),
          ),
        );

        if (response.statusCode == 200 && response.data != null) {
          data = Uint8List.fromList(response.data!);
          await _cacheService.saveImageToCache(imageUrl, data);
        }
      }

      if (data == null) {
        throw Exception('Failed to load image from $imageUrl');
      }

      return decode(await ImmutableBuffer.fromUint8List(data));
    } catch (e) {
      scheduleMicrotask(() {
        PaintingBinding.instance.imageCache.evict(key);
      });
      rethrow;
    }
  }

  @override
  bool operator ==(Object other) {
    if (other.runtimeType != runtimeType) return false;
    return other is CachedNetworkImageProvider &&
        other.imageUrl == imageUrl &&
        other.scale == scale;
  }

  @override
  int get hashCode => Object.hash(imageUrl, scale);

  @override
  String toString() =>
      '${objectRuntimeType(this, 'CachedNetworkImageProvider')}("$imageUrl", scale: $scale)';
}

/// 读取编码图片的真实宽高比。
///
/// 只解析图片头（[ImageDescriptor.encoded]），不做整图解码，适合列表里批量调用。
/// 解析失败返回 null，由调用方回落到默认比例。
Future<double?> resolveImageAspectRatio(Uint8List bytes) async {
  ImmutableBuffer? buffer;
  ImageDescriptor? descriptor;
  try {
    buffer = await ImmutableBuffer.fromUint8List(bytes);
    descriptor = await ImageDescriptor.encoded(buffer);
    if (descriptor.width <= 0 || descriptor.height <= 0) return null;
    return descriptor.width / descriptor.height;
  } catch (_) {
    return null;
  } finally {
    descriptor?.dispose();
    buffer?.dispose();
  }
}

/// 已经有图片字节时的「按原始比例显示」组件（论坛配置卡片用）。
///
/// 与 [AppCachedNetworkImage.adaptiveAspectRatio] 行为一致：比例未知时先用
/// fallback 占位，拿到真实比例后按原比例渲染，极端比例才钳制。
class AdaptiveMemoryImage extends StatefulWidget {
  const AdaptiveMemoryImage({
    super.key,
    required this.bytes,
    this.fit = BoxFit.cover,
    this.fallbackAspectRatio = 4 / 3,
    this.minAspectRatio = 0.55,
    this.maxAspectRatio = 2.0,
  });

  final Uint8List bytes;
  final BoxFit fit;
  final double fallbackAspectRatio;
  final double minAspectRatio;
  final double maxAspectRatio;

  @override
  State<AdaptiveMemoryImage> createState() => _AdaptiveMemoryImageState();
}

class _AdaptiveMemoryImageState extends State<AdaptiveMemoryImage> {
  double? _ratio;

  @override
  void initState() {
    super.initState();
    _resolve();
  }

  @override
  void didUpdateWidget(AdaptiveMemoryImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.bytes, widget.bytes)) _resolve();
  }

  Future<void> _resolve() async {
    final ratio = await resolveImageAspectRatio(widget.bytes);
    if (!mounted) return;
    setState(() => _ratio = ratio);
  }

  @override
  Widget build(BuildContext context) {
    final raw = _ratio ?? widget.fallbackAspectRatio;
    final ratio = (raw.isFinite && raw > 0)
        ? raw.clamp(widget.minAspectRatio, widget.maxAspectRatio).toDouble()
        : widget.fallbackAspectRatio;
    return AspectRatio(
      aspectRatio: ratio,
      child: Image.memory(
        widget.bytes,
        fit: widget.fit,
        width: double.infinity,
        height: double.infinity,
      ),
    );
  }
}
