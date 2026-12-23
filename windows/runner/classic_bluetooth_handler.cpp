#include "classic_bluetooth_handler.h"

#include <sstream>
#include <iomanip>
#include <algorithm>
#include <iostream>
#include <functional>
#include <thread>
#include <chrono>
#include <future>
#include <memory>
#include <cstring>
#include <cwchar>
#include <vector>
#include <atomic>
#include <fstream>
#include <ctime>

// 全局变量用于窗口过程
static ClassicBluetoothHandler* g_handlerInstance = nullptr;

namespace {

void ClassicBtLogLine(const std::wstring& line) {
    std::wcout << line << std::endl;
    OutputDebugStringW((line + L"\n").c_str());

    wchar_t tempPath[MAX_PATH] = {0};
    if (GetTempPathW(MAX_PATH, tempPath) == 0) {
        return;
    }
    std::wstring logPath = std::wstring(tempPath) + L"agc_classic_bt.log";
    std::wofstream log(logPath, std::ios::app);
    if (!log.is_open()) {
        return;
    }
    SYSTEMTIME st;
    GetLocalTime(&st);
    log << st.wYear << L'-' << st.wMonth << L'-' << st.wDay << L' '
        << st.wHour << L':' << st.wMinute << L':' << st.wSecond << L" "
        << line << std::endl;
}

}  // namespace

ClassicBluetoothHandler::ClassicBluetoothHandler()
    : isScanning_(false), 
      connectionState_(ClassicBtConnectionState::Disconnected),
      connectedSocket_(INVALID_SOCKET),
      scanWindowHandle_(nullptr),
      scanFindHandle_(nullptr),
      mainThreadHwnd_(nullptr),
      shouldStopReadThread_(false),
      cancelConnectRequested_(false),
      lastConnectionError_() {
    
    // 初始化Winsock
    WSADATA wsaData;
    WSAStartup(MAKEWORD(2, 2), &wsaData);
    
    g_handlerInstance = this;

    wchar_t tempPath[MAX_PATH] = {0};
    if (GetTempPathW(MAX_PATH, tempPath) > 0) {
        ClassicBtLogLine(std::wstring(L"[ClassicBt] 后台日志文件: ") + tempPath +
                         L"agc_classic_bt.log");
    }
}

ClassicBluetoothHandler::~ClassicBluetoothHandler() {
    StopScan();
    Disconnect();
    
    // 清理窗口（如果存在）
    if (scanWindowHandle_) {
        try {
            DestroyWindow(scanWindowHandle_);
        } catch (...) {
            // 忽略清理错误
        }
        scanWindowHandle_ = nullptr;
    }
    
    WSACleanup();
    g_handlerInstance = nullptr;
}

void ClassicBluetoothHandler::SetMainThreadWindow(HWND hwnd) {
    std::lock_guard<std::mutex> lock(hwndMutex_);
    mainThreadHwnd_ = hwnd;
}

std::string ClassicBluetoothHandler::BluetoothAddressToString(BTH_ADDR address) const {
    BLUETOOTH_ADDRESS ua = {0};
    ua.ullLong = address;
    std::ostringstream oss;
    oss << std::hex << std::uppercase << std::setfill('0');
    for (int i = 0; i < 6; ++i) {
        if (i > 0) {
            oss << ':';
        }
        oss << std::setw(2) << static_cast<int>(ua.rgBytes[i]);
    }
    return oss.str();
}

BTH_ADDR ClassicBluetoothHandler::StringToBluetoothAddress(const std::string& addressStr) {
    BLUETOOTH_ADDRESS ua = {0};
    unsigned int bytes[6] = {0};
    std::string clean = addressStr;
    clean.erase(std::remove(clean.begin(), clean.end(), ':'), clean.end());
    clean.erase(std::remove(clean.begin(), clean.end(), '-'), clean.end());
    if (clean.length() != 12) {
        return 0;
    }
    for (int i = 0; i < 6; ++i) {
        const std::string part = clean.substr(static_cast<size_t>(i * 2), 2);
        bytes[i] = static_cast<unsigned int>(std::strtoul(part.c_str(), nullptr, 16));
    }
    for (int i = 0; i < 6; ++i) {
        ua.rgBytes[i] = static_cast<BYTE>(bytes[i]);
    }
    return ua.ullLong;
}

bool ClassicBluetoothHandler::IsSppDevice(BLUETOOTH_DEVICE_INFO& deviceInfo) {
    // 对于经典蓝牙SPP设备，我们简化检查：
    // 1. 检查设备是否已配对（已配对的设备通常支持SPP）
    // 2. 对于未配对的设备，我们仍然尝试连接（某些设备可能不提供服务信息）
    
    // 检查设备是否已配对
    if (deviceInfo.fAuthenticated) {
        return true;
    }
    
    // 对于未配对的设备，也返回true（允许尝试连接）
    // 实际的SPP支持会在连接时验证
    return true;
}

void ClassicBluetoothHandler::ScanThreadProc() {
    // 创建隐藏窗口用于接收蓝牙消息
    // 注意：窗口类只需要注册一次，如果已注册则跳过
    static bool windowClassRegistered = false;
    static std::mutex windowClassMutex;
    
    {
        std::lock_guard<std::mutex> lock(windowClassMutex);
        if (!windowClassRegistered) {
            WNDCLASS wc = {0};
            wc.lpfnWndProc = ScanWindowProc;
            wc.hInstance = GetModuleHandle(nullptr);
            wc.lpszClassName = L"ClassicBtScanWindow";
            
            // 检查窗口类是否已存在
            WNDCLASS existingWc;
            if (!GetClassInfo(GetModuleHandle(nullptr), L"ClassicBtScanWindow", &existingWc)) {
                // 窗口类不存在，注册新的
                ATOM atom = RegisterClass(&wc);
                if (atom == 0) {
                    DWORD error = GetLastError();
                    if (error != ERROR_CLASS_ALREADY_EXISTS) {
                        std::wcout << L"[ClassicBt] ❌ Failed to register window class, error: " << error << std::endl;
                        isScanning_ = false;
                        return;
                    }
                }
            }
            windowClassRegistered = true;
        }
    }
    
    // 创建窗口实例（每个线程可以创建自己的窗口）
    HWND localWindowHandle = CreateWindow(
        L"ClassicBtScanWindow",
        L"",
        0, 0, 0, 0, 0,
        HWND_MESSAGE,
        nullptr,
        GetModuleHandle(nullptr),
        nullptr
    );
    
    if (!localWindowHandle) {
        DWORD error = GetLastError();
        std::wcout << L"[ClassicBt] ❌ Failed to create scan window, error: " << error << std::endl;
        isScanning_ = false;
        return;
    }
    
    // 保存窗口句柄（使用线程局部存储或原子操作会更安全，但这里简化处理）
    scanWindowHandle_ = localWindowHandle;
    
    // 开始设备发现
    BLUETOOTH_DEVICE_SEARCH_PARAMS searchParams = {0};
    searchParams.dwSize = sizeof(BLUETOOTH_DEVICE_SEARCH_PARAMS);
    searchParams.fReturnAuthenticated = TRUE;
    searchParams.fReturnRemembered = TRUE;
    searchParams.fReturnConnected = TRUE;
    const bool inquiry = scanWithInquiry_.load();
    // 连接页先结束 BLE 再扫经典：Inquiry 可与 BLE 错开；仅列已配对时不发起 Inquiry
    searchParams.fReturnUnknown = inquiry ? TRUE : FALSE;
    searchParams.fIssueInquiry = inquiry ? TRUE : FALSE;
    // cTimeoutMultiplier * 1.28s；约 8s 超时
    searchParams.cTimeoutMultiplier = inquiry ? 6 : 1;
    
    BLUETOOTH_DEVICE_INFO deviceInfo = {0};
    deviceInfo.dwSize = sizeof(BLUETOOTH_DEVICE_INFO);
    
    scanFindHandle_ = BluetoothFindFirstDevice(&searchParams, &deviceInfo);
    
    if (scanFindHandle_) {
        do {
            if (IsSppDevice(deviceInfo)) {
                ClassicBtDeviceInfo device;
                device.bluetoothAddress = deviceInfo.Address.ullLong;
                device.deviceId = BluetoothAddressToString(device.bluetoothAddress);
                
                // 转换设备名称
                if (deviceInfo.szName[0] != 0) {
                    int size_needed = WideCharToMultiByte(CP_UTF8, 0, deviceInfo.szName, -1, nullptr, 0, nullptr, nullptr);
                    if (size_needed > 0) {
                        std::vector<char> buffer(size_needed);
                        WideCharToMultiByte(CP_UTF8, 0, deviceInfo.szName, -1, buffer.data(), size_needed, nullptr, nullptr);
                        device.deviceName = std::string(buffer.data());
                    } else {
                        device.deviceName = "未知设备";
                    }
                } else {
                    device.deviceName = "未知设备";
                }
                
                device.isPaired = (deviceInfo.fAuthenticated != 0);
                
                // 检查是否已发现过
                {
                    std::lock_guard<std::mutex> lock(devicesMutex_);
                    if (discoveredDevices_.find(device.deviceId) == discoveredDevices_.end()) {
                        discoveredDevices_[device.deviceId] = device;
                        
                        // 调用回调
                        if (onDeviceFoundCallback_) {
                            onDeviceFoundCallback_(device);
                        }
                    }
                }
            }
        } while (BluetoothFindNextDevice(scanFindHandle_, &deviceInfo) && isScanning_);
        
        BluetoothFindDeviceClose(scanFindHandle_);
        scanFindHandle_ = nullptr;
    }
    
    // 清理窗口（如果存在）
    if (scanWindowHandle_) {
        try {
            DestroyWindow(scanWindowHandle_);
        } catch (...) {
            // 忽略清理错误
        }
        scanWindowHandle_ = nullptr;
    }
    
    isScanning_ = false;
}

