package com.agc.groundcontrol

import android.app.Activity
import android.hardware.input.InputManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.view.InputDevice
import android.view.KeyEvent
import android.view.MotionEvent
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.atomic.AtomicBoolean

/**
 * Android 物理手柄：InputDevice 发现 + 多设备轴/按钮合成输入。
 * 轮询激活时拦截游戏手柄 Key/Motion，避免 Flutter 焦点系统被摇杆/十字键操控。
 */
class PhysicalJoystickPlugin(
    private val activity: Activity,
) : MethodChannel.MethodCallHandler, EventChannel.StreamHandler, InputManager.InputDeviceListener {

    companion object {
        private const val METHOD_CHANNEL = "com.agc.groundcontrol/physical_joystick"
        private const val EVENT_CHANNEL = "com.agc.groundcontrol/physical_joystick_events"
        private const val POLL_MS = 40L
        /** 多 USB 设备同时插入时，等系统枚举稳定后再刷新。 */
        private const val REFRESH_DEBOUNCE_MS = 400L

        private val ANDROID_BUTTONS: IntArray = intArrayOf(
            KeyEvent.KEYCODE_DPAD_UP,
            KeyEvent.KEYCODE_DPAD_DOWN,
            KeyEvent.KEYCODE_DPAD_LEFT,
            KeyEvent.KEYCODE_DPAD_RIGHT,
            KeyEvent.KEYCODE_DPAD_CENTER,
            KeyEvent.KEYCODE_BUTTON_A,
            KeyEvent.KEYCODE_BUTTON_B,
            KeyEvent.KEYCODE_BUTTON_X,
            KeyEvent.KEYCODE_BUTTON_Y,
            KeyEvent.KEYCODE_BUTTON_L1,
            KeyEvent.KEYCODE_BUTTON_R1,
            KeyEvent.KEYCODE_BUTTON_L2,
            KeyEvent.KEYCODE_BUTTON_R2,
            KeyEvent.KEYCODE_BUTTON_START,
            KeyEvent.KEYCODE_BUTTON_SELECT,
            KeyEvent.KEYCODE_BUTTON_MODE,
            KeyEvent.KEYCODE_BUTTON_THUMBL,
            KeyEvent.KEYCODE_BUTTON_THUMBR,
            KeyEvent.KEYCODE_BUTTON_C,
            KeyEvent.KEYCODE_BUTTON_Z,
        ) + IntArray(16) { KeyEvent.KEYCODE_BUTTON_1 + it }

        private val STANDARD_AXES: IntArray = intArrayOf(
            MotionEvent.AXIS_X,
            MotionEvent.AXIS_Y,
            MotionEvent.AXIS_Z,
            MotionEvent.AXIS_RZ,
            MotionEvent.AXIS_RX,
            MotionEvent.AXIS_RY,
            MotionEvent.AXIS_RTRIGGER,
            MotionEvent.AXIS_LTRIGGER,
            MotionEvent.AXIS_BRAKE,
            MotionEvent.AXIS_GAS,
            MotionEvent.AXIS_HAT_X,
            MotionEvent.AXIS_HAT_Y,
            MotionEvent.AXIS_THROTTLE,
            MotionEvent.AXIS_RUDDER,
            MotionEvent.AXIS_WHEEL,
        )
    }

    private val handler = Handler(Looper.getMainLooper())
    private var methodChannel: MethodChannel? = null
    private var eventChannel: EventChannel? = null
    private var eventSink: EventChannel.EventSink? = null
    private val polling = AtomicBoolean(false)

    private class DeviceRuntime(
        val id: String,
        var androidId: Int,
        var name: String,
        var axisCodes: IntArray,
        var buttonCodes: IntArray,
        var axes: DoubleArray,
        var buttons: IntArray,
        var vendorId: Int = 0,
        var controllerProfile: String = "generic",
    )

    private val devices = ConcurrentHashMap<String, DeviceRuntime>()
    private var inputManager: InputManager? = null
    private var pollTick = 0

    private val pollRunnable = object : Runnable {
        override fun run() {
            if (!polling.get()) return
            pollTick++
            reconcileAndroidIds()
            if (pollTick % 50 == 0) {
                refreshDevices()
            }
            emitState()
            handler.postDelayed(this, POLL_MS)
        }
    }

    private val debouncedRefreshRunnable = Runnable {
        refreshDevices()
        emitState()
    }

    fun register(messenger: io.flutter.plugin.common.BinaryMessenger) {
        methodChannel = MethodChannel(messenger, METHOD_CHANNEL).also {
            it.setMethodCallHandler(this)
        }
        eventChannel = EventChannel(messenger, EVENT_CHANNEL).also {
            it.setStreamHandler(this)
        }
        inputManager = activity.getSystemService(Activity.INPUT_SERVICE) as InputManager
        inputManager?.registerInputDeviceListener(this, handler)
        handler.post { refreshDevices() }
    }

    /** Activity 回到前台时刷新（蓝牙手柄常在配对/连接后需要重新枚举）。 */
    fun onActivityResumed() {
        scheduleRefreshDevices()
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "isSupported" -> result.success(true)
            "discoverDevices" -> {
                refreshDevices()
                result.success(devices.values.map { it.toMapMeta() })
            }
            "startPolling" -> {
                refreshDevices()
                polling.set(true)
                handler.removeCallbacks(pollRunnable)
                handler.post(pollRunnable)
                result.success(null)
            }
            "stopPolling" -> {
                polling.set(false)
                handler.removeCallbacks(pollRunnable)
                result.success(null)
            }
            else -> result.notImplemented()
        }
    }

    override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
        eventSink = events
    }

    override fun onCancel(arguments: Any?) {
        eventSink = null
    }

    override fun onInputDeviceAdded(deviceId: Int) {
        scheduleRefreshDevices()
    }

    override fun onInputDeviceRemoved(deviceId: Int) {
        devices.entries.removeIf { it.value.androidId == deviceId }
        emitState()
    }

    override fun onInputDeviceChanged(deviceId: Int) {
        scheduleRefreshDevices()
    }

    private fun scheduleRefreshDevices() {
        handler.removeCallbacks(debouncedRefreshRunnable)
        handler.postDelayed(debouncedRefreshRunnable, REFRESH_DEBOUNCE_MS)
    }

    /** 拦截游戏手柄按键，避免 Flutter 焦点/下拉框被操控。返回 true 表示已消费。 */
    fun handleKeyEvent(event: KeyEvent): Boolean {
        if (!polling.get()) return false
        if (!isGamepadLikeEvent(event)) return false

        ensureDeviceRegistered(event.deviceId)

        val dev = findRuntimeByAndroidId(event.deviceId) ?: return true
        val idx = dev.buttonCodes.indexOf(event.keyCode)
        if (idx >= 0) {
            dev.buttons[idx] = when (event.action) {
                KeyEvent.ACTION_DOWN -> 1
                KeyEvent.ACTION_UP -> 0
                else -> dev.buttons[idx]
            }
        }
        return true
    }

    /** 拦截摇杆/扳机 Motion，更新轴值并阻止传递给 Flutter 滚动/手势。 */
    fun handleGenericMotionEvent(event: MotionEvent): Boolean {
        if (!polling.get()) return false
        if (!isGamepadLikeMotion(event)) return false

        ensureDeviceRegistered(event.deviceId)

        val dev = findRuntimeByAndroidId(event.deviceId) ?: return true
        updateAxesFromMotionEvent(dev, event)
        return true
    }

    private fun findRuntimeByAndroidId(androidId: Int): DeviceRuntime? {
        devices.values.firstOrNull { it.androidId == androidId }?.let { return it }
        val inputDevice = InputDevice.getDevice(androidId)
        if (inputDevice != null) {
            devices[buildStableId(inputDevice)]?.let { return it }
        }
        reconcileAndroidIds()
        devices.values.firstOrNull { it.androidId == androidId }?.let { return it }
        if (inputDevice != null) {
            return devices[buildStableId(inputDevice)]
        }
        return null
    }

    /**
     * Android 热插拔后 [InputDevice.getId] 会变，但 descriptor 不变。
     * 若不 reconcile，MotionEvent 会写到错误/过期的 runtime，多设备时表现为输出抽风。
     */
    private fun reconcileAndroidIds() {
        val stableToAndroid = HashMap<String, Int>()
        val stableToAxisCount = HashMap<String, Int>()
        for (id in InputDevice.getDeviceIds()) {
            val inputDevice = InputDevice.getDevice(id) ?: continue
            if (!shouldDiscoverInputDevice(inputDevice)) continue
            val stableId = buildStableId(inputDevice)
            val axisCount = collectAxisCodes(inputDevice).size
            val prev = stableToAxisCount[stableId] ?: -1
            if (axisCount >= prev) {
                stableToAndroid[stableId] = id
                stableToAxisCount[stableId] = axisCount
            }
        }
        for (entry in devices.entries) {
            val runtime = entry.value
            val mappedId = stableToAndroid[entry.key]
            if (mappedId != null) {
                if (runtime.androidId != mappedId) {
                    runtime.androidId = mappedId
                }
                val inputDevice = InputDevice.getDevice(mappedId)
                if (inputDevice != null) {
                    syncRuntimeLayout(
                        runtime,
                        inputDevice,
                        mergeAxisCodes(findGroupMembers(entry.key)),
                        mergeButtonCodes(findGroupMembers(entry.key)),
                    )
                }
            }
        }
    }

    private fun isGamepadLikeEvent(event: KeyEvent): Boolean {
        val source = event.source
        if (source and InputDevice.SOURCE_GAMEPAD != 0) return true
        if (source and InputDevice.SOURCE_JOYSTICK != 0) return true
        if (source and InputDevice.SOURCE_DPAD != 0) return true
        return isKnownGamepadDevice(event.deviceId)
    }

    private fun isGamepadLikeMotion(event: MotionEvent): Boolean {
        val source = event.source
        if (source and InputDevice.SOURCE_JOYSTICK != 0) return true
        if (source and InputDevice.SOURCE_GAMEPAD != 0) return true
        return isKnownGamepadDevice(event.deviceId)
    }

    private fun isKnownGamepadDevice(deviceId: Int): Boolean {
        if (devices.values.any { it.androidId == deviceId }) return true
        val inputDevice = InputDevice.getDevice(deviceId) ?: return false
        return isGamepadLikeInputDevice(inputDevice)
    }

    private fun isGamepadLikeInputDevice(inputDevice: InputDevice): Boolean {
        if (isBuiltInOrVirtualDevice(inputDevice)) return false
        if (isExcludedInputDevice(inputDevice)) return false
        val sources = inputDevice.sources
        if (sources and InputDevice.SOURCE_CLASS_JOYSTICK != 0) return true
        if (sources and InputDevice.SOURCE_GAMEPAD != 0) return true
        if (sources and InputDevice.SOURCE_JOYSTICK != 0) return true
        if (sources and InputDevice.SOURCE_DPAD != 0 &&
            (hasJoystickAxes(inputDevice) || hasGamepadButtons(inputDevice))
        ) {
            return true
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q &&
            inputDevice.isExternal &&
            hasGamepadButtons(inputDevice)
        ) {
            return true
        }
        if (isLikelyGamepadProductName(inputDevice.name) &&
            (hasJoystickAxes(inputDevice) || hasGamepadButtons(inputDevice))
        ) {
            return true
        }
        return false
    }

    /** 排除 Android 内置 Virtual 键盘/DPAD 等非物理手柄节点。 */
    private fun isBuiltInOrVirtualDevice(inputDevice: InputDevice): Boolean {
        if (inputDevice.isVirtual) return true
        val name = (inputDevice.name ?: "").lowercase()
        if (name == "virtual") return true
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q && !inputDevice.isExternal) {
            val sources = inputDevice.sources
            val hasJoystickClass =
                sources and InputDevice.SOURCE_CLASS_JOYSTICK != 0 ||
                    sources and InputDevice.SOURCE_GAMEPAD != 0 ||
                    sources and InputDevice.SOURCE_JOYSTICK != 0
            if (!hasJoystickClass) return true
        }
        return false
    }

    private fun isLikelyGamepadProductName(name: String?): Boolean {
        if (name.isNullOrBlank()) return false
        val n = name.lowercase()
        return n.contains("gamepad") ||
            n.contains("controller") ||
            n.contains("joystick") ||
            n.contains("xbox") ||
            n.contains("dualshock") ||
            n.contains("dualsense") ||
            n.contains("playstation") ||
            n.contains("wireless controller") ||
            n.contains("pro controller") ||
            n.contains("thunderobot") ||
            n.contains("g50") ||
            n.contains("8bitdo") ||
            n.contains("flydigi") ||
            n.contains("gamesir") ||
            n.contains("betop") ||
            n.contains("beita") ||
            n.contains("flysky") ||
            n.contains("radiomaster") ||
            n.contains("betafpv") ||
            n.contains("taranis") ||
            n.contains("hori") ||
            n.contains("logitech") ||
            n.contains("razer") ||
            n.contains("nintendo") ||
            n.contains("switch")
    }

    private fun hasGamepadButtons(inputDevice: InputDevice): Boolean {
        val probe = intArrayOf(
            KeyEvent.KEYCODE_BUTTON_A,
            KeyEvent.KEYCODE_BUTTON_B,
            KeyEvent.KEYCODE_DPAD_CENTER,
            KeyEvent.KEYCODE_BUTTON_1,
        )
        val has = inputDevice.hasKeys(*probe)
        return has.any { it }
    }

    private fun normalizeDeviceName(name: String?): String {
        if (name.isNullOrBlank()) return ""
        return name
            .replace(Regex("(?i)\\s*consumer control\\s*"), "")
            .replace(Regex("(?i)\\s*gamepad\\s*"), "")
            .trim()
    }

    private fun isExternalInputDevice(inputDevice: InputDevice): Boolean {
        return !inputDevice.isVirtual
    }

    /**
     * 蓝牙手柄常被拆成多个 HID（Consumer Control + Gamepad）。
     * 用产品名归并，避免只枚举到无轴的兄弟接口。
     */
    private fun buildStableId(inputDevice: InputDevice): String {
        if (isExternalInputDevice(inputDevice)) {
            val group = canonicalGroupKey(inputDevice)
            if (group != null) return group
        }
        val descriptor = inputDevice.descriptor ?: "dev${inputDevice.id}"
        return "android:$descriptor"
    }

    private fun canonicalGroupKey(inputDevice: InputDevice): String? {
        val name = normalizeDeviceName(inputDevice.name)
        if (name.length < 2) return null
        if (!isGamepadLikeInputDevice(inputDevice) &&
            !isGamepadSiblingCandidate(inputDevice, name)
        ) {
            return null
        }
        val slug = name.lowercase().replace(Regex("[^a-z0-9]+"), "_").trim('_')
        if (slug.isEmpty()) return null
        return "android:grp:$slug"
    }

    private fun isGamepadSiblingCandidate(inputDevice: InputDevice, normalizedName: String): Boolean {
        if (!isExternalInputDevice(inputDevice)) return false
        if (normalizedName.isEmpty()) return false
        if (isExcludedInputDevice(inputDevice)) return false
        for (id in InputDevice.getDeviceIds()) {
            val other = InputDevice.getDevice(id) ?: continue
            if (other.id == inputDevice.id) continue
            if (normalizeDeviceName(other.name) != normalizedName) continue
            if (isGamepadLikeInputDevice(other)) return true
        }
        return isLikelyGamepadProductName(inputDevice.name) &&
            (hasGamepadButtons(inputDevice) || hasJoystickAxes(inputDevice))
    }

    private fun isExcludedInputDevice(inputDevice: InputDevice): Boolean {
        val name = (inputDevice.name ?: "").lowercase()
        if (name.contains("touch") ||
            name.contains("stylus") ||
            name.contains("pen") ||
            name.contains("capacitive") ||
            name.contains("digitizer")
        ) {
            return true
        }
        val sources = inputDevice.sources
        if (sources and InputDevice.SOURCE_TOUCHSCREEN != 0) return true
        if (name.contains("consumer control") &&
            sources and InputDevice.SOURCE_GAMEPAD == 0 &&
            sources and InputDevice.SOURCE_JOYSTICK == 0 &&
            sources and InputDevice.SOURCE_CLASS_JOYSTICK == 0
        ) {
            // 蓝牙手柄常先枚举 Consumer Control 节点；已知品牌仍参与发现以便与 Gamepad 节点归并
            if (isLikelyGamepadProductName(inputDevice.name)) return false
            return true
        }
        return false
    }

    private fun hasJoystickAxes(inputDevice: InputDevice): Boolean {
        return collectAxisCodes(inputDevice).isNotEmpty()
    }

    private fun shouldDiscoverInputDevice(inputDevice: InputDevice): Boolean {
        if (isBuiltInOrVirtualDevice(inputDevice)) return false
        if (isGamepadLikeInputDevice(inputDevice)) return true
        val name = normalizeDeviceName(inputDevice.name)
        if (isLikelyGamepadProductName(inputDevice.name) && isExternalInputDevice(inputDevice)) {
            return true
        }
        return isGamepadSiblingCandidate(inputDevice, name)
    }

    private fun ensureDeviceRegistered(deviceId: Int) {
        if (devices.values.any { it.androidId == deviceId }) return
        val inputDevice = InputDevice.getDevice(deviceId) ?: return
        if (!shouldDiscoverInputDevice(inputDevice)) return
        val key = buildStableId(inputDevice)
        val members = findGroupMembers(key)
        registerInputDeviceGroup(key, members)
        scheduleRefreshDevices()
    }

    private fun findGroupMembers(stableId: String): List<InputDevice> {
        val members = mutableListOf<InputDevice>()
        for (id in InputDevice.getDeviceIds()) {
            val dev = InputDevice.getDevice(id) ?: continue
            if (!shouldDiscoverInputDevice(dev)) continue
            if (buildStableId(dev) == stableId) members.add(dev)
        }
        return members
    }

    private fun refreshDevices() {
        val groups = LinkedHashMap<String, MutableList<InputDevice>>()
        for (id in InputDevice.getDeviceIds()) {
            val inputDevice = InputDevice.getDevice(id) ?: continue
            if (!shouldDiscoverInputDevice(inputDevice)) continue
            val key = buildStableId(inputDevice)
            groups.getOrPut(key) { mutableListOf() }.add(inputDevice)
        }
        val seen = HashSet<String>()
        for ((stableId, members) in groups) {
            registerInputDeviceGroup(stableId, members)?.let { seen.add(it.id) }
        }
        devices.entries.removeIf { !seen.contains(it.key) }
    }

    private fun registerInputDevice(inputDevice: InputDevice): DeviceRuntime? {
        val stableId = buildStableId(inputDevice)
        return registerInputDeviceGroup(stableId, findGroupMembers(stableId))
    }

    private fun registerInputDeviceGroup(
        stableId: String,
        members: List<InputDevice>,
    ): DeviceRuntime? {
        if (members.isEmpty()) return null

        val primary = members.maxByOrNull { collectAxisCodes(it).size } ?: members.first()
        val axisCodes = mergeAxisCodes(members)
        val buttonCodes = mergeButtonCodes(members)
        if (axisCodes.isEmpty() && buttonCodes.isEmpty()) return null

        val displayName = normalizeDeviceName(primary.name)
            .ifEmpty { primary.name ?: "Joystick" }
        val androidId = primary.id

        val existing = devices[stableId]
        val profile = detectControllerProfile(primary)
        val vendorId = primary.vendorId

        if (existing != null) {
            existing.androidId = androidId
            existing.name = displayName
            existing.vendorId = vendorId
            existing.controllerProfile = profile
            syncRuntimeLayout(existing, primary, axisCodes, buttonCodes)
            return existing
        }

        val runtime = DeviceRuntime(
            id = stableId,
            androidId = androidId,
            name = displayName,
            axisCodes = axisCodes,
            buttonCodes = buttonCodes,
            axes = DoubleArray(axisCodes.size),
            buttons = IntArray(buttonCodes.size),
            vendorId = vendorId,
            controllerProfile = profile,
        )
        devices[stableId] = runtime
        return runtime
    }

    private fun detectControllerProfile(inputDevice: InputDevice): String {
        val vendorId = inputDevice.vendorId
        val name = normalizeDeviceName(inputDevice.name).lowercase()
        if (vendorId == 0x054C) {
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

    private fun mergeAxisCodes(members: List<InputDevice>): IntArray {
        val codes = LinkedHashSet<Int>()
        for (member in members) {
            for (code in collectAxisCodes(member)) {
                codes.add(code)
            }
        }
        if (codes.isEmpty() && members.any { member ->
                isLikelyGamepadProductName(member.name) ||
                    (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q &&
                        (member.isExternal ||
                            member.sources and InputDevice.SOURCE_CLASS_JOYSTICK != 0 ||
                            member.sources and InputDevice.SOURCE_GAMEPAD != 0))
            }
        ) {
            codes.add(MotionEvent.AXIS_X)
            codes.add(MotionEvent.AXIS_Y)
            codes.add(MotionEvent.AXIS_Z)
            codes.add(MotionEvent.AXIS_RZ)
        }
        return codes.take(32).toIntArray()
    }

    private fun mergeButtonCodes(members: List<InputDevice>): IntArray {
        val codes = LinkedHashSet<Int>()
        for (member in members) {
            val hasArr = member.hasKeys(*ANDROID_BUTTONS)
            ANDROID_BUTTONS.forEachIndexed { i, code ->
                if (i < hasArr.size && hasArr[i]) codes.add(code)
            }
        }
        if (codes.isEmpty() && members.any { isLikelyGamepadProductName(it.name) }) {
            codes.add(KeyEvent.KEYCODE_BUTTON_A)
            codes.add(KeyEvent.KEYCODE_BUTTON_B)
            codes.add(KeyEvent.KEYCODE_DPAD_CENTER)
        }
        return codes.toIntArray()
    }

    private fun syncRuntimeLayout(
        runtime: DeviceRuntime,
        inputDevice: InputDevice,
        axisCodes: IntArray = collectAxisCodes(inputDevice),
        buttonCodes: IntArray = runtime.buttonCodes,
    ) {
        if (!axisCodes.contentEquals(runtime.axisCodes)) {
            val newAxes = DoubleArray(axisCodes.size)
            for (i in axisCodes.indices) {
                val oldIdx = runtime.axisCodes.indexOf(axisCodes[i])
                if (oldIdx >= 0 && oldIdx < runtime.axes.size) {
                    newAxes[i] = runtime.axes[oldIdx]
                }
            }
            runtime.axisCodes = axisCodes
            runtime.axes = newAxes
        }
        val hasArr = inputDevice.hasKeys(*ANDROID_BUTTONS)
        val newButtonCodes = ANDROID_BUTTONS.filterIndexed { i, _ ->
            i < hasArr.size && hasArr[i]
        }.toIntArray()
        if (!newButtonCodes.contentEquals(runtime.buttonCodes)) {
            val newButtons = IntArray(newButtonCodes.size)
            for (i in newButtonCodes.indices) {
                val oldIdx = runtime.buttonCodes.indexOf(newButtonCodes[i])
                if (oldIdx >= 0 && oldIdx < runtime.buttons.size) {
                    newButtons[i] = runtime.buttons[oldIdx]
                }
            }
            runtime.buttonCodes = newButtonCodes
            runtime.buttons = newButtons
        }
    }

    private fun collectAxisCodes(inputDevice: InputDevice): IntArray {
        val codes = LinkedHashSet<Int>()
        for (axis in STANDARD_AXES) {
            if (inputDevice.getMotionRange(axis) != null) {
                codes.add(axis)
            }
        }
        inputDevice.motionRanges?.forEach { range ->
            val src = range.source
            if (src and InputDevice.SOURCE_GAMEPAD != 0 ||
                src and InputDevice.SOURCE_JOYSTICK != 0 ||
                src and InputDevice.SOURCE_DPAD != 0 ||
                isLikelyGamepadProductName(inputDevice.name)
            ) {
                codes.add(range.axis)
            }
        }
        return codes.take(32).toIntArray()
    }

    private fun updateAxesFromMotionEvent(dev: DeviceRuntime, event: MotionEvent) {
        if (event.deviceId != dev.androidId) {
            val eventDev = InputDevice.getDevice(event.deviceId) ?: return
            if (buildStableId(eventDev) != dev.id) return
            dev.androidId = event.deviceId
        }
        for (i in dev.axisCodes.indices) {
            val code = dev.axisCodes[i]
            dev.axes[i] = event.getAxisValue(code).toDouble()
        }
    }

    private fun emitState() {
        val sink = eventSink ?: return
        val devObj = HashMap<String, Any>()
        for (dev in devices.values) {
            if (InputDevice.getDevice(dev.androidId) == null) continue
            devObj[dev.id] = mapOf(
                "axes" to dev.axes.toList(),
                "buttons" to dev.buttons.toList(),
            )
        }
        handler.post { sink.success(mapOf("devices" to devObj)) }
    }

    private fun DeviceRuntime.toMapMeta(): Map<String, Any?> = mapOf(
        "id" to id,
        "name" to name,
        "axisCount" to axisCodes.size,
        "buttonCount" to buttonCodes.size,
        "isGamepad" to run {
            val inputDevice = InputDevice.getDevice(androidId)
            if (inputDevice == null) buttonCodes.size >= 4
            else {
                val src = inputDevice.sources
                (src and InputDevice.SOURCE_GAMEPAD != 0) ||
                    (src and InputDevice.SOURCE_JOYSTICK != 0)
            }
        },
        "enabled" to true,
        "vendorId" to vendorId,
        "controllerProfile" to controllerProfile,
    )
}
