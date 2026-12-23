import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter_gl/flutter_gl.dart';
import '../utils/app_text.dart';

/// Flutter GL服务
/// 统一管理Flutter GL的初始化和上下文
class FlutterGlService {
  static FlutterGlService? _instance;
  factory FlutterGlService() => _instance ??= FlutterGlService._internal();
  FlutterGlService._internal();

  FlutterGlPlugin? _flutterGl;
  dynamic _gl; // OpenGL上下文
  bool _isInitialized = false;
  bool _isInitializing = false; // 正在初始化标志，防止并发初始化
  int? _textureId;
  int _width = 1024;
  int _height = 1024;
  int _updateCount = 0; // 更新计数（用于调试）

  /// Flutter GL插件实例
  FlutterGlPlugin? get flutterGl => _flutterGl;

  /// OpenGL上下文
  dynamic get gl => _gl;

  /// 是否已初始化
  bool get isInitialized => _isInitialized;

  /// 纹理ID
  int? get textureId => _textureId;

  /// 宽度
  int get width => _width;

  /// 高度
  int get height => _height;

  /// 初始化Flutter GL
  /// [width] 渲染宽度
  /// [height] 渲染高度
  /// [antialias] 是否启用抗锯齿
  /// [alpha] 是否启用Alpha通道
  Future<void> initialize({
    int width = 1024,
    int height = 1024,
    double dpr = 1.0,
    bool antialias = true,
    bool alpha = false,
  }) async {
    if (_isInitialized) {
      debugPrint('⚠️ [FlutterGlService] 已经初始化，跳过');
      return;
    }

    // 防止并发初始化
    if (_isInitializing) {
      debugPrint('⚠️ [FlutterGlService] 正在初始化中，等待完成...');
      // 等待最多5秒
      int waitCount = 0;
      while (_isInitializing && waitCount < 50) {
        await Future.delayed(const Duration(milliseconds: 100));
        waitCount++;
        // 如果已经初始化完成，直接返回
        if (_isInitialized) {
          debugPrint('✅ [FlutterGlService] 等待初始化完成');
          return;
        }
      }
      // 等待结束后再次检查
      if (_isInitialized) {
        debugPrint('✅ [FlutterGlService] 等待初始化完成');
        return;
      }
      if (_isInitializing) {
        throw Exception('初始化超时：另一个初始化过程仍在进行中');
      }
    }

    _isInitializing = true;

    try {
      debugPrint('🔄 [FlutterGlService] 开始初始化Flutter GL...');
      debugPrint('   平台: ${_getPlatformName()}');
      debugPrint('   尺寸: ${width}x${height}');
      debugPrint('   DPR: $dpr');
      debugPrint('   抗锯齿: $antialias');
      debugPrint('   Alpha: $alpha');

      // 检查Impeller兼容性（Windows平台）
      if (Platform.isWindows) {
        debugPrint(
            '💡 [FlutterGlService] Windows平台提示：如果遇到渲染问题，尝试使用 --no-enable-impeller 运行');
        debugPrint('   💡 命令：flutter run --no-enable-impeller');
      }

      // Android平台版本检测
      if (Platform.isAndroid) {
        debugPrint('💡 [FlutterGlService] Android平台：检查版本兼容性');
        // Android < 33 时Impeller可能存在兼容性问题
        debugPrint('   💡 如果遇到渲染问题，可能需要禁用Impeller渲染器');
      }

      _width = width;
      _height = height;

      _flutterGl = FlutterGlPlugin();

      await _flutterGl!.initialize(options: {
        "width": width,
        "height": height,
        "dpr": dpr,
        "antialias": antialias,
        "alpha": alpha,
      });

      // 准备上下文（Web平台需要在DOM中）
      // Windows平台可能需要额外的时间来准备上下文
      // 参考flutter_gl官方示例：必须在initialize后立即调用prepareContext
      bool contextReady = false;
      int retryCount = 0;
      const maxRetries = 3;

      while (!contextReady && retryCount < maxRetries) {
        try {
          await _flutterGl!.prepareContext();

          // 验证上下文是否真正就绪
          _gl = _flutterGl!.gl;
          if (_gl != null) {
            // 尝试执行一个简单的OpenGL调用来验证上下文可用
            try {
              // 检查OpenGL上下文是否有效
              final testParam = _gl.getParameter(_gl.VERSION);
              if (testParam != null) {
                contextReady = true;
                debugPrint(
                    '✅ [FlutterGlService] OpenGL上下文已就绪 (重试次数: $retryCount)');
              } else {
                throw Exception('OpenGL上下文无效：无法获取版本信息');
              }
            } catch (e) {
              debugPrint('⚠️ [FlutterGlService] OpenGL上下文验证失败: $e');
              if (retryCount < maxRetries - 1) {
                retryCount++;
                await Future.delayed(Duration(milliseconds: 100 * retryCount));
                continue;
              } else {
                throw Exception('OpenGL上下文验证失败: $e');
              }
            }
          } else {
            throw Exception('无法获取OpenGL上下文对象');
          }
        } catch (e) {
          retryCount++;
          if (retryCount >= maxRetries) {
            debugPrint('❌ [FlutterGlService] prepareContext失败，已达到最大重试次数: $e');
            rethrow;
          }
          debugPrint(
              '⚠️ [FlutterGlService] prepareContext失败，等待后重试 ($retryCount/$maxRetries): $e');
          await Future.delayed(Duration(milliseconds: 100 * retryCount));
        }
      }

      // 最终验证OpenGL上下文
      if (_gl == null) {
        throw Exception('无法获取OpenGL上下文：prepareContext后gl仍为null');
      }

      // 获取纹理ID
      _textureId = _flutterGl!.textureId;
      if (_textureId == null) {
        throw Exception('无法获取纹理ID');
      }

      // Windows平台特殊提示
      if (Platform.isWindows) {
        debugPrint('💡 [FlutterGlService] Windows平台纹理ID: $_textureId');
        debugPrint('   ⚠️ 如果Texture widget显示黑屏，可能是Impeller渲染器问题');
        debugPrint('   💡 解决方案：使用 --no-enable-impeller 运行Apply');
        debugPrint('   💡 命令：flutter run --no-enable-impeller');
      }

      _isInitialized = true;
      _isInitializing = false;

      debugPrint('✅ [FlutterGlService] Flutter GL初始化成功');
      debugPrint('   纹理ID: $_textureId');
      debugPrint('   OpenGL版本: ${_getOpenGLVersion()}');

      // 验证OpenGL上下文
      try {
        final version = _gl.getParameter(_gl.VERSION);
        if (version != null) {
          debugPrint('   OpenGL信息: $version');
        }
      } catch (e) {
        debugPrint('   ⚠️ 无法获取OpenGL版本信息: $e');
      }
    } catch (e, stackTrace) {
      _isInitializing = false;
      _isInitialized = false;

      debugPrint('❌ [FlutterGlService] Flutter GL初始化失败: $e');
      debugPrint('堆栈跟踪: $stackTrace');

      // 提供诊断建议
      if (Platform.isWindows) {
        debugPrint('💡 [FlutterGlService] Windows平台诊断建议：');
        debugPrint('   1. 确保GPU驱动已更新');
        debugPrint('   2. 尝试使用 --no-enable-impeller 运行');
        debugPrint('   3. 检查Visual Studio C++工具是否已安装');
      }

      rethrow;
    }
  }