LRESULT CALLBACK ClassicBluetoothHandler::ScanWindowProc(HWND hwnd, UINT message, WPARAM wparam, LPARAM lparam) {
    return DefWindowProc(hwnd, message, wparam, lparam);
}

bool ClassicBluetoothHandler::StartScan(
    std::function<void(const ClassicBtDeviceInfo&)> onDeviceFound,
    bool issueInquiry) {
    // 如果正在扫描，先停止并清理之前的扫描
    if (isScanning_ || scanThread_.joinable()) {
        std::wcout << L"[ClassicBt] ⚠️ Already scanning or thread still running, stopping previous scan first..." << std::endl;
        StopScan();
        // 等待一小段时间确保清理完成
        std::this_thread::sleep_for(std::chrono::milliseconds(100));
    }
    
    // 确保扫描线程已经完全结束
    if (scanThread_.joinable()) {
        std::wcout << L"[ClassicBt] ⚠️ Previous scan thread still joinable, waiting for it to finish..." << std::endl;
        try {
            scanThread_.join();
        } catch (const std::exception& e) {
            std::wcout << L"[ClassicBt] ⚠️ Exception joining previous thread: " << e.what() << std::endl;
        } catch (...) {
            std::wcout << L"[ClassicBt] ⚠️ Unknown exception joining previous thread" << std::endl;
        }
    }
    
    // 确保扫描句柄已清理
    if (scanFindHandle_) {
        std::wcout << L"[ClassicBt] ⚠️ scanFindHandle_ still exists, cleaning up..." << std::endl;
        try {
            BluetoothFindDeviceClose(scanFindHandle_);
        } catch (...) {
            // 忽略清理错误
        }
        scanFindHandle_ = nullptr;
    }
    
    std::lock_guard<std::mutex> lock(devicesMutex_);
    discoveredDevices_.clear();
    onDeviceFoundCallback_ = onDeviceFound;
    scanWithInquiry_ = issueInquiry;
    isScanning_ = true;
    
    // 在单独线程中执行扫描
    try {
        scanThread_ = std::thread(&ClassicBluetoothHandler::ScanThreadProc, this);
        std::wcout << L"[ClassicBt] ✅ Scan started successfully" << std::endl;
        return true;
    } catch (const std::exception& e) {
        std::wcout << L"[ClassicBt] ❌ Exception creating scan thread: " << e.what() << std::endl;
        isScanning_ = false;
        onDeviceFoundCallback_ = nullptr;
        return false;
    } catch (...) {
        std::wcout << L"[ClassicBt] ❌ Unknown exception creating scan thread" << std::endl;
        isScanning_ = false;
        onDeviceFoundCallback_ = nullptr;
        return false;
    }
}

void ClassicBluetoothHandler::StopScan() {
    if (!isScanning_ && !scanThread_.joinable()) {
        return;
    }
    
    isScanning_ = false;
    
    // 先关闭扫描句柄
    if (scanFindHandle_) {
        try {
            BluetoothFindDeviceClose(scanFindHandle_);
        } catch (...) {
            // 忽略关闭错误
        }
        scanFindHandle_ = nullptr;
    }
    
    // 等待扫描线程结束（带超时）
    if (scanThread_.joinable()) {
        try {
            // 使用future来等待线程结束，带超时
            auto future = std::async(std::launch::async, [this]() {
                if (scanThread_.joinable()) {
                    scanThread_.join();
                }
            });
            
            if (future.wait_for(std::chrono::seconds(2)) == std::future_status::timeout) {
                std::wcout << L"[ClassicBt] ⚠️ Scan thread join timeout, detaching" << std::endl;
                if (scanThread_.joinable()) {
                    scanThread_.detach();
                }
            }
        } catch (const std::exception& e) {
            std::wcout << L"[ClassicBt] ⚠️ Exception waiting for scan thread: " << e.what() << std::endl;
            if (scanThread_.joinable()) {
                scanThread_.detach();
            }
        } catch (...) {
            std::wcout << L"[ClassicBt] ⚠️ Unknown exception waiting for scan thread, detaching" << std::endl;
            if (scanThread_.joinable()) {
                scanThread_.detach();
            }
        }
    }
    
    onDeviceFoundCallback_ = nullptr;
    
    std::wcout << L"[ClassicBt] ✅ Scan stopped and cleaned up" << std::endl;
}

bool ClassicBluetoothHandler::EnsureSppServiceEnabled(
    BTH_ADDR address, BLUETOOTH_DEVICE_INFO& deviceInfo) {
    GUID sppServiceUuid = {0x00001101, 0x0000, 0x1000,
                           {0x80, 0x00, 0x00, 0x80, 0x5F, 0x9B, 0x34, 0xFB}};

    deviceInfo.dwSize = sizeof(BLUETOOTH_DEVICE_INFO);
    deviceInfo.Address.ullLong = address;
    DWORD infoResult = BluetoothGetDeviceInfo(nullptr, &deviceInfo);
    if (infoResult != ERROR_SUCCESS) {
        std::wcout << L"[ClassicBt] ⚠️ EnsureSppServiceEnabled: get device info failed: "
                   << infoResult << std::endl;
        return false;
    }

#pragma warning(push)
#pragma warning(disable : 4995)
    DWORD serviceResult = BluetoothSetServiceState(
        nullptr, &deviceInfo, &sppServiceUuid, BLUETOOTH_SERVICE_ENABLE);
#pragma warning(pop)

    if (serviceResult == ERROR_SUCCESS) {
        std::wcout << L"[ClassicBt] ✅ SPP service enabled before connect" << std::endl;
        return true;
    }

    std::wcout << L"[ClassicBt] ⚠️ BluetoothSetServiceState enable failed: "
               << serviceResult << std::endl;
    return false;
}

bool ClassicBluetoothHandler::AuthenticateDeviceWithMainThreadFallback(
    const std::string& deviceAddress, int timeoutSeconds) {
    HWND hwnd = nullptr;
    {
        std::lock_guard<std::mutex> lock(hwndMutex_);
        hwnd = mainThreadHwnd_;
    }

    if (!hwnd) {
        return AuthenticateDevice(deviceAddress, timeoutSeconds);
    }

    DWORD mainThreadId = GetWindowThreadProcessId(hwnd, nullptr);
    if (mainThreadId != 0 && GetCurrentThreadId() == mainThreadId) {
        return AuthenticateDevice(deviceAddress, timeoutSeconds);
    }

    // 使用 PostMessage + 事件，避免 SendMessage 阻塞 UI 线程导致「未响应」
    HANDLE doneEvent = CreateEventW(nullptr, TRUE, FALSE, nullptr);
    if (!doneEvent) {
        return false;
    }

    auto* request = new ClassicBtPairRequest{
        this, deviceAddress, timeoutSeconds, false, doneEvent};

    if (!PostMessage(hwnd, WM_CLASSICBT_PAIR_REQUEST,
                     reinterpret_cast<WPARAM>(request), 0)) {
        CloseHandle(doneEvent);
        delete request;
        ClassicBtLogLine(L"[ClassicBt] ❌ PostMessage pair request failed");
        return false;
    }

    const DWORD waitMs = static_cast<DWORD>(std::max(1, timeoutSeconds)) * 1000U;
    const DWORD waitResult = WaitForSingleObject(doneEvent, waitMs);
    const bool ok = (waitResult == WAIT_OBJECT_0) && request->result;
    CloseHandle(doneEvent);
    delete request;

    if (waitResult == WAIT_TIMEOUT) {
        ClassicBtLogLine(L"[ClassicBt] ⚠️ Pair request timed out waiting for UI thread");
    }
    return ok;
}

