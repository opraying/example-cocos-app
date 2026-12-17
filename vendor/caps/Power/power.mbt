///|
/// Portable power, thermal, wake-lock, network reachability, and system lifecycle
/// capability (`supported_targets = "native+js"`, 0 C stubs).
///
/// Maps onto `IOPMAssertion` / `NSProcessInfo.thermalState` / `NWPathMonitor` /
/// `NSWorkspace` on Apple, `PowerManager` / `ConnectivityManager` on Android,
/// `GetSystemPowerStatus` / `SetThreadExecutionState` / `GetLastInputInfo` on
/// Windows, `UPower` / `org.freedesktop.ScreenSaver` on Linux, and
/// `navigator.getBattery` / `navigator.wakeLock` / `navigator.onLine` on Web.

///|
/// Snapshot of device battery and power-saving state.
#derive(Eq, Debug)
pub(all) struct BatteryState {
  level : Double
  charging : Bool
  low_power_mode : Bool
}

///|
/// Creates a `BatteryState` with sensible defaults (full, charging, normal power).
pub fn BatteryState::new(
  level~ : Double = 1.0,
  charging~ : Bool = true,
  low_power_mode~ : Bool = false,
) -> BatteryState {
  { level, charging, low_power_mode, }
}

///|
/// Device thermal pressure level.
#derive(Eq, Debug)
pub(all) enum ThermalState {
  Nominal
  Fair
  Serious
  Critical
}

///|
/// Kind of wake lock to keep the device or display awake.
#derive(Eq, Debug)
pub(all) enum WakeLockKind {
  Display
  System
}

///|
/// Underlying network transport classification.
#derive(Eq, Debug)
pub(all) enum NetworkKind {
  Offline
  Wifi
  Cellular
  Ethernet
  Other
}

///|
/// Current network reachability and cost/constraint metadata.
#derive(Eq, Debug)
pub(all) struct NetworkStatus {
  online : Bool
  kind : NetworkKind
  metered : Bool
  constrained : Bool
}

///|
/// Creates a `NetworkStatus` with sensible defaults (online Wi-Fi, unmetered).
pub fn NetworkStatus::new(
  online~ : Bool = true,
  kind~ : NetworkKind = Wifi,
  metered~ : Bool = false,
  constrained~ : Bool = false,
) -> NetworkStatus {
  { online, kind, metered, constrained, }
}

///|
/// System power and lock-screen lifecycle transitions.
#derive(Eq, Debug)
pub(all) enum PowerLifecycleEvent {
  Suspend
  Resume
  ScreenLocked
  ScreenUnlocked
}

///|
/// Platform driver contract for power, thermal, wake lock, network, and idle state.
pub(open) trait PowerDriver {
  fn battery(Self) -> BatteryState
  fn thermal_state(Self) -> ThermalState
  fn set_keep_awake(Self, WakeLockKind, Bool) -> Bool
  fn is_keep_awake(Self, WakeLockKind) -> Bool
  fn network_status(Self) -> NetworkStatus
  fn on_network_change(Self, (NetworkStatus) -> Unit) -> Unit
  fn on_lifecycle(Self, (PowerLifecycleEvent) -> Unit) -> Unit
  fn idle_seconds(Self) -> Double
}

///|
/// Deterministic in-memory `PowerDriver` for tests and headless environments.
pub struct MemoryPowerDriver {
  priv mut battery : BatteryState
  priv mut thermal : ThermalState
  priv mut display_awake : Bool
  priv mut system_awake : Bool
  priv mut network : NetworkStatus
  priv mut idle_sec : Double
  priv network_listeners : Array[(NetworkStatus) -> Unit]
  priv lifecycle_listeners : Array[(PowerLifecycleEvent) -> Unit]
}

///|
/// Constructs a `MemoryPowerDriver` with optional initial battery, thermal,
/// network, and idle state.
pub fn MemoryPowerDriver::new(
  battery~ : BatteryState = BatteryState::new(),
  thermal~ : ThermalState = Nominal,
  network~ : NetworkStatus = NetworkStatus::new(),
  idle_seconds~ : Double = 0.0,
) -> MemoryPowerDriver {
  {
    battery,
    thermal,
    display_awake: false,
    system_awake: false,
    network,
    idle_sec: if idle_seconds < 0.0 {
      0.0
    } else {
      idle_seconds
    },
    network_listeners: [],
    lifecycle_listeners: [],
  }
}

///|
/// Updates the simulated battery state.
pub fn MemoryPowerDriver::set_battery(
  self : MemoryPowerDriver,
  state : BatteryState,
) -> Unit {
  self.battery = state
}

///|
/// Updates the simulated thermal pressure state.
pub fn MemoryPowerDriver::set_thermal_state(
  self : MemoryPowerDriver,
  state : ThermalState,
) -> Unit {
  self.thermal = state
}

