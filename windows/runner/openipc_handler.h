#ifndef RUNNER_OPENIPC_HANDLER_H_
#define RUNNER_OPENIPC_HANDLER_H_

#include <flutter/encodable_value.h>
#include <flutter/method_channel.h>
#include <flutter/standard_method_codec.h>

#include <memory>

class OpenIpcHandler {
 public:
  OpenIpcHandler();
  ~OpenIpcHandler();

  static bool IsNativeStackAvailable();

  void HandleMethodCall(
      const flutter::MethodCall<flutter::EncodableValue>& call,
      std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result);

 private:
  struct Impl;
  std::unique_ptr<Impl> impl_;
};

#endif  // RUNNER_OPENIPC_HANDLER_H_
