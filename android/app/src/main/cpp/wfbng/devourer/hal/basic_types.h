#ifndef BASIC_TYPES_H
#define BASIC_TYPES_H

#include "drv_types.h"

#ifdef WFBNG_WINDOWS
#undef TRUE
#undef FALSE
#endif

#define SUCCESS 0
#define FAIL (-1)

#ifndef _TRUE
#define _TRUE 1
#endif
#ifndef _FALSE
#define _FALSE 0
#endif

#define le16_to_cpu(x) ((uint16_t)(x))
#define le32_to_cpu(x) ((uint32_t)(x))

#define LE_BITS_TO_4BYTE(__pStart, __BitOffset, __BitLen)                      \
  ((LE_P4BYTE_TO_HOST_4BYTE(__pStart) >> (__BitOffset)) &                      \
   BIT_LEN_MASK_32(__BitLen))
#define LE_P4BYTE_TO_HOST_4BYTE(__pStart) (le32_to_cpu(*((u32 *)(__pStart))))
#define BIT_LEN_MASK_32(__BitLen) ((u32)(0xFFFFFFFF >> (32 - (__BitLen))))

#define ReadLE2Byte(_ptr) le16_to_cpu(*((u16 *)(_ptr)))

#endif /* BASIC_TYPES_H */