bool ClassicBluetoothHandler::AuthenticateDevice(const std::string& deviceAddress, int timeoutSeconds) {
    (void)timeoutSeconds;
    BTH_ADDR address = StringToBluetoothAddress(deviceAddress);
    if (address == 0) {
        std::wcout << L"[ClassicBt] ❌ Invalid Bluetooth address: " << deviceAddress.c_str()
                   << std::endl;
        return false;
    }
    
    BLUETOOTH_DEVICE_INFO deviceInfo = {0};
    deviceInfo.dwSize = sizeof(BLUETOOTH_DEVICE_INFO);
    deviceInfo.Address.ullLong = address;
    
    // 检查设备是否已配对/已记住
    DWORD result = BluetoothGetDeviceInfo(nullptr, &deviceInfo);
    if (result == ERROR_SUCCESS &&
        (deviceInfo.fAuthenticated || deviceInfo.fRemembered)) {
        std::wcout << L"[ClassicBt] ✅ Device already known to system: "
                   << deviceAddress.c_str() << std::endl;
        EnsureSppServiceEnabled(address, deviceInfo);
        return true;
    }
    
    // 尝试配对
    std::wcout << L"[ClassicBt] 🔗 Attempting to pair device: " << deviceAddress.c_str() << std::endl;
    std::wcout << L"[ClassicBt] 📋 AuthenticateDevice called on thread: " << GetCurrentThreadId() << std::endl;
    
    // 确保窗口句柄有效
    HWND hwnd = mainThreadHwnd_;
    std::wcout << L"[ClassicBt] 📋 mainThreadHwnd_ value: " << std::hex << hwnd << std::dec << std::endl;
    
    if (!hwnd) {
        std::wcout << L"[ClassicBt] ⚠️ mainThreadHwnd_ is null, trying to get main window handle" << std::endl;
        // 尝试获取主窗口句柄
        hwnd = GetActiveWindow();
        std::wcout << L"[ClassicBt] 📋 GetActiveWindow returned: " << std::hex << hwnd << std::dec << std::endl;
        if (!hwnd) {
            hwnd = GetForegroundWindow();
            std::wcout << L"[ClassicBt] 📋 GetForegroundWindow returned: " << std::hex << hwnd << std::dec << std::endl;
        }
        if (!hwnd) {
            // 尝试通过进程ID查找窗口
            HWND hwndFound = nullptr;
            EnumWindows([](HWND hwnd, LPARAM lParam) -> BOOL {
                DWORD processId = 0;
                GetWindowThreadProcessId(hwnd, &processId);
                if (processId == GetCurrentProcessId()) {
                    if (IsWindowVisible(hwnd) && GetWindowTextLength(hwnd) > 0) {
                        *reinterpret_cast<HWND*>(lParam) = hwnd;
                        return FALSE; // 停止枚举
                    }
                }
                return TRUE; // 继续枚举
            }, reinterpret_cast<LPARAM>(&hwndFound));
            hwnd = hwndFound;
            std::wcout << L"[ClassicBt] 📋 EnumWindows found: " << std::hex << hwnd << std::dec << std::endl;
        }
    }
    
    if (!hwnd) {
        std::wcout << L"[ClassicBt] ❌ Could not find valid window handle for pairing dialog" << std::endl;
        std::wcout << L"[ClassicBt] 💡 Pairing dialog may not appear. Please pair the device manually in Windows Settings." << std::endl;
        std::wcout << L"[ClassicBt] 💡 建议：在Windows设置中手动配对设备，然后再尝试连接" << std::endl;
    } else {
        std::wcout << L"[ClassicBt] ✅ Using window handle: " << std::hex << hwnd << std::dec << L" for pairing dialog" << std::endl;
        // 验证窗口是否有效
        if (IsWindow(hwnd)) {
            std::wcout << L"[ClassicBt] ✅ Window handle is valid" << std::endl;
        } else {
            std::wcout << L"[ClassicBt] ⚠️ Window handle is invalid (IsWindow returned false)" << std::endl;
        }
    }
    
    // 方法1: 使用BluetoothAuthenticateDeviceEx进行配对（推荐，Windows Vista SP2+）
    // 注意：要显示配对对话框，必须：
    // 1. pbtOobData 参数必须为 NULL
    // 2. 不能注册 BluetoothRegisterForAuthenticationEx 回调
    // 3. 窗口句柄必须有效
    std::wcout << L"[ClassicBt] 🔐 调用 BluetoothAuthenticateDeviceEx..." << std::endl;
    std::wcout << L"[ClassicBt] 📋 参数 - hwnd: " << std::hex << hwnd << std::dec 
               << L", deviceAddress: " << deviceAddress.c_str() << std::endl;
    std::wcout << L"[ClassicBt] 📋 注意：pbtOobData=NULL 以确保显示配对对话框" << std::endl;
    
    // 使用 BluetoothAuthenticateDeviceEx（推荐API）
    // 参数说明：
    // - hwndParentIn: 父窗口句柄，用于显示配对对话框（NULL会显示在桌面）
    // - hRadioIn: 无线电句柄，NULL表示尝试所有无线电
    // - pbtdiInout: 设备信息结构
    // - pbtOobData: Out-of-Band数据，必须为NULL才能显示UI对话框
    // - authenticationRequirement: 认证要求，使用MITMProtectionNotRequired允许简单配对
    result = BluetoothAuthenticateDeviceEx(
        hwnd,     // 父窗口句柄，用于显示配对对话框
        nullptr,  // 不使用特定无线电句柄，尝试所有无线电
        &deviceInfo,
        nullptr,  // 关键：必须为NULL才能显示配对对话框！
        MITMProtectionNotRequired  // 认证要求：不需要中间人保护（允许简单配对）
    );
    
    std::wcout << L"[ClassicBt] 🔐 BluetoothAuthenticateDeviceEx 返回结果: " << result << std::endl;
    
    // 保存错误代码用于后续错误信息
    DWORD pairingErrorCode = result;
    
    if (result == ERROR_SUCCESS) {
        std::wcout << L"[ClassicBt] ✅ Device paired successfully via BluetoothAuthenticateDeviceEx: " << deviceAddress.c_str() << std::endl;
        
        // 配对成功后，确保设备信息已保存到系统
        // 重新获取设备信息以验证配对状态
        deviceInfo.dwSize = sizeof(BLUETOOTH_DEVICE_INFO);
        deviceInfo.Address.ullLong = address;
        result = BluetoothGetDeviceInfo(nullptr, &deviceInfo);
        if (result == ERROR_SUCCESS) {
            if (deviceInfo.fAuthenticated) {
                std::wcout << L"[ClassicBt] ✅ Device is confirmed authenticated in system" << std::endl;
                
                // 确保SPP服务已启用，这样设备会在Windows设置中显示
                GUID sppServiceUuid = {0x00001101, 0x0000, 0x1000, {0x80, 0x00, 0x00, 0x80, 0x5F, 0x9B, 0x34, 0xFB}};
                #pragma warning(push)
                #pragma warning(disable: 4995)  // 禁用弃用警告
                DWORD serviceResult = BluetoothSetServiceState(
                    nullptr,
                    &deviceInfo,
                    &sppServiceUuid,
                    BLUETOOTH_SERVICE_ENABLE
                );
                #pragma warning(pop)
                
                if (serviceResult == ERROR_SUCCESS) {
                    std::wcout << L"[ClassicBt] ✅ SPP service enabled, device should appear in Windows Settings" << std::endl;
                } else {
                    std::wcout << L"[ClassicBt] ⚠️ Failed to enable SPP service, error: " << serviceResult << std::endl;
                }
            } else {
                std::wcout << L"[ClassicBt] ⚠️ Device pairing returned success but fAuthenticated is FALSE" << std::endl;
            }
        }
        
        return true;
    } else if (result == ERROR_NO_MORE_ITEMS) {
        // 设备已经配对
        std::wcout << L"[ClassicBt] ✅ Device is already authenticated (ERROR_NO_MORE_ITEMS)" << std::endl;
        
        // 确保SPP服务已启用
        GUID sppServiceUuid = {0x00001101, 0x0000, 0x1000, {0x80, 0x00, 0x00, 0x80, 0x5F, 0x9B, 0x34, 0xFB}};
        #pragma warning(push)
        #pragma warning(disable: 4995)  // 禁用弃用警告
        DWORD serviceResult = BluetoothSetServiceState(
            nullptr,
            &deviceInfo,
            &sppServiceUuid,
            BLUETOOTH_SERVICE_ENABLE
        );
        #pragma warning(pop)
        
        if (serviceResult == ERROR_SUCCESS) {
            std::wcout << L"[ClassicBt] ✅ SPP service enabled for already-paired device" << std::endl;
        }
        
        return true;
    } else if (result == ERROR_CANCELLED) {
        std::wcout << L"[ClassicBt] ⚠️ Pairing was cancelled by user: " << deviceAddress.c_str() << std::endl;
        {
            std::lock_guard<std::mutex> errorLock(errorMutex_);
            lastConnectionError_ = "配对被用户取消。请重试或手动在Windows设置中配对设备。";
        }
        return false;
    } else {
        std::wcout << L"[ClassicBt] ⚠️ BluetoothAuthenticateDeviceEx failed, error code: " << result << std::endl;
        
        // 收集详细错误信息
        std::ostringstream errorStream;
        errorStream << "配对失败（错误代码: " << result << "）。";
        
        // 提供更详细的错误信息
        if (result == ERROR_INVALID_PARAMETER) {
            errorStream << "参数无效（可能是窗口句柄无效）。";
            std::wcout << L"[ClassicBt] 💡 错误原因: 参数无效（可能是窗口句柄无效）" << std::endl;
        } else if (result == ERROR_NOT_AUTHENTICATED) {
            errorStream << "设备未认证。";
            std::wcout << L"[ClassicBt] 💡 错误原因: 设备未认证（配对失败）" << std::endl;
        } else if (result == ERROR_REQUEST_REFUSED) {
            errorStream << "请求被拒绝（设备可能不在配对模式）。";
            std::wcout << L"[ClassicBt] 💡 错误原因: 请求被拒绝（设备可能不在配对模式）" << std::endl;
        } else if (result == ERROR_TIMEOUT) {
            errorStream << "超时（设备可能距离过远或未响应）。";
            std::wcout << L"[ClassicBt] 💡 错误原因: 超时（设备可能距离过远或未响应）" << std::endl;
        } else if (result == ERROR_NO_SYSTEM_RESOURCES) {
            errorStream << "系统资源不足。";
            std::wcout << L"[ClassicBt] 💡 错误原因: 系统资源不足" << std::endl;
        } else {
            errorStream << "未知错误。";
            std::wcout << L"[ClassicBt] 💡 错误原因: 未知错误代码 " << result << std::endl;
        }
        
        errorStream << "\n\n解决方法：\n1. 打开Windows设置 > 蓝牙和设备\n2. 如果设备已存在但未配对，先移除设备\n3. 点击\"添加设备\"或让设备进入配对模式后点击\"配对\"\n4. 配对成功后，再在应用中连接";
        
        {
            std::lock_guard<std::mutex> errorLock(errorMutex_);
            lastConnectionError_ = errorStream.str();
        }
        
        std::wcout << L"[ClassicBt] 🔄 尝试备用配对方法..." << std::endl;
        
        // 方法2: 尝试通过启用SPP服务来触发配对
        // SPP服务的UUID: {00001101-0000-1000-8000-00805F9B34FB}
        GUID sppServiceUuid = {0x00001101, 0x0000, 0x1000, {0x80, 0x00, 0x00, 0x80, 0x5F, 0x9B, 0x34, 0xFB}};
        
        // 重新获取设备信息
        deviceInfo.dwSize = sizeof(BLUETOOTH_DEVICE_INFO);
        deviceInfo.Address.ullLong = address;
        result = BluetoothGetDeviceInfo(nullptr, &deviceInfo);
        
        if (result == ERROR_SUCCESS) {
            // 尝试启用SPP服务，这可能会触发配对流程
            #pragma warning(push)
            #pragma warning(disable: 4995)  // 禁用弃用警告
            result = BluetoothSetServiceState(
                nullptr,
                &deviceInfo,
                &sppServiceUuid,
                BLUETOOTH_SERVICE_ENABLE
            );
            #pragma warning(pop)
            
            if (result == ERROR_SUCCESS) {
                std::wcout << L"[ClassicBt] ✅ SPP service enabled via BluetoothSetServiceState" << std::endl;
                // 等待一小段时间让服务启用生效
                std::this_thread::sleep_for(std::chrono::milliseconds(500));
                
                // 再次检查配对状态
                result = BluetoothGetDeviceInfo(nullptr, &deviceInfo);
                if (result == ERROR_SUCCESS) {
                    if (deviceInfo.fAuthenticated) {
                        std::wcout << L"[ClassicBt] ✅ Device is now paired and authenticated: " << deviceAddress.c_str() << std::endl;
                        std::wcout << L"[ClassicBt] ✅ Device should appear in Windows Settings as paired" << std::endl;
                        return true;
                    } else {
                        std::wcout << L"[ClassicBt] ⚠️ SPP service enabled but device is still not authenticated" << std::endl;
                        std::wcout << L"[ClassicBt] 💡 The device may require manual pairing in Windows Settings" << std::endl;
                    }
                } else {
                    std::wcout << L"[ClassicBt] ⚠️ Failed to verify pairing status after enabling service, error: " << result << std::endl;
                }
            } else {
                std::wcout << L"[ClassicBt] ⚠️ BluetoothSetServiceState failed, error: " << result << std::endl;
                
                // 提供更详细的错误信息
                if (result == ERROR_DEVICE_NOT_CONNECTED) {
                    std::wcout << L"[ClassicBt] 💡 Error: Device not connected (may need to be in pairing mode)" << std::endl;
                } else if (result == ERROR_NOT_AUTHENTICATED) {
                    std::wcout << L"[ClassicBt] 💡 Error: Device not authenticated (pairing required)" << std::endl;
                } else if (result == ERROR_SERVICE_DOES_NOT_EXIST) {
                    std::wcout << L"[ClassicBt] 💡 Error: SPP service does not exist on device" << std::endl;
                }
            }
        }
        
        // 如果所有方法都失败，更新错误信息（如果还没有设置）
        {
            std::lock_guard<std::mutex> errorLock(errorMutex_);
            if (lastConnectionError_.empty()) {
                std::ostringstream finalErrorStream;
                finalErrorStream << "配对失败（错误代码: " << pairingErrorCode << "）。所有配对方法都失败了。\n\n解决方法：\n1. 打开Windows设置 > 蓝牙和设备\n2. 如果设备已存在但未配对，先移除设备\n3. 点击\"添加设备\"或让设备进入配对模式后点击\"配对\"\n4. 配对成功后，再在应用中连接";
                lastConnectionError_ = finalErrorStream.str();
            }
        }
        
        std::wcout << L"[ClassicBt] ❌ Pairing failed: " << deviceAddress.c_str() << L", final error: " << result << std::endl;
        std::wcout << L"[ClassicBt] 💡 Please try:" << std::endl;
        std::wcout << L"   1. Pair the device manually in Windows Settings > Bluetooth & devices" << std::endl;
        std::wcout << L"   2. If device exists but not paired, remove it first, then pair again" << std::endl;
        std::wcout << L"   3. Ensure the device is in pairing mode" << std::endl;
        std::wcout << L"   4. Check that Bluetooth is enabled on your computer" << std::endl;
        return false;
    }
}

