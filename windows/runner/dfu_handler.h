#ifndef DFU_HANDLER_H_
#define DFU_HANDLER_H_

#include <string>
#include <vector>
#include <memory>
#include <functional>
#include <cstdint>

// libusb support - optional, only if available (and not explicitly stubbed)
#if defined(HAVE_LIBUSB) && !defined(DFU_STUB_MODE)
// 必须在包含 libusb.h 之前包含 winsock2.h，因为 libusb.h 会包含 windows.h
// 而 windows.h 会间接包含 winsock.h，与 winsock2.h 冲突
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
#include <libusb-1.0/libusb.h>
#define DFU_SUPPORT_ENABLED 1
#else
// Forward declarations when libusb is not available
struct libusb_context;
struct libusb_device;
struct libusb_device_handle;
struct libusb_device_descriptor;
struct libusb_config_descriptor;
#define DFU_SUPPORT_ENABLED 0
#endif

// DFU constants (reference Android implementation)
static constexpr uint8_t USB_CLASS_DFU = 0xFE;
static constexpr uint8_t USB_TYPE_CLASS = 0x20;
static constexpr uint8_t USB_RECIP_INTERFACE = 0x01;
static constexpr uint8_t USB_DIR_OUT = 0x00;
static constexpr uint8_t USB_DIR_IN = 0x80;

static constexpr uint8_t DFU_DETACH = 0;
static constexpr uint8_t DFU_DNLOAD = 1;
static constexpr uint8_t DFU_UPLOAD = 2;
static constexpr uint8_t DFU_GETSTATUS = 3;
static constexpr uint8_t DFU_CLRSTATUS = 4;
static constexpr uint8_t DFU_GETSTATE = 5;
static constexpr uint8_t DFU_ABORT = 6;

// DFU status codes
static constexpr uint8_t DFU_STATUS_OK = 0x00;
static constexpr uint8_t DFU_STATUS_ERR_VENDOR = 0x0B;

// DFU state machine states
static constexpr uint8_t DFU_STATE_DFU_IDLE = 2;
static constexpr uint8_t DFU_STATE_DFU_DOWNLOAD_SYNC = 3;
static constexpr uint8_t DFU_STATE_DFU_DOWNLOAD_BUSY = 4;
static constexpr uint8_t DFU_STATE_DFU_DOWNLOAD_IDLE = 5;
static constexpr uint8_t DFU_STATE_DFU_MANIFEST_SYNC = 6;
static constexpr uint8_t DFU_STATE_DFU_MANIFEST = 7;
static constexpr uint8_t DFU_STATE_DFU_MANIFEST_WAIT_RESET = 8;
static constexpr uint8_t DFU_STATE_DFU_UPLOAD_IDLE = 9;
static constexpr uint8_t DFU_STATE_DFU_ERROR = 10;

/// Flash sector information
struct FlashSector {
    int numPages;
    uint64_t startAddress;
    int pageSize;
    int totalSize;
};

/// Flash layout information
struct FlashLayout {
    std::string type;
    uint64_t startAddress;
    std::vector<FlashSector> sectors;
    uint64_t totalSize;
};

/// Option bytes information
struct OptionBytes {
    uint64_t startAddress;
    int totalSize;
};

/// HEX file data block
struct HexDataBlock {
    uint64_t address;
    int bytes;
    std::vector<uint8_t> data;
};

/// HEX file data
struct HexFileData {
    std::vector<HexDataBlock> data;
    uint64_t bytesTotal;
    uint64_t startLinearAddress;
};

/// DFU device information
struct DfuDeviceInfo {
    std::string deviceId;
    std::string deviceName;
    uint16_t vendorId;
    uint16_t productId;
    std::string serialNumber;
};

/// DFU status information
struct DfuStatus {
    uint8_t status;
    uint8_t state;
    int pollTimeout;
    std::string stateString;
};

/// DFU connect result with error details (Windows/libusb)
struct DfuConnectResult {
    bool success = false;
    std::string errorCode;
    std::string errorMessage;
    int libusbError = 0; // 0 for none/unknown
};

/// DFU Handler class (reference Android DfuHandler implementation)
class DfuHandler {
public:
    DfuHandler();
    ~DfuHandler();

    // Scan DFU devices
    std::vector<DfuDeviceInfo> ScanDfuDevices();

    // Connect DFU device
    bool ConnectDevice(const std::string& deviceId);
    // Connect DFU device with detailed error info (preferred by Windows UI)
    DfuConnectResult ConnectDeviceDetailed(const std::string& deviceId);

    // Disconnect
    void Disconnect();

    // Upload firmware (async)
    bool UploadFirmware(
        const std::string& firmwarePath,
        bool eraseAll,
        std::function<void(double)> onProgress,
        std::function<void(const std::string&, int, const std::string&)> onStatus
    );

    // Get status
    DfuStatus GetStatus();

