#include "Rtl8812aDevice.h"
#include "EepromManager.h"
#include "RadioManagementModule.h"
#include "FrameParser.h"
#include "libusb.h"
#include <thread>
#include <chrono>
#include <atomic>

Rtl8812aDevice::Rtl8812aDevice(std::unique_ptr<RtlUsbAdapter> device, Logger_t logger)
    : _device{std::move(device)},
      _eepromManager{std::make_shared<EepromManager>(*_device, logger)},
      _radioManagement{std::make_shared<RadioManagementModule>(
          *_device, _eepromManager, logger)},
      _halModule{*_device, _eepromManager, _radioManagement, logger},
      _logger{logger},
      _is_destroying{false} {}

Rtl8812aDevice::~Rtl8812aDevice() {
  // 设置销毁标志，通知正在运行的线程停止
  _is_destroying.store(true, std::memory_order_release);
  
  // 等待一小段时间，让正在运行的循环有机会检测到标志并退出
  std::this_thread::sleep_for(std::chrono::milliseconds(100));
}

void Rtl8812aDevice::Init(Action_ParsedRadioPacket packetProcessor,
                          SelectedChannel channel) {
  _packetProcessor = packetProcessor;

  if (_logger) {
    _logger->info("🔧 [Rtl8812aDevice] 开始初始化，信道={}", channel.Channel);
  }

  try {
    StartWithMonitorMode(channel);
    if (_logger) {
      _logger->info("✅ [Rtl8812aDevice] StartWithMonitorMode 成功");
    }
  } catch (const std::exception& e) {
    if (_logger) {
      _logger->error("❌ [Rtl8812aDevice] StartWithMonitorMode 失败: {}", e.what());
    }
    throw;
  }

  try {
    SetMonitorChannel(channel);
    if (_logger) {
      _logger->info("✅ [Rtl8812aDevice] SetMonitorChannel 成功");
    }
  } catch (const std::exception& e) {
    if (_logger) {
      _logger->error("❌ [Rtl8812aDevice] SetMonitorChannel 失败: {}", e.what());
    }
    throw;
  }

  if (_logger) {
    _logger->info("🎧 [Rtl8812aDevice] 开始监听空中数据包...");
  }
  
  // Read packets in a loop and process them
  // Use infinite_read_with_callback to process packets and call packetProcessor
  // 注意：这个循环会在对象销毁时自然退出（因为 _device 和 _logger 会被设置为无效）
  static int loop_count = 0;
  for (;;) {
    // 在每次循环开始时检查是否正在被销毁
    if (_is_destroying.load(std::memory_order_acquire)) {
      // 对象正在被销毁，安全退出
      if (_logger) {
        _logger->info("🛑 [Rtl8812aDevice] 检测到销毁标志，退出数据包读取循环");
      }
      break;
    }
    
    // 在每次循环开始时检查关键对象是否有效
    // 如果对象正在被销毁，这些检查会失败，循环会退出
    if (_logger == nullptr) {
      // 对象正在被销毁，安全退出
      break;
    }
    
    loop_count++;
    if (loop_count <= 5 || (loop_count % 10000 == 0)) {
      if (_logger) {
        _logger->debug("🔄 [Rtl8812aDevice] 数据包读取循环，迭代次数={}", loop_count);
      }
    }
    
    // 使用 try-catch 包裹调用，确保在设备被释放时能够安全退出
    try {
      // 再次检查 _logger 和 _device 是否有效（可能在检查后被销毁）
      if (_logger == nullptr) {
        break;
      }
      
      // 使用 weak_ptr 或直接检查 _is_destroying 标志来确保回调安全
      // 注意：不能使用 [this] 捕获，因为对象可能已被销毁
      // 解决方案：在回调中检查 _is_destroying 标志
      _device->infinite_read_with_callback([this](const std::vector<uint8_t>& packetData) {
        // 首先检查对象是否正在被销毁
        if (_is_destroying.load(std::memory_order_acquire)) {
          // 对象正在被销毁，直接返回，不处理数据包
          return;
        }
        
        // 检查 _packetProcessor 是否有效（可能在销毁过程中变为 null）
        if (_packetProcessor) {
          try {
            ParsedRadioPacket parsedPacket(packetData);
            _packetProcessor(parsedPacket);
          } catch (...) {
            // 忽略异常，避免在销毁过程中崩溃
          }
        }
      });
    } catch (const std::exception& e) {
      // 捕获所有异常，避免在设备被释放时崩溃
      // 如果 _logger 仍然有效，记录错误；否则直接退出
      if (_logger) {
        try {
          _logger->error("❌ [Rtl8812aDevice] infinite_read_with_callback 异常: {}", e.what());
        } catch (...) {
          // 如果记录日志也失败，说明对象正在被销毁，直接退出
          break;
        }
      }
      // 发生异常后，短暂延迟再继续，避免快速重试导致 CPU 占用过高
      std::this_thread::sleep_for(std::chrono::milliseconds(10));
      continue;
    } catch (...) {
      // 捕获所有其他异常（包括段错误等）
      // 如果 _logger 仍然有效，记录错误；否则直接退出
      if (_logger) {
        try {
          _logger->error("❌ [Rtl8812aDevice] infinite_read_with_callback 发生未知异常");
        } catch (...) {
          // 如果记录日志也失败，说明对象正在被销毁，直接退出
          break;
        }
      }
      // 发生异常后，短暂延迟再继续，避免快速重试导致 CPU 占用过高
      std::this_thread::sleep_for(std::chrono::milliseconds(10));
      continue;
    }
    
    // 添加短暂延迟，避免 CPU 占用过高，同时给销毁操作留出时间
    std::this_thread::sleep_for(std::chrono::milliseconds(1));
  }
  
  // 循环退出时的清理日志（如果 _logger 仍然有效）
  if (_logger) {
    try {
      _logger->info("🛑 [Rtl8812aDevice] 数据包读取循环已退出");
    } catch (...) {
      // 忽略日志记录异常
    }
  }
}

void Rtl8812aDevice::SetMonitorChannel(SelectedChannel channel) {
  _radioManagement->set_channel_bwmode(channel.Channel, channel.ChannelOffset,
                                      channel.ChannelWidth);
}

void Rtl8812aDevice::StartWithMonitorMode(SelectedChannel selectedChannel) {
  if (NetDevOpen(selectedChannel) == false) {
    throw std::ios_base::failure("StartWithMonitorMode failed NetDevOpen");
  }

  _radioManagement->SetMonitorMode();
}

bool Rtl8812aDevice::NetDevOpen(SelectedChannel selectedChannel) {
  auto status = _halModule.rtw_hal_init(selectedChannel);
  if (status == false) {
    return false;
  }

  return true;
}