bool ClassicBluetoothHandler::PairDevice(const std::string& deviceAddress, int timeoutSeconds) {
    return AuthenticateDevice(deviceAddress, timeoutSeconds);
}

bool ClassicBluetoothHandler::PairDeviceOnMainThread(const std::string& deviceAddress, int timeoutSeconds) {
    // 这个方法应该只在主线程上调用
    std::wcout << L"[ClassicBt] 🔐 PairDeviceOnMainThread called on thread: " << GetCurrentThreadId() << std::endl;
    return AuthenticateDevice(deviceAddress, timeoutSeconds);
}

bool ClassicBluetoothHandler::ConnectDevice(
    const std::string& deviceAddress,
    std::function<void(ClassicBtConnectionState)> onConnectionStateChanged,
    std::function<void(const std::vector<uint8_t>&)> onDataReceived) {
    
    if (deviceAddress.empty()) {
        ClassicBtLogLine(L"[ClassicBt] ❌ Invalid device address: empty string");
        return false;
    }

    std::function<void(ClassicBtConnectionState)> stateCallback;
    {
        std::lock_guard<std::mutex> lock(connectionMutex_);
        if (connectionState_ == ClassicBtConnectionState::Connected ||
            connectionState_ == ClassicBtConnectionState::Connecting) {
            ClassicBtLogLine(L"[ClassicBt] ⚠️ Already connected or connecting");
            return false;
        }
        CleanupConnection();
        connectionState_ = ClassicBtConnectionState::Connecting;
        cancelConnectRequested_ = false;
        onConnectionStateChangedCallback_ = onConnectionStateChanged;
        onDataReceivedCallback_ = onDataReceived;
        stateCallback = onConnectionStateChangedCallback_;
    }

    {
        std::wstring addrW(deviceAddress.begin(), deviceAddress.end());
        ClassicBtLogLine(L"[ClassicBt] ConnectDevice start: " + addrW +
                         L" thread=" + std::to_wstring(GetCurrentThreadId()));
    }

    if (stateCallback) {
        try {
            stateCallback(ClassicBtConnectionState::Connecting);
        } catch (...) {
        }
    }
    
    try {
        BTH_ADDR btAddr = StringToBluetoothAddress(deviceAddress);
        bool isSystemConnected = IsDeviceConnectedBySystem(btAddr);
        if (isSystemConnected) {
            ClassicBtLogLine(L"[ClassicBt] Device connected by system, disconnecting first");
            if (!DisconnectSystemConnection(btAddr)) {
                ClassicBtLogLine(L"[ClassicBt] Failed to disconnect system connection, trying anyway");
            } else {
                std::this_thread::sleep_for(std::chrono::milliseconds(500));
            }
        }

        {
            std::lock_guard<std::mutex> errorLock(errorMutex_);
            lastConnectionError_ = "配对失败";
        }

        if (cancelConnectRequested_) {
            ClassicBtLogLine(L"[ClassicBt] Connect cancelled before pairing");
            std::lock_guard<std::mutex> lock(connectionMutex_);
            CleanupConnection();
            return false;
        }

        bool pairingResult = AuthenticateDeviceWithMainThreadFallback(deviceAddress, 15);
        ClassicBtLogLine(pairingResult ? L"[ClassicBt] Pairing OK"
                                       : L"[ClassicBt] Pairing failed");

        if (cancelConnectRequested_) {
            ClassicBtLogLine(L"[ClassicBt] Connect cancelled after pairing");
            std::lock_guard<std::mutex> lock(connectionMutex_);
            CleanupConnection();
            return false;
        }
        
        if (!pairingResult) {
            std::function<void(ClassicBtConnectionState)> callback;
            {
                std::lock_guard<std::mutex> errorLock(errorMutex_);
                lastConnectionError_ =
                    "配对失败：设备未配对或配对被取消。\n\n解决方法：\n1. 打开Windows设置 > 蓝牙和设备\n2. "
                    "点击\"添加设备\"或找到设备并点击\"配对\"\n3. 配对成功后，再在应用中连接";
            }
            {
                std::lock_guard<std::mutex> lock(connectionMutex_);
                callback = onConnectionStateChangedCallback_;
                CleanupConnection();
                connectionState_ = ClassicBtConnectionState::Error;
            }
            if (callback) {
                try {
                    callback(ClassicBtConnectionState::Error);
                } catch (...) {
                }
            }
            auto callbackPtr = std::make_shared<std::function<void(ClassicBtConnectionState)>>(callback);
            std::thread([callbackPtr]() {
                std::this_thread::sleep_for(std::chrono::seconds(2));
                if (callbackPtr && *callbackPtr) {
                    try {
                        (*callbackPtr)(ClassicBtConnectionState::Disconnected);
                    } catch (...) {
                    }
                }
            }).detach();
            return false;
        }
        
        SOCKET connectSocket = socket(AF_BTH, SOCK_STREAM, BTHPROTO_RFCOMM);
        if (connectSocket == INVALID_SOCKET) {
            int error = WSAGetLastError();
            ClassicBtLogLine(L"[ClassicBt] Failed to create socket, error=" +
                             std::to_wstring(error));
            std::function<void(ClassicBtConnectionState)> callback;
            {
                std::lock_guard<std::mutex> lock(connectionMutex_);
                callback = onConnectionStateChangedCallback_;
                CleanupConnection();
                connectionState_ = ClassicBtConnectionState::Error;
            }
            if (callback) {
                try {
                    callback(ClassicBtConnectionState::Error);
                } catch (...) {
                }
            }
            auto callbackPtr = std::make_shared<std::function<void(ClassicBtConnectionState)>>(callback);
            std::thread([callbackPtr]() {
                std::this_thread::sleep_for(std::chrono::seconds(2));
                if (callbackPtr && *callbackPtr) {
                    try {
                        (*callbackPtr)(ClassicBtConnectionState::Disconnected);
                    } catch (...) {
                    }
                }
            }).detach();
            return false;
        }
        
        u_long mode = 0;
        if (ioctlsocket(connectSocket, FIONBIO, &mode) == SOCKET_ERROR) {
            ClassicBtLogLine(L"[ClassicBt] Failed to set socket blocking mode");
        }
        
        SOCKADDR_BTH socketAddr = {0};
        socketAddr.addressFamily = AF_BTH;
        socketAddr.btAddr = StringToBluetoothAddress(deviceAddress);
        if (socketAddr.btAddr == 0) {
            ClassicBtLogLine(L"[ClassicBt] Invalid device address format");
            closesocket(connectSocket);
            std::function<void(ClassicBtConnectionState)> callback;
            {
                std::lock_guard<std::mutex> lock(connectionMutex_);
                callback = onConnectionStateChangedCallback_;
                CleanupConnection();
                connectionState_ = ClassicBtConnectionState::Error;
            }
            if (callback) {
                try {
                    callback(ClassicBtConnectionState::Error);
                } catch (...) {
                }
            }
            auto callbackPtr = std::make_shared<std::function<void(ClassicBtConnectionState)>>(callback);
            std::thread([callbackPtr]() {
                std::this_thread::sleep_for(std::chrono::seconds(2));
                if (callbackPtr && *callbackPtr) {
                    try {
                        (*callbackPtr)(ClassicBtConnectionState::Disconnected);
                    } catch (...) {
                    }
                }
            }).detach();
            return false;
        }
        socketAddr.serviceClassId = RFCOMM_PROTOCOL_UUID;
        
        // 查询RFCOMM端口
        int rfcommPort = QueryRfcommPort(socketAddr.btAddr);
        
        // 如果查询到端口，使用查询到的端口；否则尝试常用端口
        std::vector<int> portsToTry;
        if (rfcommPort > 0) {
            portsToTry.push_back(rfcommPort);
            ClassicBtLogLine(L"[ClassicBt] SDP port: " + std::to_wstring(rfcommPort));
        } else {
            for (int i = 1; i <= 8; ++i) {
                portsToTry.push_back(i);
            }
            ClassicBtLogLine(L"[ClassicBt] SDP failed, trying ports 1-8");
        }
        
        DWORD timeout = 2000;
        if (setsockopt(connectSocket, SOL_SOCKET, SO_RCVTIMEO, (const char*)&timeout, sizeof(timeout)) == SOCKET_ERROR) {
            ClassicBtLogLine(L"[ClassicBt] Failed to set receive timeout");
        }
        if (setsockopt(connectSocket, SOL_SOCKET, SO_SNDTIMEO, (const char*)&timeout, sizeof(timeout)) == SOCKET_ERROR) {
            ClassicBtLogLine(L"[ClassicBt] Failed to set send timeout");
        }
        
        bool connected = false;
        int lastErrorCode = 0;
        int attemptedPorts = 0;
        
        for (int port : portsToTry) {
            if (cancelConnectRequested_) {
                ClassicBtLogLine(L"[ClassicBt] Connect cancelled during RFCOMM");
                break;
            }
            socketAddr.port = static_cast<BYTE>(port);
            attemptedPorts++;
            
            ClassicBtLogLine(L"[ClassicBt] RFCOMM connect port " + std::to_wstring(port) +
                             L" (" + std::to_wstring(attemptedPorts) + L"/" +
                             std::to_wstring(portsToTry.size()) + L")");
            
            WSASetLastError(0);
            
            if (connect(connectSocket, (SOCKADDR*)&socketAddr, sizeof(socketAddr)) == 0) {
                ClassicBtLogLine(L"[ClassicBt] Connected on port " + std::to_wstring(port));
                connected = true;
                break;
            } else {
                int error = WSAGetLastError();
                lastErrorCode = error;
                ClassicBtLogLine(L"[ClassicBt] Port " + std::to_wstring(port) +
                                 L" failed, error=" + std::to_wstring(error));
                
                if (connectSocket == INVALID_SOCKET) {
                    connectSocket = socket(AF_BTH, SOCK_STREAM, BTHPROTO_RFCOMM);
                    if (connectSocket == INVALID_SOCKET) {
                        lastErrorCode = WSAGetLastError();
                        break;
                    }
                    setsockopt(connectSocket, SOL_SOCKET, SO_RCVTIMEO, (const char*)&timeout, sizeof(timeout));
                    setsockopt(connectSocket, SOL_SOCKET, SO_SNDTIMEO, (const char*)&timeout, sizeof(timeout));
                    u_long socketMode = 0;
                    ioctlsocket(connectSocket, FIONBIO, &socketMode);
                }
                
                if (error == WSAEHOSTDOWN || error == WSAENETUNREACH) {
                    break;
                }
            }
        }
        
        if (!connected) {
            std::wcout << L"[ClassicBt] ❌ Connect failed after attempting " << attemptedPorts << L" port(s), last error: " << lastErrorCode << std::endl;
            
            // 收集错误信息
            std::ostringstream errorStream;
            errorStream << "连接失败：尝试了 " << attemptedPorts << " 个端口，最后错误代码: " << lastErrorCode;
            
            // 根据错误代码提供更详细的诊断信息和建议
            if (lastErrorCode == WSAECONNREFUSED) {
                errorStream << " (连接被拒绝 - 设备可能不支持SPP或端口不正确)";
                std::wcout << L"[ClassicBt] 💡 Diagnosis: Connection refused on all ports" << std::endl;
                std::wcout << L"[ClassicBt] 💡 Possible causes:" << std::endl;
                std::wcout << L"   1. Device does not support SPP/Serial Port Profile" << std::endl;
                std::wcout << L"   2. Device requires specific initialization sequence" << std::endl;
                std::wcout << L"   3. Device is in a mode that doesn't accept connections" << std::endl;
                std::wcout << L"   4. Wrong RFCOMM port (SDP query may have failed)" << std::endl;
            } else if (lastErrorCode == WSAETIMEDOUT) {
                errorStream << " (连接超时 - 设备可能距离过远或未响应)";
                std::wcout << L"[ClassicBt] 💡 Diagnosis: Connection timeout" << std::endl;
                std::wcout << L"[ClassicBt] 💡 Possible causes:" << std::endl;
                std::wcout << L"   1. Device is too far away (move closer, within 1 meter)" << std::endl;
                std::wcout << L"   2. Signal interference" << std::endl;
                std::wcout << L"   3. Device is not responding" << std::endl;
            } else if (lastErrorCode == WSAEHOSTDOWN || lastErrorCode == WSAENETUNREACH) {
                errorStream << " (设备不可达 - 设备可能已关闭或超出范围)";
                std::wcout << L"[ClassicBt] 💡 Diagnosis: Device unreachable" << std::endl;
                std::wcout << L"[ClassicBt] 💡 Possible causes:" << std::endl;
                std::wcout << L"   1. Device is turned off" << std::endl;
                std::wcout << L"   2. Device is out of Bluetooth range" << std::endl;
                std::wcout << L"   3. Bluetooth adapter issue" << std::endl;
            } else if (lastErrorCode == WSAEADDRINUSE || lastErrorCode == WSAEISCONN) {
                errorStream << " (端口/地址冲突 - 设备可能已被其他应用连接)";
                std::wcout << L"[ClassicBt] 💡 Diagnosis: Port/address conflict" << std::endl;
                std::wcout << L"[ClassicBt] 💡 Possible causes:" << std::endl;
                std::wcout << L"   1. Device may still be connected by another application" << std::endl;
                std::wcout << L"   2. Previous connection not properly closed" << std::endl;
            } else {
                errorStream << " (未知错误)";
                std::wcout << L"[ClassicBt] 💡 Diagnosis: Unknown error (" << lastErrorCode << L")" << std::endl;
                std::wcout << L"[ClassicBt] 💡 Please check:" << std::endl;
                std::wcout << L"   1. Device is powered on and in range" << std::endl;
                std::wcout << L"   2. Device supports SPP/Serial Port Profile" << std::endl;
                std::wcout << L"   3. Device documentation for connection requirements" << std::endl;
            }
            
            // 保存错误信息
            {
                std::lock_guard<std::mutex> errorLock(errorMutex_);
                lastConnectionError_ = errorStream.str();
            }
            
            if (connectSocket != INVALID_SOCKET) {
                closesocket(connectSocket);
            }
            std::function<void(ClassicBtConnectionState)> callback;
            {
                std::lock_guard<std::mutex> lock(connectionMutex_);
                callback = onConnectionStateChangedCallback_;
                CleanupConnection();
                connectionState_ = ClassicBtConnectionState::Error;
            }
            if (callback) {
                try {
                    callback(ClassicBtConnectionState::Error);
                } catch (...) {
                }
            }
            // 延迟恢复状态，使用shared_ptr管理回调
            auto callbackPtr = std::make_shared<std::function<void(ClassicBtConnectionState)>>(callback);
            std::thread([callbackPtr]() {
                std::this_thread::sleep_for(std::chrono::seconds(2));
                if (callbackPtr && *callbackPtr) {
                    try {
                        (*callbackPtr)(ClassicBtConnectionState::Disconnected);
                    } catch (...) {
                        // 忽略回调中的异常
                    }
                }
            }).detach();
            return false;
        }
        
        ClassicBtLogLine(L"[ClassicBt] RFCOMM connected, finalizing");

        // 端口扫描阶段的 2s 超时仅用于 connect()；连接成功后必须清掉。
        // 否则拉参洪峰时 send 反压超过 2s 会失败，UI 线程再同步写会饿死 RX。
        {
            DWORD infinite = 0;
            if (setsockopt(connectSocket, SOL_SOCKET, SO_RCVTIMEO,
                           reinterpret_cast<const char*>(&infinite),
                           sizeof(infinite)) == SOCKET_ERROR) {
                ClassicBtLogLine(L"[ClassicBt] Failed to clear SO_RCVTIMEO after connect");
            }
            if (setsockopt(connectSocket, SOL_SOCKET, SO_SNDTIMEO,
                           reinterpret_cast<const char*>(&infinite),
                           sizeof(infinite)) == SOCKET_ERROR) {
                ClassicBtLogLine(L"[ClassicBt] Failed to clear SO_SNDTIMEO after connect");
            } else {
                ClassicBtLogLine(L"[ClassicBt] Cleared SO_RCVTIMEO/SO_SNDTIMEO after RFCOMM connect");
            }
        }
        
        BLUETOOTH_DEVICE_INFO postConnectInfo = {0};
        postConnectInfo.dwSize = sizeof(BLUETOOTH_DEVICE_INFO);
        EnsureSppServiceEnabled(StringToBluetoothAddress(deviceAddress), postConnectInfo);
        
        {
            std::lock_guard<std::mutex> lock(connectionMutex_);
            if (cancelConnectRequested_) {
                closesocket(connectSocket);
                CleanupConnection();
                ClassicBtLogLine(L"[ClassicBt] Connect cancelled before finalize");
                return false;
            }
            connectedSocket_ = connectSocket;
            connectionState_ = ClassicBtConnectionState::Connected;
            if (onConnectionStateChangedCallback_) {
                onConnectionStateChangedCallback_(connectionState_);
            }
            shouldStopReadThread_ = false;
            if (readThread_.joinable()) {
                readThread_.join();
            }
            readThread_ = std::thread(&ClassicBluetoothHandler::ReadThreadProc, this);
            StartWriteThreadLocked();
        }
        
        ClassicBtLogLine(L"[ClassicBt] ConnectDevice success");
        return true;
    }
    catch (const std::exception& e) {
        ClassicBtLogLine(std::wstring(L"[ClassicBt] Exception in ConnectDevice: ") +
                         std::wstring(e.what(), e.what() + strlen(e.what())));
        std::function<void(ClassicBtConnectionState)> callback;
        {
            std::lock_guard<std::mutex> lock(connectionMutex_);
            callback = onConnectionStateChangedCallback_;
            CleanupConnection();
            connectionState_ = ClassicBtConnectionState::Error;
        }
        if (callback) {
            try {
                callback(ClassicBtConnectionState::Error);
            } catch (...) {
            }
        }
        // 延迟恢复状态，使用shared_ptr管理回调
        auto callbackPtr = std::make_shared<std::function<void(ClassicBtConnectionState)>>(callback);
        std::thread([callbackPtr]() {
            std::this_thread::sleep_for(std::chrono::seconds(2));
            if (callbackPtr && *callbackPtr) {
                try {
                    (*callbackPtr)(ClassicBtConnectionState::Disconnected);
                } catch (...) {
                    // 忽略回调中的异常
                }
            }
        }).detach();
        return false;
    }
    catch (...) {
        ClassicBtLogLine(L"[ClassicBt] Unknown exception in ConnectDevice");
        std::function<void(ClassicBtConnectionState)> callback;
        {
            std::lock_guard<std::mutex> lock(connectionMutex_);
            callback = onConnectionStateChangedCallback_;
            CleanupConnection();
            connectionState_ = ClassicBtConnectionState::Error;
        }
        if (callback) {
            try {
                callback(ClassicBtConnectionState::Error);
            } catch (...) {
            }
        }
        // 延迟恢复状态，使用shared_ptr管理回调
        auto callbackPtr = std::make_shared<std::function<void(ClassicBtConnectionState)>>(callback);
        std::thread([callbackPtr]() {
            std::this_thread::sleep_for(std::chrono::seconds(2));
            if (callbackPtr && *callbackPtr) {
                try {
                    (*callbackPtr)(ClassicBtConnectionState::Disconnected);
                } catch (...) {
                    // 忽略回调中的异常
                }
            }
        }).detach();
        return false;
    }
}

