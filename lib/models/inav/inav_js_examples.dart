// GENERATED FILE - DO NOT EDIT.
// Source: js/transpiler/examples/index.js (官方镜像，只读)
// Regenerate: python tool/gen_inav_js_examples.py
// ignore_for_file: prefer_single_quotes

/// 官方 JS 编程示例（22 个）。
///
/// 官方把它们放在 `js/transpiler/examples/index.js` 的 ESM 常量里，
/// 这里由生成器提取，保证与官方同步；不要手改，改生成器重跑。
class InavJsExample {
  final String id;
  final String name;
  final String description;
  final String category;
  final String code;

  const InavJsExample({
    required this.id,
    required this.name,
    required this.description,
    required this.category,
    required this.code,
  });
}

const inavJsExamples = <InavJsExample>[
  InavJsExample(
    id: r'''arm-init''',
    name: r'''Arm Initialization''',
    description: r'''Initialize variables once when arming (executes once)''',
    category: r'''Basic''',
    code: r'''// Initialize variables on arm (executes only once)

inav.events.edge(() => inav.flight.armTimer > 1000, { duration: 0 }, () => {
  inav.gvar[0] = inav.flight.yaw;    // Save initial heading
  inav.gvar[1] = 0;                  // Reset counter
});''',
  ),
  InavJsExample(
    id: r'''vtx-distance''',
    name: r'''VTX Power by Distance''',
    description: r'''Increase VTX power automatically when far from home''',
    category: r'''VTX''',
    code: r'''// Auto VTX power based on distance

if (inav.flight.homeDistance > 100) {
  inav.override.vtx.power = 3; // High power
}

if (inav.flight.homeDistance > 500) {
  inav.override.vtx.power = 4; // Max power
}''',
  ),
  InavJsExample(
    id: r'''battery-protection''',
    name: r'''Battery Protection''',
    description: r'''Reduce throttle when battery voltage is low''',
    category: r'''Safety''',
    code: r'''// Battery protection - reduce throttle on low voltage

if (inav.flight.cellVoltage < 350) {
  inav.override.throttleScale = 50; // 50% throttle limit
}

if (inav.flight.cellVoltage < 330) {
  inav.override.throttleScale = 25; // 25% throttle limit - RTH!
}''',
  ),
  InavJsExample(
    id: r'''rssi-vtx''',
    name: r'''RSSI-based VTX Power''',
    description: r'''Boost VTX power when RSSI drops''',
    category: r'''VTX''',
    code: r'''// Boost VTX power when signal weakens

if (inav.flight.rssi < 50) {
  inav.override.vtx.power = 3;
}

if (inav.flight.rssi < 30) {
  inav.override.vtx.power = 4; // Max power
}''',
  ),
  InavJsExample(
    id: r'''altitude-stages''',
    name: r'''Altitude-based Stages''',
    description: r'''Different settings at different altitudes''',
    category: r'''Navigation''',
    code: r'''// Different VTX settings by altitude

if (inav.flight.altitude > 50) {
  inav.override.vtx.power = 3;
}

if (inav.flight.altitude > 100) {
  inav.override.vtx.power = 4;
}

if (inav.flight.altitude < 10) {
  inav.override.vtx.power = 1; // Low power near ground
}''',
  ),
  InavJsExample(
    id: r'''heading-tracking''',
    name: r'''Track Heading Changes''',
    description: r'''Initialize heading on arm, then monitor changes''',
    category: r'''Navigation''',
    code: r'''// Track heading changes

// Save initial heading once on arm
inav.events.edge(() => inav.flight.armTimer > 1000, { duration: 0 }, () => {
  inav.gvar[0] = inav.flight.yaw;
});

// If heading changed more than 90 degrees
if (Math.abs(inav.flight.yaw - inav.gvar[0]) > 90) {
  inav.gvar[1] = 1; // Set flag
}''',
  ),
  InavJsExample(
    id: r'''gps-check''',
    name: r'''GPS Fix Check''',
    description: r'''Monitor GPS fix status''',
    category: r'''Safety''',
    code: r'''// Check GPS fix before allowing certain operations

if (inav.flight.gpsSats < 6) {
  inav.gvar[0] = 0; // No GPS - flag it
}

if (inav.flight.gpsSats >= 6) {
  inav.gvar[0] = 1; // Good GPS
}''',
  ),
  InavJsExample(
    id: r'''multi-condition''',
    name: r'''Multiple Conditions''',
    description: r'''Combine multiple flight parameters''',
    category: r'''Advanced''',
    code: r'''// Multiple conditions example

// Only boost VTX if far AND high
if (inav.flight.homeDistance > 200 && inav.flight.altitude > 50) {
  inav.override.vtx.power = 4;
}

// Reduce throttle if battery low OR RSSI weak
if (inav.flight.cellVoltage < 350 || inav.flight.rssi < 40) {
  inav.override.throttleScale = 60;
}''',
  ),
  InavJsExample(
    id: r'''simple-counter''',
    name: r'''Simple Counter''',
    description: r'''Count events using global variables''',
    category: r'''Basic''',
    code: r'''// Simple event counter

// Initialize counter once on arm
inav.events.edge(() => inav.flight.armTimer > 1000, { duration: 0 }, () => {
  inav.gvar[0] = 0;
});

// This runs continuously - increments every time altitude > 100
if (inav.flight.altitude > 100) {
  inav.gvar[0] = inav.gvar[0] + 1;
}''',
  ),
  InavJsExample(
    id: r'''edge-detection''',
    name: r'''Edge Detection''',
    description: r'''Detect rising edge of a condition (executes once)''',
    category: r'''Advanced''',
    code: r'''// Detect when RSSI drops below threshold (once)

inav.events.edge(() => inav.flight.rssi < 30, { duration: 100 }, () => {
  inav.gvar[0] = 1; // Set warning flag
  inav.override.vtx.power = 4; // Boost power
});''',
  ),
  InavJsExample(
    id: r'''waypoint-arrival''',
    name: r'''Waypoint Arrival Detection''',
    description: r'''Detect when arriving at waypoint''',
    category: r'''Navigation''',
    code: r'''// Detect waypoint arrival

if (inav.waypoint.distance < 10) {
  inav.gvar[0] = 1; // Arrived at waypoint
}

if (inav.waypoint.distance > 20) {
  inav.gvar[0] = 0; // Not at waypoint
}''',
  ),
  InavJsExample(
    id: r'''rc-controlled''',
    name: r'''RC Switch Control''',
    description: r'''Use RC switch to control features''',
    category: r'''RC Control''',
    code: r'''// Use RC switch to control VTX power

if (inav.rc[5].high) {
  inav.override.vtx.power = 4; // Switch high = max power
}

if (inav.rc[5].mid) {
  inav.override.vtx.power = 2; // Switch mid = medium power
}

if (inav.rc[5].low) {
  inav.override.vtx.power = 1; // Switch low = min power
}''',
  ),
  InavJsExample(
    id: r'''override-rc''',
    name: r'''Override RC channel from speed''',
    description: r'''Override RC channel based on ground speed''',
    category: r'''RC Control''',
    code: r'''// Override RC channel based on ground speed

if (inav.flight.groundSpeed > 1000) {  // >10 m/s
  inav.rc[9] = 1700;
} else {
  inav.rc[9] = 1500;   // Center
}''',
  ),
  InavJsExample(
    id: r'''debounce-edge''',
    name: r'''Debounced Edge Detection''',
    description: r'''Detect condition change with debounce time''',
    category: r'''Advanced''',
    code: r'''// Detect RSSI drop with 500ms debounce

// Only triggers once when RSSI < 40, ignores bouncing
inav.events.edge(() => inav.flight.rssi < 40, { duration: 500 }, () => {
  inav.gvar[0] = inav.gvar[0] + 1; // Count RSSI drop events
});''',
  ),
  InavJsExample(
    id: r'''sticky-condition''',
    name: r'''Sticky/Latching Condition''',
    description: r'''Condition that latches ON and needs reset''',
    category: r'''Advanced''',
    code: r'''// Sticky condition - latches ON until reset

// Create a latch: ON when RSSI < 30, OFF when RSSI > 70
var rssiWarning = inav.events.sticky({
  on: () => inav.flight.rssi < 30,
  off: () => inav.flight.rssi > 70
});

// Use the latch to control actions
if (rssiWarning) {
  inav.override.vtx.power = 4; // Max power while latched
}''',
  ),
  InavJsExample(
    id: r'''sticky-variable''',
    name: r'''Sticky with Variable''',
    description: r'''Assign sticky state to a variable for reuse''',
    category: r'''Advanced''',
    code: r'''// Sticky condition stored in a variable

// Create a latch variable that can be referenced multiple times
var lowBatteryLatch = inav.events.sticky({
  on: () => inav.flight.cellVoltage < 330,
  off: () => inav.flight.cellVoltage > 350
});

// Use the latch variable to control multiple actions
if (lowBatteryLatch) {
  inav.override.throttleScale = 50;
  inav.gvar[0] = 1;  // Warning flag
}''',
  ),
  InavJsExample(
    id: r'''let-variables''',
    name: r'''Let/Const Variables''',
    description: r'''Use named variables for cleaner code''',
    category: r'''Advanced''',
    code: r'''// Named variables make code more readable

// Define thresholds as named constants
let lowVoltage = 330;
let criticalVoltage = 310;
let farDistance = 500;
let veryFarDistance = 1000;

// Use in conditions
if (inav.flight.cellVoltage < lowVoltage) {
  inav.override.throttleScale = 50;
}

if (inav.flight.cellVoltage < criticalVoltage) {
  inav.override.throttleScale = 25;
}

// Combine conditions with named variables
let isFarAway = inav.flight.homeDistance > farDistance;
let isVeryFarAway = inav.flight.homeDistance > veryFarDistance;

if (isVeryFarAway) {
  inav.override.vtx.power = 4;
} else if (isFarAway) {
  inav.override.vtx.power = 3;
}''',
  ),
  InavJsExample(
    id: r'''ternary-operator''',
    name: r'''Ternary Operator''',
    description: r'''Conditional value assignment''',
    category: r'''Advanced''',
    code: r'''// Use ternary operator for conditional values

// Choose throttle limit based on voltage
let throttleLimit = inav.flight.cellVoltage < 330 ? 25 : 50;

if (inav.flight.cellVoltage < 350) {
  inav.override.throttleScale = throttleLimit;
}

// Nested ternary for multiple conditions
let powerLevel = inav.flight.rssi < 30 ? 4 :
                 inav.flight.rssi < 50 ? 3 :
                 inav.flight.rssi < 70 ? 2 : 1;

inav.override.vtx.power = powerLevel;''',
  ),
  InavJsExample(
    id: r'''pid-output''',
    name: r'''PID Controller Output''',
    description: r'''Read PID controller output values''',
    category: r'''PID''',
    code: r'''// Read programming PID controller outputs

// PID controllers are configured in the Programming PID tab
// Here we read the output and use it for control

// Use PID 0 output to adjust throttle
if (inav.pid[0].output > 500) {
  inav.override.throttle = 1600;
}

// Store PID output in a gvar for OSD display
inav.gvar[0] = inav.pid[0].output;

// Combine multiple PID outputs
inav.gvar[1] = inav.pid[0].output + inav.pid[1].output;''',
  ),
  InavJsExample(
    id: r'''flight-modes''',
    name: r'''Flight Mode Detection''',
    description: r'''Check active flight modes and respond''',
    category: r'''Flight Modes''',
    code: r'''// Check active flight modes

// Check if position hold is active
if (inav.flight.mode.poshold === 1) {
  inav.gvar[0] = 1;  // Flag: in poshold
}

// Check if RTH is active
if (inav.flight.mode.rth === 1) {
  inav.override.vtx.power = 4;  // Max power during RTH
}

// Check altitude hold
if (inav.flight.mode.althold === 1) {
  inav.gvar[1] = inav.flight.altitude;  // Store altitude
}

// Check for failsafe
if (inav.flight.mode.failsafe === 1) {
  inav.gvar[7] = 1;  // Emergency flag
}''',
  ),
  InavJsExample(
    id: r'''pid-throttle-control''',
    name: r'''PID-based Throttle Control''',
    description: r'''Use PID output to control throttle''',
    category: r'''PID''',
    code: r'''// Use PID controller for custom throttle control

// PID 3 is configured to maintain altitude (set up in PID tab)
// Map the output to throttle range

// Clamp PID output to throttle range
let throttleBase = 1500;
let pidContribution = Math.min(300, Math.max(-300, inav.pid[3].output));
inav.override.throttle = throttleBase + pidContribution;''',
  ),
  InavJsExample(
    id: r'''mode-based-vtx''',
    name: r'''Mode-based VTX Control''',
    description: r'''Adjust VTX power based on flight mode''',
    category: r'''Flight Modes''',
    code: r'''// VTX power control based on flight mode

// Low power in manual/acro modes (close range)
if (inav.flight.mode.manual === 1) {
  inav.override.vtx.power = 1;
}

// Medium power in angle/horizon modes
if (inav.flight.mode.angle === 1 || inav.flight.mode.horizon === 1) {
  inav.override.vtx.power = 2;
}

// High power during autonomous modes (may be far away)
if (inav.flight.mode.rth === 1 || inav.flight.mode.poshold === 1) {
  inav.override.vtx.power = 4;
}

// Max power during waypoint mission
if (inav.flight.mode.waypointMission === 1) {
  inav.override.vtx.power = 4;
}''',
  ),
];
