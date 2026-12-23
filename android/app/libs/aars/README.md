# threeegl.aar 文件说明

## 问题

`flutter_gl` 插件需要 `threeegl.aar` 文件才能编译。如果文件不存在或为空，会导致 Kotlin 编译错误。

## 解决方案

### 方法 1：手动下载（推荐）

1. 访问以下链接下载文件：
   ```
   https://github.com/wasabia/flutter_gl/raw/master/example/android/app/libs/aars/threeegl.aar
   ```

2. 将下载的文件保存到：
   ```
   android/app/libs/aars/threeegl.aar
   ```

3. 确保文件大小大于 0 字节

### 方法 2：使用脚本下载

运行以下命令：
```powershell
.\scripts\download_threeegl.ps1
```

### 方法 3：从 GitHub 克隆示例项目

```powershell
git clone https://github.com/wasabia/flutter_gl.git
Copy-Item flutter_gl\example\android\app\libs\aars\threeegl.aar -Destination android\app\libs\aars\threeegl.aar
```

## 注意

- 即使 Android 平台使用 WebView 方案（不需要 `threeegl` 运行时），编译时仍然需要此文件
- 如果文件为空（0 字节），构建仍会失败
- 文件下载后，重新运行构建命令即可