void ClassicBluetoothHandler::ReadThreadProc() {
    char buffer[1024];
    
    try {
        while (!shouldStopReadThread_) {
            // 检查socket是否有效
            SOCKET currentSocket = INVALID_SOCKET;
            {
                std::lock_guard<std::mutex> lock(connectionMutex_);
                currentSocket = connectedSocket_;
            }
            
            if (currentSocket == INVALID_SOCKET) {
                std::wcout << L"[ClassicBt] ⚠️ Socket is invalid, exiting read thread" << std::endl;
                break;
            }
            
            int bytesReceived = recv(currentSocket, buffer, sizeof(buffer), 0);
            
            if (bytesReceived > 0) {
                std::vector<uint8_t> data(buffer, buffer + bytesReceived);
                if (onDataReceivedCallback_) {
                    try {
                        onDataReceivedCallback_(data);
                    } catch (...) {
                        std::wcout << L"[ClassicBt] ⚠️ Exception in data callback, continuing" << std::endl;
                    }
                }
            } else if (bytesReceived == 0) {
                // 连接关闭
                std::wcout << L"[ClassicBt] ⚠️ Connection closed by remote" << std::endl;
                break;
            } else {
                int error = WSAGetLastError();
                // SO_RCVTIMEO=2s。拉参时飞控会停发遥测，PARAM_VALUE 之间常有超过 2 秒的空窗。
                // 超时不是断线；若在这里退出，界面会停在某个进度然后显示断开。安卓没有这条超时。
                if (error == WSAETIMEDOUT || error == WSAEWOULDBLOCK || error == WSAEINTR || error == 0) {
                    continue;
                }
                if (error == WSAECONNRESET || error == WSAENOTSOCK || error == WSAECONNABORTED) {
                    std::wcout << L"[ClassicBt] ⚠️ Connection reset/aborted, error: " << error << std::endl;
                    break;
                }
                std::wcout << L"[ClassicBt] ❌ Read error: " << error << std::endl;
                break;
            }
        }
    } catch (const std::exception& e) {
        std::wcout << L"[ClassicBt] ❌ Exception in ReadThreadProc: " << e.what() << std::endl;
    } catch (...) {
        std::wcout << L"[ClassicBt] ❌ Unknown exception in ReadThreadProc" << std::endl;
    }
    
    // 连接断开
    std::function<void(ClassicBtConnectionState)> callback;
    {
        std::lock_guard<std::mutex> lock(connectionMutex_);
        if (connectionState_ == ClassicBtConnectionState::Connected || 
            connectionState_ == ClassicBtConnectionState::Connecting) {
            connectionState_ = ClassicBtConnectionState::Disconnected;
            // 保存回调副本，避免在锁内调用
            callback = onConnectionStateChangedCallback_;
        }
    }
    // 在锁外调用回调，避免死锁
    if (callback) {
        try {
            callback(ClassicBtConnectionState::Disconnected);
        } catch (...) {
            std::wcout << L"[ClassicBt] ⚠️ Exception in connection state callback" << std::endl;
        }
    }
}

