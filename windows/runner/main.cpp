#include <flutter/dart_project.h>
#include <flutter/flutter_view_controller.h>

// 必须在所有 Windows 头文件之前定义这些宏，包括 winrt/base.h
// 这些宏已经在 CMakeLists.txt 中全局定义，但为了确保兼容性，我们在这里也定义它们
#ifndef WIN32_LEAN_AND_MEAN
#define WIN32_LEAN_AND_MEAN
#endif
#ifndef NOMINMAX
#define NOMINMAX
#endif
// 定义 _WINSOCKAPI_ 以防止 windows.h 包含 winsock.h（使用 winsock2.h 代替）
#ifndef _WINSOCKAPI_
#define _WINSOCKAPI_
#endif

// 先包含 winsock2.h（必须在 windows.h 之前）
#include <winsock2.h>
#include <ws2tcpip.h>

// 现在可以安全地包含 windows.h
#include <windows.h>

// winrt/base.h 必须在 windows.h 之后包含，并且需要正确的宏定义
#include <winrt/base.h>

#include <cstdlib>
#include <filesystem>
#include <fstream>
#include <sstream>
#include <string>
#include <tlhelp32.h>

#include "flutter_window.h"
#include "utils.h"

namespace {
std::filesystem::path GetStartupLogPath() {
  wchar_t buf[MAX_PATH];
  DWORD len = ::GetEnvironmentVariableW(L"LOCALAPPDATA", buf, MAX_PATH);
  std::filesystem::path base = (len > 0 && len < MAX_PATH) ? std::filesystem::path(buf)
                                                           : std::filesystem::current_path();
  std::filesystem::path dir = base / L"AGC";
  std::error_code ec;
  std::filesystem::create_directories(dir, ec);
  return dir / L"startup_error.log";
}

std::wstring HResultToHexString(winrt::hresult hr) {
  std::wstringstream ss;
  ss << L"0x" << std::hex << std::uppercase << static_cast<uint32_t>(hr.value);
  return ss.str();
}

void AppendStartupLog(const std::wstring& line) {
  try {
    auto path = GetStartupLogPath();
    std::wofstream f(path, std::ios::app);
    if (!f.is_open()) return;

    SYSTEMTIME st{};
    ::GetLocalTime(&st);
    f << L"["
      << st.wYear << L"-"
      << st.wMonth << L"-"
      << st.wDay << L" "
      << st.wHour << L":"
      << st.wMinute << L":"
      << st.wSecond << L"."
      << st.wMilliseconds
      << L"] " << line << L"\r\n";
  } catch (...) {
    // 忽略日志写入失败，避免影响启动流程
  }
}

struct AgcWindowSearch {
  HWND hwnd = nullptr;
  DWORD current_pid = 0;
};

BOOL CALLBACK FindAgcMainWindowProc(HWND hwnd, LPARAM lparam) {
  auto* st = reinterpret_cast<AgcWindowSearch*>(lparam);
  if (!::IsWindowVisible(hwnd)) {
    return TRUE;
  }
  DWORD pid = 0;
  ::GetWindowThreadProcessId(hwnd, &pid);
  if (pid == 0 || pid == st->current_pid) {
    return TRUE;
  }
  wchar_t title[256] = {};
  const int title_len = ::GetWindowTextW(hwnd, title, 256);
  if (title_len <= 0 || wcscmp(title, L"AGC") != 0) {
    return TRUE;
  }
  st->hwnd = hwnd;
  return FALSE;
}

HWND FindOtherAgcMainWindow() {
  AgcWindowSearch state;
  state.current_pid = ::GetCurrentProcessId();
  ::EnumWindows(FindAgcMainWindowProc, reinterpret_cast<LPARAM>(&state));
  return state.hwnd;
}

bool HasVisibleAgcMainWindow() {
  return FindOtherAgcMainWindow() != nullptr;
}

void ActivateExistingAgcWindow(HWND hwnd) {
  if (!hwnd) return;
  if (::IsIconic(hwnd)) {
    ::ShowWindow(hwnd, SW_RESTORE);
  }
  ::SetForegroundWindow(hwnd);
}

int TerminateOtherAgcFlutterProcesses() {
  const DWORD current_pid = ::GetCurrentProcessId();
  HANDLE snapshot = ::CreateToolhelp32Snapshot(TH32CS_SNAPPROCESS, 0);
  if (snapshot == INVALID_HANDLE_VALUE) {
    return 0;
  }

  PROCESSENTRY32W entry{};
  entry.dwSize = sizeof(entry);
  int terminated = 0;
  if (::Process32FirstW(snapshot, &entry)) {
    do {
      if (_wcsicmp(entry.szExeFile, L"agc_flutter.exe") != 0) {
        continue;
      }
      if (entry.th32ProcessID == current_pid) {
        continue;
      }
      HANDLE process =
          ::OpenProcess(PROCESS_TERMINATE | SYNCHRONIZE, FALSE, entry.th32ProcessID);
      if (!process) {
        continue;
      }
      if (::TerminateProcess(process, 0)) {
        ::WaitForSingleObject(process, 3000);
        ++terminated;
      }
      ::CloseHandle(process);
    } while (::Process32NextW(snapshot, &entry));
  }
  ::CloseHandle(snapshot);
  return terminated;
}

bool TryRecoverFromStaleSingleInstance() {
  if (HasVisibleAgcMainWindow()) {
    return false;
  }
  const int terminated = TerminateOtherAgcFlutterProcesses();
  if (terminated <= 0) {
    return false;
  }
  ::Sleep(300);
  AppendStartupLog(L"Recovered stale single-instance lock by terminating " +
                   std::to_wstring(terminated) + L" agc_flutter.exe process(es)");
  return true;
}
}  // namespace

