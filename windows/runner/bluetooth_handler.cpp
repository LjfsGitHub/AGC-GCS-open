// 必须在包含 windows.h 之前包含 WinRT 头文件
// bluetooth_handler.h 已经包含了 WinRT 头文件，所以先包含它
#include "bluetooth_handler.h"

#include <sstream>
#include <iomanip>
#include <algorithm>
#include <iostream>
#include <functional>
#include <memory>
#include <utility>

// 现在可以安全地包含 windows.h，因为 WinRT 头文件已经包含
// 使用 WIN32_LEAN_AND_MEAN 来减少冲突
#ifndef WIN32_LEAN_AND_MEAN
#define WIN32_LEAN_AND_MEAN
#endif
#ifndef NOMINMAX
#define NOMINMAX
#endif
// 确保 _WINSOCKAPI_ 已定义，防止 windows.h 包含 winsock.h
#ifndef _WINSOCKAPI_
#define _WINSOCKAPI_
#endif

// 包含 windows.h
// WinRT 的 IUnknown 在 winrt 命名空间中，传统 COM 的 IUnknown 在全局命名空间
// 它们应该不会冲突，但如果仍然有冲突，可能需要使用 #undef
#include <windows.h>

// WinRT 集合迭代辅助：使用临时变量和直接调用
// 注意：WinRT 的 Size() 和 GetAt() 需要 auto 推导，所以我们在调用处直接使用

// 辅助函数：在 STA 线程上使用消息泵等待异步操作完成
// 这避免了在 STA 线程上使用 .get() 导致的死锁问题

/// 安全取消/关闭未完成的 WinRT IAsyncOperation，避免超时或断开后句柄/线程池泄漏。
/// 对 Completed 状态调用 Close 是幂等的；对 Started/Error 状态调用 Close 可立即释放底层资源。
template <typename T>
void CloseAsyncOperation(winrt::Windows::Foundation::IAsyncOperation<T> const& op) {
    if (!op) return;
    try {
        const auto status = op.Status();
        if (status == winrt::Windows::Foundation::AsyncStatus::Started ||
            status == winrt::Windows::Foundation::AsyncStatus::Canceled ||
            status == winrt::Windows::Foundation::AsyncStatus::Error) {
            op.Close();
        }
    } catch (const winrt::hresult_error& e) {
        std::wcout << L"[BluetoothHandler] ⚠️ CloseAsyncOperation: 0x" << std::hex
                   << e.code().value << std::dec << std::endl;
    } catch (...) {
        // 忽略取消过程中的异常，不要因清理失败而中断主流程
    }
}

// 重载 1: 处理 IAsyncOperation<BluetoothLEDevice>
BluetoothLEDevice WaitForAsyncWithMessagePump(winrt::Windows::Foundation::IAsyncOperation<BluetoothLEDevice> asyncOp) {
    bool completed = false;
    BluetoothLEDevice result{ nullptr };
    winrt::hresult error = S_OK;
    const DWORD timeoutMs = 30000; // 30秒超时
    DWORD startTime = GetTickCount();
    
    try {
        asyncOp.Completed([&completed, &result, &error](winrt::Windows::Foundation::IAsyncOperation<BluetoothLEDevice> const& op, winrt::Windows::Foundation::AsyncStatus status) {
            try {
                if (status == winrt::Windows::Foundation::AsyncStatus::Completed) {
                    try {
                        result = op.GetResults();
                    } catch (const winrt::hresult_error& e) {
                        error = e.code();
                    } catch (...) {
                        error = winrt::hresult_error(winrt::to_hresult()).code();
                    }
                } else {
                    error = op.ErrorCode();
                }
            } catch (...) {
                error = E_FAIL;
            }
            completed = true;
        });
        
        MSG msg;
        while (!completed) {
            // 检查超时
            DWORD elapsed = GetTickCount() - startTime;
            if (elapsed > timeoutMs) {
                std::wcout << L"[BluetoothHandler] ⚠️ WaitForAsyncWithMessagePump timeout after " << elapsed << L"ms" << std::endl;
                error = ERROR_TIMEOUT;
                completed = true;
                CloseAsyncOperation(asyncOp);
                break;
            }
            
            while (PeekMessage(&msg, nullptr, 0, 0, PM_REMOVE)) {
                TranslateMessage(&msg);
                DispatchMessage(&msg);
            }
            
            if (completed) {
                break;
            }
            
            Sleep(1);
        }
        
        if (FAILED(error)) {
            std::wcout << L"[BluetoothHandler] ❌ WaitForAsyncWithMessagePump failed with error: 0x" << std::hex << error.value << std::dec << std::endl;
            throw winrt::hresult_error(error);
        }
    } catch (const winrt::hresult_error& e) {
        std::wcout << L"[BluetoothHandler] ❌ WinRT exception in WaitForAsyncWithMessagePump: 0x" << std::hex << e.code().value << std::dec << L", " << e.message().c_str() << std::endl;
        throw;
    } catch (const std::exception& e) {
        std::wcout << L"[BluetoothHandler] ❌ Exception in WaitForAsyncWithMessagePump: " << e.what() << std::endl;
        throw winrt::hresult_error(E_FAIL);
    } catch (...) {
        std::wcout << L"[BluetoothHandler] ❌ Unknown exception in WaitForAsyncWithMessagePump" << std::endl;
        throw winrt::hresult_error(E_FAIL);
    }
    
    return result;
}

// 重载 2: 处理 IAsyncOperation<GattDeviceServicesResult>
GattDeviceServicesResult WaitForAsyncWithMessagePump(winrt::Windows::Foundation::IAsyncOperation<GattDeviceServicesResult> asyncOp) {
    bool completed = false;
    GattDeviceServicesResult result{ nullptr };
    winrt::hresult error = S_OK;
    const DWORD timeoutMs = 30000; // 30秒超时
    DWORD startTime = GetTickCount();
    
    try {
        asyncOp.Completed([&completed, &result, &error](winrt::Windows::Foundation::IAsyncOperation<GattDeviceServicesResult> const& op, winrt::Windows::Foundation::AsyncStatus status) {
            try {
                if (status == winrt::Windows::Foundation::AsyncStatus::Completed) {
                    try {
                        result = op.GetResults();
                    } catch (const winrt::hresult_error& e) {
                        error = e.code();
                    } catch (...) {
                        error = winrt::hresult_error(winrt::to_hresult()).code();
                    }
                } else {
                    error = op.ErrorCode();
                }
            } catch (...) {
                error = E_FAIL;
            }
            completed = true;
        });
        
        MSG msg;
        while (!completed) {
            // 检查超时
            DWORD elapsed = GetTickCount() - startTime;
            if (elapsed > timeoutMs) {
                std::wcout << L"[BluetoothHandler] ⚠️ WaitForAsyncWithMessagePump timeout after " << elapsed << L"ms" << std::endl;
                error = ERROR_TIMEOUT;
                completed = true;
                CloseAsyncOperation(asyncOp);
                break;
            }
            
            while (PeekMessage(&msg, nullptr, 0, 0, PM_REMOVE)) {
                TranslateMessage(&msg);
                DispatchMessage(&msg);
            }
            
            if (completed) {
                break;
            }
            
            Sleep(1);
        }
        
        if (FAILED(error)) {
            std::wcout << L"[BluetoothHandler] ❌ WaitForAsyncWithMessagePump failed with error: 0x" << std::hex << error.value << std::dec << std::endl;
            throw winrt::hresult_error(error);
        }
    } catch (const winrt::hresult_error& e) {
        std::wcout << L"[BluetoothHandler] ❌ WinRT exception in WaitForAsyncWithMessagePump: 0x" << std::hex << e.code().value << std::dec << L", " << e.message().c_str() << std::endl;
        throw;
    } catch (const std::exception& e) {
        std::wcout << L"[BluetoothHandler] ❌ Exception in WaitForAsyncWithMessagePump: " << e.what() << std::endl;
        throw winrt::hresult_error(E_FAIL);
    } catch (...) {
        std::wcout << L"[BluetoothHandler] ❌ Unknown exception in WaitForAsyncWithMessagePump" << std::endl;
        throw winrt::hresult_error(E_FAIL);
    }
    
    return result;
}

// 重载 3: 处理 IAsyncOperation<GattCharacteristicsResult>
GattCharacteristicsResult WaitForAsyncWithMessagePump(winrt::Windows::Foundation::IAsyncOperation<GattCharacteristicsResult> asyncOp) {
    bool completed = false;
    GattCharacteristicsResult result{ nullptr };
    winrt::hresult error = S_OK;
    const DWORD timeoutMs = 30000; // 30秒超时
    DWORD startTime = GetTickCount();
    
    try {
        asyncOp.Completed([&completed, &result, &error](winrt::Windows::Foundation::IAsyncOperation<GattCharacteristicsResult> const& op, winrt::Windows::Foundation::AsyncStatus status) {
            try {
                if (status == winrt::Windows::Foundation::AsyncStatus::Completed) {
                    try {
                        result = op.GetResults();
                    } catch (const winrt::hresult_error& e) {
                        error = e.code();
                    } catch (...) {
                        error = winrt::hresult_error(winrt::to_hresult()).code();
                    }
                } else {
                    error = op.ErrorCode();
                }
            } catch (...) {
                error = E_FAIL;
            }
            completed = true;
        });
        
        MSG msg;
        while (!completed) {
            // 检查超时
            DWORD elapsed = GetTickCount() - startTime;
            if (elapsed > timeoutMs) {
                std::wcout << L"[BluetoothHandler] ⚠️ WaitForAsyncWithMessagePump timeout after " << elapsed << L"ms" << std::endl;
                error = ERROR_TIMEOUT;
                completed = true;
                CloseAsyncOperation(asyncOp);
                break;
            }
            
            while (PeekMessage(&msg, nullptr, 0, 0, PM_REMOVE)) {
                TranslateMessage(&msg);
                DispatchMessage(&msg);
            }
            
            if (completed) {
                break;
            }
            
            Sleep(1);
        }
        
        if (FAILED(error)) {
            std::wcout << L"[BluetoothHandler] ❌ WaitForAsyncWithMessagePump failed with error: 0x" << std::hex << error.value << std::dec << std::endl;
            throw winrt::hresult_error(error);
        }
    } catch (const winrt::hresult_error& e) {
        std::wcout << L"[BluetoothHandler] ❌ WinRT exception in WaitForAsyncWithMessagePump: 0x" << std::hex << e.code().value << std::dec << L", " << e.message().c_str() << std::endl;
        throw;
    } catch (const std::exception& e) {
        std::wcout << L"[BluetoothHandler] ❌ Exception in WaitForAsyncWithMessagePump: " << e.what() << std::endl;
        throw winrt::hresult_error(E_FAIL);
    } catch (...) {
        std::wcout << L"[BluetoothHandler] ❌ Unknown exception in WaitForAsyncWithMessagePump" << std::endl;
        throw winrt::hresult_error(E_FAIL);
    }
    
    return result;
}

