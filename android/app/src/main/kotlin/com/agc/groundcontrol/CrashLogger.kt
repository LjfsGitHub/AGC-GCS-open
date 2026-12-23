package com.agc.groundcontrol

import android.content.Context
import android.os.Build
import android.util.Log
import java.io.File
import java.io.PrintWriter
import java.io.StringWriter
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

/**
 * 把未捕获异常写到 AGC 的应用私有目录，便于现场回传。
 *
 * 位置：Android/data/<包名>/files/crash/crash_yyyyMMdd_HHmmss.txt
 * 注意：native SIGSEGV 不会被这里捕获（那种情况需要 adb logcat / tombstone）。
 */
object CrashLogger {
    private const val TAG = "AgcCrash"

    fun install(context: Context) {
        val app = context.applicationContext
        val previous = Thread.getDefaultUncaughtExceptionHandler()
        Thread.setDefaultUncaughtExceptionHandler { thread, throwable ->
            try {
                write(app, thread, throwable)
            } catch (t: Throwable) {
                Log.e(TAG, "write crash log failed", t)
            }
            previous?.uncaughtException(thread, throwable)
        }
        Log.i(TAG, "installed, dir=${dir(app).absolutePath}")
    }

    fun dir(context: Context): File {
        val base = context.getExternalFilesDir(null) ?: context.filesDir
        return File(base, "crash")
    }

    private fun write(context: Context, thread: Thread, throwable: Throwable) {
        val stamp = SimpleDateFormat("yyyyMMdd_HHmmss", Locale.US).format(Date())
        val out = File(dir(context), "crash_$stamp.txt")
        out.parentFile?.mkdirs()

        val sw = StringWriter()
        PrintWriter(sw).use { pw ->
            pw.println("time=${SimpleDateFormat("yyyy-MM-dd HH:mm:ss", Locale.US).format(Date())}")
            pw.println("thread=${thread.name} (id=${thread.id})")
            pw.println("device=${Build.MANUFACTURER} ${Build.MODEL} android=${Build.VERSION.RELEASE} sdk=${Build.VERSION.SDK_INT}")
            pw.println("app=${context.packageName}")
            pw.println("--- stack ---")
            throwable.printStackTrace(pw)
        }
        out.writeText(sw.toString())
        Log.e(TAG, "crash written to ${out.absolutePath}", throwable)
    }
}
