# XinyuRC CRSF SDK 使用文档

`crsf-sdk` 是一个专为 Android 平台设计的 ELRS/CRSF 协议通信库。它支持通过 USB 串口或高性能 CH347 硬件芯片与遥控设备（如高频头、接收机）进行全双工通信。

## 1. 快速集成

### 1.1 仓库配置
在项目根目录的 `settings.gradle` 或 `build.gradle` 中确保已添加 **Maven Central** 和 **JitPack** 仓库：

```kotlin
repositories {
    google()
    mavenCentral()
    maven { url = uri("https://jitpack.io") }
}
```

### 1.2 AAR 导入
1. 将 `crsf-sdk-release.aar` 拷贝到调用方工程的 `libs` 目录下。
2. 在 `build.gradle` 中添加依赖：

```kotlin
dependencies {
    // 引入 SDK AAR 包
    implementation(files("libs/crsf-sdk-release.aar"))
    
    // SDK 运行必需的第三方依赖
    implementation("androidx.appcompat:appcompat:1.6.1")
    implementation("com.google.code.gson:gson:2.10.1")
    implementation("com.github.mik3y:usb-serial-for-android:3.7.3")
}
```

## 2. 核心功能

*   **多设备支持**：适配标准 USB 串口设备及 CH347F 高性能硬件（支持 12 位 ADC 采样）。
*   **协议解析**：完整实现 CRSF 协议的封包与拆包，自动处理校验和。
*   **重试机制**：内置指令发送自动重试逻辑，适用于参数配置场景。
*   **心跳管理**：支持自动发送心跳包以维持连接状态。

## 3. 快速上手

### 3.1 初始化与打开设备
建议在 `Service` 或 `Activity` 中持有 `UsbDeviceAdapter` 实例。

```java
UsbDeviceAdapter adapter = UsbDeviceAdapter.getInstance();

/**
 * 参数说明：
 * @param context 上下文
 * @param usbManager 系统 UsbManager
 * @param usbDevice 目标 USB 设备
 * @param devType 设备类型 (DevType.SERIAL 或 DevType.CH347CHIP)
 * @param serialBaud 波特率 (通常为 420000)
 * @param softChannel 软件通道监听 (可选)
 * @return 1 表示成功，其他值表示失败
 */
int status = adapter.open(context, usbManager, usbDevice, DevType.SERIAL, 420000, null);

if (status == 1) {
    // 设备打开成功
}
```

### 3.2 接收遥测数据 (Telemetry)
通过添加监听器处理来自设备的数据包：

```java
adapter.addListener(new FrameListener() {
    @Override
    public void onReceive(BaseFrame packet) {
        // 根据帧类型解析数据
        switch (packet.getType()) {
            case LINK_STATISTICS:
                // 链路统计（信号强度、SNR等）
                handleLinkStats(packet.getPayload());
                break;
            case BATTERY_SENSOR:
                // 电池信息（电压、电流等）
                handleBatteryInfo(packet.getPayload());
                break;
        }
    }
});
```

### 3.3 RC 通道控制与发送
`RCChannel` 用于封装 16 个通道的数值（CRSF 标准有效值范围：172-1811，中心点 992）。

```java
// 1. 准备通道数据
RCChannel rcChannel = new RCChannel();
rcChannel.initRCChannel(0.5f, 0.5f, 0.0f, 0.5f); // 设置油门、方向等
rcChannel.setChannel(4, 1811); // 设置 AUX1 为高

// 2. 封装并发送
RCChannelFrame frame = new RCChannelFrame(new byte[26]);
frame.fillData(DevAddress.HANDSET_ADDRESS, rcChannel.getChannels());
adapter.sendFrame(frame, false, null);
```

### 3.4 释放资源
在退出应用或断开 USB 时，务必释放资源：

```java
adapter.closeDevice(context, usbManager, usbDevice);
```

## 4. 核心 API 参考

### `UsbDeviceAdapter`
*   `getInstance()`: 获取单例。
*   `open(...)`: 打开设备，返回 `1` 为成功。
*   `sendFrame(BaseFrame frame, boolean retry, FrameListener listener)`: 发送数据。`retry` 为 true 时，若未收到响应会持续重试。
*   `startHeartbeat()`: 开始每秒发送一次心跳包。

### `FrameType` (常用类型)
*   `RC_CHANNELS_PACKED`: 通道数据。
*   `LINK_STATISTICS`: 链路信息。
*   `BATTERY_SENSOR`: 电池传感器。
*   `DEVICE_INFO`: 设备信息（用于 ELRS 配置）。

## 5. 常见问题 (FAQ)

1.  **无法打开 USB 设备**：请检查是否在 `AndroidManifest.xml` 中声明了 `android.hardware.usb.host` 特性，并且用户已授予该 USB 设备的临时访问权限。
2.  **通道数据抖动**：若使用 `SERIAL` 模式，请确保外部输入信号稳定；若使用 `CH347CHIP`，SDK 内部已包含 12 位 ADC 采样优化。
3.  **波特率匹配**：ELRS 协议对波特率极其敏感，请优先尝试 `420000`。