// 重载 4: 处理 IAsyncOperation<GattCommunicationStatus>
GattCommunicationStatus WaitForAsyncWithMessagePump(winrt::Windows::Foundation::IAsyncOperation<GattCommunicationStatus> asyncOp) {
    bool completed = false;
    GattCommunicationStatus result = GattCommunicationStatus::Unreachable;
    winrt::hresult error = S_OK;
    const DWORD timeoutMs = 30000; // 30秒超时
    DWORD startTime = GetTickCount();
    
    try {
        asyncOp.Completed([&completed, &result, &error](winrt::Windows::Foundation::IAsyncOperation<GattCommunicationStatus> const& op, winrt::Windows::Foundation::AsyncStatus status) {
            try {
                if (status == winrt::Windows::Foundation::AsyncStatus::Completed) {
                    try {
                        result = op.GetResults();
                    } catch (const winrt::hresult_error& e) {
                        error = e.code();
                    } catch (...) {
                        error = winrt::hresult_error(winrt::to_hresult()).code();
                    }
                } else {
                    error = op.ErrorCode();
                }
            } catch (...) {
                error = E_FAIL;
            }
            completed = true;
        });
        
        MSG msg;
        while (!completed) {
            // 检查超时
            DWORD elapsed = GetTickCount() - startTime;
            if (elapsed > timeoutMs) {
                std::wcout << L"[BluetoothHandler] ⚠️ WaitForAsyncWithMessagePump timeout after " << elapsed << L"ms" << std::endl;
                error = ERROR_TIMEOUT;
                completed = true;
                CloseAsyncOperation(asyncOp);
                break;
            }
            
            while (PeekMessage(&msg, nullptr, 0, 0, PM_REMOVE)) {
                TranslateMessage(&msg);
                DispatchMessage(&msg);
            }
            
            if (completed) {
                break;
            }
            
            Sleep(1);
        }
        
        if (FAILED(error)) {
            std::wcout << L"[BluetoothHandler] ❌ WaitForAsyncWithMessagePump failed with error: 0x" << std::hex << error.value << std::dec << std::endl;
            throw winrt::hresult_error(error);
        }
    } catch (const winrt::hresult_error& e) {
        std::wcout << L"[BluetoothHandler] ❌ WinRT exception in WaitForAsyncWithMessagePump: 0x" << std::hex << e.code().value << std::dec << L", " << e.message().c_str() << std::endl;
        throw;
    } catch (const std::exception& e) {
        std::wcout << L"[BluetoothHandler] ❌ Exception in WaitForAsyncWithMessagePump: " << e.what() << std::endl;
        throw winrt::hresult_error(E_FAIL);
    } catch (...) {
        std::wcout << L"[BluetoothHandler] ❌ Unknown exception in WaitForAsyncWithMessagePump" << std::endl;
        throw winrt::hresult_error(E_FAIL);
    }
    
    return result;
}

// 重载 5: 处理 IAsyncOperation<DeviceInformationCollection>（已配对 BLE 枚举）
DeviceInformationCollection WaitForAsyncWithMessagePump(
    winrt::Windows::Foundation::IAsyncOperation<DeviceInformationCollection> asyncOp) {
    bool completed = false;
    DeviceInformationCollection result{ nullptr };
    winrt::hresult error = S_OK;
    const DWORD timeoutMs = 30000;
    DWORD startTime = GetTickCount();

    try {
        asyncOp.Completed([&completed, &result, &error](
                              winrt::Windows::Foundation::IAsyncOperation<DeviceInformationCollection> const& op,
                              winrt::Windows::Foundation::AsyncStatus status) {
            try {
                if (status == winrt::Windows::Foundation::AsyncStatus::Completed) {
                    try {
                        result = op.GetResults();
                    } catch (const winrt::hresult_error& e) {
                        error = e.code();
                    } catch (...) {
                        error = winrt::hresult_error(winrt::to_hresult()).code();
                    }
                } else {
                    error = op.ErrorCode();
                }
            } catch (...) {
                error = E_FAIL;
            }
            completed = true;
        });

        while (!completed) {
            const DWORD elapsed = GetTickCount() - startTime;
            if (elapsed > timeoutMs) {
                std::wcout << L"[BluetoothHandler] ⚠️ WaitForAsyncWithMessagePump timeout after "
                           << elapsed << L"ms" << std::endl;
                CloseAsyncOperation(asyncOp);
                throw winrt::hresult_error(HRESULT_FROM_WIN32(WAIT_TIMEOUT));
            }

            MSG msg;
            while (PeekMessage(&msg, nullptr, 0, 0, PM_REMOVE)) {
                TranslateMessage(&msg);
                DispatchMessage(&msg);
            }

            Sleep(1);
        }

        if (FAILED(error)) {
            throw winrt::hresult_error(error);
        }
    } catch (...) {
        throw;
    }

    return result;
}

DeviceInformation WaitForAsyncWithMessagePump(
    winrt::Windows::Foundation::IAsyncOperation<DeviceInformation> asyncOp) {
    bool completed = false;
    DeviceInformation result{ nullptr };
    winrt::hresult error = S_OK;
    const DWORD timeoutMs = 30000;
    DWORD startTime = GetTickCount();

    asyncOp.Completed([&completed, &result, &error](
                          winrt::Windows::Foundation::IAsyncOperation<DeviceInformation> const& op,
                          winrt::Windows::Foundation::AsyncStatus status) {
        try {
            if (status == winrt::Windows::Foundation::AsyncStatus::Completed) {
                result = op.GetResults();
            } else {
                error = op.ErrorCode();
            }
        } catch (...) {
            error = E_FAIL;
        }
        completed = true;
    });

    while (!completed) {
        if (GetTickCount() - startTime > timeoutMs) {
            CloseAsyncOperation(asyncOp);
            throw winrt::hresult_error(HRESULT_FROM_WIN32(WAIT_TIMEOUT));
        }
        MSG msg;
        while (PeekMessage(&msg, nullptr, 0, 0, PM_REMOVE)) {
            TranslateMessage(&msg);
            DispatchMessage(&msg);
        }
        Sleep(1);
    }
    if (FAILED(error)) {
        throw winrt::hresult_error(error);
    }
    return result;
}

DevicePairingResult WaitForAsyncWithMessagePump(
    winrt::Windows::Foundation::IAsyncOperation<DevicePairingResult> asyncOp) {
    bool completed = false;
    DevicePairingResult result{ nullptr };
    winrt::hresult error = S_OK;
    const DWORD timeoutMs = 20000; // 配对弹窗等待上限 20 秒
    DWORD startTime = GetTickCount();

    asyncOp.Completed([&completed, &result, &error](
                          winrt::Windows::Foundation::IAsyncOperation<DevicePairingResult> const& op,
                          winrt::Windows::Foundation::AsyncStatus status) {
        try {
            if (status == winrt::Windows::Foundation::AsyncStatus::Completed) {
                result = op.GetResults();
            } else {
                error = op.ErrorCode();
            }
        } catch (...) {
            error = E_FAIL;
        }
        completed = true;
    });

    while (!completed) {
        if (GetTickCount() - startTime > timeoutMs) {
            CloseAsyncOperation(asyncOp);
            throw winrt::hresult_error(HRESULT_FROM_WIN32(WAIT_TIMEOUT));
        }
        MSG msg;
        while (PeekMessage(&msg, nullptr, 0, 0, PM_REMOVE)) {
            TranslateMessage(&msg);
            DispatchMessage(&msg);
        }
        Sleep(1);
    }
    if (FAILED(error)) {
        throw winrt::hresult_error(error);
    }
    return result;
}

bool TryPairBleDeviceInfo(const DeviceInformation& devInfo) {
    try {
        const DeviceInformationPairing pairing = devInfo.Pairing();
        if (pairing.IsPaired()) {
            std::wcout << L"[BluetoothHandler] ✅ BLE device already paired" << std::endl;
            return true;
        }
        if (!pairing.CanPair()) {
            std::wcout << L"[BluetoothHandler] ℹ️ BLE device cannot pair via API, continuing" << std::endl;
            return true;
        }
        std::wcout << L"[BluetoothHandler] 🔐 Pairing BLE device before GATT connect..." << std::endl;
        const DevicePairingResult pairResult = WaitForAsyncWithMessagePump(
            pairing.Custom().PairAsync(DevicePairingKinds::ConfirmOnly));
        const auto status = pairResult.Status();
        std::wcout << L"[BluetoothHandler] 🔐 Pair result status: "
                   << static_cast<int>(status) << std::endl;
        return status == DevicePairingResultStatus::Paired ||
               status == DevicePairingResultStatus::AlreadyPaired;
    } catch (const winrt::hresult_error& e) {
        std::wcout << L"[BluetoothHandler] ⚠️ TryPairBleDeviceInfo failed: 0x"
                   << std::hex << e.code().value << std::dec << std::endl;
        return true;
    } catch (...) {
        return true;
    }
}

