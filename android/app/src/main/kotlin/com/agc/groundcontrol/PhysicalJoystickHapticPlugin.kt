package com.agc.groundcontrol

import android.app.Activity
import android.os.Handler
import android.os.Looper
import android.os.Vibrator
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.ConcurrentHashMap

/**
 * Android 物理手柄震动输出（VibratorManager + 兄弟接口匹配 + 系统 fallback）。
 */
class PhysicalJoystickHapticPlugin(
    private val activity: Activity,
) : MethodChannel.MethodCallHandler {

    companion object {
        private const val METHOD_CHANNEL = "com.agc.groundcontrol/physical_joystick_haptic"
    }

    private val handler = Handler(Looper.getMainLooper())
    private var methodChannel: MethodChannel? = null
    private val continuousStates = ConcurrentHashMap<String, ContinuousState>()
    private var continuousRunnable: Runnable? = null

    private data class ContinuousState(
        var left: Double = 0.0,
        var right: Double = 0.0,
        var axisX: Double? = null,
        var axisY: Double? = null,
        var axisZ: Double? = null,
        var triAxis: Boolean = false,
        var active: Boolean = false,
    )

    fun register(messenger: io.flutter.plugin.common.BinaryMessenger) {
        methodChannel = MethodChannel(messenger, METHOD_CHANNEL).also {
            it.setMethodCallHandler(this)
        }
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "isSupported" -> result.success(true)
            "queryCapabilities" -> {
                val deviceId = call.argument<String>("deviceId") ?: ""
                result.success(
                    AndroidGamepadHapticHelper.queryCapabilities(deviceId, systemVibrator()),
                )
            }
            "playRumble" -> {
                val deviceId = call.argument<String>("deviceId") ?: ""
                val left = call.argument<Double>("left") ?: 0.0
                val right = call.argument<Double>("right") ?: 0.0
                val durationMs = call.argument<Int>("durationMs") ?: 200
                val pattern = call.argument<String>("pattern")
                AndroidGamepadHapticHelper.playRumble(
                    deviceId, left, right, durationMs, pattern, systemVibrator(),
                )
                result.success(null)
            }
            "setContinuousRumble" -> {
                val deviceId = call.argument<String>("deviceId") ?: ""
                val left = call.argument<Double>("left") ?: 0.0
                val right = call.argument<Double>("right") ?: 0.0
                val axisX = call.argument<Double>("axisX")
                val axisY = call.argument<Double>("axisY")
                val axisZ = call.argument<Double>("axisZ")
                val triAxis = call.argument<Boolean>("triAxis") ?: false
                setContinuous(deviceId, left, right, axisX, axisY, axisZ, triAxis)
                result.success(null)
            }
            "setForceEffect" -> result.success(null)
            "stopAll" -> {
                val deviceId = call.argument<String>("deviceId") ?: ""
                AndroidGamepadHapticHelper.stop(deviceId, systemVibrator())
                continuousStates.remove(deviceId)
                result.success(null)
            }
            "stopAllDevices" -> {
                stopAllDevices()
                result.success(null)
            }
            else -> result.notImplemented()
        }
    }

    private fun systemVibrator(): Vibrator? {
        return activity.getSystemService(Vibrator::class.java)
    }

    private fun setContinuous(
        deviceId: String,
        left: Double,
        right: Double,
        axisX: Double?,
        axisY: Double?,
        axisZ: Double?,
        triAxis: Boolean,
    ) {
        val state = continuousStates.getOrPut(deviceId) { ContinuousState() }
        state.left = left
        state.right = right
        state.axisX = axisX
        state.axisY = axisY
        state.axisZ = axisZ
        state.triAxis = triAxis
        state.active = left > 0.001 || right > 0.001 ||
            (axisX ?: 0.0) > 0.001 ||
            (axisY ?: 0.0) > 0.001 ||
            (axisZ ?: 0.0) > 0.001
        if (!state.active) {
            AndroidGamepadHapticHelper.stop(deviceId, systemVibrator())
        }
        ensureContinuousLoop()
    }

    private fun ensureContinuousLoop() {
        if (continuousRunnable != null) return
        continuousRunnable = object : Runnable {
            override fun run() {
                var anyActive = false
                for ((deviceId, state) in continuousStates) {
                    if (!state.active) continue
                    anyActive = true
                    AndroidGamepadHapticHelper.setContinuousRumble(
                        deviceId,
                        state.left,
                        state.right,
                        state.axisX,
                        state.axisY,
                        state.axisZ,
                        state.triAxis,
                        systemVibrator(),
                    )
                }
                if (anyActive) {
                    handler.postDelayed(this, 40)
                } else {
                    continuousRunnable = null
                }
            }
        }
        handler.post(continuousRunnable!!)
    }

    private fun stopAllDevices() {
        continuousStates.clear()
        AndroidGamepadHapticHelper.stopAll(systemVibrator())
        continuousRunnable?.let { handler.removeCallbacks(it) }
        continuousRunnable = null
    }
}
