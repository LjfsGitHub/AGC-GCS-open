#ifndef WFBNG_WINDOWS_SHIM_H_
#define WFBNG_WINDOWS_SHIM_H_

#ifdef WFBNG_WINDOWS

#ifndef _WINSOCKAPI_
#define _WINSOCKAPI_
#endif
#include <winsock2.h>
#include <ws2tcpip.h>
#include <windows.h>

#include <cerrno>
#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <ctime>

#ifndef ssize_t
using ssize_t = intptr_t;
#endif

inline int clock_gettime(int /*clk_id*/, struct timespec* ts) {
  if (!ts) return -1;
  FILETIME ft;
  GetSystemTimeAsFileTime(&ft);
  ULARGE_INTEGER uli;
  uli.LowPart = ft.dwLowDateTime;
  uli.HighPart = ft.dwHighDateTime;
  const uint64_t ns = (uli.QuadPart - 116444736000000000ULL) * 100ULL;
  ts->tv_sec = static_cast<long>(ns / 1000000000ULL);
  ts->tv_nsec = static_cast<long>(ns % 1000000000ULL);
  return 0;
}

#ifndef CLOCK_MONOTONIC
#define CLOCK_MONOTONIC 1
#endif

#ifndef le32toh
#define le32toh(x) (x)
#endif

#ifndef htobe32
inline uint32_t htobe32(uint32_t host_32) {
  return _byteswap_ulong(host_32);
}
#endif

#ifndef be16toh
#define be16toh(x) _byteswap_ushort(x)
#endif
#ifndef be64toh
#define be64toh(x) _byteswap_uint64(x)
#endif

#ifndef MSG_DONTWAIT
#define MSG_DONTWAIT 0
#endif

#ifndef be32toh
#define be32toh(x) _byteswap_ulong(x)
#endif

#ifndef SCHAR_MIN
#define SCHAR_MIN (-128)
#endif
#ifndef SCHAR_MAX
#define SCHAR_MAX 127
#endif

// Minimal pcap stubs (Receiver path disabled on Windows builds).
typedef struct pcap pcap_t;
struct pcap_pkthdr {
  uint32_t caplen;
};
#define PCAP_ERRBUF_SIZE 256
#define DLT_IEEE802_11_RADIO 127

#define bzero(s, n) memset((s), 0, (n))

#endif  // WFBNG_WINDOWS

#endif  // WFBNG_WINDOWS_SHIM_H_