BluetoothLEDevice OpenBleDevice(uint64_t address) {
    try {
        auto device = WaitForAsyncWithMessagePump(
            BluetoothLEDevice::FromBluetoothAddressAsync(address));
        if (!device) {
            return nullptr;
        }
        try {
            const DeviceInformation devInfo = WaitForAsyncWithMessagePump(
                DeviceInformation::CreateFromIdAsync(device.DeviceId()));
            if (devInfo) {
                TryPairBleDeviceInfo(devInfo);
            }
        } catch (...) {
        }
        std::wcout << L"[BluetoothHandler] ✅ OpenBleDevice via FromBluetoothAddressAsync" << std::endl;
        return device;
    } catch (const winrt::hresult_error& e) {
        std::wcout << L"[BluetoothHandler] ⚠️ OpenBleDevice failed: 0x"
                   << std::hex << e.code().value << std::dec << L", "
                   << e.message().c_str() << std::endl;
    } catch (...) {
    }
    return nullptr;
}

namespace {

std::string TrimAsciiWhitespace(const std::string& s) {
    size_t start = 0;
    while (start < s.size()) {
        const unsigned char c = static_cast<unsigned char>(s[start]);
        if (c == ' ' || c == '\t' || c == '\r' || c == '\n') {
            ++start;
        } else {
            break;
        }
    }
    size_t end = s.size();
    while (end > start) {
        const unsigned char c = static_cast<unsigned char>(s[end - 1]);
        if (c == ' ' || c == '\t' || c == '\r' || c == '\n') {
            --end;
        } else {
            break;
        }
    }
    return s.substr(start, end - start);
}

// 与 Flutter `_bleAdvertisedNameIsMeaningful` 对齐：WinRT 常把无友好名设备填成 Bluetooth
bool IsPlaceholderBleDisplayNameUtf8(const std::string& raw) {
    const std::string t = TrimAsciiWhitespace(raw);
    if (t.empty()) {
        return true;
    }
    std::string lower;
    lower.reserve(t.size());
    for (unsigned char uc : t) {
        char c = static_cast<char>(uc);
        if (c >= 'A' && c <= 'Z') {
            lower += static_cast<char>(c - 'A' + 'a');
        } else {
            lower += c;
        }
    }
    if (lower == "bluetooth" || lower == "bluetooth le" || lower == "bluetoothlowenergy") {
        return true;
    }
    // WinRT 无友好名时常返回 "Bluetooth 48:9e:bd:89:f1:68" 这类占位
    if (lower.rfind("bluetooth ", 0) == 0 || lower.rfind("bluetooth le ", 0) == 0) {
        return true;
    }
    if (lower == "unknown device") {
        return true;
    }
    // UTF-8 字面量避免 u8""（C++20 下为 char8_t*，与 std::string 不可直接 ==）
    static const char kUnknownZh[] = "\xe6\x9c\xaa\xe7\x9f\xa5\xe8\xae\xbe\xe5\xa4\x87";  // 未知设备
    static const char kBluetoothZh[] = "\xe8\x93\x9d\xe7\x89\x99";                          // 蓝牙
    if (t == kUnknownZh || t == kBluetoothZh) {
        return true;
    }
    return false;
}

std::string WideStringToUtf8(std::wstring_view wstr) {
    if (wstr.empty()) {
        return {};
    }
    const int sizeNeeded = WideCharToMultiByte(
        CP_UTF8, 0, wstr.data(), static_cast<int>(wstr.size()),
        nullptr, 0, nullptr, nullptr);
    if (sizeNeeded <= 0) {
        return {};
    }
    std::string result(static_cast<size_t>(sizeNeeded), '\0');
    WideCharToMultiByte(
        CP_UTF8, 0, wstr.data(), static_cast<int>(wstr.size()),
        result.data(), sizeNeeded, nullptr, nullptr);
    return result;
}

std::string ReadUtf8AdvertisementField(const IBuffer& buffer) {
    if (!buffer || buffer.Length() == 0) {
        return {};
    }
    DataReader reader = DataReader::FromBuffer(buffer);
    const uint32_t length = reader.UnconsumedBufferLength();
    if (length == 0) {
        return {};
    }
    std::vector<uint8_t> bytes(length);
    reader.ReadBytes(bytes);
    std::string name;
    name.reserve(length);
    for (uint8_t byte : bytes) {
        if (byte == 0) {
            break;
        }
        name += static_cast<char>(byte);
    }
    return TrimAsciiWhitespace(name);
}

// 从 AD 包解析 Complete/Short Local Name（0x09/0x08）；Scan Response 常在此携带真实广播名。
std::string ExtractLocalNameFromDataSections(const BluetoothLEAdvertisement& advertisement) {
    std::string completeName;
    std::string shortName;
    try {
        for (const auto& section : advertisement.DataSections()) {
            const uint8_t dataType = section.DataType();
            if (dataType != 0x08 && dataType != 0x09) {
                continue;
            }
            const std::string parsed = ReadUtf8AdvertisementField(section.Data());
            if (parsed.empty() || IsPlaceholderBleDisplayNameUtf8(parsed)) {
                continue;
            }
            if (dataType == 0x09) {
                completeName = parsed;
            } else if (shortName.empty()) {
                shortName = parsed;
            }
        }
    } catch (...) {
    }
    return !completeName.empty() ? completeName : shortName;
}

std::string ExtractBleAdvertisedName(const BluetoothLEAdvertisement& advertisement) {
    std::string name;
    try {
        const auto localName = advertisement.LocalName();
        if (!localName.empty()) {
            name = WideStringToUtf8(localName);
            if (!name.empty() && !IsPlaceholderBleDisplayNameUtf8(name)) {
                return name;
            }
        }
    } catch (...) {
        name.clear();
    }

    const std::string fromSections = ExtractLocalNameFromDataSections(advertisement);
    if (!fromSections.empty()) {
        return fromSections;
    }
    return name;
}

}  // namespace

BluetoothHandler::BluetoothHandler()
    : isScanning_(false), connectionState_(BleConnectionState::Disconnected), mainThreadHwnd_(nullptr), mainThreadId_(0) {
    // WinRT 已在 main.cpp 中初始化，这里不需要再次初始化
}

void BluetoothHandler::SetMainThreadWindow(HWND hwnd, uint32_t threadId) {
    std::lock_guard<std::mutex> lock(hwndMutex_);
    mainThreadHwnd_ = hwnd;
    mainThreadId_ = threadId;
}

void BluetoothHandler::ProcessDataReceivedOnMainThread(const std::vector<uint8_t>& data) {
    // 拉参时每秒可能上千包；旧条件 `data.size() > 0` 等于每包打日志，UI 会被日志拖死后 30s 无进度断连。
    static int dataCount = 0;
    dataCount++;
    if (dataCount == 1 || dataCount % 500 == 0) {
        std::wcout << L"[BluetoothHandler] 📥 BLE RX batches=" << dataCount
                   << L" last_len=" << data.size() << std::endl;
    }

    if (onDataReceivedCallback_) {
        onDataReceivedCallback_(data);
    }
}

void BluetoothHandler::ProcessAdvertisementOnMainThread(uint64_t address, int rssi, bool isConnectable, const std::string& deviceName) {
    PublishAdvertisedDevice(address, rssi, isConnectable, deviceName);
}

void BluetoothHandler::PublishAdvertisedDevice(
    uint64_t address, int rssi, bool isConnectable, const std::string& rawName) {
    const std::string mac = BluetoothAddressToString(address);
    std::string displayName = mac;
    if (!rawName.empty() && rawName != "未知设备" &&
        !IsPlaceholderBleDisplayNameUtf8(rawName)) {
        displayName = rawName;
    }

    bool shouldNotify = true;
    {
        std::lock_guard<std::mutex> lock(devicesMutex_);
        const auto it = discoveredDevices_.find(address);
        if (it != discoveredDevices_.end()) {
            const std::string& prevName = it->second.deviceName;
            const bool prevHasRealName =
                prevName != mac &&
                !IsPlaceholderBleDisplayNameUtf8(prevName) &&
                prevName != "未知设备";
            const bool newHasRealName = displayName != mac;
            if (prevHasRealName && !newHasRealName) {
                shouldNotify = false;
            } else if (prevName == displayName) {
                shouldNotify = false;
            }
        }
        if (shouldNotify) {
            BleDeviceInfo device;
            device.bluetoothAddress = address;
            device.deviceId = mac;
            device.rssi = rssi;
            device.isConnectable = isConnectable;
            device.deviceName = displayName;
            discoveredDevices_[address] = device;
        }
    }

    if (shouldNotify && onDeviceFoundCallback_) {
        BleDeviceInfo device;
        device.bluetoothAddress = address;
        device.deviceId = mac;
        device.rssi = rssi;
        device.isConnectable = isConnectable;
        device.deviceName = displayName;
        onDeviceFoundCallback_(device);
    }
}

void BluetoothHandler::StopScanOnMainThread() {
    // 这个方法应该只在主线程上调用
    try {
        if (watcher_) {
            try {
                watcher_.Stop();
            } catch (...) {
                // 忽略停止错误，继续清理
            }
            try {
                watcher_.Received(watcherReceivedToken_);
            } catch (...) {
                // 忽略取消注册错误，继续清理
            }
            try {
                watcher_.Stopped(watcherStoppedToken_);
            } catch (...) {
                // 忽略取消注册错误，继续清理
            }
            watcher_ = nullptr;
        }
        isScanning_ = false;
        onDeviceFoundCallback_ = nullptr;
        
        std::wcout << L"[BluetoothHandler] ✅ Scan stopped and cleaned up on main thread" << std::endl;
    } catch (const winrt::hresult_error& e) {
        std::wcout << L"[BluetoothHandler] ❌ WinRT exception in StopScanOnMainThread: 0x" << std::hex << e.code().value << std::dec << L", " << e.message().c_str() << std::endl;
        // 即使出错也要确保状态被重置
        watcher_ = nullptr;
        isScanning_ = false;
        onDeviceFoundCallback_ = nullptr;
    } catch (const std::exception& e) {
        std::wcout << L"[BluetoothHandler] ❌ Exception in StopScanOnMainThread: " << e.what() << std::endl;
        // 即使出错也要确保状态被重置
        watcher_ = nullptr;
        isScanning_ = false;
        onDeviceFoundCallback_ = nullptr;
    } catch (...) {
        std::wcout << L"[BluetoothHandler] ❌ Unknown exception in StopScanOnMainThread" << std::endl;
        // 即使出错也要确保状态被重置
        watcher_ = nullptr;
        isScanning_ = false;
        onDeviceFoundCallback_ = nullptr;
    }
}

