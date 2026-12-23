package com.agc.groundcontrol

import android.os.Build
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager
import android.view.InputDevice
import kotlin.math.sqrt

/**
 * 解析 Android 手柄震动马达（优先 InputDevice VibratorManager，其次同名兄弟接口）。
 */
internal object AndroidGamepadHapticHelper {

    private const val SONY_VID = 0x054C
    private const val MICROSOFT_VID = 0x045E

    data class ResolvedMotors(
        val left: Vibrator?,
        val right: Vibrator?,
        val extra: Vibrator?,
        val fallback: Vibrator?,
        val backend: String,
        val motorCount: Int,
        val controllerProfile: String = "generic",
    ) {
        val supportsRumble: Boolean
            get() = (left?.hasVibrator() == true) ||
                (right?.hasVibrator() == true) ||
                (extra?.hasVibrator() == true) ||
                (fallback?.hasVibrator() == true)

        val isPlayStation: Boolean
            get() = controllerProfile == "playstation_ds4" ||
                controllerProfile == "playstation_dualsense"
    }

    fun queryCapabilities(deviceId: String, systemVibrator: Vibrator?): Map<String, Any?> {
        val motors = resolveMotors(deviceId, systemVibrator)
        return mapOf(
            "supportsRumble" to motors.supportsRumble,
            "supportsForceFeedback" to false,
            "motorCount" to motors.motorCount,
            "backend" to motors.backend,
            "controllerProfile" to motors.controllerProfile,
        )
    }

    fun resolveMotors(deviceId: String, systemVibrator: Vibrator?): ResolvedMotors {
        val candidates = collectMotorCandidates(deviceId)
        val primary = pickBestInputDevice(candidates)

        var mergedLeft: Vibrator? = null
        var mergedRight: Vibrator? = null
        var mergedExtra: Vibrator? = null
        var profile = primary?.let { detectControllerProfile(it) } ?: "generic"
        var motorCount = 0
        var backend = "android"

        for (dev in candidates) {
            val extracted = resolveFromDevice(dev) ?: continue
            profile = extracted.controllerProfile
            if (extracted.controllerProfile.startsWith("playstation")) {
                backend = "android_ps"
            }
            motorCount = maxOf(motorCount, extracted.motorCount)
            if (extracted.motorCount >= 2 && extracted.left != null) {
                mergedLeft = extracted.left
                mergedRight = extracted.right
                mergedExtra = extracted.extra
                motorCount = extracted.motorCount
                break
            }
            if (mergedLeft == null) mergedLeft = extracted.left
            if (mergedRight == null) mergedRight = extracted.right
            if (mergedExtra == null) mergedExtra = extracted.extra
        }

        if (mergedLeft != null || mergedRight != null || mergedExtra != null) {
            return ResolvedMotors(
                left = mergedLeft,
                right = mergedRight,
                extra = mergedExtra,
                fallback = null,
                backend = backend,
                motorCount = motorCount,
                controllerProfile = profile,
            )
        }

        // Xbox 360 等老手柄常无 VibratorManager；用手机/平板震动兜底，避免 UI 显示 0 马达且完全无反馈
        val gamepadInGroup = candidates.any { isGamepadCandidate(it) }
        if (systemVibrator?.hasVibrator() == true && gamepadInGroup) {
            val fallbackProfile = primary?.let { detectControllerProfile(it) } ?: "generic"
            return ResolvedMotors(
                left = null,
                right = null,
                extra = null,
                fallback = systemVibrator,
                backend = "android_fallback",
                motorCount = 1,
                controllerProfile = fallbackProfile,
            )
        }

        return ResolvedMotors(null, null, null, null, "none", 0)
    }

