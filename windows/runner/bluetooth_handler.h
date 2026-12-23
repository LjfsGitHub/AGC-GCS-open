#ifndef BLUETOOTH_HANDLER_H_
#define BLUETOOTH_HANDLER_H_

// 必须在包含任何可能间接包含 windows.h 的头文件之前包含 winsock2.h
// WinRT 头文件可能会间接包含 windows.h，而 windows.h 会间接包含 winsock.h
// 这会导致与 winsock2.h 冲突
#ifdef _WIN32
#ifndef WIN32_LEAN_AND_MEAN
#define WIN32_LEAN_AND_MEAN
#endif
#ifndef NOMINMAX
#define NOMINMAX
#endif
// 临时取消 _WINSOCKAPI_ 定义（如果存在），以便包含 winsock2.h
#ifdef _WINSOCKAPI_
#undef _WINSOCKAPI_
#endif
#include <winsock2.h>
// 重新定义 _WINSOCKAPI_ 以防止 windows.h 包含 winsock.h
#ifndef _WINSOCKAPI_
#define _WINSOCKAPI_
#endif
#endif  // _WIN32

#include <string>
#include <vector>
#include <memory>
#include <functional>
#include <cstdint>
#include <map>
#include <mutex>

// WinRT headers for BLE
// 注意：必须在包含 windows.h 之前包含 WinRT 头文件
// 如果出现 IUnknown 冲突，确保包含此头文件的文件在包含 windows.h 之前包含此头文件
#include <winrt/base.h>
#include <winrt/Windows.Foundation.h>
#include <winrt/Windows.Foundation.Collections.h>
#include <winrt/Windows.Devices.Bluetooth.h>
#include <winrt/Windows.Devices.Bluetooth.Advertisement.h>
#include <winrt/Windows.Devices.Bluetooth.GenericAttributeProfile.h>
#include <winrt/Windows.Storage.Streams.h>
#include <winrt/Windows.Devices.Enumeration.h>

// 前向声明 HWND，避免包含 windows.h 导致 IUnknown 冲突
struct HWND__;
typedef struct HWND__* HWND;

using namespace winrt;
using namespace Windows::Devices::Bluetooth;
using namespace Windows::Devices::Bluetooth::Advertisement;
using namespace Windows::Devices::Bluetooth::GenericAttributeProfile;
using namespace Windows::Devices::Enumeration;
using namespace Windows::Foundation;
using namespace Windows::Foundation::Collections;
using namespace Windows::Storage::Streams;

/// BLE 设备信息
struct BleDeviceInfo {
    std::string deviceId;        // 设备地址（MAC地址的字符串形式）
    std::string deviceName;       // 设备名称
    uint64_t bluetoothAddress;    // 蓝牙地址（64位）
    int rssi;                     // 信号强度
    bool isConnectable;           // 是否可连接
};

/// BLE 服务信息
struct BleServiceInfo {
    std::string uuid;             // 服务 UUID
};

/// BLE 特征值信息
struct BleCharacteristicInfo {
    std::string uuid;             // 特征值 UUID
    bool canRead;                 // 是否可读
    bool canWrite;                // 是否可写
    bool canNotify;               // 是否支持通知
};

/// BLE 连接状态
enum class BleConnectionState {
    Disconnected,
    Connecting,
    Connected,
    Error
};

/// BLE Handler 类
class BluetoothHandler {
public:
    BluetoothHandler();
    ~BluetoothHandler();

    // 开始扫描 BLE 设备
    bool StartScan(std::function<void(const BleDeviceInfo&)> onDeviceFound);

    // 停止扫描
    void StopScan();

    // 连接设备
    bool ConnectDevice(const std::string& deviceId,
                      std::function<void(BleConnectionState)> onConnectionStateChanged,
                      std::function<void(const std::vector<uint8_t>&)> onDataReceived);

    // 断开连接
    void Disconnect();

    // 发送数据
    bool WriteData(const std::vector<uint8_t>& data);

    // 获取已配对设备
    std::vector<BleDeviceInfo> GetBondedDevices();

    // 检查是否已连接
    bool IsConnected() const;

    // 获取当前连接的设备信息
    BleDeviceInfo GetConnectedDevice() const;
    
    // 设置主线程窗口句柄和线程ID（用于事件回调的线程封送）
    void SetMainThreadWindow(HWND hwnd, uint32_t threadId);
    
    // 在主线程上处理设备发现（从非主线程封送过来）
    void ProcessAdvertisementOnMainThread(uint64_t address, int rssi, bool isConnectable, const std::string& deviceName);
    
    // 发布扫描到的 BLE 设备（无广播名时用 MAC 作为展示名）
    void PublishAdvertisedDevice(uint64_t address, int rssi, bool isConnectable, const std::string& rawName);
    
    // 在主线程上处理数据接收（从非主线程封送过来）
    void ProcessDataReceivedOnMainThread(const std::vector<uint8_t>& data);
    
    // 在主线程上停止扫描（从非主线程封送过来）
    void StopScanOnMainThread();
    
    // 在主线程上清理连接（从非主线程封送过来）
    void CleanupConnectionOnMainThread();

private:
    // 扫描相关
    BluetoothLEAdvertisementWatcher watcher_{ nullptr };
    std::function<void(const BleDeviceInfo&)> onDeviceFoundCallback_;
    std::map<uint64_t, BleDeviceInfo> discoveredDevices_;
    std::mutex devicesMutex_;
    bool isScanning_;

    // 连接相关
    BluetoothLEDevice connectedDevice_{ nullptr };
    GattDeviceServicesResult servicesResult_{ nullptr };
    std::vector<GattDeviceService> services_;
    std::vector<GattCharacteristic> notifyCharacteristics_;
    GattCharacteristic writeCharacteristic_{ nullptr };
    std::function<void(BleConnectionState)> onConnectionStateChangedCallback_;
    std::function<void(const std::vector<uint8_t>&)> onDataReceivedCallback_;
    std::mutex connectionMutex_;
    BleConnectionState connectionState_;
    // WriteWithoutResponse 的 IAsyncOperation 必须保活到 Completed，否则析构会取消写入。
    std::mutex pendingWriteMutex_;
    std::vector<winrt::Windows::Foundation::IAsyncOperation<GattCommunicationStatus>>
        pendingWrites_;
    
    // 主线程窗口句柄和线程ID（用于事件回调的线程封送）
    HWND mainThreadHwnd_{ nullptr };
    uint32_t mainThreadId_{ 0 };
    std::mutex hwndMutex_;

    // 事件令牌
    event_token watcherReceivedToken_;
    event_token watcherStoppedToken_;
    std::map<GattCharacteristic, event_token> characteristicValueChangedTokens_;

    // 内部方法
    void OnAdvertisementReceived(BluetoothLEAdvertisementWatcher sender,
                                  BluetoothLEAdvertisementReceivedEventArgs args);
    void OnWatcherStopped(BluetoothLEAdvertisementWatcher sender,
                         BluetoothLEAdvertisementWatcherStoppedEventArgs args);
    void OnCharacteristicValueChanged(GattCharacteristic sender,
                                      GattValueChangedEventArgs args);
    
    // 发现服务和特征值
    bool DiscoverServices();
    bool SubscribeToCharacteristics();
    
    // 工具函数
    std::string BluetoothAddressToString(uint64_t address) const;
    uint64_t StringToBluetoothAddress(const std::string& addressStr);
    std::string GuidToString(const winrt::guid& guid);
    void CleanupConnection();
};

#endif  // BLUETOOTH_HANDLER_H_