void ClassicBluetoothHandler::Disconnect() {
    cancelConnectRequested_ = true;
    StopWriteThread();
    std::thread threadToJoin;
    SOCKET socketToClose = INVALID_SOCKET;
    {
        std::lock_guard<std::mutex> lock(connectionMutex_);
        onConnectionStateChangedCallback_ = nullptr;
        onDataReceivedCallback_ = nullptr;
        shouldStopReadThread_ = true;
        // 取出 socket 和 readThread 在锁外操作，避免死锁：
        // ReadThreadProc 退出时需获取 connectionMutex_，若此处持锁等待 join 会死锁导致软件卡死
        socketToClose = connectedSocket_;
        connectedSocket_ = INVALID_SOCKET;
        if (readThread_.joinable()) {
            threadToJoin = std::move(readThread_);
        }
    }
    if (socketToClose != INVALID_SOCKET) {
        try { shutdown(socketToClose, SD_BOTH); } catch (...) {}
        try { closesocket(socketToClose); } catch (...) {}
    }
    if (threadToJoin.joinable()) {
        try {
            auto future = std::async(std::launch::async, [&threadToJoin]() {
                if (threadToJoin.joinable()) threadToJoin.join();
            });
            if (future.wait_for(std::chrono::seconds(2)) == std::future_status::timeout) {
                std::wcout << L"[ClassicBt] ⚠️ Read thread join timeout, detaching" << std::endl;
                threadToJoin.detach();
            }
        } catch (...) {
            if (threadToJoin.joinable()) threadToJoin.detach();
        }
    }
    {
        std::lock_guard<std::mutex> lock(connectionMutex_);
        connectionState_ = ClassicBtConnectionState::Disconnected;
        onConnectionStateChangedCallback_ = nullptr;
        onDataReceivedCallback_ = nullptr;
    }
}