    fun playRumble(
        deviceId: String,
        left: Double,
        right: Double,
        durationMs: Int,
        pattern: String?,
        systemVibrator: Vibrator?,
    ) {
        val motors = resolveMotors(deviceId, systemVibrator)
        if (!motors.supportsRumble) return

        val leftIntensity = scaleIntensity(left.coerceIn(0.0, 1.0), motors)
        val rightIntensity = scaleIntensity(right.coerceIn(0.0, 1.0), motors)
        val avg = ((leftIntensity + rightIntensity) * 0.5).coerceIn(0.0, 1.0)
        if (avg <= 0.001 && leftIntensity <= 0.001 && rightIntensity <= 0.001) return

        if (motors.left != null || motors.right != null) {
            playOnMotors(motors.left, leftIntensity, durationMs, pattern, motors)
            playOnMotors(motors.right, rightIntensity, durationMs, pattern, motors)
            return
        }

        playOnMotors(motors.fallback, avg, durationMs, pattern, motors)
    }

    fun setContinuousRumble(
        deviceId: String,
        left: Double,
        right: Double,
        axisX: Double?,
        axisY: Double?,
        axisZ: Double?,
        triAxis: Boolean,
        systemVibrator: Vibrator?,
    ) {
        val motors = resolveMotors(deviceId, systemVibrator)
        if (!motors.supportsRumble) return
        val duration = if (motors.isPlayStation) 68 else 35

        val (leftOut, rightOut, extraOut) = resolveMotorIntensities(
            motors, left, right, axisX, axisY, axisZ, triAxis,
        )

        if (motors.left != null || motors.right != null || motors.extra != null) {
            playOnMotors(motors.left, leftOut, duration, null, motors)
            playOnMotors(motors.right, rightOut, duration, null, motors)
            playOnMotors(motors.extra, extraOut, duration, null, motors)
        } else {
            val avg = ((leftOut + rightOut + extraOut) / 3.0).coerceIn(0.0, 1.0)
            playOnMotors(motors.fallback, avg, duration, null, motors)
        }
    }

    private fun resolveMotorIntensities(
        motors: ResolvedMotors,
        left: Double,
        right: Double,
        axisX: Double?,
        axisY: Double?,
        axisZ: Double?,
        triAxis: Boolean,
    ): Triple<Double, Double, Double> {
        if (!triAxis || axisX == null || axisY == null || axisZ == null) {
            return Triple(
                scaleIntensity(left.coerceIn(0.0, 1.0), motors),
                scaleIntensity(right.coerceIn(0.0, 1.0), motors),
                0.0,
            )
        }

        val x = scaleIntensity(axisX.coerceIn(0.0, 1.0), motors)
        val y = scaleIntensity(axisY.coerceIn(0.0, 1.0), motors)
        val z = scaleIntensity(axisZ.coerceIn(0.0, 1.0), motors)

        return when {
            motors.motorCount >= 3 && motors.extra != null -> Triple(x, y, z)
            motors.motorCount >= 2 -> Triple(
                (x + z * 0.35).coerceIn(0.0, 1.0),
                (y + z * 0.35).coerceIn(0.0, 1.0),
                0.0,
            )
            else -> {
                val peak = maxOf(x, y, z)
                Triple(peak, peak, 0.0)
            }
        }
    }

    fun stop(deviceId: String, systemVibrator: Vibrator?) {
        val motors = resolveMotors(deviceId, systemVibrator)
        motors.left?.cancel()
        motors.right?.cancel()
        motors.extra?.cancel()
        motors.fallback?.cancel()
    }

    fun stopAll(systemVibrator: Vibrator?) {
        systemVibrator?.cancel()
    }

    private fun scaleIntensity(intensity: Double, motors: ResolvedMotors): Double {
        if (intensity <= 0.001) return 0.0
        if (!motors.isPlayStation) return intensity.coerceIn(0.0, 1.0)
        // PS 马达低幅更敏感：混合 sqrt 曲线，保留小信号可感知输出
        var curved = sqrt(intensity) * 0.28 + intensity * 0.82
        if (curved > 0.001 && curved < 0.08) {
            curved = 0.08
        }
        return curved.coerceIn(0.0, 1.0)
    }

