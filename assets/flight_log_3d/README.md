# 飞行日志3D视图 - Three.js离线支持

## 概述

3D视图使用Three.js库来渲染飞行轨迹。为了支持离线使用，可以将Three.js库下载到本地。

## 快速开始

### 方法1：使用下载脚本（推荐）

**Windows:**
```batch
download_threejs.bat
```

**Linux/Mac:**
```bash
chmod +x download_threejs.sh
./download_threejs.sh
```

**PowerShell (跨平台):**
```powershell
.\download_threejs.ps1
```

### 方法2：手动下载

1. 创建 `js` 目录：
   ```
   assets/flight_log_3d/js/
   ```

2. 下载以下文件到 `js` 目录：
   - **Three.js核心库**: https://cdnjs.cloudflare.com/ajax/libs/three.js/r128/three.min.js
     - 保存为: `js/three.min.js`
   
   - **OrbitControls**: https://cdn.jsdelivr.net/npm/three@0.128.0/examples/js/controls/OrbitControls.js
     - 保存为: `js/OrbitControls.js`

## 工作原理

`index.html` 文件会：
1. 首先尝试加载本地的 `js/three.min.js` 和 `js/OrbitControls.js`
2. 如果本地文件不存在或加载失败，自动回退到CDN
3. 这样即使没有下载Three.js，3D视图仍然可以工作（需要网络连接）

## 文件结构

```
assets/flight_log_3d/
├── index.html              # 主HTML文件
├── js/                     # Three.js库目录（需要下载）
│   ├── three.min.js       # Three.js核心库
│   └── OrbitControls.js   # 轨道控制器
├── download_threejs.bat   # Windows下载脚本
├── download_threejs.sh    # Linux/Mac下载脚本
├── download_threejs.ps1   # PowerShell下载脚本
└── README.md              # 本文件
```

## 注意事项

- 下载Three.js后，3D视图可以在完全离线的情况下工作
- 如果没有下载Three.js，3D视图仍然可以工作，但需要网络连接来加载CDN资源
- 确保 `pubspec.yaml` 中包含 `assets/flight_log_3d/` 目录（已包含）

## 故障排除

如果3D视图一直显示加载中：

1. **检查网络连接**：如果没有下载Three.js，需要网络连接
2. **检查文件是否存在**：确认 `js/three.min.js` 和 `js/OrbitControls.js` 存在
3. **查看浏览器控制台**：检查是否有JavaScript错误
4. **重新下载**：删除 `js` 目录，重新运行下载脚本
