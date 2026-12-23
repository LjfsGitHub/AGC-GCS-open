#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

/// macOS DFU 桥接（libusb + 与 Windows 共用的 DfuHandler）。
@interface MacDfuBridge : NSObject

+ (NSArray<NSDictionary *> *)scanDevices;

+ (BOOL)connectDeviceId:(NSString *)deviceId
              errorCode:(NSString *_Nullable *_Nullable)errorCode
           errorMessage:(NSString *_Nullable *_Nullable)errorMessage
            libusbError:(int *_Nullable)libusbError;

+ (void)disconnect;

+ (nullable NSDictionary *)getStatus;

+ (BOOL)clearStatus;

+ (void)uploadFirmwareAtPath:(NSString *)path
                    eraseAll:(BOOL)eraseAll
                  onProgress:(void (^)(double progress))onProgress
                    onStatus:(void (^)(NSString *state, NSInteger status,
                                       NSString *_Nullable errorMessage))onStatus
                  completion:(void (^)(BOOL success,
                                       NSString *_Nullable errorMessage))completion;

@end

NS_ASSUME_NONNULL_END