    private fun detectControllerProfile(device: InputDevice): String {
        val vendorId = device.vendorId
        val name = normalizeName(device.name).lowercase()
        if (vendorId == SONY_VID) {
            return if (name.contains("dualsense")) "playstation_dualsense" else "playstation_ds4"
        }
        if (name.contains("dualsense")) return "playstation_dualsense"
        if (name.contains("dualshock") ||
            name.contains("playstation") ||
            name.contains("ps4") ||
            name.contains("ps5") ||
            (name.contains("wireless controller") && !name.contains("xbox"))
        ) {
            return if (name.contains("dualsense") || name.contains("ps5")) {
                "playstation_dualsense"
            } else {
                "playstation_ds4"
            }
        }
        return "generic"
    }

    /** 收集同一物理手柄的所有 HID 节点（含 Consumer Control / Rumble 兄弟接口）。 */
    private fun collectMotorCandidates(deviceId: String): LinkedHashSet<InputDevice> {
        val candidates = LinkedHashSet<InputDevice>()
        val matched = findAllMatchingDevices(deviceId)
        candidates.addAll(matched)
        val primary = pickBestInputDevice(matched) ?: matched.firstOrNull() ?: return candidates

        val base = normalizeName(primary.name)
        val profile = detectControllerProfile(primary)
        val isPs = profile.startsWith("playstation")
        val isXbox = primary.vendorId == MICROSOFT_VID ||
            base.lowercase().contains("x-box") ||
            base.lowercase().contains("xbox")
        val vendorId = primary.vendorId
        val productId = primary.productId

        for (id in InputDevice.getDeviceIds()) {
            val dev = InputDevice.getDevice(id) ?: continue
            if (dev.isVirtual) continue
            if (dev.id == primary.id) continue
            val sameName = base.isNotEmpty() && normalizeName(dev.name) == base
            val sameProduct = vendorId != 0 &&
                dev.vendorId == vendorId &&
                (productId == 0 || dev.productId == productId)
            val sonySibling = isPs && dev.vendorId == SONY_VID
            val xboxSibling = isXbox && dev.vendorId == MICROSOFT_VID
            if (sameName || sameProduct || sonySibling || xboxSibling) {
                candidates.add(dev)
            }
        }
        return candidates
    }

    private fun findAllMatchingDevices(deviceId: String): List<InputDevice> {
        val out = ArrayList<InputDevice>()
        if (deviceId.startsWith("android:grp:")) {
            val slug = deviceId.removePrefix("android:grp:")
            for (id in InputDevice.getDeviceIds()) {
                val dev = InputDevice.getDevice(id) ?: continue
                if (dev.isVirtual) continue
                if (deviceSlug(dev) == slug) out.add(dev)
            }
            return out
        }
        if (!deviceId.startsWith("android:")) return out
        for (id in InputDevice.getDeviceIds()) {
            val dev = InputDevice.getDevice(id) ?: continue
            if (dev.isVirtual) continue
            val descriptor = dev.descriptor ?: continue
            if ("android:$descriptor" == deviceId) out.add(dev)
        }
        return out
    }

    private fun pickBestInputDevice(devices: Collection<InputDevice>): InputDevice? {
        if (devices.isEmpty()) return null
        return devices.maxByOrNull { scoreInputDevice(it) }
    }

