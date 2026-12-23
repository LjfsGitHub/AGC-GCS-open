#pragma once

// Some plugin targets compile with `_WINSOCKAPI_` defined (to prevent `windows.h`
// from including `winsock.h`), but still indirectly pull headers (e.g. WIL)
// that expect Winsock symbols (SOCKET/closesocket) to be available.
//
// Force including winsock2 *first* for those targets.
#ifdef _WINSOCKAPI_
#undef _WINSOCKAPI_
#endif

#include <winsock2.h>

// Keep the original intent: prevent `windows.h` from including `winsock.h`.
#ifndef _WINSOCKAPI_
#define _WINSOCKAPI_
#endif