  /// 更新纹理（通知Flutter更新显示）
  /// [sourceTexture] 可以是int（纹理ID）或dynamic（纹理对象，flutter_gl可能返回对象）
  void updateTexture(dynamic sourceTexture) {
    // 添加详细的参数验证和状态检查
    if (!_isInitialized) {
      if (_updateCount % 300 == 0) {
        debugPrint('⚠️ [FlutterGlService] 服务未初始化，无法更新纹理');
      }
      return;
    }

    if (_flutterGl == null) {
      if (_updateCount % 300 == 0) {
        debugPrint('⚠️ [FlutterGlService] FlutterGlPlugin为null，无法更新纹理');
      }
      return;
    }

    // 验证参数有效性
    if (sourceTexture == null) {
      debugPrint('❌ [FlutterGlService] updateTexture参数为null');
      return;
    }

    // 前几次调用记录详细信息
    if (_updateCount < 3) {
      debugPrint(
          '🔄 [FlutterGlService] 准备调用updateTexture (次数: ${_updateCount + 1})');
      debugPrint('   参数类型: ${sourceTexture.runtimeType}');
      debugPrint('   参数值: $sourceTexture');
      debugPrint('   Flutter纹理ID: $_textureId');
      debugPrint('   服务初始化状态: $_isInitialized');
      debugPrint('   FlutterGlPlugin状态: ${_flutterGl != null}');
    }

    try {
      // flutter_gl的updateTexture可能接受int或对象
      _flutterGl!.updateTexture(sourceTexture);

      // 前几次调用记录成功信息
      if (_updateCount < 3) {
        debugPrint(
            '✅ [FlutterGlService] updateTexture调用成功 (次数: ${_updateCount + 1})');
      }

      // 每60次调用打印一次调试信息（避免日志过多）
      if (++_updateCount % 60 == 0) {
        debugPrint(
            '🔄 [FlutterGlService] 纹理更新调用 (次数: $_updateCount, 参数类型: ${sourceTexture.runtimeType}, 值: $sourceTexture)');
      }
    } catch (e, stackTrace) {
      debugPrint('❌ [FlutterGlService] 更新纹理失败: $e');
      debugPrint('   参数类型: ${sourceTexture.runtimeType}');
      debugPrint('   参数值: $sourceTexture');
      debugPrint('   Flutter纹理ID: $_textureId');
      debugPrint('   服务初始化状态: $_isInitialized');
      debugPrint('   FlutterGlPlugin状态: ${_flutterGl != null}');
      debugPrint('   更新次数: $_updateCount');
      debugPrint('   堆栈跟踪: $stackTrace');

      // 记录当前调用栈
      try {
        final currentStack = StackTrace.current;
        debugPrint(
            '   当前调用栈: ${currentStack.toString().split('\n').take(10).join('\n')}');
      } catch (_) {
        // 忽略堆栈获取失败
      }

      // 不重新抛出异常，避免崩溃
    }
  }