void BluetoothHandler::CleanupConnectionOnMainThread() {
    // 这个方法应该只在主线程上调用
    try {
        std::wcout << L"[BluetoothHandler] 🧹 Starting connection cleanup on main thread..." << std::endl;
        std::wcout << L"[BluetoothHandler] 📊 Current connection state before cleanup: " << static_cast<int>(connectionState_) << std::endl;
        
        // 第一步：先写入None到所有特征值的CCCD（停止设备端通知）
        // 这是Microsoft官方最佳实践：先停止设备端通知，再取消订阅
        for (auto& pair : characteristicValueChangedTokens_) {
            try {
                if (pair.first) {
                    // 先写入None到CCCD，停止设备端发送通知
                    try {
                        GattCommunicationStatus status = WaitForAsyncWithMessagePump(
                            pair.first.WriteClientCharacteristicConfigurationDescriptorAsync(
                                GattClientCharacteristicConfigurationDescriptorValue::None));
                        if (status != GattCommunicationStatus::Success) {
                            std::wcout << L"[BluetoothHandler] ⚠️ Failed to write None to CCCD, status: " << static_cast<int>(status) << std::endl;
                        }
                    } catch (const winrt::hresult_error& e) {
                        // 如果设备已断开，写入CCCD可能失败，这是正常的
                        if (e.code() != RO_E_CLOSED) {
                            std::wcout << L"[BluetoothHandler] ⚠️ WinRT exception writing None to CCCD: 0x" << std::hex << e.code().value << std::dec << std::endl;
                        }
                    } catch (...) {
                        // 忽略其他错误，继续清理
                    }
                    
                    // 然后取消订阅
                    try {
                        pair.first.ValueChanged(pair.second);
                    } catch (const winrt::hresult_error& e) {
                        std::wcout << L"[BluetoothHandler] ⚠️ WinRT exception unsubscribing characteristic: 0x" << std::hex << e.code().value << std::dec << std::endl;
                    } catch (const std::exception& e) {
                        std::wcout << L"[BluetoothHandler] ⚠️ Exception unsubscribing characteristic: " << e.what() << std::endl;
                    } catch (...) {
                        // 忽略其他错误，继续清理
                    }
                }
            } catch (...) {
                // 忽略单个特征值清理的错误，继续清理其他特征值
            }
        }
        characteristicValueChangedTokens_.clear();
        
        // 第二步：清理特征值和服务（使用std::exchange）
        notifyCharacteristics_.clear();
        writeCharacteristic_ = nullptr;
        {
            std::lock_guard<std::mutex> lock(pendingWriteMutex_);
            // 清空前取消所有未完成的 WriteWithoutResponse 异步操作，避免句柄泄漏。
            for (auto& pendingOp : pendingWrites_) {
                CloseAsyncOperation(pendingOp);
            }
            pendingWrites_.clear();
        }
        services_.clear();
        servicesResult_ = nullptr;
        
        // 第三步：关闭设备（使用std::exchange和Close）
        // Microsoft官方最佳实践：显式调用Close()关闭设备
        auto device = std::exchange(connectedDevice_, nullptr);
        if (device) {
            try {
                device.Close();  // 显式关闭设备
                std::wcout << L"[BluetoothHandler] ✅ Device closed successfully" << std::endl;
            } catch (const winrt::hresult_error& e) {
                std::wcout << L"[BluetoothHandler] ⚠️ WinRT exception closing device: 0x" << std::hex << e.code().value << std::dec << std::endl;
            } catch (...) {
                std::wcout << L"[BluetoothHandler] ⚠️ Exception closing device" << std::endl;
            }
        }

        // 第四步：清空回调和状态（使用std::exchange）
        // 注意：不要在清理时调用回调，因为清理可能是由于错误或其他原因触发的
        // 只有在正常断开时才应该调用回调
        auto oldState = connectionState_;
        auto stateCallback = std::exchange(onConnectionStateChangedCallback_, nullptr);
        auto dataCallback = std::exchange(onDataReceivedCallback_, nullptr);
        connectionState_ = BleConnectionState::Disconnected;
        // 回调已被安全地交换，现在可以安全地忽略它们（不调用回调，避免触发断开状态）
        
        std::wcout << L"[BluetoothHandler] ✅ Connection cleaned up on main thread (callbacks cleared, not called)" << std::endl;
        std::wcout << L"[BluetoothHandler] 📊 State changed from " << static_cast<int>(oldState) << L" to Disconnected during cleanup" << std::endl;
    } catch (const winrt::hresult_error& e) {
        std::wcout << L"[BluetoothHandler] ❌ WinRT exception in CleanupConnectionOnMainThread: 0x" << std::hex << e.code().value << std::dec << L", " << e.message().c_str() << std::endl;
        // 即使清理出错，也要确保状态被重置
        connectionState_ = BleConnectionState::Disconnected;
        onConnectionStateChangedCallback_ = nullptr;
        onDataReceivedCallback_ = nullptr;
    } catch (const std::exception& e) {
        std::wcout << L"[BluetoothHandler] ❌ Exception in CleanupConnectionOnMainThread: " << e.what() << std::endl;
        // 即使清理出错，也要确保状态被重置
        connectionState_ = BleConnectionState::Disconnected;
        onConnectionStateChangedCallback_ = nullptr;
        onDataReceivedCallback_ = nullptr;
    } catch (...) {
        std::wcout << L"[BluetoothHandler] ❌ Unknown exception in CleanupConnectionOnMainThread" << std::endl;
        // 即使清理出错，也要确保状态被重置
        connectionState_ = BleConnectionState::Disconnected;
        onConnectionStateChangedCallback_ = nullptr;
        onDataReceivedCallback_ = nullptr;
    }
}

BluetoothHandler::~BluetoothHandler() {
    StopScan();
    Disconnect();
}

std::string BluetoothHandler::BluetoothAddressToString(uint64_t address) const {
    std::ostringstream oss;
    oss << std::hex << std::setfill('0') << std::setw(12) << address;
    std::string result = oss.str();
    // 格式化为 MAC 地址格式：XX:XX:XX:XX:XX:XX
    std::string formatted;
    for (size_t i = 0; i < result.length(); i += 2) {
        if (i > 0) formatted += ":";
        formatted += result.substr(i, 2);
    }
    return formatted;
}

uint64_t BluetoothHandler::StringToBluetoothAddress(const std::string& addressStr) {
    // 移除冒号分隔符
    std::string clean = addressStr;
    clean.erase(std::remove(clean.begin(), clean.end(), ':'), clean.end());
    
    uint64_t address = 0;
    std::istringstream iss(clean);
    iss >> std::hex >> address;
    return address;
}

std::string BluetoothHandler::GuidToString(const winrt::guid& guid) {
    std::ostringstream oss;
    oss << std::hex << std::setfill('0')
        << std::setw(8) << guid.Data1 << "-"
        << std::setw(4) << guid.Data2 << "-"
        << std::setw(4) << guid.Data3 << "-"
        << std::setw(4) << (guid.Data4[0] << 8 | guid.Data4[1]) << "-"
        << std::setw(12) << ((uint64_t(guid.Data4[2]) << 40) |
                            (uint64_t(guid.Data4[3]) << 32) |
                            (uint64_t(guid.Data4[4]) << 24) |
                            (uint64_t(guid.Data4[5]) << 16) |
                            (uint64_t(guid.Data4[6]) << 8) |
                            guid.Data4[7]);
    return oss.str();
}

bool BluetoothHandler::StartScan(std::function<void(const BleDeviceInfo&)> onDeviceFound) {
    // 如果正在扫描，先停止并清理之前的扫描
    if (isScanning_) {
        std::wcout << L"[BluetoothHandler] ⚠️ Already scanning, stopping previous scan first..." << std::endl;
        StopScan();
        // 等待一小段时间确保清理完成
        Sleep(100);
    }

    // 确保watcher已经完全清理
    if (watcher_) {
        std::wcout << L"[BluetoothHandler] ⚠️ Watcher still exists, cleaning up..." << std::endl;
        try {
            watcher_.Stop();
            watcher_.Received(watcherReceivedToken_);
            watcher_.Stopped(watcherStoppedToken_);
        } catch (...) {
            // 忽略清理错误
        }
        watcher_ = nullptr;
    }

    onDeviceFoundCallback_ = onDeviceFound;
    discoveredDevices_.clear();

    try {
        // 确保在 STA 线程上创建 WinRT 对象
        watcher_ = BluetoothLEAdvertisementWatcher();
        
        // 设置扫描模式为主动扫描（可以获取更多信息）
        watcher_.ScanningMode(BluetoothLEScanningMode::Active);
        
        // 注册事件处理器
        watcherReceivedToken_ = watcher_.Received(
            [this](BluetoothLEAdvertisementWatcher sender,
                   BluetoothLEAdvertisementReceivedEventArgs args) {
                OnAdvertisementReceived(sender, args);
            });

        watcherStoppedToken_ = watcher_.Stopped(
            [this](BluetoothLEAdvertisementWatcher sender,
                   BluetoothLEAdvertisementWatcherStoppedEventArgs args) {
                OnWatcherStopped(sender, args);
            });

        // 开始扫描
        watcher_.Start();
        isScanning_ = true;
        std::wcout << L"[BluetoothHandler] ✅ Scan started successfully" << std::endl;
        return true;
    }
    catch (const winrt::hresult_error& e) {
        std::wcout << L"[BluetoothHandler] ❌ WinRT exception in StartScan: 0x" << std::hex << e.code().value << std::dec << L", " << e.message().c_str() << std::endl;
        watcher_ = nullptr;
        isScanning_ = false;
        return false;
    }
    catch (const std::exception& e) {
        std::wcout << L"[BluetoothHandler] ❌ Exception in StartScan: " << e.what() << std::endl;
        watcher_ = nullptr;
        isScanning_ = false;
        return false;
    }
    catch (...) {
        std::wcout << L"[BluetoothHandler] ❌ Unknown exception in StartScan" << std::endl;
        watcher_ = nullptr;
        isScanning_ = false;
        return false;
    }
}

