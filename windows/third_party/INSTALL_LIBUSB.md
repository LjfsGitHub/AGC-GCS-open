# libusb 安装说明

## 已下载的文件
- `libusb-1.0.26-binaries.7z` - libusb 预编译二进制文件

## 安装步骤

### 方法 1：使用 7-Zip 解压（推荐）

1. 如果没有安装 7-Zip，请从 https://www.7-zip.org/ 下载并安装

2. 解压文件：
   - 右键点击 `libusb-1.0.26-binaries.7z`
   - 选择 "7-Zip" -> "Extract Here" 或 "Extract to libusb-1.0.26-binaries/"
   - 或者使用命令行：
     ```
     7z x libusb-1.0.26-binaries.7z -o. -y
     ```

3. 解压后会得到以下目录结构：
   ```
   libusb-1.0.26-binaries/
   ├── MS32/          (32位库)
   │   ├── dll/
   │   ├── lib/
   │   └── include/
   └── MS64/          (64位库，我们使用这个)
       ├── dll/
       │   └── libusb-1.0.dll
       ├── lib/
       │   └── libusb-1.0.lib
       └── include/
           └── libusb-1.0/
               └── libusb.h
   ```

4. 配置项目：
   - 将 `MS64` 目录重命名为 `libusb`，或复制 `MS64` 目录的内容到 `libusb` 目录
   - 最终目录结构应该是：
     ```
     windows/third_party/libusb/
     ├── dll/
     │   └── libusb-1.0.dll
     ├── lib/
     │   └── libusb-1.0.lib
     └── include/
         └── libusb-1.0/
             └── libusb.h
     ```

### 方法 2：使用在线解压工具

1. 访问在线 7z 解压工具（如 https://www.extract.me/）
2. 上传 `libusb-1.0.26-binaries.7z` 文件
3. 下载解压后的文件
4. 按照方法 1 的步骤 4 配置项目

### 方法 3：使用 WinRAR（如果已安装）

1. 右键点击 `libusb-1.0.26-binaries.7z`
2. 选择 "Extract to libusb-1.0.26-binaries/"
3. 按照方法 1 的步骤 4 配置项目

## 验证安装

完成上述步骤后，CMake 应该能够自动找到 libusb。重新运行构建命令：

```bash
flutter build windows
```

如果 CMake 成功找到 libusb，您会看到类似以下的消息：
```
STATUS Found libusb manually: .../libusb-1.0.lib
```

而不是警告消息。

## 注意事项

- 确保使用 `MS64` 目录（64位版本），因为 Windows 应用通常是 64 位的
- `libusb-1.0.dll` 需要在运行时可用，建议将其复制到应用程序的输出目录
- 如果编译成功但运行时出错，可能需要将 `libusb-1.0.dll` 复制到 `build/windows/x64/runner/Release/` 目录

