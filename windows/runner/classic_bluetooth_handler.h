#ifndef CLASSIC_BLUETOOTH_HANDLER_H_
#define CLASSIC_BLUETOOTH_HANDLER_H_

#include <string>
#include <vector>
#include <memory>
#include <functional>
#include <cstdint>
#include <map>
#include <mutex>
#include <thread>
#include <atomic>
#include <condition_variable>
#include <queue>

// 强制在 windows.h 之前包含 winsock2.h，避免冲突
// 关键：必须在包含 windows.h 之前包含 winsock2.h
#ifndef WIN32_LEAN_AND_MEAN
#define WIN32_LEAN_AND_MEAN
#endif
#ifndef NOMINMAX
#define NOMINMAX
#endif

// 临时取消 _WINSOCKAPI_ 定义（如果存在），以便包含 winsock2.h
// 注意：这必须在包含 winsock2.h 之前完成
#ifdef _WINSOCKAPI_
#undef _WINSOCKAPI_
#endif

// 先包含 winsock2.h（必须在 windows.h 之前）
// 这是关键：winsock2.h 必须在任何包含 windows.h 的文件之前被包含
#include <winsock2.h>
#include <ws2tcpip.h>

// 重新定义 _WINSOCKAPI_ 以防止 windows.h 包含 winsock.h
#ifndef _WINSOCKAPI_
#define _WINSOCKAPI_
#endif

// 然后包含蓝牙相关头文件（这些头文件需要 winsock2.h）
#include <bthsdpdef.h>
#include <ws2bth.h>
#include <bthdef.h>

// 最后包含 windows.h（如果还没有被包含）
// 注意：此时 _WINSOCKAPI_ 已定义，所以 windows.h 不会包含 winsock.h
#ifndef _WINDOWS_
#include <windows.h>
#endif

// 蓝牙 API 头文件（需要在 windows.h 之后）
#include <bluetoothapis.h>

#pragma comment(lib, "ws2_32.lib")
#pragma comment(lib, "bthprops.lib")

// 前向声明 HWND
struct HWND__;
typedef struct HWND__* HWND;

/// SPP 设备信息
struct ClassicBtDeviceInfo {
    std::string deviceId;        // 设备地址（MAC地址的字符串形式）
    std::string deviceName;       // 设备名称
    uint64_t bluetoothAddress;    // 蓝牙地址（64位）
    bool isPaired;                // 是否已配对
};

/// SPP 连接状态
enum class ClassicBtConnectionState {
    Disconnected,
    Connecting,
    Connected,
    Error
};

class ClassicBluetoothHandler;

// 供 Flutter 主窗口消息循环处理 SPP 配对（须 UI 线程）
struct ClassicBtPairRequest {
    ClassicBluetoothHandler* handler;
    std::string address;
    int timeoutSeconds;
    bool result;
    HANDLE doneEvent;
};

constexpr UINT WM_CLASSICBT_PAIR_REQUEST = WM_APP + 100;

/// SPP Bluetooth Handler 类
class ClassicBluetoothHandler {
public:
    ClassicBluetoothHandler();
    ~ClassicBluetoothHandler();

    // 开始扫描 SPP 设备；[issueInquiry] 为 true 时发起经典 Inquiry（连接页在 BLE 结束后使用）
    bool StartScan(std::function<void(const ClassicBtDeviceInfo&)> onDeviceFound,
                   bool issueInquiry = true);

    // 停止扫描
    void StopScan();

    // 配对设备
    bool PairDevice(const std::string& deviceAddress, int timeoutSeconds = 30);
    
    // 在主线程上执行配对（用于显示配对对话框）
    bool PairDeviceOnMainThread(const std::string& deviceAddress, int timeoutSeconds = 30);

    // 连接设备
    bool ConnectDevice(const std::string& deviceAddress,
                      std::function<void(ClassicBtConnectionState)> onConnectionStateChanged,
                      std::function<void(const std::vector<uint8_t>&)> onDataReceived);
    
    // 获取最后一次连接错误信息
    std::string GetLastConnectionError() const;

    // 断开连接
    void Disconnect();

    // 发送数据（入队后立即返回，由写线程真正 send，避免堵死 UI/读路径）
    bool WriteData(const std::vector<uint8_t>& data);

    // 获取已配对设备
    std::vector<ClassicBtDeviceInfo> GetPairedDevices();

    // 检查是否已连接
    bool IsConnected() const;

    // 设置主线程窗口句柄（用于事件回调的线程封送）
    void SetMainThreadWindow(HWND hwnd);

private:
    // 扫描相关
    std::atomic<bool> isScanning_;
    std::atomic<bool> scanWithInquiry_{true};
    std::function<void(const ClassicBtDeviceInfo&)> onDeviceFoundCallback_;
    std::map<std::string, ClassicBtDeviceInfo> discoveredDevices_;
    std::mutex devicesMutex_;
    std::thread scanThread_;
    HWND scanWindowHandle_;
    HBLUETOOTH_DEVICE_FIND scanFindHandle_;

    // 连接相关
    SOCKET connectedSocket_;
    std::function<void(ClassicBtConnectionState)> onConnectionStateChangedCallback_;
    std::function<void(const std::vector<uint8_t>&)> onDataReceivedCallback_;
    std::mutex connectionMutex_;
    ClassicBtConnectionState connectionState_;
    std::thread readThread_;
    std::atomic<bool> shouldStopReadThread_;
    std::atomic<bool> cancelConnectRequested_;

    // 写队列：对齐 Android「IO 协程写、channel 立刻成功」
    std::thread writeThread_;
    std::atomic<bool> shouldStopWriteThread_{false};
    std::mutex writeMutex_;
    std::condition_variable writeCv_;
    std::queue<std::vector<uint8_t>> writeQueue_;
    static constexpr size_t kMaxWriteQueueBytes = 256 * 1024;
    size_t writeQueueBytes_ = 0;
    
    // 主线程窗口句柄
    HWND mainThreadHwnd_;
    std::mutex hwndMutex_;
    
    // 最后一次连接错误信息
    mutable std::mutex errorMutex_;
    std::string lastConnectionError_;

    // 内部方法
    void ScanThreadProc();
    static LRESULT CALLBACK ScanWindowProc(HWND hwnd, UINT message, WPARAM wparam, LPARAM lparam);
    void ReadThreadProc();
    void WriteThreadProc();
    void StartWriteThreadLocked();
    void StopWriteThread();
    bool SendAllOnSocket(SOCKET sock, const std::vector<uint8_t>& data);
    
    // 工具函数
    std::string BluetoothAddressToString(BTH_ADDR address) const;
    BTH_ADDR StringToBluetoothAddress(const std::string& addressStr);
    bool IsSppDevice(BLUETOOTH_DEVICE_INFO& deviceInfo);
    void CleanupConnection();
    
    // 配对相关
    bool AuthenticateDevice(const std::string& deviceAddress, int timeoutSeconds);
    bool AuthenticateDeviceWithMainThreadFallback(const std::string& deviceAddress,
                                                  int timeoutSeconds);
    bool EnsureSppServiceEnabled(BTH_ADDR address, BLUETOOTH_DEVICE_INFO& deviceInfo);
    
    // SDP查询相关
    int QueryRfcommPort(BTH_ADDR address);
    
    // 检查设备是否已被系统连接
    bool IsDeviceConnectedBySystem(BTH_ADDR address);
    
    // 断开系统对设备的连接
    bool DisconnectSystemConnection(BTH_ADDR address);
};

#endif  // CLASSIC_BLUETOOTH_HANDLER_H_