void BluetoothHandler::StopScan() {
    if (!isScanning_ && !watcher_) {
        return;
    }

    try {
        // 确保在主线程上停止和清理 watcher
        // 检查当前线程是否为主线程
        HWND hwnd = nullptr;
        uint32_t mainThreadId = 0;
        {
            std::lock_guard<std::mutex> hwndLock(hwndMutex_);
            hwnd = mainThreadHwnd_;
            mainThreadId = mainThreadId_;
        }
        
        DWORD currentThreadId = GetCurrentThreadId();
        
        // 如果不在主线程，同步封送到主线程（PostMessage 会与后续 StartScan 乱序，导致扫不到设备）
        if (hwnd && static_cast<uint32_t>(currentThreadId) != mainThreadId) {
            SendMessage(hwnd, WM_USER + 10, 0, 0);
            return;
        }
        
        // 在主线程上执行清理
        if (watcher_) {
            try {
                watcher_.Stop();
            } catch (...) {
                // 忽略停止错误，继续清理
            }
            try {
                watcher_.Received(watcherReceivedToken_);
            } catch (...) {
                // 忽略取消注册错误，继续清理
            }
            try {
                watcher_.Stopped(watcherStoppedToken_);
            } catch (...) {
                // 忽略取消注册错误，继续清理
            }
            watcher_ = nullptr;
        }
        isScanning_ = false;
        onDeviceFoundCallback_ = nullptr;
        
        std::wcout << L"[BluetoothHandler] ✅ Scan stopped and cleaned up on main thread" << std::endl;
    }
    catch (const winrt::hresult_error& e) {
        std::wcout << L"[BluetoothHandler] ❌ WinRT exception in StopScan: 0x" << std::hex << e.code().value << std::dec << L", " << e.message().c_str() << std::endl;
        // 即使出错也要确保状态被重置
        watcher_ = nullptr;
        isScanning_ = false;
        onDeviceFoundCallback_ = nullptr;
    }
    catch (const std::exception& e) {
        std::wcout << L"[BluetoothHandler] ❌ Exception in StopScan: " << e.what() << std::endl;
        // 即使出错也要确保状态被重置
        watcher_ = nullptr;
        isScanning_ = false;
        onDeviceFoundCallback_ = nullptr;
    }
    catch (...) {
        std::wcout << L"[BluetoothHandler] ❌ Unknown exception in StopScan" << std::endl;
        // 即使出错也要确保状态被重置
        watcher_ = nullptr;
        isScanning_ = false;
        onDeviceFoundCallback_ = nullptr;
    }
}

void BluetoothHandler::OnAdvertisementReceived(
    BluetoothLEAdvertisementWatcher sender,
    BluetoothLEAdvertisementReceivedEventArgs args) {
    
    const uint64_t address = args.BluetoothAddress();
    const int rssi = args.RawSignalStrengthInDBm();
    const bool isConnectable = args.IsConnectable();

    DWORD threadId = GetCurrentThreadId();
    HWND hwnd = nullptr;
    uint32_t mainThreadId = 0;
    {
        std::lock_guard<std::mutex> hwndLock(hwndMutex_);
        hwnd = mainThreadHwnd_;
        mainThreadId = mainThreadId_;
    }
    
    // 在回调线程即解析广播名（LocalName + AD 0x08/0x09），再封送到主线程；原先传空名导致列表只有 MAC。
    std::string deviceName;
    try {
        deviceName = ExtractBleAdvertisedName(args.Advertisement());
    } catch (...) {
        deviceName.clear();
    }

    if (hwnd && static_cast<uint32_t>(threadId) != mainThreadId) {
        struct AdvertisementData {
            uint64_t address;
            int rssi;
            bool isConnectable;
            std::string deviceName;
        };

        auto* adData = new AdvertisementData{address, rssi, isConnectable, deviceName};
        PostMessage(hwnd, WM_USER + 7, reinterpret_cast<WPARAM>(adData), 0);
        return;
    }

    PublishAdvertisedDevice(address, rssi, isConnectable, deviceName);
}

void BluetoothHandler::OnWatcherStopped(
    BluetoothLEAdvertisementWatcher sender,
    BluetoothLEAdvertisementWatcherStoppedEventArgs args) {
    
    // 调试：记录线程ID
    DWORD threadId = GetCurrentThreadId();
    std::wcout << L"[BluetoothHandler] OnWatcherStopped called on thread: " << threadId << std::endl;
    
    // 检查是否在主线程，如果不是则封送到主线程
    HWND hwnd = nullptr;
    uint32_t mainThreadId = 0;
    {
        std::lock_guard<std::mutex> hwndLock(hwndMutex_);
        hwnd = mainThreadHwnd_;
        mainThreadId = mainThreadId_;
    }
    
    // 如果不在主线程，封送到主线程
    if (hwnd && static_cast<uint32_t>(threadId) != mainThreadId) {
        std::wcout << L"[BluetoothHandler] Not on main thread, marshaling watcher stopped event to main thread..." << std::endl;
        
        // 在回调线程上提取错误信息（基本类型）
        auto error = args.Error();
        int errorCode = static_cast<int>(error);  // 转换为 int
        
        // 创建包含错误信息的结构体
        struct WatcherStoppedData {
            int error;  // 使用 int 存储错误代码
        };
        
        auto* stoppedData = new WatcherStoppedData{errorCode};
        
        // 封送到主线程处理（使用 WM_USER + 9）
        PostMessage(hwnd, WM_USER + 9, reinterpret_cast<WPARAM>(stoppedData), 0);
        return;
    }
    
    // 在主线程上处理扫描停止事件
    std::wcout << L"[BluetoothHandler] 📴 Watcher stopped on main thread" << std::endl;
    auto error = args.Error();
    if (static_cast<int>(error) != 0) {  // 0 表示 Success
        std::wcout << L"[BluetoothHandler] ⚠️ Watcher stopped with error: " << static_cast<int>(error) << std::endl;
    }
}

std::vector<BleDeviceInfo> BluetoothHandler::GetBondedDevices() {
    std::vector<BleDeviceInfo> devices;

    try {
        const winrt::hstring selector =
            BluetoothLEDevice::GetDeviceSelectorFromPairingState(true);
        const DeviceInformationCollection infos =
            WaitForAsyncWithMessagePump(DeviceInformation::FindAllAsync(selector));

        std::wcout << L"[BluetoothHandler] GetBondedDevices: paired count="
                   << infos.Size() << std::endl;

        for (const DeviceInformation& info : infos) {
            try {
                BluetoothLEDevice leDevice =
                    WaitForAsyncWithMessagePump(BluetoothLEDevice::FromIdAsync(info.Id()));
                if (!leDevice) {
                    continue;
                }

                BleDeviceInfo device;
                device.bluetoothAddress = leDevice.BluetoothAddress();
                device.deviceId = BluetoothAddressToString(device.bluetoothAddress);
                device.rssi = 0;
                device.isConnectable = true;

                std::string displayName = device.deviceId;
                try {
                    const auto leName = leDevice.Name();
                    if (!leName.empty()) {
                        displayName = WideStringToUtf8(leName);
                    } else if (!info.Name().empty()) {
                        displayName = WideStringToUtf8(info.Name());
                    }
                } catch (...) {
                    if (!info.Name().empty()) {
                        displayName = WideStringToUtf8(info.Name());
                    }
                }

                if (!displayName.empty() &&
                    !IsPlaceholderBleDisplayNameUtf8(displayName)) {
                    device.deviceName = displayName;
                } else {
                    device.deviceName = device.deviceId;
                }

                devices.push_back(device);
                std::wcout << L"[BluetoothHandler]   paired BLE: "
                           << winrt::to_hstring(device.deviceName).c_str()
                           << L" (" << winrt::to_hstring(device.deviceId).c_str()
                           << L")" << std::endl;

                // 只读元数据不需要保持连接：显式 Close 释放底层句柄。
                // 微软文档要求 BluetoothLEDevice 用完必须 Close()，
                // 否则句柄要等引用计数归零/终结器才释放；枚举已配对设备
                // 每次刷新都会走到这里，漏了会随刷新次数累积。
                try {
                    leDevice.Close();
                } catch (...) {
                }
            } catch (const winrt::hresult_error& e) {
                std::wcout << L"[BluetoothHandler] ⚠️ GetBondedDevices item failed: 0x"
                           << std::hex << e.code().value << std::dec << std::endl;
            } catch (...) {
            }
        }
    } catch (const winrt::hresult_error& e) {
        std::wcout << L"[BluetoothHandler] ❌ GetBondedDevices failed: 0x"
                   << std::hex << e.code().value << std::dec << L", "
                   << e.message().c_str() << std::endl;
    } catch (...) {
        std::wcout << L"[BluetoothHandler] ❌ GetBondedDevices unknown error" << std::endl;
    }

    return devices;
}

