#pragma once

#include <android/log.h>

#undef __android_log_print
#define __android_log_print(...) (0)

#undef __android_log_write
#define __android_log_write(...) (0)

#undef __android_log_vprint
#define __android_log_vprint(...) (0)

#undef __android_log_buf_write
#define __android_log_buf_write(...) (0)

#undef __android_log_buf_print
#define __android_log_buf_print(...) (0)