void ClassicBluetoothHandler::CleanupConnection() {
    // 注意：此方法会被 ConnectDevice 在持有 connectionMutex_ 时调用，不能在此处 join 读取线程
    // （否则与 ReadThreadProc 退出时获取锁形成死锁）。关闭 socket 后读取线程会自行退出，
    // 此处使用 detach 避免阻塞，由 Disconnect() 处理完整的 join 逻辑。
    shouldStopReadThread_ = true;
    shouldStopWriteThread_ = true;
    writeCv_.notify_all();
    {
        std::lock_guard<std::mutex> wlock(writeMutex_);
        while (!writeQueue_.empty()) {
            writeQueueBytes_ -= writeQueue_.front().size();
            writeQueue_.pop();
        }
        writeQueueBytes_ = 0;
    }
    if (writeThread_.joinable()) {
        writeThread_.detach();
    }
    if (connectedSocket_ != INVALID_SOCKET) {
        try { shutdown(connectedSocket_, SD_BOTH); } catch (...) {}
        try { closesocket(connectedSocket_); } catch (...) {}
        connectedSocket_ = INVALID_SOCKET;
    }
    if (readThread_.joinable()) {
        readThread_.detach();
    }
    connectionState_ = ClassicBtConnectionState::Disconnected;
    onConnectionStateChangedCallback_ = nullptr;
    onDataReceivedCallback_ = nullptr;
}

void ClassicBluetoothHandler::StartWriteThreadLocked() {
    shouldStopWriteThread_ = false;
    {
        std::lock_guard<std::mutex> wlock(writeMutex_);
        while (!writeQueue_.empty()) {
            writeQueue_.pop();
        }
        writeQueueBytes_ = 0;
    }
    if (writeThread_.joinable()) {
        writeThread_.detach();
    }
    writeThread_ = std::thread(&ClassicBluetoothHandler::WriteThreadProc, this);
}

void ClassicBluetoothHandler::StopWriteThread() {
    shouldStopWriteThread_ = true;
    writeCv_.notify_all();
    {
        std::lock_guard<std::mutex> wlock(writeMutex_);
        while (!writeQueue_.empty()) {
            writeQueue_.pop();
        }
        writeQueueBytes_ = 0;
    }
    if (writeThread_.joinable()) {
        try {
            auto future = std::async(std::launch::async, [this]() {
                if (writeThread_.joinable()) writeThread_.join();
            });
            if (future.wait_for(std::chrono::seconds(2)) == std::future_status::timeout) {
                ClassicBtLogLine(L"[ClassicBt] Write thread join timeout, detaching");
                writeThread_.detach();
            }
        } catch (...) {
            if (writeThread_.joinable()) writeThread_.detach();
        }
    }
}

bool ClassicBluetoothHandler::SendAllOnSocket(SOCKET sock, const std::vector<uint8_t>& data) {
    size_t total = 0;
    int softFailStreak = 0;
    while (total < data.size()) {
        if (shouldStopWriteThread_) {
            return false;
        }
        const int remaining = static_cast<int>(data.size() - total);
        const int chunk = remaining > 512 ? 512 : remaining;
        const int sent = send(sock,
                              reinterpret_cast<const char*>(data.data() + total),
                              chunk,
                              0);
        if (sent > 0) {
            total += static_cast<size_t>(sent);
            softFailStreak = 0;
            continue;
        }
        const int error = WSAGetLastError();
        if (error == WSAETIMEDOUT || error == WSAEWOULDBLOCK || error == WSAEINTR || error == 0) {
            softFailStreak++;
            if (softFailStreak > 200) {
                ClassicBtLogLine(L"[ClassicBt] Write soft-fail streak exceeded");
                return false;
            }
            std::this_thread::sleep_for(std::chrono::milliseconds(5));
            continue;
        }
        ClassicBtLogLine(L"[ClassicBt] Write hard error: " + std::to_wstring(error));
        return false;
    }
    return true;
}

void ClassicBluetoothHandler::WriteThreadProc() {
    ClassicBtLogLine(L"[ClassicBt] Write thread started");
    try {
        while (!shouldStopWriteThread_) {
            std::vector<uint8_t> packet;
            {
                std::unique_lock<std::mutex> lock(writeMutex_);
                writeCv_.wait(lock, [this]() {
                    return shouldStopWriteThread_ || !writeQueue_.empty();
                });
                if (shouldStopWriteThread_ && writeQueue_.empty()) {
                    break;
                }
                if (writeQueue_.empty()) {
                    continue;
                }
                packet = std::move(writeQueue_.front());
                writeQueue_.pop();
                writeQueueBytes_ -= packet.size();
            }

            SOCKET sock = INVALID_SOCKET;
            {
                std::lock_guard<std::mutex> lock(connectionMutex_);
                if (connectionState_ == ClassicBtConnectionState::Connected) {
                    sock = connectedSocket_;
                }
            }
            if (sock == INVALID_SOCKET) {
                continue;
            }
            if (!SendAllOnSocket(sock, packet)) {
                // 写失败不立刻拆连接；读线程会在对端复位时收尾。
                ClassicBtLogLine(L"[ClassicBt] Write packet failed, bytes=" +
                                 std::to_wstring(packet.size()));
            }
        }
    } catch (const std::exception& e) {
        ClassicBtLogLine(std::wstring(L"[ClassicBt] Write thread exception: ") +
                         std::wstring(e.what(), e.what() + strlen(e.what())));
    } catch (...) {
        ClassicBtLogLine(L"[ClassicBt] Write thread unknown exception");
    }
    ClassicBtLogLine(L"[ClassicBt] Write thread exited");
}

bool ClassicBluetoothHandler::WriteData(const std::vector<uint8_t>& data) {
    if (data.empty()) {
        return true;
    }
    {
        std::lock_guard<std::mutex> lock(connectionMutex_);
        if (connectionState_ != ClassicBtConnectionState::Connected ||
            connectedSocket_ == INVALID_SOCKET ||
            shouldStopWriteThread_) {
            return false;
        }
    }

    // 对齐 Android：channel 立刻返回，真正 send 在写线程，避免堵 UI / 饿死 RX。
    {
        std::lock_guard<std::mutex> lock(writeMutex_);
        if (writeQueueBytes_ + data.size() > kMaxWriteQueueBytes) {
            ClassicBtLogLine(L"[ClassicBt] Write queue overflow, dropping packet");
            return false;
        }
        writeQueue_.push(data);
        writeQueueBytes_ += data.size();
    }
    writeCv_.notify_one();
    return true;
}

std::vector<ClassicBtDeviceInfo> ClassicBluetoothHandler::GetPairedDevices() {
    std::vector<ClassicBtDeviceInfo> devices;
    
    BLUETOOTH_DEVICE_SEARCH_PARAMS searchParams = {0};
    searchParams.dwSize = sizeof(BLUETOOTH_DEVICE_SEARCH_PARAMS);
    searchParams.fReturnAuthenticated = TRUE;
    searchParams.fReturnRemembered = TRUE;
    searchParams.fReturnUnknown = FALSE;
    searchParams.fReturnConnected = TRUE;
    searchParams.fIssueInquiry = FALSE;
    
    BLUETOOTH_DEVICE_INFO deviceInfo = {0};
    deviceInfo.dwSize = sizeof(BLUETOOTH_DEVICE_INFO);
    
    HBLUETOOTH_DEVICE_FIND findHandle = BluetoothFindFirstDevice(&searchParams, &deviceInfo);
    
    if (findHandle) {
        do {
            if (IsSppDevice(deviceInfo)) {
                ClassicBtDeviceInfo device;
                device.bluetoothAddress = deviceInfo.Address.ullLong;
                device.deviceId = BluetoothAddressToString(device.bluetoothAddress);
                device.isPaired = (deviceInfo.fAuthenticated != 0);
                
                // 转换设备名称
                if (deviceInfo.szName[0] != 0) {
                    int size_needed = WideCharToMultiByte(CP_UTF8, 0, deviceInfo.szName, -1, nullptr, 0, nullptr, nullptr);
                    if (size_needed > 0) {
                        std::vector<char> buffer(size_needed);
                        WideCharToMultiByte(CP_UTF8, 0, deviceInfo.szName, -1, buffer.data(), size_needed, nullptr, nullptr);
                        device.deviceName = std::string(buffer.data());
                    } else {
                        device.deviceName = "未知设备";
                    }
                } else {
                    device.deviceName = "未知设备";
                }
                
                devices.push_back(device);
            }
        } while (BluetoothFindNextDevice(findHandle, &deviceInfo));
        
        BluetoothFindDeviceClose(findHandle);
    }
    
    return devices;
}

