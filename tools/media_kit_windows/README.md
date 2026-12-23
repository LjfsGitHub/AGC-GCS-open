# media_kit Windows 原生库（libmpv + ANGLE）

`media_kit_libs_windows_video` 在 CMake 配置阶段会从 GitHub 下载以下归档；国内网络可能极慢或失败。
本目录预置相同文件，构建时由 `windows/CMakeLists.txt` 复制到 `build/windows/x64/`，插件校验 MD5 通过后直接使用。

| 文件 | MD5 | 来源 |
|------|-----|------|
| `mpv-dev-x86_64-20230924-git-652a1dd.7z` | `a832ef24b3a6ff97cd2560b5b9d04cd8` | [libmpv-win32-video-build 2023-09-24](https://github.com/media-kit/libmpv-win32-video-build/releases/tag/2023-09-24) |
| `ANGLE.7z` | `e866f13e8d552348058afaafe869b1ed` | [flutter-windows-ANGLE-OpenGL-ES v1.0.1](https://github.com/alexmercerind/flutter-windows-ANGLE-OpenGL-ES/releases/tag/v1.0.1) |

对应 pub 包：`media_kit_libs_windows_video` ^1.0.11