bool BluetoothHandler::ConnectDevice(
    const std::string& deviceId,
    std::function<void(BleConnectionState)> onConnectionStateChanged,
    std::function<void(const std::vector<uint8_t>&)> onDataReceived) {
    
    // 调试：记录线程ID
    DWORD threadId = GetCurrentThreadId();
    std::wcout << L"[BluetoothHandler] 🔵 ConnectDevice called on thread: " << threadId << L", deviceId: " << deviceId.c_str() << std::endl;

    // WinRT：扫描与 GATT 连接不能同时进行，否则易卡住
    if (isScanning_) {
        std::wcout << L"[BluetoothHandler] 🛑 Stopping BLE scan before connect..." << std::endl;
        StopScan();
    }
    
    // 验证输入参数
    if (deviceId.empty()) {
        std::wcout << L"[BluetoothHandler] ❌ Invalid deviceId: empty string" << std::endl;
        return false;
    }
    
    std::lock_guard<std::mutex> lock(connectionMutex_);
    
    if (connectionState_ == BleConnectionState::Connected ||
        connectionState_ == BleConnectionState::Connecting) {
        std::wcout << L"[BluetoothHandler] ⚠️ Already connected or connecting, state: " << static_cast<int>(connectionState_) << std::endl;
        return false;
    }

    try {
        connectionState_ = BleConnectionState::Connecting;
        std::wcout << L"[BluetoothHandler] 🔄 Setting connection state to Connecting" << std::endl;
        onConnectionStateChangedCallback_ = onConnectionStateChanged;
        onDataReceivedCallback_ = onDataReceived;

        uint64_t address = StringToBluetoothAddress(deviceId);
        if (address == 0) {
            std::wcout << L"[BluetoothHandler] ❌ Invalid device address: " << deviceId.c_str() << std::endl;
            connectionState_ = BleConnectionState::Error;
            if (onConnectionStateChangedCallback_) {
                onConnectionStateChangedCallback_(connectionState_);
            }
            return false;
        }
        
        std::wcout << L"[BluetoothHandler] 📍 Opening BLE device, address: 0x" << std::hex << address << std::dec << std::endl;

        connectedDevice_ = OpenBleDevice(address);
        std::wcout << L"[BluetoothHandler] ✅ OpenBleDevice completed" << std::endl;

        // 空指针检查
        if (!connectedDevice_) {
            std::wcout << L"[BluetoothHandler] ❌ Failed to get BluetoothLEDevice (nullptr)" << std::endl;
            CleanupConnection();
            connectionState_ = BleConnectionState::Error;
            if (onConnectionStateChangedCallback_) {
                onConnectionStateChangedCallback_(connectionState_);
            }
            return false;
        }

        std::wcout << L"[BluetoothHandler] 🔍 Starting service discovery..." << std::endl;
        // 发现服务
        if (!DiscoverServices()) {
            std::wcout << L"[BluetoothHandler] ❌ Service discovery failed" << std::endl;
            CleanupConnection();
            connectionState_ = BleConnectionState::Error;
            if (onConnectionStateChangedCallback_) {
                onConnectionStateChangedCallback_(connectionState_);
            }
            return false;
        }

        std::wcout << L"[BluetoothHandler] 🔍 Starting characteristic subscription..." << std::endl;
        // 订阅特征值
        if (!SubscribeToCharacteristics()) {
            std::wcout << L"[BluetoothHandler] ❌ Characteristic subscription failed" << std::endl;
            CleanupConnection();
            connectionState_ = BleConnectionState::Error;
            if (onConnectionStateChangedCallback_) {
                onConnectionStateChangedCallback_(connectionState_);
            }
            return false;
        }

        std::wcout << L"[BluetoothHandler] ✅ Connection successful!" << std::endl;
        connectionState_ = BleConnectionState::Connected;
        if (onConnectionStateChangedCallback_) {
            std::wcout << L"[BluetoothHandler] 📤 Calling onConnectionStateChangedCallback_ with Connected state" << std::endl;
            onConnectionStateChangedCallback_(connectionState_);
        } else {
            std::wcout << L"[BluetoothHandler] ⚠️ onConnectionStateChangedCallback_ is nullptr, cannot notify connection success" << std::endl;
        }

        return true;
    }
    catch (const winrt::hresult_error& e) {
        std::wcout << L"[BluetoothHandler] ❌ WinRT exception in ConnectDevice: 0x" << std::hex << e.code().value << std::dec << L", " << e.message().c_str() << std::endl;
        CleanupConnection();
        connectionState_ = BleConnectionState::Error;
        if (onConnectionStateChangedCallback_) {
            onConnectionStateChangedCallback_(connectionState_);
        }
        return false;
    }
    catch (const std::exception& e) {
        std::wcout << L"[BluetoothHandler] ❌ Exception in ConnectDevice: " << e.what() << std::endl;
        CleanupConnection();
        connectionState_ = BleConnectionState::Error;
        if (onConnectionStateChangedCallback_) {
            onConnectionStateChangedCallback_(connectionState_);
        }
        return false;
    }
    catch (...) {
        std::wcout << L"[BluetoothHandler] ❌ Unknown exception in ConnectDevice" << std::endl;
        CleanupConnection();
        connectionState_ = BleConnectionState::Error;
        if (onConnectionStateChangedCallback_) {
            onConnectionStateChangedCallback_(connectionState_);
        }
        return false;
    }
}

bool BluetoothHandler::DiscoverServices() {
    try {
        // 空指针检查
        if (!connectedDevice_) {
            std::wcout << L"[BluetoothHandler] ❌ DiscoverServices: connectedDevice_ is nullptr" << std::endl;
            return false;
        }
        
        std::wcout << L"[BluetoothHandler] 🔍 Discovering GATT services..." << std::endl;
        // 使用消息泵等待异步操作，避免在 STA 线程上阻塞导致死锁
        servicesResult_ = WaitForAsyncWithMessagePump(connectedDevice_.GetGattServicesAsync());
        
        // 空指针检查
        if (!servicesResult_) {
            std::wcout << L"[BluetoothHandler] ❌ DiscoverServices: servicesResult_ is nullptr" << std::endl;
            return false;
        }
        
        if (servicesResult_.Status() != GattCommunicationStatus::Success) {
            std::wcout << L"[BluetoothHandler] ❌ GetGattServicesAsync failed with status: " << static_cast<int>(servicesResult_.Status()) << std::endl;
            return false;
        }

        services_.clear();
        auto servicesView = servicesResult_.Services();
        
        // 空指针检查
        if (!servicesView) {
            std::wcout << L"[BluetoothHandler] ❌ DiscoverServices: servicesView is nullptr" << std::endl;
            return false;
        }
        
        int serviceCount = 0;
        // 使用 WinRT 集合的标准迭代方式
        // 直接在循环中使用 Size() 和 GetAt()，让编译器在循环上下文中推导类型
        // 使用临时变量存储 Size() 的结果
        decltype(servicesView.Size()) size = servicesView.Size();
        
        for (uint32_t i = 0; i < size; i++) {
            try {
                decltype(servicesView.GetAt(0)) service = servicesView.GetAt(i);
                if (service) {
                    services_.push_back(service);
                    serviceCount++;
                    std::string uuidStr = GuidToString(service.Uuid());
                    std::wstring serviceUuid(uuidStr.begin(), uuidStr.end());
                    std::wcout << L"[BluetoothHandler] 📋 Found service: " << serviceUuid << std::endl;
                }
            } catch (const std::exception& e) {
                std::wcout << L"[BluetoothHandler] ⚠️ Exception getting service at index " << i << L": " << e.what() << std::endl;
                continue;
            } catch (...) {
                std::wcout << L"[BluetoothHandler] ⚠️ Unknown exception getting service at index " << i << std::endl;
                continue;
            }
        }
        std::wcout << L"[BluetoothHandler] ✅ Discovered " << serviceCount << L" services" << std::endl;

        if (serviceCount == 0) {
            std::wcout << L"[BluetoothHandler] ⚠️ No services found" << std::endl;
            return false;
        }

        return true;
    }
    catch (const winrt::hresult_error& e) {
        std::wcout << L"[BluetoothHandler] ❌ WinRT exception in DiscoverServices: 0x" << std::hex << e.code().value << std::dec << L", " << e.message().c_str() << std::endl;
        return false;
    }
    catch (const std::exception& e) {
        std::wcout << L"[BluetoothHandler] ❌ Exception in DiscoverServices: " << e.what() << std::endl;
        return false;
    }
    catch (...) {
        std::wcout << L"[BluetoothHandler] ❌ Unknown exception in DiscoverServices" << std::endl;
        return false;
    }
}

