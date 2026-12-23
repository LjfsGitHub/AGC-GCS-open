#import "DfuChannelBridge.h"

#include <atomic>

#include "../../windows/runner/dfu_handler.h"

#include <memory>
#include <string>

static std::unique_ptr<DfuHandler> gDfuHandler;

static DfuHandler *Handler() {
  if (!gDfuHandler) {
    gDfuHandler = std::make_unique<DfuHandler>();
  }
  return gDfuHandler.get();
}

static NSString *NSStringFromStdString(const std::string &s) {
  return [NSString stringWithUTF8String:s.c_str()] ?: @"";
}

@implementation MacDfuBridge

+ (NSArray<NSDictionary *> *)scanDevices {
  const auto devices = Handler()->ScanDfuDevices();
  NSMutableArray<NSDictionary *> *list = [NSMutableArray arrayWithCapacity:devices.size()];
  for (const auto &device : devices) {
    NSMutableDictionary *map = [NSMutableDictionary dictionary];
    map[@"deviceId"] = NSStringFromStdString(device.deviceId);
    map[@"deviceName"] = NSStringFromStdString(device.deviceName);
    map[@"vendorId"] = @(static_cast<NSInteger>(device.vendorId));
    map[@"productId"] = @(static_cast<NSInteger>(device.productId));
    map[@"serialNumber"] = NSStringFromStdString(device.serialNumber);
    [list addObject:map];
  }
  return list;
}

+ (BOOL)connectDeviceId:(NSString *)deviceId
              errorCode:(NSString *_Nullable *_Nullable)errorCode
           errorMessage:(NSString *_Nullable *_Nullable)errorMessage
            libusbError:(int *_Nullable)libusbError {
  const std::string id = deviceId.UTF8String ?: "";
  const DfuConnectResult conn = Handler()->ConnectDeviceDetailed(id);
  if (conn.success) {
    return YES;
  }
  if (errorCode) {
    *errorCode = NSStringFromStdString(conn.errorCode);
  }
  if (errorMessage) {
    *errorMessage = NSStringFromStdString(conn.errorMessage);
  }
  if (libusbError) {
    *libusbError = conn.libusbError;
  }
  return NO;
}

+ (void)disconnect {
  Handler()->Disconnect();
}

+ (NSDictionary *)getStatus {
  const DfuStatus status = Handler()->GetStatus();
  return @{
    @"state" : NSStringFromStdString(status.stateString),
    @"status" : @(static_cast<NSInteger>(status.status)),
    @"pollTimeout" : @(status.pollTimeout),
  };
}

+ (BOOL)clearStatus {
  return Handler()->ClearStatusSync() ? YES : NO;
}

+ (void)uploadFirmwareAtPath:(NSString *)path
                    eraseAll:(BOOL)eraseAll
                  onProgress:(void (^)(double))onProgress
                    onStatus:(void (^)(NSString *, NSInteger,
                                       NSString *_Nullable))onStatus
                  completion:(void (^)(BOOL, NSString *_Nullable))completion {
  const std::string firmwarePath = path.UTF8String ?: "";
  dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
    bool hadStatusError = false;
    std::string lastErr;

    const bool success = Handler()->UploadFirmware(
        firmwarePath, eraseAll ? true : false,
        [onProgress](double progress) {
          if (onProgress) {
            dispatch_async(dispatch_get_main_queue(), ^{
              onProgress(progress);
            });
          }
        },
        [&hadStatusError, &lastErr, onStatus](const std::string &state, int status,
                                               const std::string &errorMessage) {
          if (!errorMessage.empty() || status != 0 || state == "error") {
            hadStatusError = true;
            lastErr = errorMessage;
          }
          if (onStatus) {
            dispatch_async(dispatch_get_main_queue(), ^{
              onStatus(NSStringFromStdString(state), status,
                       errorMessage.empty() ? nil
                                            : NSStringFromStdString(errorMessage));
            });
          }
        });

    try {
      Handler()->Disconnect();
    } catch (...) {
    }

    dispatch_async(dispatch_get_main_queue(), ^{
      if (completion) {
        if (success) {
          completion(YES, nil);
        } else {
          const bool hadError = hadStatusError;
          NSString *msg = hadError && !lastErr.empty()
                              ? NSStringFromStdString(lastErr)
                              : @"Firmware upload failed";
          completion(NO, msg);
        }
      }
    });
  });
}

@end