int APIENTRY wWinMain(_In_ HINSTANCE instance, _In_opt_ HINSTANCE prev,
                      _In_ wchar_t *command_line, _In_ int show_command) {
  PrepareGStreamerRuntimeAtProcessStart();

  // Attach to console when present (e.g., 'flutter run') or create a
  // new console when running with a debugger.
  if (!::AttachConsole(ATTACH_PARENT_PROCESS) && ::IsDebuggerPresent()) {
    CreateAndAttachConsole();
  }

  // Initialize WinRT apartment (STA) for the main thread
  // This is required for WinRT APIs including Bluetooth LE
  try {
    winrt::init_apartment(winrt::apartment_type::single_threaded);
  } catch (const std::exception& e) {
    std::string utf8Msg = e.what();
    int size_needed = MultiByteToWideChar(CP_UTF8, 0, utf8Msg.c_str(), -1, nullptr, 0);
    std::wstring wMsg(size_needed, 0);
    MultiByteToWideChar(CP_UTF8, 0, utf8Msg.c_str(), -1, &wMsg[0], size_needed);
    MessageBoxW(nullptr, 
                (L"初始化 WinRT 组件失败。\n\n" + wMsg + L"\n\n这可能是由于系统配置问题导致的。\n请检查系统是否已安装必要的运行时库。").c_str(),
                L"AGC 启动错误", 
                MB_OK | MB_ICONERROR);
    return EXIT_FAILURE;
  } catch (...) {
    MessageBoxW(nullptr, 
                L"初始化 WinRT 组件失败。\n\n这可能是由于系统配置问题导致的。\n请检查系统是否已安装必要的运行时库。",
                L"AGC 启动错误", 
                MB_OK | MB_ICONERROR);
    return EXIT_FAILURE;
  }

  // 单实例：若已有 AGC 在运行，提示并退出，避免任务管理器出现多个 AGC 进程
  HANDLE singleInstanceMutex = ::CreateMutexW(nullptr, TRUE, L"Local\\AGC_SingleInstance_Mutex");
  if (singleInstanceMutex && ::GetLastError() == ERROR_ALREADY_EXISTS) {
    if (TryRecoverFromStaleSingleInstance()) {
      ::CloseHandle(singleInstanceMutex);
      singleInstanceMutex =
          ::CreateMutexW(nullptr, TRUE, L"Local\\AGC_SingleInstance_Mutex");
    }
  }
  if (singleInstanceMutex && ::GetLastError() == ERROR_ALREADY_EXISTS) {
    HWND existing = FindOtherAgcMainWindow();
    if (singleInstanceMutex) ::CloseHandle(singleInstanceMutex);
    if (existing) {
      ActivateExistingAgcWindow(existing);
      AppendStartupLog(L"Single-instance: activated existing AGC window");
    } else {
      MessageBoxW(nullptr,
                  L"AGC 已在运行中，但没有可见窗口。\n\n"
                  L"请在任务管理器中结束「agc_flutter」或「AGC」进程后再打开。",
                  L"AGC",
                  MB_OK | MB_ICONINFORMATION);
      AppendStartupLog(L"Single-instance: mutex held without a visible window");
    }
    winrt::uninit_apartment();
    return EXIT_FAILURE;
  }
  // 不关闭 singleInstanceMutex，进程退出时自动释放，从而允许下次启动

  try {
    flutter::DartProject project(L"data");

    std::vector<std::string> command_line_arguments =
        GetCommandLineArguments();

    // Windows 桌面：禁用 Impeller，避免 flutter_map / Texture 黑屏（与 --no-enable-impeller 等效）。
    command_line_arguments.push_back("--disable-impeller");

    project.set_dart_entrypoint_arguments(std::move(command_line_arguments));

    FlutterWindow window(project);
    Win32Window::Point origin(10, 10);
    Win32Window::Size size(1280, 720);
    if (!window.Create(L"AGC", origin, size)) {
      MessageBoxW(nullptr, 
                  L"无法创建应用程序窗口。\n\n可能的原因：\n"
                  L"• 缺少 Visual C++ 2015-2022 Redistributable (x64)\n"
                  L"• 系统资源不足\n"
                  L"• 权限问题\n\n"
                  L"请尝试：\n"
                  L"1. 手动安装 VC++ Redistributable (x64)：\n"
                  L"   https://aka.ms/vs/17/release/vc_redist.x64.exe\n"
                  L"2. 使用官方安装包重新安装\n"
                  L"3. 查看事件查看器中的详细错误信息",
                  L"AGC 启动错误", 
                  MB_OK | MB_ICONERROR);
      winrt::uninit_apartment();
      return EXIT_FAILURE;
    }
    window.SetQuitOnClose(true);

    ::MSG msg;
    while (::GetMessage(&msg, nullptr, 0, 0)) {
      ::TranslateMessage(&msg);
      ::DispatchMessage(&msg);
    }

    // 直接强制结束进程，不再调用 winrt::uninit_apartment()。
    // uninit 可能因后台线程持有 COM 而阻塞，导致进程无法退出、单实例 Mutex 未释放，
    // 再次启动时提示「AGC 已在运行」且任务管理器仍看到残留的 flutter/agc 进程。
    // 进程退出时 OS 会释放所有句柄（含 Mutex），因此直接 ExitProcess 可保证下次能正常启动。
    ::ExitProcess(0);
  } catch (const winrt::hresult_error& e) {
    // WinRT/HRESULT 异常通常包含关键错误码（例如驱动/系统组件/权限/图形初始化失败）
    std::wstring hr = HResultToHexString(e.code());
    std::wstring detail = e.message().c_str();

    AppendStartupLog(L"WinRT HRESULT exception: " + hr + L" - " + detail);

    std::filesystem::path logPath = GetStartupLogPath();
    std::wstring errorMsg =
        L"应用程序启动失败（系统组件/驱动/权限相关错误）。\n\n"
        L"错误码(HRESULT): " + hr + L"\n"
        L"错误信息: " + detail + L"\n\n"
        L"建议：\n"
        L"1. 使用官方安装包重新安装（不要仅复制 exe 文件）\n"
        L"2. 在安装目录运行 diagnose_windows_startup.ps1 生成检查结果\n"
        L"3. 打开“事件查看器 → Windows 日志 → 应用程序”，查看 agc_flutter 的错误模块\n\n"
        L"日志已写入：\n" + logPath.wstring();

    MessageBoxW(nullptr, errorMsg.c_str(), L"AGC 启动错误", MB_OK | MB_ICONERROR);
    winrt::uninit_apartment();
    return EXIT_FAILURE;
  } catch (const std::exception& e) {
    // Catch C++ exceptions and show error message
    std::wstring errorMsg = L"应用程序启动时发生异常：\n\n";
    std::string utf8Msg = e.what();
    int size_needed = MultiByteToWideChar(CP_UTF8, 0, utf8Msg.c_str(), -1, nullptr, 0);
    std::wstring wMsg(size_needed, 0);
    MultiByteToWideChar(CP_UTF8, 0, utf8Msg.c_str(), -1, &wMsg[0], size_needed);
    errorMsg += wMsg;

    AppendStartupLog(L"std::exception: " + wMsg);

    std::filesystem::path logPath = GetStartupLogPath();
    errorMsg += L"\n\n建议：\n"
                L"1. 使用官方安装包重新安装（确保 data/ 与 DLL 完整）\n"
                L"2. 在安装目录运行 diagnose_windows_startup.ps1\n"
                L"3. 查看事件查看器中的错误模块与错误代码\n\n"
                L"日志已写入：\n" + logPath.wstring();
    
    MessageBoxW(nullptr, errorMsg.c_str(), L"AGC 启动错误", MB_OK | MB_ICONERROR);
    winrt::uninit_apartment();
    return EXIT_FAILURE;
  } catch (...) {
    // Catch any other exceptions
    AppendStartupLog(L"Unknown non-std exception (catch-all)");
    std::filesystem::path logPath = GetStartupLogPath();
    std::wstring unknownErrorMsg =
        L"应用程序启动时发生未知错误。\n\n"
        L"可能的原因：\n"
        L"• 缺少 Visual C++ 2015-2022 Redistributable (x64)\n"
        L"• 系统配置/驱动问题\n"
        L"• 权限或安全软件拦截\n"
        L"• 安装文件不完整/损坏\n\n"
        L"请尝试：\n"
        L"1. 重新安装应用程序（使用官方安装包）\n"
        L"2. 手动安装 VC++ Redistributable (x64)：\n"
        L"   https://aka.ms/vs/17/release/vc_redist.x64.exe\n"
        L"3. 在安装目录运行 diagnose_windows_startup.ps1 并查看事件查看器\n\n"
        L"启动日志已写入：\n" + logPath.wstring();
    MessageBoxW(nullptr, unknownErrorMsg.c_str(), L"AGC 启动错误", MB_OK | MB_ICONERROR);
    winrt::uninit_apartment();
    return EXIT_FAILURE;
  }
}