bool BluetoothHandler::SubscribeToCharacteristics() {
    try {
        // 空指针检查
        if (services_.empty()) {
            std::wcout << L"[BluetoothHandler] ❌ SubscribeToCharacteristics: services_ is empty" << std::endl;
            return false;
        }
        
        notifyCharacteristics_.clear();
        writeCharacteristic_ = nullptr;

        // AET-F405-mini-ble：同一 FFE0 服务里 FFE1=write+notify、FFE2=read+notify。
        // 旧逻辑订阅了所有 notify，拉参时双通道洪泛 UI，进度卡住后 30s 断连。
        // 新逻辑：先选 UART 服务，再只订阅该服务里真正的 TX notify（优先与 write 同特征）。
        struct ServiceCandidate {
            GattDeviceService service{ nullptr };
            GattCharacteristic writeChar{ nullptr };
            std::vector<GattCharacteristic> notifyChars;
            bool writeWithoutResponse{ false };
            bool writeAlsoNotifies{ false };
            std::wstring serviceUuid;
            std::wstring writeUuid;
            int score{ 0 };
        };
        std::vector<ServiceCandidate> candidates;
        GattCharacteristic fallbackWrite{ nullptr };

        auto scoreUuid = [](const std::wstring& u) {
            std::wstring lower = u;
            for (auto& ch : lower) {
                if (ch >= L'A' && ch <= L'Z') ch = static_cast<wchar_t>(ch - L'A' + L'a');
            }
            int score = 0;
            if (lower.find(L"ffe0") != std::wstring::npos) score += 100;
            if (lower.find(L"6e400001") != std::wstring::npos) score += 100;
            if (lower.find(L"ffe1") != std::wstring::npos) score += 40;
            if (lower.find(L"6e400002") != std::wstring::npos) score += 40;
            return score;
        };

        for (const auto& service : services_) {
            if (!service) continue;
            try {
                auto characteristicsResult = WaitForAsyncWithMessagePump(service.GetCharacteristicsAsync());
                if (!characteristicsResult ||
                    characteristicsResult.Status() != GattCommunicationStatus::Success) {
                    continue;
                }
                auto characteristicsView = characteristicsResult.Characteristics();
                if (!characteristicsView) continue;

                ServiceCandidate cand;
                cand.service = service;
                {
                    std::string serviceUuidStr = GuidToString(service.Uuid());
                    cand.serviceUuid.assign(serviceUuidStr.begin(), serviceUuidStr.end());
                }
                cand.score = scoreUuid(cand.serviceUuid);

                decltype(characteristicsView.Size()) charSize = characteristicsView.Size();
                for (uint32_t i = 0; i < charSize; i++) {
                    auto characteristic = characteristicsView.GetAt(i);
                    if (!characteristic) continue;
                    auto properties = characteristic.CharacteristicProperties();
                    std::string uuidStr = GuidToString(characteristic.Uuid());
                    std::wstring charUuid(uuidStr.begin(), uuidStr.end());

                    const bool canNotify =
                        (properties & GattCharacteristicProperties::Notify) != GattCharacteristicProperties::None;
                    const bool canIndicate =
                        (properties & GattCharacteristicProperties::Indicate) != GattCharacteristicProperties::None;
                    const bool canWrite =
                        (properties & GattCharacteristicProperties::Write) != GattCharacteristicProperties::None;
                    const bool canWriteWithoutResponse =
                        (properties & GattCharacteristicProperties::WriteWithoutResponse) != GattCharacteristicProperties::None;

                    if (canNotify || canIndicate) {
                        cand.notifyChars.push_back(characteristic);
                        std::wcout << L"[BluetoothHandler] 📡 Found notify characteristic: " << charUuid << std::endl;
                    }
                    if (canWrite || canWriteWithoutResponse) {
                        const int writeScore = scoreUuid(charUuid);
                        const bool prefer =
                            !cand.writeChar ||
                            writeScore > scoreUuid(cand.writeUuid) ||
                            (writeScore == scoreUuid(cand.writeUuid) && canWriteWithoutResponse && !cand.writeWithoutResponse);
                        if (prefer) {
                            cand.writeChar = characteristic;
                            cand.writeWithoutResponse = canWriteWithoutResponse;
                            cand.writeAlsoNotifies = canNotify || canIndicate;
                            cand.writeUuid = charUuid;
                            cand.score = std::max(cand.score, writeScore);
                        }
                        if (!fallbackWrite) {
                            fallbackWrite = characteristic;
                        }
                        std::wcout << L"[BluetoothHandler] ✍️ Found write characteristic: " << charUuid
                                   << (canWriteWithoutResponse ? L" (WriteWithoutResponse)" : L" (Write)") << std::endl;
                    }
                }

                if (cand.writeChar && !cand.notifyChars.empty()) {
                    candidates.push_back(std::move(cand));
                }
            } catch (const winrt::hresult_error& e) {
                std::wcout << L"[BluetoothHandler] ⚠️ WinRT exception getting characteristics: 0x"
                           << std::hex << e.code().value << std::dec << L", " << e.message().c_str() << std::endl;
            } catch (...) {
                std::wcout << L"[BluetoothHandler] ⚠️ Exception getting characteristics for a service" << std::endl;
            }
        }

        std::wcout << L"[BluetoothHandler] 📊 UART service candidates: " << candidates.size() << std::endl;
        if (candidates.empty()) {
            std::wcout << L"[BluetoothHandler] ❌ No paired notify+write service found" << std::endl;
            if (fallbackWrite) {
                writeCharacteristic_ = fallbackWrite;
            }
            return false;
        }

        std::sort(candidates.begin(), candidates.end(),
                  [](const ServiceCandidate& a, const ServiceCandidate& b) {
                      if (a.score != b.score) return a.score > b.score;
                      if (a.writeAlsoNotifies != b.writeAlsoNotifies) return a.writeAlsoNotifies;
                      return a.writeWithoutResponse && !b.writeWithoutResponse;
                  });
        const auto& best = candidates.front();
        writeCharacteristic_ = best.writeChar;
        std::wcout << L"[BluetoothHandler] ✅ Selected UART write=" << best.writeUuid
                   << L" service=" << best.serviceUuid
                   << L" score=" << best.score << std::endl;

        // FFE0 常见拆分：FFE1=主机写(+偶发 notify)，FFE2=设备 TX notify。
        // 只订 FFE1 会几乎收不到 PARAM_VALUE；优先订“可 notify 但不可写”的 TX 特征。
        std::vector<GattCharacteristic> toSubscribe;
        for (const auto& nchar : best.notifyChars) {
            if (!nchar) continue;
            auto props = nchar.CharacteristicProperties();
            const bool canWrite =
                (props & GattCharacteristicProperties::Write) != GattCharacteristicProperties::None;
            const bool canWriteWithoutResponse =
                (props & GattCharacteristicProperties::WriteWithoutResponse) != GattCharacteristicProperties::None;
            if (!canWrite && !canWriteWithoutResponse) {
                toSubscribe.push_back(nchar);
            }
        }
        if (toSubscribe.empty() && best.writeAlsoNotifies) {
            toSubscribe.push_back(best.writeChar);
        }
        if (toSubscribe.empty()) {
            toSubscribe = best.notifyChars;
        }

        for (const auto& characteristic : toSubscribe) {
            if (!characteristic) continue;
            auto properties = characteristic.CharacteristicProperties();
            const bool canNotify =
                (properties & GattCharacteristicProperties::Notify) != GattCharacteristicProperties::None;
            const bool canIndicate =
                (properties & GattCharacteristicProperties::Indicate) != GattCharacteristicProperties::None;
            if (!canNotify && !canIndicate) continue;

            std::string uuidStr = GuidToString(characteristic.Uuid());
            std::wstring charUuid(uuidStr.begin(), uuidStr.end());
            try {
                const auto cccdValue = canNotify
                    ? GattClientCharacteristicConfigurationDescriptorValue::Notify
                    : GattClientCharacteristicConfigurationDescriptorValue::Indicate;
                GattCommunicationStatus status = WaitForAsyncWithMessagePump(
                    characteristic.WriteClientCharacteristicConfigurationDescriptorAsync(cccdValue));
                if (status == GattCommunicationStatus::Success) {
                    event_token token = characteristic.ValueChanged(
                        [this](GattCharacteristic sender, GattValueChangedEventArgs args) {
                            OnCharacteristicValueChanged(sender, args);
                        });
                    characteristicValueChangedTokens_[characteristic] = token;
                    notifyCharacteristics_.push_back(characteristic);
                    std::wcout << L"[BluetoothHandler] ✅ Subscribed UART notify: " << charUuid << std::endl;
                } else {
                    std::wcout << L"[BluetoothHandler] ❌ Failed to enable notify for: " << charUuid
                               << L", status: " << static_cast<int>(status) << std::endl;
                }
            } catch (const winrt::hresult_error& e) {
                std::wcout << L"[BluetoothHandler] ❌ WinRT exception enabling notify for " << charUuid
                           << L": 0x" << std::hex << e.code().value << std::dec << L", "
                           << e.message().c_str() << std::endl;
            } catch (const std::exception& e) {
                std::wcout << L"[BluetoothHandler] ❌ Exception enabling notify for " << charUuid
                           << L": " << e.what() << std::endl;
            }
        }

        if (notifyCharacteristics_.empty()) {
            std::wcout << L"[BluetoothHandler] ❌ No UART notify subscribed" << std::endl;
            return false;
        }

        return true;
    }
    catch (const winrt::hresult_error& e) {
        std::wcout << L"[BluetoothHandler] ❌ WinRT exception in SubscribeToCharacteristics: 0x" << std::hex << e.code().value << std::dec << L", " << e.message().c_str() << std::endl;
        return false;
    }
    catch (const std::exception& e) {
        std::wcout << L"[BluetoothHandler] ❌ Exception in SubscribeToCharacteristics: " << e.what() << std::endl;
        return false;
    }
    catch (...) {
        std::wcout << L"[BluetoothHandler] ❌ Unknown exception in SubscribeToCharacteristics" << std::endl;
        return false;
    }
}

void BluetoothHandler::OnCharacteristicValueChanged(
    GattCharacteristic sender,
    GattValueChangedEventArgs args) {
    // 不要在热路径上每包打日志：拉参时 notify 极密，wcout 会拖垮 UI/断连。
    DWORD threadId = GetCurrentThreadId();

    // 检查是否在主线程，如果不是则封送到主线程
    HWND hwnd = nullptr;
    uint32_t mainThreadId = 0;
    {
        std::lock_guard<std::mutex> hwndLock(hwndMutex_);
        hwnd = mainThreadHwnd_;
        mainThreadId = mainThreadId_;
    }
    
    // 如果不在主线程，封送到主线程
    if (hwnd && static_cast<uint32_t>(threadId) != mainThreadId) {
        try {
            // 在回调线程上立即提取数据（基本类型）
            auto buffer = args.CharacteristicValue();
            auto reader = DataReader::FromBuffer(buffer);
            
            uint32_t length = buffer.Length();
            std::vector<uint8_t>* data = new std::vector<uint8_t>(length);
            reader.ReadBytes(winrt::array_view<uint8_t>(*data));
            
            // 封送到主线程处理（使用 WM_USER + 8）
            PostMessage(hwnd, WM_USER + 8, reinterpret_cast<WPARAM>(data), 0);
            return;
        } catch (const std::exception& e) {
            std::wcout << L"[BluetoothHandler] ❌ Exception extracting data on callback thread: " << e.what() << std::endl;
        } catch (...) {
            std::wcout << L"[BluetoothHandler] ❌ Unknown exception extracting data on callback thread" << std::endl;
        }
        return;
    }
    
    // 在主线程上处理数据
    try {
        // 提取数据（现在在主线程上，可以安全访问 WinRT 对象）
        auto buffer = args.CharacteristicValue();
        auto reader = DataReader::FromBuffer(buffer);
        
        uint32_t length = buffer.Length();
        std::vector<uint8_t> data(length);
        reader.ReadBytes(winrt::array_view<uint8_t>(data));
        
        static int dataCount = 0;
        dataCount++;
        if (dataCount == 1 || dataCount % 500 == 0) {
            std::wcout << L"[BluetoothHandler] 📥 BLE notify#" << dataCount
                       << L" len=" << length << std::endl;
        }

        if (onDataReceivedCallback_) {
            onDataReceivedCallback_(data);
        }
    }
    catch (const std::exception& e) {
        std::wcout << L"[BluetoothHandler] ❌ Exception in OnCharacteristicValueChanged: " << e.what() << std::endl;
    }
    catch (...) {
        std::wcout << L"[BluetoothHandler] ❌ Unknown exception in OnCharacteristicValueChanged" << std::endl;
    }
}

