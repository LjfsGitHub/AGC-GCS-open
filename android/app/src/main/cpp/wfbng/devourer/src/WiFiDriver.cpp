#include "WiFiDriver.h"
#include "Rtl8812aDevice.h"

WiFiDriver::WiFiDriver(Logger_t logger)
    : _logger{logger} {}

std::unique_ptr<Rtl8812aDevice>
WiFiDriver::CreateRtlDevice(libusb_device_handle *dev_handle) {
  _logger->info("Creating Rtl8812aDevice from LibUSB");

  // 创建 RtlUsbAdapter 对象，然后传递给 Rtl8812aDevice
  // 注意：RtlUsbAdapter 现在包含 std::atomic，不可复制，所以使用 unique_ptr 管理
  auto usbAdapter = std::make_unique<RtlUsbAdapter>(dev_handle, _logger);
  return std::make_unique<Rtl8812aDevice>(std::move(usbAdapter), _logger);
}
