#ifndef RTLUSBADAPTER_H
#define RTLUSBADAPTER_H

#include <iostream>
#include <functional>
#include <vector>

#include <libusb.h>

#include "drv_types.h"
#include "hal_com_reg.h"
#include "logger.h"

#ifdef WFBNG_WINDOWS
#include "wfbng_windows_shim.h"
#endif

#define rtw_read8 rtw_read<uint8_t>
#define rtw_read16 rtw_read<uint16_t>
#define rtw_read32 rtw_read<uint32_t>

#define rtw_write8 rtw_write<uint8_t>
#define rtw_write16 rtw_write<uint16_t>
#define rtw_write32 rtw_write<uint32_t>

#define REALTEK_USB_VENQT_READ 0xC0
#define REALTEK_USB_VENQT_WRITE 0x40
#define USB_TIMEOUT 500

enum TxSele {
  TX_SELE_HQ = 1 << (0), /* High Queue */
  TX_SELE_LQ = 1 << (1), /* Low Queue */
  TX_SELE_NQ = 1 << (2), /* Normal Queue */
  TX_SELE_EQ = 1 << (3), /* Extern Queue */
};

class RtlUsbAdapter {
  libusb_device_handle *_dev_handle;
  Logger_t _logger;
  std::atomic<bool> _is_destroying{false}; // 标记对象是否正在被销毁

  enum libusb_speed usbSpeed;
  uint8_t numOutPipes = 0;

public:
  RtlUsbAdapter(libusb_device_handle *dev_handle, Logger_t logger);
  ~RtlUsbAdapter();

  bool AutoloadFailFlag = false;
  bool EepromOrEfuse = false;
  uint8_t OutEpQueueSel;
  uint8_t OutEpNumber;
  uint8_t rxagg_usb_size;
  uint8_t rxagg_usb_timeout;

  void infinite_read();
  void infinite_read_with_callback(std::function<void(const std::vector<uint8_t>&)> callback);
  uint8_t efuse_OneByteRead(uint16_t addr, uint8_t *data);
  void phy_set_bb_reg(uint16_t regAddr, uint32_t bitMask, uint32_t data);

  template <typename T> T rtw_read(uint16_t reg_num) {
    // 安全检查：如果对象正在被销毁或 logger 无效，直接返回 0 或抛出异常
    if (_is_destroying.load(std::memory_order_acquire) || _logger == nullptr || _dev_handle == nullptr) {
      // 不调用 _logger，因为可能已经被销毁
      throw std::ios_base::failure("rtw_read: object is being destroyed or invalid");
    }
    
    T data = 0;
    int result = libusb_control_transfer(_dev_handle, REALTEK_USB_VENQT_READ, 5, reg_num,
                                        0, (uint8_t *)&data, sizeof(T),
                                        USB_TIMEOUT);
    if (result == sizeof(T)) {
      return data;
    }

    // 再次检查对象是否正在被销毁（可能在 libusb 调用后被销毁）
    if (_is_destroying.load(std::memory_order_acquire) || _logger == nullptr) {
      throw std::ios_base::failure("rtw_read: object is being destroyed");
    }
    
    _logger->error("rtw_read({:x}) failed: libusb_control_transfer returned {}, expected {}", 
                   reg_num, result, sizeof(T));
    throw std::ios_base::failure("rtw_read");
    return 0;
  }

  template <typename T> bool rtw_write(uint16_t reg_num, T value) {
    // 安全检查：如果对象正在被销毁或 logger 无效，直接返回 false
    if (_is_destroying.load(std::memory_order_acquire) || _logger == nullptr || _dev_handle == nullptr) {
      // 不调用 _logger，因为可能已经被销毁
      return false;
    }
    
    int result = libusb_control_transfer(_dev_handle, REALTEK_USB_VENQT_WRITE, 5,
                                         reg_num, 0, (uint8_t *)&value, sizeof(T),
                                         USB_TIMEOUT);
    if (result == sizeof(T)) {
      return true;
    }
    
    _logger->error("rtw_write({:x}) failed: libusb_control_transfer returned {}, expected {}", 
                   reg_num, result, sizeof(T));
    return false;
  }

  bool WriteBytes(uint16_t reg_num, uint8_t *ptr, size_t size);

  void rtl8812au_hw_reset();
  void _8051Reset8812();
  void ReadEFuseByte(uint16_t _offset, uint8_t *pbuf);

private:
  void InitDvObj();
  const char *strUsbSpeed();
  void GetChipOutEP8812();
  void PHY_SetBBReg8812(uint16_t regAddr, uint32_t bitMask,
                        uint32_t dataOriginal);
};

#endif /* RTLUSBADAPTER_H */