bool BluetoothHandler::WriteData(const std::vector<uint8_t>& data) {
    GattCharacteristic writeChar{ nullptr };
    BleConnectionState state = BleConnectionState::Disconnected;
    {
        std::lock_guard<std::mutex> lock(connectionMutex_);
        state = connectionState_;
        writeChar = writeCharacteristic_;
    }

    if (state != BleConnectionState::Connected || !writeChar) {
        return false;
    }

    try {
        auto writer = DataWriter();
        writer.WriteBytes(winrt::array_view<const uint8_t>(data));
        auto buffer = writer.DetachBuffer();

        // 不要在 WaitForAsync 期间握着 connectionMutex_，否则 notify 回调/断开会卡住。
        auto props = writeChar.CharacteristicProperties();
        const bool canWriteWithoutResponse =
            (props & GattCharacteristicProperties::WriteWithoutResponse) !=
            GattCharacteristicProperties::None;
        if (canWriteWithoutResponse) {
            // 拉参补洞会高频写：不等待完成，但必须把 IAsyncOperation 保活到 Completed。
            auto op = writeChar.WriteValueAsync(
                buffer, GattWriteOption::WriteWithoutResponse);
            {
                std::lock_guard<std::mutex> lock(pendingWriteMutex_);
                pendingWrites_.push_back(op);
            }
            op.Completed(
                [this](winrt::Windows::Foundation::IAsyncOperation<GattCommunicationStatus> const& completedOp,
                       winrt::Windows::Foundation::AsyncStatus) {
                    // Completed 到达后显式关闭，避免 WinRT 异步对象继续占用句柄。
                    CloseAsyncOperation(completedOp);
                    std::lock_guard<std::mutex> lock(pendingWriteMutex_);
                    pendingWrites_.erase(
                        std::remove_if(
                            pendingWrites_.begin(),
                            pendingWrites_.end(),
                            [&](auto const& pending) {
                                return pending == completedOp;
                            }),
                        pendingWrites_.end());
                });
            return true;
        }
        auto status = WaitForAsyncWithMessagePump(
            writeChar.WriteValueAsync(buffer, GattWriteOption::WriteWithResponse));
        return status == GattCommunicationStatus::Success;
    }
    catch (const std::exception& e) {
        std::wcout << L"[BluetoothHandler] ❌ Exception in WriteData: " << e.what() << std::endl;
        return false;
    }
    catch (...) {
        std::wcout << L"[BluetoothHandler] ❌ Unknown exception in WriteData" << std::endl;
        return false;
    }
}

void BluetoothHandler::Disconnect() {
    std::lock_guard<std::mutex> lock(connectionMutex_);
    CleanupConnection();
}

void BluetoothHandler::CleanupConnection() {
    // 确保在主线程上清理 WinRT 对象
    std::wcout << L"[BluetoothHandler] 🔍 CleanupConnection called, current state: " << static_cast<int>(connectionState_) << std::endl;
    
    HWND hwnd = nullptr;
    uint32_t mainThreadId = 0;
    {
        std::lock_guard<std::mutex> hwndLock(hwndMutex_);
        hwnd = mainThreadHwnd_;
        mainThreadId = mainThreadId_;
    }
    
    DWORD currentThreadId = GetCurrentThreadId();
    
    // 如果不在主线程，需要封送到主线程
    if (hwnd && static_cast<uint32_t>(currentThreadId) != mainThreadId) {
        // 使用 PostMessage 封送到主线程
        std::wcout << L"[BluetoothHandler] 📤 Marshaling cleanup to main thread (WM_USER+11)" << std::endl;
        PostMessage(hwnd, WM_USER + 11, 0, 0);  // WM_USER + 11 用于清理连接
        return;
    }
    
    // 在主线程上执行清理
    try {
        std::wcout << L"[BluetoothHandler] 🧹 Starting connection cleanup..." << std::endl;
        std::wcout << L"[BluetoothHandler] 📊 Current connection state before cleanup: " << static_cast<int>(connectionState_) << std::endl;
        
        // 第一步：先写入None到所有特征值的CCCD（停止设备端通知）
        for (auto& pair : characteristicValueChangedTokens_) {
            try {
                if (pair.first) {
                    // 先写入None到CCCD，停止设备端发送通知
                    try {
                        GattCommunicationStatus status = WaitForAsyncWithMessagePump(
                            pair.first.WriteClientCharacteristicConfigurationDescriptorAsync(
                                GattClientCharacteristicConfigurationDescriptorValue::None));
                        if (status != GattCommunicationStatus::Success) {
                            std::wcout << L"[BluetoothHandler] ⚠️ Failed to write None to CCCD, status: " << static_cast<int>(status) << std::endl;
                        }
                    } catch (const winrt::hresult_error& e) {
                        // 如果设备已断开，写入CCCD可能失败，这是正常的
                        // RO_E_CLOSED = 0x80000013
                        if (e.code().value != 0x80000013) {
                            std::wcout << L"[BluetoothHandler] ⚠️ WinRT exception writing None to CCCD: 0x" << std::hex << e.code().value << std::dec << std::endl;
                        }
                    } catch (...) {
                        // 忽略其他错误，继续清理
                    }
                    
                    // 然后取消订阅
                    try {
                        pair.first.ValueChanged(pair.second);
                    } catch (const winrt::hresult_error& e) {
                        std::wcout << L"[BluetoothHandler] ⚠️ WinRT exception unsubscribing characteristic: 0x" << std::hex << e.code().value << std::dec << std::endl;
                    } catch (const std::exception& e) {
                        std::wcout << L"[BluetoothHandler] ⚠️ Exception unsubscribing characteristic: " << e.what() << std::endl;
                    } catch (...) {
                        // 忽略其他错误，继续清理
                    }
                }
            } catch (...) {
                // 忽略单个特征值清理的错误，继续清理其他特征值
            }
        }
        characteristicValueChangedTokens_.clear();
        
        // 第二步：清理特征值和服务（使用std::exchange）
        notifyCharacteristics_.clear();
        writeCharacteristic_ = nullptr;
        {
            std::lock_guard<std::mutex> lock(pendingWriteMutex_);
            // 清空前取消所有未完成的 WriteWithoutResponse 异步操作，避免句柄泄漏。
            for (auto& pendingOp : pendingWrites_) {
                CloseAsyncOperation(pendingOp);
            }
            pendingWrites_.clear();
        }
        services_.clear();
        servicesResult_ = nullptr;
        
        // 第三步：关闭设备（使用std::exchange和Close）
        auto device = std::exchange(connectedDevice_, nullptr);
        if (device) {
            try {
                device.Close();  // 显式关闭设备
                std::wcout << L"[BluetoothHandler] ✅ Device closed successfully" << std::endl;
            } catch (const winrt::hresult_error& e) {
                std::wcout << L"[BluetoothHandler] ⚠️ WinRT exception closing device: 0x" << std::hex << e.code().value << std::dec << std::endl;
            } catch (...) {
                std::wcout << L"[BluetoothHandler] ⚠️ Exception closing device" << std::endl;
            }
        }

        // 第四步：清空回调和状态（使用std::exchange）
        // 注意：不要在清理时调用回调，因为清理可能是由于错误或其他原因触发的
        // 只有在正常断开时才应该调用回调
        auto oldState = connectionState_;
        auto stateCallback = std::exchange(onConnectionStateChangedCallback_, nullptr);
        auto dataCallback = std::exchange(onDataReceivedCallback_, nullptr);
        connectionState_ = BleConnectionState::Disconnected;
        // 回调已被安全地交换，现在可以安全地忽略它们（不调用回调，避免触发断开状态）
        
        std::wcout << L"[BluetoothHandler] ✅ Connection cleaned up (callbacks cleared, not called)" << std::endl;
        std::wcout << L"[BluetoothHandler] 📊 State changed from " << static_cast<int>(oldState) << L" to Disconnected during cleanup" << std::endl;
    } catch (const winrt::hresult_error& e) {
        std::wcout << L"[BluetoothHandler] ❌ WinRT exception in CleanupConnection: 0x" << std::hex << e.code().value << std::dec << L", " << e.message().c_str() << std::endl;
        // 即使清理出错，也要确保状态被重置
        connectionState_ = BleConnectionState::Disconnected;
        onConnectionStateChangedCallback_ = nullptr;
        onDataReceivedCallback_ = nullptr;
    } catch (const std::exception& e) {
        std::wcout << L"[BluetoothHandler] ❌ Exception in CleanupConnection: " << e.what() << std::endl;
        // 即使清理出错，也要确保状态被重置
        connectionState_ = BleConnectionState::Disconnected;
        onConnectionStateChangedCallback_ = nullptr;
        onDataReceivedCallback_ = nullptr;
    } catch (...) {
        std::wcout << L"[BluetoothHandler] ❌ Unknown exception in CleanupConnection" << std::endl;
        // 即使清理出错，也要确保状态被重置
        connectionState_ = BleConnectionState::Disconnected;
        onConnectionStateChangedCallback_ = nullptr;
        onDataReceivedCallback_ = nullptr;
    }
}

bool BluetoothHandler::IsConnected() const {
    return connectionState_ == BleConnectionState::Connected;
}

BleDeviceInfo BluetoothHandler::GetConnectedDevice() const {
    BleDeviceInfo device;
    if (connectedDevice_) {
        device.bluetoothAddress = connectedDevice_.BluetoothAddress();
        device.deviceId = BluetoothAddressToString(device.bluetoothAddress);
        // 获取设备名称需要异步操作，这里简化处理
        device.deviceName = "已连接设备";
    }
    return device;
}
