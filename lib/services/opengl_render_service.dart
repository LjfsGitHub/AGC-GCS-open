import 'dart:async';
import 'dart:typed_data';
import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:vector_math/vector_math_64.dart' as vm;
import 'package:flutter_gl/flutter_gl.dart';
import 'package:flutter_gl/native-array/index.dart';
import 'flutter_gl_service.dart';
import '../models/terrain_data.dart';
import 'camera_controller.dart';
import '../models/flight_log_entry.dart';
import 'package:latlong2/latlong.dart';
import '../utils/app_text.dart';

/// OpenGL渲染服务
/// 管理渲染循环、FBO、纹理等
class OpenGLRenderService {
  final FlutterGlService _glService;
  Timer? _renderTimer;
  bool _isRendering = false;
  int _fps = 60;
  int _frameCount = 0; // 帧计数器（用于调试）
  int _skipCount = 0; // 跳过渲染的帧计数（用于调试）

  // 性能监控
  DateTime? _lastFpsCheckTime;
  int _fpsFrameCount = 0;
  double _actualFps = 0.0; // 实际FPS
  DateTime? _lastRenderStartTime;
  double _lastRenderTime = 0.0; // 上次渲染耗时（毫秒）

  // OpenGL资源（flutter_gl返回的是对象，不是int）
  dynamic _fbo; // 帧缓冲对象
  dynamic _rbo; // 渲染缓冲对象
  dynamic _texture; // 纹理对象

  // 着色器程序
  dynamic _shaderProgram;
  dynamic _vertexShader;
  dynamic _fragmentShader;

  // 地形数据
  TerrainRegion? _terrainRegion;
  List<double>? _vertexBuffer;
  List<int>? _indexBuffer;
  dynamic _vao; // 顶点数组对象
  dynamic _vbo; // 顶点缓冲区对象
  dynamic _ebo; // 索引缓冲区对象

  // NativeArray缓冲区（可重用，避免每帧重新分配）
  Float32Array? _vertexNativeArray;
  Uint16Array? _indexNativeArray;
  Float32Array? _trajectoryNativeArray;

  // 轨迹数据
  List<vm.Vector3>? _trajectoryPoints;
  dynamic _trajectoryVao;

  // 相机控制器
  CameraController? _cameraController;

  // 统一变量位置（flutter_gl可能返回对象或int）
  dynamic _uModelMatrixLoc;
  dynamic _uViewMatrixLoc;
  dynamic _uProjectionMatrixLoc;
  dynamic _uNormalMatrixLoc;
  dynamic _uTerrainTextureLoc;
  dynamic _uLightDirectionLoc;
  dynamic _uLightColorLoc;
  dynamic _uAmbientStrengthLoc;
  dynamic _uDiffuseStrengthLoc;
  dynamic _uUseTextureLoc;

  OpenGLRenderService(this._glService);

  /// 是否正在渲染
  bool get isRendering => _isRendering;

  /// FPS（目标FPS）
  int get fps => _fps;

  /// 实际FPS（性能监控）
  double get actualFps => _actualFps;

  /// 上次渲染耗时（毫秒）
  double get lastRenderTime => _lastRenderTime;

  /// 设置FPS
  set fps(int value) {
    _fps = value.clamp(30, 120);
    if (_isRendering) {
      _restartRenderLoop();
    }
  }