    // Clear error status
    bool ClearStatusSync();

    // Check if connected
    bool IsConnected() const { return deviceHandle_ != nullptr; }

private:
    // USB相关
    libusb_context* usbContext_;
    libusb_device_handle* deviceHandle_;
    int interfaceNumber_;
    int altSetting_;

    // 设备信息
    DfuDeviceInfo currentDevice_;

    // Flash信息
    std::unique_ptr<FlashLayout> flashLayout_;
    std::unique_ptr<OptionBytes> optionBytes_;
    int transferSize_;

    // HEX文件数据
    std::unique_ptr<HexFileData> hexFileData_;
    
    // 验证数据
    std::vector<std::vector<uint8_t>> verifyHexData_;

    // 初始化libusb
    bool InitializeUsb();

    // 清理USB资源
    void CleanupUsb();

    // DFU命令（参考Android实现）
    bool DfuDetach(int timeout);
    bool DfuDownload(int blockNumber, const uint8_t* data, int length);
    bool DfuUpload(int blockNumber, uint8_t* data, int length);
    DfuStatus DfuGetStatus();
    bool DfuClrStatus();
    bool DfuAbort();
    uint8_t DfuGetState();

    // 工具函数
    std::string StateToString(uint8_t state);

    // 获取Flash布局信息（参考Android getChipInfo实现）
    std::unique_ptr<FlashLayout> GetChipInfo();

    // 读取选项字节（参考Android实现）
    std::unique_ptr<OptionBytes> ReadOptionBytes();

    // 检查读保护（参考Android checkReadProtection实现）
    bool CheckReadProtection(
        const OptionBytes& optionBytes,
        std::function<void(double)> onProgress,
        std::function<void(const std::string&, int, const std::string&)> onStatus
    );

    // 解除读保护（参考Android unprotectMemory实现）
    bool UnprotectMemory(
        std::function<void(double)> onProgress,
        std::function<void(const std::string&, int, const std::string&)> onStatus
    );

    // 加载地址（参考Android loadAddress实现）
    bool LoadAddress(uint64_t address);

    // 获取DFU功能描述符（参考Android getFunctionalDescriptor实现）
    int GetFunctionalDescriptor();

    // 解析HEX文件（参考Android parseHexFile实现）
    std::unique_ptr<HexFileData> ParseHexFile(const std::string& filePath);

    // 计算擦除页面（参考Android calculateErasePages实现）
    std::vector<std::pair<int, int>> CalculateErasePages(
        const FlashLayout& layout,
        const HexFileData& hexData
    );

    // 计算全盘擦除页面（参考Android calculateAllErasePages实现）
    std::vector<std::pair<int, int>> CalculateAllErasePages(const FlashLayout& layout);

    // 擦除页面（参考Android erasePages实现）
    bool ErasePages(
        const std::vector<std::pair<int, int>>& pages,
        const FlashLayout& layout,
        std::function<void(double)> onProgress,
        std::function<void(const std::string&, int, const std::string&)> onStatus
    );

    // 写入HEX文件（参考Android writeHexFileData实现）
    bool WriteHexFileData(
        const HexFileData& hexData,
        const FlashLayout* layout,
        std::function<void(double)> onProgress,
        std::function<void(const std::string&, int, const std::string&)> onStatus
    );

    // 写入BIN文件（参考Android writeBinFileData实现）
    bool WriteBinFileData(
        const std::string& firmwarePath,
        const FlashLayout* layout,
        int64_t fileSize,
        std::function<void(double)> onProgress,
        std::function<void(const std::string&, int, const std::string&)> onStatus
    );

    // 验证固件（参考Android verifyFirmware实现）
    bool VerifyFirmware(
        const HexFileData& hexData,
        std::function<void(double)> onProgress,
        std::function<void(const std::string&, int, const std::string&)> onStatus
    );

    // 完成上传并退出DFU模式（参考Android finishUploadAndWaitManifest实现）
    bool FinishUploadAndWaitManifest(
        uint64_t startAddress,
        std::function<void(double)> onProgress,
        std::function<void(const std::string&, int, const std::string&)> onStatus
    );

    // 解析Flash布局描述符（参考Android parseFlashLayout实现）
    std::unique_ptr<FlashLayout> ParseFlashLayout(const std::string& descriptorString);

    // 获取字符串描述符（参考Android getString实现）
    std::string GetString(int index);

    // 获取接口描述符（参考Android getInterfaceDescriptor实现）
    std::vector<std::string> GetInterfaceDescriptors(int interfaceNum);

    // 工具函数
    std::string DeviceIdFromVidPid(uint16_t vid, uint16_t pid, const std::string& serial);
    void SleepMs(int ms);
    std::string GetDeviceString(libusb_device_handle* handle, uint8_t index);
    bool IsDfuDevice(libusb_device* device);
};

#endif  // DFU_HANDLER_H_

