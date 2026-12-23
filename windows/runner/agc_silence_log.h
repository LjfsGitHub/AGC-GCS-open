#pragma once

#include <iostream>
#ifdef _WIN32
#include <windows.h>
#endif

#if defined(AGC_DISABLE_LOGS) && AGC_DISABLE_LOGS

struct AgcNullStream {
  template <typename T>
  AgcNullStream& operator<<(const T&) {
    return *this;
  }
  AgcNullStream& operator<<(std::ostream& (*)(std::ostream&)) {
    return *this;
  }
};

inline AgcNullStream agc_null_stream;
#define AGC_NATIVE_LOG agc_null_stream
#define AGC_NATIVE_CERR agc_null_stream
#define AGC_OUTPUT_DEBUG_STRINGW(msg) ((void)0)
#define AGC_APPEND_PLUGIN_REGISTRANT_LOG(line) ((void)0)

#else

#define AGC_NATIVE_LOG std::cout
#define AGC_NATIVE_CERR std::cerr
#ifdef _WIN32
#define AGC_OUTPUT_DEBUG_STRINGW(msg) OutputDebugStringW(msg)
#define AGC_APPEND_PLUGIN_REGISTRANT_LOG(line) AgcAppendPluginRegistrantLogImpl(line)
#else
#define AGC_OUTPUT_DEBUG_STRINGW(msg) ((void)0)
#define AGC_APPEND_PLUGIN_REGISTRANT_LOG(line) ((void)0)
#endif

#endif