  /// 初始化渲染器
  Future<void> initialize() async {
    if (!_glService.isInitialized) {
      throw StateError('Flutter GL服务未初始化');
    }

    final gl = _glService.gl;
    if (gl == null) {
      throw StateError('OpenGL上下文不可用');
    }

    try {
      debugPrint('🔄 [OpenGLRenderService] 初始化渲染器...');

      // 创建帧缓冲对象（flutter_gl可能返回对象）
      _fbo = gl.createFramebuffer();
      if (_fbo == null) {
        throw Exception('无法创建帧缓冲对象');
      }
      gl.bindFramebuffer(gl.FRAMEBUFFER, _fbo);

      // 创建纹理（flutter_gl可能返回对象）
      _texture = gl.createTexture();
      if (_texture == null) {
        throw Exception('无法创建纹理对象');
      }
      gl.bindTexture(gl.TEXTURE_2D, _texture);

      // 创建纹理数据（使用null表示未初始化的纹理，后续由FBO填充）
      gl.texImage2D(
        gl.TEXTURE_2D,
        0,
        gl.RGBA,
        _glService.width,
        _glService.height,
        0,
        gl.RGBA,
        gl.UNSIGNED_BYTE,
        null,
      );

      // 设置纹理参数（确保正确设置，避免渲染问题）
      gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MIN_FILTER, gl.LINEAR);
      gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MAG_FILTER, gl.LINEAR);
      gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_S, gl.CLAMP_TO_EDGE);
      gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_T, gl.CLAMP_TO_EDGE);

      // 验证纹理参数（某些平台可能需要）
      _checkGLError(AppText.ui('创建纹理'));

      // 注意：不需要生成mipmap，因为我们使用的是LINEAR过滤且纹理大小固定

      // 创建渲染缓冲对象（深度和模板）
      _rbo = gl.createRenderbuffer();
      if (_rbo == null) {
        throw Exception('无法创建渲染缓冲对象');
      }
      gl.bindRenderbuffer(gl.RENDERBUFFER, _rbo);
      gl.renderbufferStorage(
        gl.RENDERBUFFER,
        gl.DEPTH24_STENCIL8,
        _glService.width,
        _glService.height,
      );

      // 附加纹理和渲染缓冲到帧缓冲
      gl.framebufferTexture2D(
        gl.FRAMEBUFFER,
        gl.COLOR_ATTACHMENT0,
        gl.TEXTURE_2D,
        _texture,
        0,
      );
      gl.framebufferRenderbuffer(
        gl.FRAMEBUFFER,
        gl.DEPTH_ATTACHMENT,
        gl.RENDERBUFFER,
        _rbo,
      );

      // 检查帧缓冲完整性（关键步骤：确保FBO配置正确）
      final status = gl.checkFramebufferStatus(gl.FRAMEBUFFER);
      if (status != gl.FRAMEBUFFER_COMPLETE) {
        final statusName = _getFramebufferStatusName(status);
        throw Exception('帧缓冲不完整: $statusName ($status)');
      }

      // 验证纹理已正确附加到FBO
      _checkGLError(AppText.ui('配置帧缓冲'));

      debugPrint('✅ [OpenGLRenderService] FBO配置完成');
      debugPrint('   FBO: $_fbo');
      debugPrint('   纹理: $_texture');
      debugPrint('   纹理尺寸: ${_glService.width}x${_glService.height}');
      debugPrint('   RBO: $_rbo');

      // 解绑（Windows平台可能不支持null，使用0）
      // 注意：解绑FBO后，后续渲染时需要重新绑定
      try {
        gl.bindFramebuffer(gl.FRAMEBUFFER, null);
      } catch (e) {
        try {
          gl.bindFramebuffer(gl.FRAMEBUFFER, 0);
        } catch (e2) {
          debugPrint('⚠️ [OpenGLRenderService] 无法解绑帧缓冲: $e2');
        }
      }

      // 解绑纹理（可选，但有助于避免意外修改）
      try {
        gl.bindTexture(gl.TEXTURE_2D, null);
      } catch (e) {
        try {
          gl.bindTexture(gl.TEXTURE_2D, 0);
        } catch (e2) {
          // 忽略解绑纹理失败
        }
      }

      // 加载并编译着色器（可选，如果失败不影响基本渲染）
      try {
        await _loadShaders(gl);
      } catch (e) {
        debugPrint('⚠️ [OpenGLRenderService] 着色器加载失败，将使用基本渲染: $e');
      }

      // 初始化相机控制器
      _cameraController = CameraController();

      debugPrint('✅ [OpenGLRenderService] 渲染器初始化成功');
    } catch (e, stackTrace) {
      debugPrint('❌ [OpenGLRenderService] 渲染器初始化失败: $e');
      debugPrint('堆栈跟踪: $stackTrace');
      rethrow;
    }
  }

  /// 加载着色器
  Future<void> _loadShaders(dynamic gl) async {
    try {
      debugPrint('🔄 [OpenGLRenderService] 加载着色器...');

      // 加载顶点着色器
      String vertexShaderSource;
      try {
        vertexShaderSource =
            await rootBundle.loadString('assets/shaders/terrain_vertex.glsl');
      } catch (e) {
        // 如果文件不存在，使用内嵌着色器代码
        debugPrint('⚠️ [OpenGLRenderService] 无法加载着色器文件，使用内嵌代码: $e');
        vertexShaderSource = _getDefaultVertexShader();
      }
      _vertexShader = _compileShader(gl, gl.VERTEX_SHADER, vertexShaderSource);

      // 加载片段着色器
      String fragmentShaderSource;
      try {
        fragmentShaderSource =
            await rootBundle.loadString('assets/shaders/terrain_fragment.glsl');
      } catch (e) {
        debugPrint('⚠️ [OpenGLRenderService] 无法加载片段着色器文件，使用内嵌代码: $e');
        fragmentShaderSource = _getDefaultFragmentShader();
      }
      _fragmentShader =
          _compileShader(gl, gl.FRAGMENT_SHADER, fragmentShaderSource);

      // 创建着色器程序（flutter_gl可能返回对象）
      _shaderProgram = gl.createProgram();
      if (_shaderProgram == null) {
        throw Exception('无法创建着色器程序');
      }
      if (_vertexShader == null || _fragmentShader == null) {
        throw Exception('着色器未编译');
      }
      gl.attachShader(_shaderProgram, _vertexShader);
      gl.attachShader(_shaderProgram, _fragmentShader);
      gl.linkProgram(_shaderProgram);

      // 检查链接状态
      final linkStatus = gl.getProgramParameter(_shaderProgram, gl.LINK_STATUS);
      if (linkStatus == null || linkStatus == 0) {
        final infoLog = gl.getProgramInfoLog(_shaderProgram);
        throw Exception('着色器程序链接失败: $infoLog');
      }

      // 获取统一变量位置（getUniformLocation可能返回-1或null，需要处理）
      _uModelMatrixLoc =
          _getUniformLocation(gl, _shaderProgram, 'uModelMatrix');
      _uViewMatrixLoc = _getUniformLocation(gl, _shaderProgram, 'uViewMatrix');
      _uProjectionMatrixLoc =
          _getUniformLocation(gl, _shaderProgram, 'uProjectionMatrix');
      _uNormalMatrixLoc =
          _getUniformLocation(gl, _shaderProgram, 'uNormalMatrix');
      _uTerrainTextureLoc =
          _getUniformLocation(gl, _shaderProgram, 'uTerrainTexture');
      _uLightDirectionLoc =
          _getUniformLocation(gl, _shaderProgram, 'uLightDirection');
      _uLightColorLoc = _getUniformLocation(gl, _shaderProgram, 'uLightColor');
      _uAmbientStrengthLoc =
          _getUniformLocation(gl, _shaderProgram, 'uAmbientStrength');
      _uDiffuseStrengthLoc =
          _getUniformLocation(gl, _shaderProgram, 'uDiffuseStrength');
      _uUseTextureLoc = _getUniformLocation(gl, _shaderProgram, 'uUseTexture');

      debugPrint('✅ [OpenGLRenderService] 着色器加载成功');
    } catch (e, stackTrace) {
      debugPrint('❌ [OpenGLRenderService] 着色器加载失败: $e');
      debugPrint('堆栈跟踪: $stackTrace');
      // 着色器加载失败不影响基本渲染，继续执行
    }
  }

  /// 编译着色器
  dynamic _compileShader(dynamic gl, int type, String source) {
    final shader = gl.createShader(type);
    if (shader == null) {
      throw Exception('无法创建着色器');
    }
    gl.shaderSource(shader, source);
    gl.compileShader(shader);

    // 检查编译状态
    final compileStatus = gl.getShaderParameter(shader, gl.COMPILE_STATUS);
    if (compileStatus == null || compileStatus == 0) {
      final infoLog = gl.getShaderInfoLog(shader);
      gl.deleteShader(shader);
      throw Exception('着色器编译失败: $infoLog');
    }

    return shader;
  }

  /// 将Float64List转换为Float32List（OpenGL ES需要Float32）
  Float32List _toFloat32List(Float64List float64List) {
    return Float32List.fromList(float64List);
  }

  /// 获取统一变量位置（处理null和-1的情况）
  dynamic _getUniformLocation(dynamic gl, dynamic program, String name) {
    try {
      final location = gl.getUniformLocation(program, name);
      // getUniformLocation可能返回null、-1或一个对象（取决于实现）
      if (location == null) {
        debugPrint('⚠️ [OpenGLRenderService] 统一变量不存在: $name');
        return null;
      }
      // 如果返回的是数字，检查是否为-1或负数（无效值）
      if (location is int && (location == -1 || location < 0)) {
        debugPrint('⚠️ [OpenGLRenderService] 统一变量位置无效: $name (值: $location)');
        return null;
      }
      // 返回原始值（可能是int或对象）
      return location;
    } catch (e) {
      debugPrint('⚠️ [OpenGLRenderService] 获取统一变量位置失败: $name, $e');
      return null;
    }
  }

  /// 验证统一变量位置是否有效
  bool _isValidUniformLocation(dynamic location) {
    if (location == null) {
      return false;
    }
    // 如果是int类型，检查是否为负数或-1（无效值）
    if (location is int) {
      return location >= 0;
    }
    // 如果是其他类型（对象），假设有效
    return true;
  }

  /// 检查OpenGL错误
  void _checkGLError(String operation) {
    final gl = _glService.gl;
    if (gl == null) return;

    try {
      // 添加额外的空值检查
      if (gl.getError == null) {
        return; // 如果getError方法不可用，直接返回
      }

      final error = gl.getError();
      if (error != null && error != gl.NO_ERROR) {
        final errorName = _getGLErrorName(error);
        debugPrint(
            '❌ [OpenGLRenderService] OpenGL错误 ($operation): $errorName ($error)');
      }
    } catch (e) {
      // getError可能在某些情况下不可用或导致问题，静默处理
      // 不打印错误，避免日志过多
    }
  }

  /// 获取OpenGL错误名称
  String _getGLErrorName(dynamic error) {
    final gl = _glService.gl;
    if (gl == null) return 'Unknown';

    try {
      // OpenGL ES错误代码
      if (error == 0x0500) return 'GL_INVALID_ENUM';
      if (error == 0x0501) return 'GL_INVALID_VALUE';
      if (error == 0x0502) return 'GL_INVALID_OPERATION';
      if (error == 0x0503) return 'GL_OUT_OF_MEMORY';
      if (error == 0x0505) return 'GL_INVALID_FRAMEBUFFER_OPERATION';
      return 'Unknown($error)';
    } catch (e) {
      return 'Unknown($error)';
    }
  }

  /// 获取帧缓冲状态名称
  String _getFramebufferStatusName(dynamic status) {
    final gl = _glService.gl;
    if (gl == null) return 'Unknown';

    try {
      // OpenGL ES帧缓冲状态代码
      if (status == gl.FRAMEBUFFER_COMPLETE) return 'FRAMEBUFFER_COMPLETE';
      if (status == gl.FRAMEBUFFER_INCOMPLETE_ATTACHMENT)
        return 'FRAMEBUFFER_INCOMPLETE_ATTACHMENT';
      if (status == gl.FRAMEBUFFER_INCOMPLETE_MISSING_ATTACHMENT)
        return 'FRAMEBUFFER_INCOMPLETE_MISSING_ATTACHMENT';
      if (status == gl.FRAMEBUFFER_INCOMPLETE_DIMENSIONS)
        return 'FRAMEBUFFER_INCOMPLETE_DIMENSIONS';
      if (status == gl.FRAMEBUFFER_UNSUPPORTED)
        return 'FRAMEBUFFER_UNSUPPORTED';
      return 'Unknown($status)';
    } catch (e) {
      return 'Unknown($status)';
    }
  }

  /// 获取默认顶点着色器（内嵌代码）
  String _getDefaultVertexShader() {
    return '''
#version 300 es
layout(location = 0) in vec3 aPosition;
layout(location = 1) in vec2 aTexCoord;
layout(location = 2) in vec3 aNormal;
out vec2 vTexCoord;
out vec3 vNormal;
out vec3 vPosition;
uniform mat4 uModelMatrix;
uniform mat4 uViewMatrix;
uniform mat4 uProjectionMatrix;
uniform mat4 uNormalMatrix;
void main() {
    vec4 worldPos = uModelMatrix * vec4(aPosition, 1.0);
    vec4 viewPos = uViewMatrix * worldPos;
    gl_Position = uProjectionMatrix * viewPos;
    vTexCoord = aTexCoord;
    vNormal = normalize(mat3(uNormalMatrix) * aNormal);
    vPosition = viewPos.xyz;
}
''';
  }

  /// 获取默认片段着色器（内嵌代码）
  String _getDefaultFragmentShader() {
    return '''
#version 300 es
precision mediump float;
in vec2 vTexCoord;
in vec3 vNormal;
in vec3 vPosition;
out vec4 fragColor;
uniform vec3 uLightDirection;
uniform vec3 uLightColor;
uniform float uAmbientStrength;
uniform float uDiffuseStrength;
uniform bool uUseTexture;
void main() {
    vec3 normal = normalize(vNormal);
    vec3 lightDir = normalize(-uLightDirection);
    float diff = max(dot(normal, lightDir), 0.0);
    vec3 diffuse = uDiffuseStrength * diff * uLightColor;
    vec3 ambient = uAmbientStrength * uLightColor;
    vec3 baseColor = vec3(0.2, 0.6, 0.2);
    vec3 finalColor = (ambient + diffuse) * baseColor;
    fragColor = vec4(finalColor, 1.0);
}
''';
  }

  /// 设置相机控制器
  void setCameraController(CameraController controller) {
    _cameraController = controller;
  }

  /// 获取相机控制器
  CameraController? get cameraController => _cameraController;

  /// 加载地形数据
  void loadTerrain(TerrainRegion terrainRegion) {
    try {
      debugPrint('🔄 [OpenGLRenderService] 开始加载地形数据...');
      debugPrint(
          '   地形区域: ${terrainRegion.resolutionX}x${terrainRegion.resolutionY}');

      // 估算内存使用
      final gridSize = terrainRegion.resolutionX * terrainRegion.resolutionY;
      final estimatedMemoryMB =
          (gridSize * 8 * 2) / (1024 * 1024); // 顶点数据 + 索引数据
      debugPrint('   💾 估算GPU内存使用: ${estimatedMemoryMB.toStringAsFixed(2)} MB');

      _terrainRegion = terrainRegion;
      _generateTerrainGeometry();
      _uploadTerrainToGPU();

      debugPrint('✅ [OpenGLRenderService] 地形数据加载完成');
    } catch (e, stackTrace) {
      debugPrint('❌ [OpenGLRenderService] 加载地形数据失败: $e');
      debugPrint('堆栈跟踪: $stackTrace');
      rethrow;
    }
  }

  /// 设置轨迹点
  void setTrajectoryPoints(List<vm.Vector3> points) {
    _trajectoryPoints = points;
    _uploadTrajectoryToGPU();
  }

  /// 上传轨迹数据到GPU
  void _uploadTrajectoryToGPU() {
    if (_trajectoryPoints == null || _trajectoryPoints!.isEmpty) {
      return;
    }

    final gl = _glService.gl;
    if (gl == null) {
      return;
    }

    try {
      _checkGLError(AppText.ui('上传轨迹数据前'));

      // 创建轨迹VAO
      _trajectoryVao = gl.createVertexArray();
      if (_trajectoryVao == null) {
        throw Exception('无法创建轨迹VAO');
      }
      gl.bindVertexArray(_trajectoryVao);
      _checkGLError(AppText.ui('创建轨迹VAO'));

      // 创建轨迹VBO
      final trajectoryVbo = gl.createBuffer();
      if (trajectoryVbo == null) {
        throw Exception('无法创建轨迹VBO');
      }
      gl.bindBuffer(gl.ARRAY_BUFFER, trajectoryVbo);
      _checkGLError(AppText.ui('绑定轨迹VBO'));

      // 使用NativeArray上传轨迹数据
      final pointCount = _trajectoryPoints!.length;
      final floatCount = pointCount * 3; // 每个点3个float (x, y, z)

      if (_trajectoryNativeArray == null ||
          _trajectoryNativeArray!.length < floatCount) {
        _trajectoryNativeArray = Float32Array(floatCount);
        debugPrint('📦 [OpenGLRenderService] 创建轨迹NativeArray: $floatCount 个元素');
      }

      // 填充轨迹数据
      int idx = 0;
      for (final point in _trajectoryPoints!) {
        _trajectoryNativeArray![idx++] = point.x;
        _trajectoryNativeArray![idx++] = point.y;
        _trajectoryNativeArray![idx++] = point.z;
      }

      // 尝试多种bufferData调用方式（Windows平台兼容性）
      final trajectoryBytes = floatCount * 4; // Float32 = 4 bytes
      try {
        // 方案1：直接传递NativeArray（推荐）
        gl.bufferData(gl.ARRAY_BUFFER, _trajectoryNativeArray!, gl.STATIC_DRAW);
        _checkGLError(AppText.ui('上传轨迹数据（方案1：直接传递NativeArray）'));
      } catch (e1) {
        try {
          // 方案2：显式传递大小和NativeArray（Windows平台可能需要）
          gl.bufferData(gl.ARRAY_BUFFER, trajectoryBytes,
              _trajectoryNativeArray!, gl.STATIC_DRAW);
          _checkGLError(AppText.ui('上传轨迹数据（方案2：显式大小+NativeArray）'));
        } catch (e2) {
          // 方案3：回退到TypedData
          debugPrint('⚠️ [OpenGLRenderService] NativeArray不可用，回退到TypedData');
          debugPrint('   错误1: $e1');
          debugPrint('   错误2: $e2');
          final trajectoryData = <double>[];
          for (final point in _trajectoryPoints!) {
            trajectoryData.addAll([point.x, point.y, point.z]);
          }
          final trajectoryBuffer = Float32List.fromList(trajectoryData);
          gl.bufferData(gl.ARRAY_BUFFER, trajectoryBuffer.lengthInBytes,
              trajectoryBuffer, gl.STATIC_DRAW);
          _checkGLError(AppText.ui('上传轨迹数据（方案3：TypedData）'));
        }
      }

      // 设置顶点属性（仅位置）
      gl.vertexAttribPointer(0, 3, gl.FLOAT, false, 3 * 4, 0);
      gl.enableVertexAttribArray(0);
      _checkGLError(AppText.ui('设置轨迹顶点属性'));

      // 解绑VAO（Windows平台可能不支持null，尝试使用0或跳过）
      try {
        gl.bindVertexArray(null);
      } catch (e) {
        // Windows平台可能不支持bindVertexArray(null)，尝试使用0
        try {
          gl.bindVertexArray(0);
        } catch (e2) {
          // 如果都不支持，跳过解绑（某些平台可能不需要显式解绑）
          debugPrint('⚠️ [OpenGLRenderService] 无法解绑VAO: $e2');
        }
      }

      debugPrint('✅ [OpenGLRenderService] 轨迹数据已上传到GPU: $pointCount 个点');
    } catch (e, stackTrace) {
      debugPrint('❌ [OpenGLRenderService] 上传轨迹数据失败: $e');
      debugPrint('堆栈跟踪: $stackTrace');
      _checkGLError(AppText.ui('上传轨迹数据失败后'));
    }
  }

  /// 生成地形几何体
  void _generateTerrainGeometry() {
    if (_terrainRegion == null) {
      return;
    }

    final region = _terrainRegion!;
    final gridX = region.resolutionX;
    final gridY = region.resolutionY;

    // 生成顶点
    _vertexBuffer = [];
    final scale = 111000.0; // 1度约等于111km
    final centerLat = (region.minLat + region.maxLat) / 2;
    final centerLon = (region.minLon + region.maxLon) / 2;

    for (int y = 0; y < gridY; y++) {
      for (int x = 0; x < gridX; x++) {
        final lat =
            region.minLat + (y / (gridY - 1)) * (region.maxLat - region.minLat);
        final lon =
            region.minLon + (x / (gridX - 1)) * (region.maxLon - region.minLon);
        final elevation = region.elevationGrid[y][x];

        // 转换为3D坐标（相对于中心点）
        final xPos = (lon - centerLon) * scale;
        final yPos = elevation;
        final zPos = -(lat - centerLat) * scale;

        // 顶点位置
        _vertexBuffer!.addAll([xPos, yPos, zPos]);

        // UV坐标
        _vertexBuffer!.addAll([x / (gridX - 1), y / (gridY - 1)]);

        // 法线（暂时设为向上，后续计算）
        _vertexBuffer!.addAll([0.0, 1.0, 0.0]);
      }
    }

    // 生成索引
    _indexBuffer = [];
    for (int y = 0; y < gridY - 1; y++) {
      for (int x = 0; x < gridX - 1; x++) {
        final i = y * gridX + x;

        // 第一个三角形
        _indexBuffer!.addAll([i, i + 1, i + gridX]);

        // 第二个三角形
        _indexBuffer!.addAll([i + 1, i + gridX + 1, i + gridX]);
      }
    }

    debugPrint('✅ [OpenGLRenderService] 地形几何体生成完成');
    debugPrint('   顶点数: ${_vertexBuffer!.length ~/ 8}');
    debugPrint('   索引数: ${_indexBuffer!.length}');
  }

  /// 上传地形数据到GPU
  void _uploadTerrainToGPU() {
    if (_vertexBuffer == null || _indexBuffer == null) {
      return;
    }

    final gl = _glService.gl;
    if (gl == null) {
      return;
    }

    try {
      // 检查OpenGL错误
      _checkGLError(AppText.ui('上传地形数据前'));

      // 创建VAO
      _vao = gl.createVertexArray();
      if (_vao == null) {
        throw Exception('无法创建VAO');
      }
      gl.bindVertexArray(_vao);
      _checkGLError(AppText.ui('创建VAO'));

      // 创建VBO
      _vbo = gl.createBuffer();
      if (_vbo == null) {
        throw Exception('无法创建VBO');
      }
      gl.bindBuffer(gl.ARRAY_BUFFER, _vbo);
      _checkGLError(AppText.ui('绑定VBO'));

      // 使用NativeArray上传顶点数据（避免FFI内存拷贝）
      final vertexCount = _vertexBuffer!.length;
      if (_vertexNativeArray == null ||
          _vertexNativeArray!.length < vertexCount) {
        _vertexNativeArray = Float32Array(vertexCount);
        debugPrint(
            '📦 [OpenGLRenderService] 创建顶点NativeArray: $vertexCount 个元素');
      }

      // 填充NativeArray数据
      for (int i = 0; i < vertexCount; i++) {
        _vertexNativeArray![i] = _vertexBuffer![i];
      }

      // 尝试多种bufferData调用方式（Windows平台兼容性）
      // Windows平台可能需要4个参数：target, size, data, usage
      final vertexBytes = vertexCount * 4; // Float32 = 4 bytes
      try {
        // 方案1：直接传递NativeArray（推荐）
        gl.bufferData(gl.ARRAY_BUFFER, _vertexNativeArray!, gl.STATIC_DRAW);
        _checkGLError(AppText.ui('上传顶点数据（方案1：直接传递NativeArray）'));
      } catch (e1) {
        try {
          // 方案2：显式传递大小和NativeArray（Windows平台可能需要）
          gl.bufferData(gl.ARRAY_BUFFER, vertexBytes, _vertexNativeArray!,
              gl.STATIC_DRAW);
          _checkGLError(AppText.ui('上传顶点数据（方案2：显式大小+NativeArray）'));
        } catch (e2) {
          // 方案3：回退到普通TypedData（如果NativeArray完全不可用）
          debugPrint('⚠️ [OpenGLRenderService] NativeArray不可用，回退到TypedData');
          debugPrint('   错误1: $e1');
          debugPrint('   错误2: $e2');
          final vertexData = Float32List.fromList(_vertexBuffer!);
          gl.bufferData(gl.ARRAY_BUFFER, vertexData.lengthInBytes, vertexData,
              gl.STATIC_DRAW);
          _checkGLError(AppText.ui('上传顶点数据（方案3：TypedData）'));
        }
      }

      // 设置顶点属性
      // 位置 (location 0)
      gl.vertexAttribPointer(0, 3, gl.FLOAT, false, 8 * 4, 0);
      gl.enableVertexAttribArray(0);

      // UV (location 1)
      gl.vertexAttribPointer(1, 2, gl.FLOAT, false, 8 * 4, 3 * 4);
      gl.enableVertexAttribArray(1);

      // 法线 (location 2)
      gl.vertexAttribPointer(2, 3, gl.FLOAT, false, 8 * 4, 5 * 4);
      gl.enableVertexAttribArray(2);
      _checkGLError(AppText.ui('设置顶点属性'));

      // 创建EBO
      _ebo = gl.createBuffer();
      if (_ebo == null) {
        throw Exception('无法创建EBO');
      }
      gl.bindBuffer(gl.ELEMENT_ARRAY_BUFFER, _ebo);
      _checkGLError(AppText.ui('绑定EBO'));

      // 使用NativeArray上传索引数据
      final indexCount = _indexBuffer!.length;
      if (_indexNativeArray == null || _indexNativeArray!.length < indexCount) {
        _indexNativeArray = Uint16Array(indexCount);
        debugPrint('📦 [OpenGLRenderService] 创建索引NativeArray: $indexCount 个元素');
      }

      // 填充索引数据
      for (int i = 0; i < indexCount; i++) {
        _indexNativeArray![i] = _indexBuffer![i];
      }

      // 尝试多种bufferData调用方式（Windows平台兼容性）
      final indexBytes = indexCount * 2; // Uint16 = 2 bytes
      try {
        // 方案1：直接传递NativeArray（推荐）
        gl.bufferData(
            gl.ELEMENT_ARRAY_BUFFER, _indexNativeArray!, gl.STATIC_DRAW);
        _checkGLError(AppText.ui('上传索引数据（方案1：直接传递NativeArray）'));
      } catch (e1) {
        try {
          // 方案2：显式传递大小和NativeArray（Windows平台可能需要）
          gl.bufferData(gl.ELEMENT_ARRAY_BUFFER, indexBytes, _indexNativeArray!,
              gl.STATIC_DRAW);
          _checkGLError(AppText.ui('上传索引数据（方案2：显式大小+NativeArray）'));
        } catch (e2) {
          // 方案3：回退到TypedData
          debugPrint('⚠️ [OpenGLRenderService] NativeArray不可用，回退到TypedData');
          debugPrint('   错误1: $e1');
          debugPrint('   错误2: $e2');
          final indexData = Uint16List.fromList(_indexBuffer!);
          gl.bufferData(gl.ELEMENT_ARRAY_BUFFER, indexData.lengthInBytes,
              indexData, gl.STATIC_DRAW);
          _checkGLError(AppText.ui('上传索引数据（方案3：TypedData）'));
        }
      }

      // 解绑VAO（Windows平台可能不支持null，尝试使用0或跳过）
      try {
        gl.bindVertexArray(null);
      } catch (e) {
        // Windows平台可能不支持bindVertexArray(null)，尝试使用0
        try {
          gl.bindVertexArray(0);
        } catch (e2) {
          // 如果都不支持，跳过解绑（某些平台可能不需要显式解绑）
          debugPrint('⚠️ [OpenGLRenderService] 无法解绑VAO: $e2');
        }
      }

      debugPrint('✅ [OpenGLRenderService] 地形数据已上传到GPU');
      debugPrint('   顶点数: ${vertexCount ~/ 8}, 索引数: $indexCount');
    } catch (e, stackTrace) {
      debugPrint('❌ [OpenGLRenderService] 上传地形数据失败: $e');
      debugPrint('堆栈跟踪: $stackTrace');
      _checkGLError(AppText.ui('上传地形数据失败后'));
    }

    // 记录上传完成后的内存估算
    if (_vertexNativeArray != null && _indexNativeArray != null) {
      final vertexSize = _vertexNativeArray!.length * 8; // double = 8 bytes
      final indexSize = _indexNativeArray!.length * 2; // short = 2 bytes
      final totalSizeMB = (vertexSize + indexSize) / (1024 * 1024);
      debugPrint(
          '   💾 GPU内存使用: ${totalSizeMB.toStringAsFixed(2)} MB (顶点: ${(vertexSize / 1024 / 1024).toStringAsFixed(2)} MB, 索引: ${(indexSize / 1024 / 1024).toStringAsFixed(2)} MB)');
    }
  }

  /// 开始渲染循环
  void startRenderLoop() {
    if (_isRendering) {
      debugPrint('⚠️ [OpenGLRenderService] 渲染循环已在运行');
      return;
    }

    // 验证初始化状态
    if (!_glService.isInitialized) {
      debugPrint('❌ [OpenGLRenderService] GL服务未初始化，无法启动渲染循环');
      return;
    }

    if (_fbo == null || _texture == null || _glService.textureId == null) {
      debugPrint('❌ [OpenGLRenderService] 关键资源缺失，无法启动渲染循环');
      debugPrint('   FBO: $_fbo, 纹理: $_texture, 纹理ID: ${_glService.textureId}');
      return;
    }

    _isRendering = true;
    _frameCount = 0;
    _skipCount = 0;
    _fpsFrameCount = 0;
    _lastFpsCheckTime = DateTime.now();
    _actualFps = 0.0;

    _renderTimer =
        Timer.periodic(Duration(milliseconds: 1000 ~/ _fps), (timer) {
      if (!_isRendering) {
        timer.cancel();
        return;
      }
      try {
        // 性能监控：记录渲染开始时间
        _lastRenderStartTime = DateTime.now();

        // 添加额外的安全检查
        if (!_glService.isInitialized || _glService.gl == null) {
          if (_frameCount % 300 == 0) {
            debugPrint('⚠️ [OpenGLRenderService] GL服务未初始化，跳过渲染');
          }
          _skipCount++;
          return;
        }

        // 确保在渲染前所有资源都准备好
        if (_fbo == null || _texture == null || _glService.textureId == null) {
          if (_frameCount % 300 == 0) {
            debugPrint('⚠️ [OpenGLRenderService] 关键资源缺失，跳过渲染');
            debugPrint(
                '   FBO: $_fbo, 纹理: $_texture, 纹理ID: ${_glService.textureId}');
          }
          _skipCount++;
          return;
        }

        renderFrame();
        _frameCount++;
        _fpsFrameCount++;

        // 性能监控：计算渲染耗时
        if (_lastRenderStartTime != null) {
          final renderDuration =
              DateTime.now().difference(_lastRenderStartTime!);
          _lastRenderTime = renderDuration.inMicroseconds / 1000.0; // 转换为毫秒
        }

        // 性能监控：每秒计算一次实际FPS
        final now = DateTime.now();
        if (_lastFpsCheckTime != null) {
          final elapsed = now.difference(_lastFpsCheckTime!);
          if (elapsed.inSeconds >= 1) {
            _actualFps = _fpsFrameCount / elapsed.inSeconds;
            _fpsFrameCount = 0;
            _lastFpsCheckTime = now;

            // 每60秒打印一次性能统计
            if (_frameCount % (60 * _fps) == 0) {
              debugPrint('📊 [OpenGLRenderService] 性能统计:');
              debugPrint(
                  '   目标FPS: $_fps, 实际FPS: ${_actualFps.toStringAsFixed(1)}');
              debugPrint('   渲染耗时: ${_lastRenderTime.toStringAsFixed(2)}ms');
              debugPrint('   总帧数: $_frameCount, 跳过: $_skipCount');
            }
          }
        } else {
          _lastFpsCheckTime = now;
        }
      } catch (e, stackTrace) {
        debugPrint('❌ [OpenGLRenderService] 渲染循环异常: $e');
        debugPrint('堆栈跟踪: $stackTrace');
        _skipCount++;

        // 如果连续失败太多次，可能需要停止
        if (_skipCount > 100 && _skipCount % 50 == 0) {
          debugPrint('⚠️ [OpenGLRenderService] 渲染连续失败 $_skipCount 次，考虑检查资源状态');
        }
      }
    });

    debugPrint('✅ [OpenGLRenderService] 渲染循环已启动 (FPS: $_fps)');
  }

  /// 停止渲染循环
  void stopRenderLoop() {
    _isRendering = false;
    _renderTimer?.cancel();
    _renderTimer = null;
    debugPrint('✅ [OpenGLRenderService] 渲染循环已停止');
  }

  /// 重启渲染循环
  void _restartRenderLoop() {
    stopRenderLoop();
    startRenderLoop();
  }

  /// 渲染一帧
  void renderFrame() {
    // 添加全局异常捕获，防止崩溃
    try {
      // 检查服务状态
      if (!_glService.isInitialized) {
        if (_frameCount == 0 || _frameCount % 300 == 0) {
          debugPrint('⚠️ [OpenGLRenderService] Flutter GL服务未初始化，跳过渲染');
        }
        return;
      }

      final gl = _glService.gl;
      if (gl == null) {
        if (_frameCount == 0 || _frameCount % 300 == 0) {
          debugPrint('⚠️ [OpenGLRenderService] OpenGL上下文为null，跳过渲染');
        }
        return;
      }

      // 检查是否有数据需要渲染
      if (_vao == null && _trajectoryVao == null) {
        // 没有地形和轨迹数据，跳过渲染
        if (++_skipCount % 60 == 0) {
          debugPrint('⚠️ [OpenGLRenderService] 无数据可渲染 (跳过帧: $_skipCount)');
        }
        return;
      }

      // 检查关键资源是否存在
      if (_fbo == null) {
        if (_frameCount == 0 || _frameCount % 300 == 0) {
          debugPrint('⚠️ [OpenGLRenderService] FBO为null，跳过渲染');
        }
        return;
      }

      if (_texture == null) {
        if (_frameCount == 0 || _frameCount % 300 == 0) {
          debugPrint('⚠️ [OpenGLRenderService] 纹理对象为null，跳过渲染');
        }
        return;
      }

      if (_glService.textureId == null) {
        if (_frameCount == 0 || _frameCount % 300 == 0) {
          debugPrint('⚠️ [OpenGLRenderService] Flutter纹理ID为null，跳过渲染');
        }
        return;
      }

      try {
        // 检查必要的OpenGL对象是否存在（已在外部检查，这里再次确认）
        if (_fbo == null || _texture == null || _glService.textureId == null) {
          if (_frameCount == 0 || _frameCount % 300 == 0) {
            debugPrint('⚠️ [OpenGLRenderService] 关键资源缺失，跳过渲染');
            debugPrint(
                '   FBO: $_fbo, 纹理: $_texture, 纹理ID: ${_glService.textureId}');
          }
          return;
        }

        _checkGLError(AppText.ui('渲染开始'));

        // 绑定帧缓冲
        gl.bindFramebuffer(gl.FRAMEBUFFER, _fbo);

        // 设置视口
        gl.viewport(0, 0, _glService.width, _glService.height);

        // 清除颜色和深度缓冲（使用非常明显的背景色以便调试）
        // 使用纯红色背景以便验证渲染是否工作（如果看到红色，说明渲染管道工作）
        gl.clearColor(1.0, 0.0, 0.0, 1.0); // 纯红色背景（非常明显，用于调试）
        gl.clear(gl.COLOR_BUFFER_BIT | gl.DEPTH_BUFFER_BIT);

        if (_frameCount == 1) {
          debugPrint('🎨 [OpenGLRenderService] 使用红色背景进行调试（如果看到红色，说明渲染管道工作）');
        }

        // 首次渲染时打印相机信息
        if (_frameCount == 1 && _cameraController != null) {
          final viewMatrix = _cameraController!.getViewMatrix();
          final projectionMatrix = _cameraController!.getProjectionMatrix(
            aspect: _glService.width / _glService.height,
          );
          debugPrint('📷 [OpenGLRenderService] 相机信息:');
          debugPrint('   位置: ${_cameraController!.position}');
          debugPrint('   目标: ${_cameraController!.target}');
          debugPrint('   距离: ${_cameraController!.distance}');
          debugPrint('   视口: ${_glService.width}x${_glService.height}');
        }

        // 启用深度测试
        gl.enable(gl.DEPTH_TEST);
        gl.depthFunc(gl.LEQUAL);

        // 使用着色器程序
        if (_shaderProgram != null) {
          gl.useProgram(_shaderProgram);

          // 设置统一变量
          if (_cameraController != null) {
            final viewMatrix = _cameraController!.getViewMatrix();
            final projectionMatrix = _cameraController!.getProjectionMatrix(
              aspect: _glService.width / _glService.height,
            );
            final modelMatrix = vm.Matrix4.identity();
            final normalMatrix = vm.Matrix4.identity(); // 简化：假设无缩放

            // 设置矩阵（需要转换为Float32List）
            // 添加有效性检查，避免传递null或无效值
            if (_isValidUniformLocation(_uViewMatrixLoc)) {
              try {
                gl.uniformMatrix4fv(
                    _uViewMatrixLoc, false, _toFloat32List(viewMatrix.storage));
              } catch (e) {
                debugPrint('⚠️ [OpenGLRenderService] 设置uViewMatrix失败: $e');
              }
            }
            if (_isValidUniformLocation(_uProjectionMatrixLoc)) {
              try {
                gl.uniformMatrix4fv(_uProjectionMatrixLoc, false,
                    _toFloat32List(projectionMatrix.storage));
              } catch (e) {
                debugPrint(
                    '⚠️ [OpenGLRenderService] 设置uProjectionMatrix失败: $e');
              }
            }
            if (_isValidUniformLocation(_uModelMatrixLoc)) {
              try {
                gl.uniformMatrix4fv(_uModelMatrixLoc, false,
                    _toFloat32List(modelMatrix.storage));
              } catch (e) {
                debugPrint('⚠️ [OpenGLRenderService] 设置uModelMatrix失败: $e');
              }
            }
            if (_isValidUniformLocation(_uNormalMatrixLoc)) {
              try {
                gl.uniformMatrix4fv(_uNormalMatrixLoc, false,
                    _toFloat32List(normalMatrix.storage));
              } catch (e) {
                debugPrint('⚠️ [OpenGLRenderService] 设置uNormalMatrix失败: $e');
              }
            }

            // 设置光照参数
            if (_isValidUniformLocation(_uLightDirectionLoc)) {
              try {
                gl.uniform3f(_uLightDirectionLoc, 0.5, 1.0, 0.5); // 从上方偏右
              } catch (e) {
                debugPrint('⚠️ [OpenGLRenderService] 设置uLightDirection失败: $e');
              }
            }
            if (_isValidUniformLocation(_uLightColorLoc)) {
              try {
                gl.uniform3f(_uLightColorLoc, 1.0, 1.0, 1.0); // 白色光
              } catch (e) {
                debugPrint('⚠️ [OpenGLRenderService] 设置uLightColor失败: $e');
              }
            }
            if (_isValidUniformLocation(_uAmbientStrengthLoc)) {
              try {
                gl.uniform1f(_uAmbientStrengthLoc, 0.3); // 环境光强度
              } catch (e) {
                debugPrint('⚠️ [OpenGLRenderService] 设置uAmbientStrength失败: $e');
              }
            }
            if (_isValidUniformLocation(_uDiffuseStrengthLoc)) {
              try {
                gl.uniform1f(_uDiffuseStrengthLoc, 0.7); // 漫反射强度
              } catch (e) {
                debugPrint('⚠️ [OpenGLRenderService] 设置uDiffuseStrength失败: $e');
              }
            }
            if (_isValidUniformLocation(_uUseTextureLoc)) {
              try {
                gl.uniform1i(_uUseTextureLoc, 0); // 暂时不使用纹理
              } catch (e) {
                debugPrint('⚠️ [OpenGLRenderService] 设置uUseTexture失败: $e');
              }
            }
          }
        }

        // 渲染地形（如果有）
        if (_vao != null &&
            _ebo != null &&
            _indexBuffer != null &&
            _indexBuffer!.isNotEmpty) {
          gl.bindVertexArray(_vao);
          final indexCount = _indexBuffer!.length;
          gl.drawElements(
            gl.TRIANGLES,
            indexCount,
            gl.UNSIGNED_SHORT,
            0,
          );
          _checkGLError(AppText.ui('绘制地形'));
          // 首次渲染时打印调试信息
          if (_frameCount == 1) {
            debugPrint('✅ [OpenGLRenderService] 首次渲染地形: $indexCount 个索引');
          }
          // 解绑VAO（Windows平台可能不支持null）
          try {
            gl.bindVertexArray(null);
          } catch (e) {
            try {
              gl.bindVertexArray(0);
            } catch (e2) {
              // 跳过解绑
            }
          }
        }

        // 渲染轨迹（如果有）
        if (_trajectoryVao != null &&
            _trajectoryPoints != null &&
            _trajectoryPoints!.isNotEmpty) {
          // 使用简单的线条着色器
          gl.bindVertexArray(_trajectoryVao);
          final trajectoryCount = _trajectoryPoints!.length;
          gl.drawArrays(gl.LINE_STRIP, 0, trajectoryCount);
          _checkGLError(AppText.ui('绘制轨迹'));
          // 解绑VAO（Windows平台可能不支持null）
          try {
            gl.bindVertexArray(null);
          } catch (e) {
            try {
              gl.bindVertexArray(0);
            } catch (e2) {
              // 跳过解绑
            }
          }
        }

        // 解绑着色器程序（Windows平台可能不支持null，使用0）
        if (_shaderProgram != null) {
          try {
            gl.useProgram(null);
          } catch (e) {
            try {
              gl.useProgram(0);
            } catch (e2) {
              // 跳过解绑
              debugPrint('⚠️ [OpenGLRenderService] 无法解绑着色器程序: $e2');
            }
          }
        }

        // 关键步骤：确保所有渲染命令完成后再更新纹理
        // 参考flutter_gl官方示例，必须在渲染完成后调用gl.finish()或gl.flush()
        try {
          gl.finish(); // 等待所有OpenGL命令完成（阻塞直到完成）
        } catch (e) {
          // 如果finish不可用，尝试flush（非阻塞）
          try {
            gl.flush();
          } catch (e2) {
            debugPrint('⚠️ [OpenGLRenderService] 无法调用gl.finish或gl.flush: $e2');
          }
        }
        _checkGLError(AppText.ui('完成渲染命令'));

        // 解绑帧缓冲（Windows平台可能不支持null，使用0）
        try {
          gl.bindFramebuffer(gl.FRAMEBUFFER, null);
          _checkGLError(AppText.ui('解绑帧缓冲'));
        } catch (e) {
          try {
            gl.bindFramebuffer(gl.FRAMEBUFFER, 0);
            _checkGLError(AppText.ui('解绑帧缓冲（使用0）'));
          } catch (e2) {
            debugPrint('⚠️ [OpenGLRenderService] 无法解绑帧缓冲: $e2');
          }
        }

        // 更新纹理（关键步骤：通知Flutter纹理已更新）
        // 根据flutter_gl官方示例，updateTexture需要传递Flutter纹理ID，而不是OpenGL纹理对象
        // Flutter纹理ID是flutter_gl在初始化时注册的，用于Texture widget显示
        // OpenGL纹理对象（_texture）是用于FBO渲染的，不应该传递给updateTexture
        if (_glService.textureId != null) {
          try {
            // 添加详细的调试日志（仅前几帧）
            if (_frameCount <= 3) {
              debugPrint(
                  '🔄 [OpenGLRenderService] 准备调用updateTexture (帧: $_frameCount)');
              debugPrint('   Flutter纹理ID: ${_glService.textureId}');
              debugPrint('   GL服务初始化状态: ${_glService.isInitialized}');
            }

            // 调用updateTexture通知Flutter纹理已更新
            _glService.updateTexture(_glService.textureId!);

            // 添加调用后的日志（仅前几帧）
            if (_frameCount <= 3) {
              debugPrint(
                  '✅ [OpenGLRenderService] updateTexture调用成功 (帧: $_frameCount)');
            }
          } catch (e, stackTrace) {
            debugPrint('❌ [OpenGLRenderService] updateTexture调用失败: $e');
            debugPrint('堆栈跟踪: $stackTrace');
            debugPrint('   帧计数: $_frameCount');
            debugPrint('   纹理ID: ${_glService.textureId}');
            debugPrint('   GL服务状态: ${_glService.isInitialized}');

            // 不重新抛出异常，避免崩溃，但记录错误
          }
        } else {
          if (_frameCount % 300 == 0) {
            debugPrint('❌ [OpenGLRenderService] Flutter纹理ID为null，无法更新纹理');
            debugPrint('   帧计数: $_frameCount');
            debugPrint('   GL服务状态: ${_glService.isInitialized}');
          }
        }

        // 每60帧打印一次调试信息（避免日志过多）
        if (_frameCount > 0 && _frameCount % 60 == 0) {
          debugPrint(
              '🔄 [OpenGLRenderService] 渲染统计 (帧: $_frameCount, 跳过: $_skipCount)');
          if (_actualFps > 0) {
            debugPrint(
                '   实际FPS: ${_actualFps.toStringAsFixed(1)}, 渲染耗时: ${_lastRenderTime.toStringAsFixed(2)}ms');
          }
        }

        // 首次渲染时打印详细信息
        if (_frameCount == 1) {
          try {
            debugPrint('✅ [OpenGLRenderService] 首次渲染完成');
            debugPrint('   OpenGL纹理对象: $_texture (用于FBO渲染)');
            debugPrint(
                '   Flutter纹理ID: ${_glService.textureId} (传递给updateTexture)');
            debugPrint('   视口尺寸: ${_glService.width}x${_glService.height}');
            debugPrint('   ✅ 修复：现在使用Flutter纹理ID而不是OpenGL纹理对象');
            debugPrint(
                '   ⚠️ 如果屏幕仍是黑色，可能是Impeller兼容性问题，尝试使用 --no-enable-impeller 运行');
          } catch (e, stackTrace) {
            debugPrint('❌ [OpenGLRenderService] 首次渲染日志输出失败: $e');
            debugPrint('堆栈跟踪: $stackTrace');
          }
        }

        _checkGLError(AppText.ui('渲染完成'));

        // 前几帧记录详细状态
        if (_frameCount <= 3) {
          debugPrint('✅ [OpenGLRenderService] 渲染完成 (帧: $_frameCount)');
          debugPrint(
              '   FBO: $_fbo, 纹理: $_texture, 纹理ID: ${_glService.textureId}');
          debugPrint('   VAO: $_vao, 轨迹VAO: $_trajectoryVao');
        }
      } catch (e, stackTrace) {
        debugPrint('❌ [OpenGLRenderService] 渲染内部异常: $e');
        debugPrint('   帧计数: $_frameCount');
        debugPrint('   堆栈跟踪: $stackTrace');
        // 记录当前状态
        debugPrint(
            '   当前状态: FBO=$_fbo, 纹理=$_texture, 纹理ID=${_glService.textureId}');
        _checkGLError(AppText.ui('渲染内部异常后'));
        // 不重新抛出，继续运行
      }
    } catch (e, stackTrace) {
      // 外层异常捕获，防止整个渲染循环崩溃
      debugPrint('❌ [OpenGLRenderService] 渲染框架异常: $e');
      debugPrint('   帧计数: $_frameCount');
      debugPrint('   堆栈跟踪: $stackTrace');
      // 记录完整堆栈
      try {
        final currentStack = StackTrace.current;
        debugPrint('   当前调用栈: $currentStack');
      } catch (_) {
        // 忽略堆栈获取失败
      }
      // 不重新抛出，让渲染循环继续
    }
  }

  /// 清理资源
  void dispose() {
    stopRenderLoop();

    // 清理NativeArray（如果支持dispose方法）
    try {
      // NativeArray可能需要手动释放，但取决于具体实现
      _vertexNativeArray = null;
      _indexNativeArray = null;
      _trajectoryNativeArray = null;
    } catch (e) {
      debugPrint('⚠️ [OpenGLRenderService] 清理NativeArray时出错: $e');
    }

    final gl = _glService.gl;
    if (gl != null) {
      try {
        // 清理OpenGL资源（每个操作单独try-catch，避免一个失败影响其他）
        try {
          if (_vao != null) {
            gl.deleteVertexArray(_vao);
            _vao = null;
          }
        } catch (e) {
          debugPrint('⚠️ [OpenGLRenderService] 删除VAO失败: $e');
        }

        try {
          if (_vbo != null) {
            gl.deleteBuffer(_vbo);
            _vbo = null;
          }
        } catch (e) {
          debugPrint('⚠️ [OpenGLRenderService] 删除VBO失败: $e');
        }

        try {
          if (_ebo != null) {
            gl.deleteBuffer(_ebo);
            _ebo = null;
          }
        } catch (e) {
          debugPrint('⚠️ [OpenGLRenderService] 删除EBO失败: $e');
        }

        try {
          if (_trajectoryVao != null) {
            gl.deleteVertexArray(_trajectoryVao);
            _trajectoryVao = null;
          }
        } catch (e) {
          debugPrint('⚠️ [OpenGLRenderService] 删除轨迹VAO失败: $e');
        }

        try {
          if (_fbo != null) {
            gl.deleteFramebuffer(_fbo);
            _fbo = null;
          }
        } catch (e) {
          debugPrint('⚠️ [OpenGLRenderService] 删除FBO失败: $e');
        }

        try {
          if (_rbo != null) {
            gl.deleteRenderbuffer(_rbo);
            _rbo = null;
          }
        } catch (e) {
          debugPrint('⚠️ [OpenGLRenderService] 删除RBO失败: $e');
        }

        try {
          if (_texture != null) {
            gl.deleteTexture(_texture);
            _texture = null;
          }
        } catch (e) {
          debugPrint('⚠️ [OpenGLRenderService] 删除纹理失败: $e');
        }

        try {
          if (_shaderProgram != null) {
            gl.deleteProgram(_shaderProgram);
            _shaderProgram = null;
          }
        } catch (e) {
          debugPrint('⚠️ [OpenGLRenderService] 删除着色器程序失败: $e');
        }

        _checkGLError(AppText.ui('清理资源'));
        debugPrint('✅ [OpenGLRenderService] 资源已清理');
      } catch (e, stackTrace) {
        debugPrint('❌ [OpenGLRenderService] 清理资源时出错: $e');
        debugPrint('堆栈跟踪: $stackTrace');
      }
    }
  }
}