///|
/// Updates the simulated network status and notifies all `on_network_change` listeners.
pub fn MemoryPowerDriver::set_network_status(
  self : MemoryPowerDriver,
  status : NetworkStatus,
) -> Unit {
  self.network = status
  for cb in self.network_listeners {
    cb(status)
  }
}

///|
/// Dispatches a simulated power lifecycle event to all `on_lifecycle` listeners.
pub fn MemoryPowerDriver::emit_lifecycle(
  self : MemoryPowerDriver,
  event : PowerLifecycleEvent,
) -> Unit {
  for cb in self.lifecycle_listeners {
    cb(event)
  }
}

///|
/// Updates the simulated user idle duration in seconds (clamped to `>= 0.0`).
pub fn MemoryPowerDriver::set_idle_seconds(
  self : MemoryPowerDriver,
  seconds : Double,
) -> Unit {
  self.idle_sec = if seconds < 0.0 { 0.0 } else { seconds }
}

///|
pub impl PowerDriver for MemoryPowerDriver with fn battery(self) {
  self.battery
}

///|
pub impl PowerDriver for MemoryPowerDriver with fn thermal_state(self) {
  self.thermal
}

///|
pub impl PowerDriver for MemoryPowerDriver with fn set_keep_awake(
  self,
  kind,
  enabled,
) {
  match kind {
    Display => self.display_awake = enabled
    System => self.system_awake = enabled
  }
  true
}

///|
pub impl PowerDriver for MemoryPowerDriver with fn is_keep_awake(self, kind) {
  match kind {
    Display => self.display_awake
    System => self.system_awake
  }
}

///|
pub impl PowerDriver for MemoryPowerDriver with fn network_status(self) {
  self.network
}

///|
pub impl PowerDriver for MemoryPowerDriver with fn on_network_change(self, cb) {
  self.network_listeners.push(cb)
}

///|
pub impl PowerDriver for MemoryPowerDriver with fn on_lifecycle(self, cb) {
  self.lifecycle_listeners.push(cb)
}

///|
pub impl PowerDriver for MemoryPowerDriver with fn idle_seconds(self) {
  self.idle_sec
}

///|
/// High-level portable host facade over any `PowerDriver`.
pub struct PowerHost(&PowerDriver)

///|
/// Wraps a concrete `PowerDriver` implementation in a `PowerHost`.
pub fn[D : PowerDriver] PowerHost::new(driver : D) -> PowerHost {
  PowerHost(driver)
}

///|
/// Wraps a trait object `&PowerDriver` in a `PowerHost`.
pub fn PowerHost::new_dyn(driver : &PowerDriver) -> PowerHost {
  PowerHost(driver)
}

///|
/// Returns the current battery snapshot.
pub fn PowerHost::battery(self : PowerHost) -> BatteryState {
  self.0.battery()
}

///|
/// Returns the current thermal pressure state.
pub fn PowerHost::thermal_state(self : PowerHost) -> ThermalState {
  self.0.thermal_state()
}

///|
/// Enables or disables a wake lock of the requested kind.
pub fn PowerHost::set_keep_awake(
  self : PowerHost,
  kind : WakeLockKind,
  enabled : Bool,
) -> Bool {
  self.0.set_keep_awake(kind, enabled)
}

///|
/// Queries whether a wake lock of the requested kind is active.
pub fn PowerHost::is_keep_awake(self : PowerHost, kind : WakeLockKind) -> Bool {
  self.0.is_keep_awake(kind)
}

///|
/// Returns the current network reachability status.
pub fn PowerHost::network_status(self : PowerHost) -> NetworkStatus {
  self.0.network_status()
}

///|
/// Registers a callback invoked when network reachability changes.
pub fn PowerHost::on_network_change(
  self : PowerHost,
  cb : (NetworkStatus) -> Unit,
) -> Unit {
  self.0.on_network_change(cb)
}

///|
/// Registers a callback invoked on system power/screen lifecycle events.
pub fn PowerHost::on_lifecycle(
  self : PowerHost,
  cb : (PowerLifecycleEvent) -> Unit,
) -> Unit {
  self.0.on_lifecycle(cb)
}

///|
/// Returns elapsed user input idle time in seconds.
pub fn PowerHost::idle_seconds(self : PowerHost) -> Double {
  self.0.idle_seconds()
}

///|
/// Convenience check for whether the device currently has network connectivity.
pub fn PowerHost::is_online(self : PowerHost) -> Bool {
  self.0.network_status().online
}

///|
/// Convenience check for whether low-power mode is active.
pub fn PowerHost::is_low_power(self : PowerHost) -> Bool {
  self.0.battery().low_power_mode
}
