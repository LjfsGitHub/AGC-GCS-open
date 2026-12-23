# 3D飞机模型在线资源使用指南

## 概述

3D视图现在支持从在线URL加载GLTF/GLB格式的飞机模型。如果在线模型加载失败，会自动回退到几何体模型。

## 使用方法

### 方法1：在代码中配置URL（推荐）

编辑 `assets/flight_log_3d/index.html` 文件，在 `modelPaths` 数组中添加模型URL：

```javascript
const modelPaths = [
    // 添加你的模型URL（按优先级排序）
    'https://your-cdn.com/models/aircraft.glb',
    'https://github.com/user/repo/raw/main/models/airplane.glb',
    // 本地路径
    'models/aircraft.glb',
    // ...
];
```

### 方法2：通过Flutter代码动态加载

在Dart代码中调用：

```dart
// 获取3D查看器实例
final viewer = FlightLog3DViewer(...);

// 从URL加载模型
viewer.loadAircraftModelFromUrl('https://your-url.com/model.glb');
```

## 推荐的免费模型资源

### 1. Three.js 官方示例
- URL: `https://raw.githubusercontent.com/mrdoob/three.js/dev/examples/models/gltf/Parrot.glb`
- 注意：这是无人机模型，非固定翼飞机

### 2. Sketchfab
- 网站：https://sketchfab.com
- 搜索：免费商用飞机模型（CC0或CC BY许可）
- 下载GLTF格式，上传到自己的CDN或GitHub

### 3. TurboSquid
- 网站：https://www.turbosquid.com
- 筛选：Free + GLTF格式
- 注意：需要确认License允许商用

### 4. Poly Haven / Poly Haven Models
- 网站：https://polyhaven.com/models
- 完全免费，CC0许可
- 需要自行上传模型文件到CDN

### 5. GitHub
- 搜索GitHub上的开源飞机模型项目
- 使用Raw URL格式：`https://raw.githubusercontent.com/user/repo/branch/path/model.glb`

## 技术要求

1. **格式要求**：
   - 支持GLTF 2.0格式（.gltf或.glb）
   - GLB格式更推荐（单个文件，包含所有资源）

2. **CORS要求**：
   - 模型所在的服务器必须允许跨域访问
   - GitHub Raw URLs通常支持CORS
   - 需要配置CDN的CORS策略

3. **文件大小**：
   - 建议模型文件小于5MB
   - 过大的模型会影响加载速度

4. **模型方向**：
   - 模型的机头应该朝向+X或+Z方向
   - 如果方向不对，代码会自动尝试调整

5. **缩放**：
   - 代码会自动检测模型尺寸并调整到合适大小（约2-5米）

## 注意事项

1. **网络依赖**：在线模型需要网络连接，首次加载可能较慢
2. **稳定性**：确保模型URL稳定可用，避免使用临时链接
3. **版权**：确保使用的模型有合法的使用许可
4. **性能**：过于复杂的模型可能影响性能，建议面数在5000以下

## 示例：使用GitHub作为CDN

1. 在GitHub上创建仓库
2. 上传GLB模型文件
3. 使用Raw URL：
   ```
   https://raw.githubusercontent.com/你的用户名/仓库名/分支名/路径/model.glb
   ```

## 故障排除

如果在线模型加载失败：
- 检查浏览器控制台的错误信息
- 确认URL可访问（在浏览器中直接打开URL测试）
- 检查CORS设置
- 系统会自动回退到几何体模型
