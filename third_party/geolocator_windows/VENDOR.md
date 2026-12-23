# geolocator_windows（vendored）

- **上游**：`geolocator_windows` 0.2.5（baseflow/flutter-geolocators）
- **引入方式**：`pubspec.yaml` 的 `dependency_overrides` 指向本目录
- **引入时间**：2026-11-20（R57，计划里编号 Q-3）
- **目录内容**：`pubspec.yaml` / `windows/` / `LICENSE` / `README.md` / `CHANGELOG.md`
  / `AUTHORS` / `analysis_options.yaml`。**上游的 `example/` 未收录**（只是示例工程，
  与作为依赖无关）。本包是纯 C++ 插件，上游本就没有 `lib/`。

## 为什么要 vendor

上游 `windows/CMakeLists.txt` 每次 configure 都做两件重活：

1. `nuget install Microsoft.Windows.CppWinRT -Version 2.0.220418.1`（走
   `dist.nuget.org`，需要联网）；
2. 执行 `cppwinrt.exe -input sdk -output include`，把 Windows SDK 的 C++/WinRT
   投影头生成到 `<build>/windows/x64/include`。

在本机（Windows + VS2022 + Flutter 3.x）实测的两种故障：

- `cppwinrt.exe` 偶发**僵死**：CPU 占用停在某个值不再增长，进程不退出，
  `execute_process` 永不返回，`flutter build windows` 卡在
  `Building Windows application...` 无限期等待；
- nuget 那一步在断网 / 镜像抖动时直接 `FATAL_ERROR`，构建被打断。

投影头只取决于本机 Windows SDK 版本，生成一次即可长期复用，因此把这两步一起
做成「有就跳过」。

## 与上游的差异（唯一改动：`windows/CMakeLists.txt`）

上游结构：

```
FetchContent_Declare(nuget ...)      # 无条件
find_program(NUGET nuget) …          # 无条件
execute_process(<nuget> install …)   # 无条件
set(CPPWINRT …)
if (NOT EXISTS <include>/winrt/Windows.Foundation.h)   # 只守住了 cppwinrt
    execute_process(<cppwinrt> … TIMEOUT 600)
endif()
```

本副本：

```
set(CPPWINRT …)
if (EXISTS <include>/winrt/Windows.Foundation.h)
    message(STATUS "geolocator_windows[vendor]: 复用已有 cppwinrt 投影头，跳过 nuget 与 cppwinrt.exe")
else()
    FetchContent_Declare(nuget ...)   # 只在首次生成时才联网
    … nuget install …
    … cppwinrt.exe -input sdk -output include（带 TIMEOUT 600）…
endif()
```

要点：

- 判定条件沿用上游那个（`<build>/windows/x64/include/winrt/Windows.Foundation.h`），
  所以「什么时候需要生成」的判断与官方一致，只是把 nuget 也纳入同一个条件；
- 头部已生成时**完全不联网、不执行任何外部 exe**，构建可离线复现；
- 首次构建（或 `flutter clean` 抹掉 `build/windows/x64/include` 后）行为与上游相同；
- 该包只有 Windows 平台实现，不涉及 Android/iOS 侧改动。

## 升级上游时怎么做

1. 从 pub-cache 取新版本的 `pubspec.yaml` + `windows/`（仍需跳过 `example/`）覆盖本目录；
2. 按上面「本副本」那段结构，把 nuget 与 cppwinrt 两步重新包进
   `if (EXISTS …) else() … endif()`，并保留 `TIMEOUT 600`；
3. `flutter pub get`，确认 `pubspec.lock` 里 `geolocator_windows` 是
   `source: path`；
4. `flutter build windows --debug`，日志里应出现
   `geolocator_windows[vendor]: 复用已有 cppwinrt 投影头…`（增量构建时）。