    private fun scoreInputDevice(dev: InputDevice): Int {
        var score = 0
        val sources = dev.sources
        if (sources and InputDevice.SOURCE_CLASS_JOYSTICK != 0) score += 120
        if (sources and InputDevice.SOURCE_GAMEPAD != 0) score += 100
        if (sources and InputDevice.SOURCE_JOYSTICK != 0) score += 80
        score += dev.motionRanges?.size ?: 0
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            val manager = dev.vibratorManager
            val ids = manager.vibratorIds
            score += ids.size * 50
            for (vibId in ids) {
                if (manager.getVibrator(vibId).hasVibrator()) score += 80
            }
        } else {
            @Suppress("DEPRECATION")
            if (dev.vibrator.hasVibrator()) score += 80
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q && dev.isExternal) score += 40
        if (dev.isVirtual) score -= 500
        return score
    }

    private fun deviceSlug(dev: InputDevice): String {
        return normalizeName(dev.name)
            .lowercase()
            .replace(Regex("[^a-z0-9]+"), "_")
            .trim('_')
    }

    private fun resolveFromDevice(device: InputDevice?): ResolvedMotors? {
        if (device == null) return null
        val profile = detectControllerProfile(device)
        val backendBase = if (profile.startsWith("playstation_")) "android_ps" else "android"
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            val manager: VibratorManager = device.vibratorManager
            val ids = manager.vibratorIds
            if (ids.isNotEmpty()) {
                val left = manager.getVibrator(ids[0])
                val right = if (ids.size > 1) manager.getVibrator(ids[1]) else null
                val extra = if (ids.size > 2) manager.getVibrator(ids[2]) else null
                val count = ids.size
                if (left.hasVibrator() ||
                    right?.hasVibrator() == true ||
                    extra?.hasVibrator() == true
                ) {
                    return ResolvedMotors(
                        left,
                        right,
                        extra,
                        null,
                        backendBase,
                        count,
                        profile,
                    )
                }
            }
        }
        @Suppress("DEPRECATION")
        val legacy = device.vibrator
        if (legacy.hasVibrator()) {
            return ResolvedMotors(
                legacy,
                null,
                null,
                null,
                backendBase,
                1,
                profile,
            )
        }
        return null
    }

    private fun playOnMotors(
        vibrator: Vibrator?,
        intensity: Double,
        durationMs: Int,
        pattern: String?,
        motors: ResolvedMotors,
    ) {
        if (vibrator == null || !vibrator.hasVibrator()) return
        if (intensity <= 0.001) {
            vibrator.cancel()
            return
        }
        val amplitude = toAmplitude(intensity, motors)
        val timings = buildPatternTimings(pattern, durationMs, motors)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            if (timings.size == 2) {
                vibrator.vibrate(
                    VibrationEffect.createOneShot(timings[1], amplitude),
                )
            } else {
                val amplitudes = IntArray(timings.size) { i ->
                    if (i % 2 == 0) 0 else amplitude
                }
                vibrator.vibrate(VibrationEffect.createWaveform(timings, amplitudes, -1))
            }
        } else {
            @Suppress("DEPRECATION")
            vibrator.vibrate(timings[1].coerceAtLeast(if (motors.isPlayStation) 90 else 80))
        }
    }

    private fun toAmplitude(intensity: Double, motors: ResolvedMotors): Int {
        return (intensity * 255).toInt().coerceIn(1, 255)
    }

    private fun buildPatternTimings(
        pattern: String?,
        durationMs: Int,
        motors: ResolvedMotors,
    ): LongArray {
        val minPulse = if (motors.isPlayStation) 100L else 80L
        return when (pattern) {
            "tripleHeavy" -> longArrayOf(0, 120, 70, 120, 70, 120)
            "doubleLight" -> longArrayOf(0, 70, 50, 70)
            "lightPulse" -> longArrayOf(0, 60)
            "heavyPulse" -> longArrayOf(0, 180)
            "mediumPulse" -> longArrayOf(0, 120)
            "continuousStrong" -> longArrayOf(0, durationMs.toLong().coerceAtLeast(200))
            "periodicMedium" -> longArrayOf(0, 150)
            else -> longArrayOf(0, durationMs.toLong().coerceAtLeast(minPulse))
        }
    }

    private fun normalizeName(name: String?): String {
        if (name.isNullOrBlank()) return ""
        return name
            .replace(Regex("(?i)\\s*consumer control\\s*"), "")
            .replace(Regex("(?i)\\s*gamepad\\s*"), "")
            .trim()
    }

    private fun isGamepadCandidate(device: InputDevice): Boolean {
        if (device.isVirtual) return false
        val name = (device.name ?: "").lowercase()
        if (name == "virtual") return false
        val sources = device.sources
        if (sources and InputDevice.SOURCE_CLASS_JOYSTICK != 0) return true
        if (sources and InputDevice.SOURCE_GAMEPAD != 0) return true
        if (sources and InputDevice.SOURCE_JOYSTICK != 0) return true
        return false
    }
}
