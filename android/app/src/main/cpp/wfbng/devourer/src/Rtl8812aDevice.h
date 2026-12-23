#ifndef RTL8812ADEVICE_H
#define RTL8812ADEVICE_H

#include <functional>
#include <atomic>

#include "logger.h"
#include "HalModule.h"
#include "ParsedRadioPacket.h"
#include "SelectedChannel.h"
#include "EepromManager.h"
#include "RadioManagementModule.h"

using Action_ParsedRadioPacket = std::function<void(const ParsedRadioPacket&)>;

class Rtl8812aDevice {
  std::unique_ptr<RtlUsbAdapter> _device;  // 使用 unique_ptr，因为 RtlUsbAdapter 不可复制
  std::shared_ptr<EepromManager> _eepromManager;
  std::shared_ptr<RadioManagementModule> _radioManagement;
  HalModule _halModule;
  Logger_t _logger;
  Action_ParsedRadioPacket _packetProcessor = nullptr;
  std::atomic<bool> _is_destroying{false}; // 标记对象是否正在被销毁

public:
  Rtl8812aDevice(std::unique_ptr<RtlUsbAdapter> device, Logger_t logger);
  ~Rtl8812aDevice(); // 添加析构函数
  void Init(Action_ParsedRadioPacket packetProcessor, SelectedChannel channel);
  void SetMonitorChannel(SelectedChannel channel);

private:
  void StartWithMonitorMode(SelectedChannel selectedChannel);
  bool NetDevOpen(SelectedChannel selectedChannel);
};

#endif /* RTL8812ADEVICE_H */