  /// 获取OpenGL版本信息
  String _getOpenGLVersion() {
    if (_gl == null) {
      return AppText.ui('未知');
    }

    try {
      // 尝试获取OpenGL版本
      final version = _gl.getParameter(_gl.VERSION);
      return version?.toString() ?? AppText.ui('未知');
    } catch (e) {
      return AppText.ui('未知');
    }
  }

  /// 获取平台名称
  String _getPlatformName() {
    if (kIsWeb) {
      return 'Web';
    } else if (Platform.isAndroid) {
      return 'Android';
    } else if (Platform.isIOS) {
      return 'iOS';
    } else if (Platform.isMacOS) {
      return 'macOS';
    } else if (Platform.isWindows) {
      return 'Windows';
    } else if (Platform.isLinux) {
      return 'Linux';
    } else {
      return 'Unknown';
    }
  }

  /// 清理资源
  void dispose() {
    if (_flutterGl != null) {
      try {
        // 清理OpenGL资源
        if (_gl != null) {
          // 子类负责清理具体的OpenGL资源
        }

        _flutterGl = null;
        _gl = null;
        _isInitialized = false;
        _isInitializing = false; // 重置初始化标志
        _textureId = null;

        debugPrint('✅ [FlutterGlService] 资源已清理');
      } catch (e) {
        debugPrint('⚠️ [FlutterGlService] 清理资源时出错: $e');
      }
    }
  }
}