bool ClassicBluetoothHandler::IsConnected() const {
    return connectionState_ == ClassicBtConnectionState::Connected;
}

int ClassicBluetoothHandler::QueryRfcommPort(BTH_ADDR address) {
    // SPP服务的UUID: {00001101-0000-1000-8000-00805F9B34FB}
    GUID sppServiceUuid = {0x00001101, 0x0000, 0x1000, {0x80, 0x00, 0x00, 0x80, 0x5F, 0x9B, 0x34, 0xFB}};
    
    const std::string addrUtf8 = BluetoothAddressToString(address);
    std::wstring formattedAddr(addrUtf8.begin(), addrUtf8.end());
    
    std::wcout << L"[ClassicBt] 🔍 Querying RFCOMM port for device: " << formattedAddr << std::endl;
    
    // 初始化WSAQUERYSET结构
    WSAQUERYSET querySet = {0};
    querySet.dwSize = sizeof(WSAQUERYSET);
    querySet.dwNameSpace = NS_BTH;
    
    // 设置查询条件 - 使用设备地址字符串
    wchar_t addrString[40];
    size_t addrLen = formattedAddr.length();
    if (addrLen >= sizeof(addrString) / sizeof(wchar_t)) {
        addrLen = (sizeof(addrString) / sizeof(wchar_t)) - 1;
    }
    wcsncpy_s(addrString, sizeof(addrString) / sizeof(wchar_t), formattedAddr.c_str(), addrLen);
    addrString[addrLen] = L'\0';
    querySet.lpszContext = addrString;
    
    // 设置服务UUID
    querySet.lpServiceClassId = &sppServiceUuid;
    
    // 开始查询
    HANDLE hLookup = nullptr;
    DWORD flags = LUP_RETURN_NAME | LUP_RETURN_ADDR | LUP_RETURN_BLOB;
    
    int result = WSALookupServiceBegin(&querySet, flags, &hLookup);
    if (result != 0) {
        int error = WSAGetLastError();
        std::wcout << L"[ClassicBt] ⚠️ WSALookupServiceBegin failed, error: " << error << std::endl;
        return -1;
    }
    
    int port = -1;
    char buffer[4096];
    WSAQUERYSET* resultSet = reinterpret_cast<WSAQUERYSET*>(buffer);
    
    try {
        while (true) {
            DWORD bufferSize = sizeof(buffer);
            result = WSALookupServiceNext(hLookup, flags, &bufferSize, resultSet);
            
            if (result != 0) {
                int error = WSAGetLastError();
                if (error == WSA_E_NO_MORE) {
                    // 没有更多结果
                    break;
                } else {
                    std::wcout << L"[ClassicBt] ⚠️ WSALookupServiceNext failed, error: " << error << std::endl;
                    break;
                }
            }
            
            // 检查返回的地址是否匹配
            if (resultSet->lpcsaBuffer && resultSet->lpcsaBuffer->RemoteAddr.lpSockaddr) {
                SOCKADDR_BTH* bthAddr = reinterpret_cast<SOCKADDR_BTH*>(resultSet->lpcsaBuffer->RemoteAddr.lpSockaddr);
                if (bthAddr->btAddr == address) {
                    // 找到了匹配的设备，提取端口号
                    port = static_cast<int>(bthAddr->port);
                    std::wcout << L"[ClassicBt] ✅ Found RFCOMM port: " << port << L" for device " << formattedAddr << std::endl;
                    break;
                }
            }
        }
    } catch (...) {
        std::wcout << L"[ClassicBt] ⚠️ Exception in QueryRfcommPort" << std::endl;
    }
    
    if (hLookup != nullptr) {
        WSALookupServiceEnd(hLookup);
    }
    
    if (port == -1) {
        std::wcout << L"[ClassicBt] ⚠️ Could not find RFCOMM port via SDP, will try common ports" << std::endl;
    }
    
    return port;
}

bool ClassicBluetoothHandler::IsDeviceConnectedBySystem(BTH_ADDR address) {
    BLUETOOTH_DEVICE_INFO deviceInfo = {0};
    deviceInfo.dwSize = sizeof(BLUETOOTH_DEVICE_INFO);
    deviceInfo.Address.ullLong = address;
    
    DWORD result = BluetoothGetDeviceInfo(nullptr, &deviceInfo);
    if (result == ERROR_SUCCESS) {
        // 如果设备未配对（fAuthenticated == false），说明设备已被删除，不应该检查连接状态
        // 因为即使设备不在配对列表中，注册表中可能仍有残留信息
        if (!deviceInfo.fAuthenticated) {
            std::wcout << L"[ClassicBt] ℹ️ Device is not paired (fAuthenticated=FALSE), treating as not connected by system" << std::endl;
            return false;
        }
        
        // 检查设备是否已连接（fConnected标志）
        if (deviceInfo.fConnected) {
            std::wcout << L"[ClassicBt] ⚠️ Device is connected by system (fConnected=TRUE, fAuthenticated=TRUE)" << std::endl;
            return true;
        } else {
            std::wcout << L"[ClassicBt] ℹ️ Device is paired but not connected (fConnected=FALSE, fAuthenticated=TRUE)" << std::endl;
        }
    } else {
        // 如果获取设备信息失败，说明设备可能已被完全删除
        std::wcout << L"[ClassicBt] ℹ️ Failed to get device info (error: " << result << L"), device may be completely removed" << std::endl;
    }
    
    return false;
}

bool ClassicBluetoothHandler::DisconnectSystemConnection(BTH_ADDR address) {
    // SPP服务的UUID: {00001101-0000-1000-8000-00805F9B34FB}
    GUID sppServiceUuid = {0x00001101, 0x0000, 0x1000, {0x80, 0x00, 0x00, 0x80, 0x5F, 0x9B, 0x34, 0xFB}};
    
    BLUETOOTH_DEVICE_INFO deviceInfo = {0};
    deviceInfo.dwSize = sizeof(BLUETOOTH_DEVICE_INFO);
    deviceInfo.Address.ullLong = address;
    
    // 获取设备信息
    DWORD result = BluetoothGetDeviceInfo(nullptr, &deviceInfo);
    if (result != ERROR_SUCCESS) {
        std::wcout << L"[ClassicBt] ⚠️ Failed to get device info for disconnection, error: " << result << std::endl;
        return false;
    }
    
    std::wcout << L"[ClassicBt] 🔍 Device connection status - fConnected: " << (deviceInfo.fConnected ? L"TRUE" : L"FALSE") 
               << L", fAuthenticated: " << (deviceInfo.fAuthenticated ? L"TRUE" : L"FALSE") << std::endl;
    
    // 方法1: 尝试禁用SPP服务以断开系统连接
    #pragma warning(push)
    #pragma warning(disable: 4995)  // 禁用弃用警告
    result = BluetoothSetServiceState(
        nullptr,
        &deviceInfo,
        &sppServiceUuid,
        BLUETOOTH_SERVICE_DISABLE
    );
    #pragma warning(pop)
    
    if (result == ERROR_SUCCESS) {
        std::wcout << L"[ClassicBt] ✅ Successfully disabled SPP service" << std::endl;
        // 等待服务禁用生效
        std::this_thread::sleep_for(std::chrono::milliseconds(300));
        
        // 再次检查连接状态
        result = BluetoothGetDeviceInfo(nullptr, &deviceInfo);
        if (result == ERROR_SUCCESS && !deviceInfo.fConnected) {
            std::wcout << L"[ClassicBt] ✅ Device is no longer connected by system" << std::endl;
            return true;
        }
    } else {
        std::wcout << L"[ClassicBt] ⚠️ BluetoothSetServiceState failed, error: " << result << std::endl;
    }
    
    // 方法2: 如果设备仍然显示为已连接，尝试移除并重新配对（仅在必要时）
    // 注意：这可能会删除配对信息，所以只在其他方法都失败时使用
    if (deviceInfo.fConnected) {
        std::wcout << L"[ClassicBt] ⚠️ Device still shows as connected, but will proceed with connection attempt" << std::endl;
        std::wcout << L"[ClassicBt] 💡 Tip: If connection still fails, try removing the device from Windows Settings and re-pairing" << std::endl;
    }
    
    return false; // 返回false表示未能完全断开，但允许继续尝试连接
}

std::string ClassicBluetoothHandler::GetLastConnectionError() const {
    std::lock_guard<std::mutex> errorLock(errorMutex_);
    return lastConnectionError_;
}
