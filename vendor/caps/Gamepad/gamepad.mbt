///|
/// Portable game controller polling, deadzone filtering, controller family
/// detection, and dual-motor haptics/rumble (`GameController.framework` on Apple,
/// `InputDevice` on Android, `XInput` on Windows, `evdev` on Linux, Web Gamepad
/// API on JS, `MemoryGamepadDriver` for tests/headless).

///|
#derive(Eq, Debug)
pub(all) enum GamepadFamily {
  Xbox
  PlayStation
  Nintendo
  Generic
}

///|
#derive(Eq, Debug)
pub(all) struct GamepadSnapshot {
  index : Int32
  id : String
  name : String
  family : GamepadFamily
  connected : Bool
  buttons : Array[Double]
  axes : Array[Double]
}

///|
#derive(Eq, Debug)
pub(all) struct RumbleSpec {
  low_freq : Double
  high_freq : Double
  duration_ms : Int32
}

///|
fn clamp_unit(v : Double) -> Double {
  if v < 0.0 {
    0.0
  } else if v > 1.0 {
    1.0
  } else {
    v
  }
}

///|
fn clamp_signed_unit(v : Double) -> Double {
  if v < -1.0 {
    -1.0
  } else if v > 1.0 {
    1.0
  } else {
    v
  }
}

///|
/// Apply a symmetric inner deadzone to an analog axis value in `[-1.0, 1.0]`,
/// rescaling values outside the deadzone smoothly onto `[-1.0, 1.0]`.
pub fn apply_deadzone(v : Double, deadzone~ : Double = 0.12) -> Double {
  let clamped = clamp_signed_unit(v)
  if deadzone <= 0.0 {
    return clamped
  }
  if deadzone >= 1.0 {
    return 0.0
  }
  let mag = if clamped < 0.0 { -clamped } else { clamped }
  if mag <= deadzone {
    return 0.0
  }
  let rescaled = (mag - deadzone) / (1.0 - deadzone)
  if clamped < 0.0 {
    -rescaled
  } else {
    rescaled
  }
}

///|
/// Classify a controller product name into a canonical `GamepadFamily`.
pub fn detect_gamepad_family(name : String) -> GamepadFamily {
  let lower = name.to_lower()
  if lower.contains("xbox") ||
    lower.contains("xinput") ||
    lower.contains("x-box") ||
    lower.contains("elite series") ||
    lower.contains("microsoft controller") {
    Xbox
  } else if lower.contains("playstation") ||
    lower.contains("dualshock") ||
    lower.contains("dualsense") ||
    lower.contains("ps5") ||
    lower.contains("ps4") ||
    lower.contains("ps3") ||
    lower.contains("sony") {
    PlayStation
  } else if lower.contains("nintendo") ||
    lower.contains("joy-con") ||
    lower.contains("joycon") ||
    lower.contains("switch") ||
    lower.contains("pro controller") ||
    lower.contains("gamecube") ||
    lower.contains("wiimote") ||
    lower.contains("wii u") {
    Nintendo
  } else {
    Generic
  }
}

///|
/// Return a clamped copy of `RumbleSpec` with frequencies in `[0.0, 1.0]`
/// and non-negative `duration_ms`.
pub fn RumbleSpec::clamped(self : RumbleSpec) -> RumbleSpec {
  {
    low_freq: clamp_unit(self.low_freq),
    high_freq: clamp_unit(self.high_freq),
    duration_ms: if self.duration_ms < 0 {
      0
    } else {
      self.duration_ms
    },
  }
}

///|
/// Safely read a button value (`0.0` if out of range).
pub fn GamepadSnapshot::button(self : GamepadSnapshot, idx : Int32) -> Double {
  if idx < 0 || idx >= self.buttons.length() {
    0.0
  } else {
    self.buttons[idx]
  }
}

///|
/// Check whether a button exceeds the pressed threshold.
pub fn GamepadSnapshot::is_pressed(
  self : GamepadSnapshot,
  idx : Int32,
  threshold~ : Double = 0.5,
) -> Bool {
  self.button(idx) >= threshold
}

///|
/// Safely read an analog axis with `apply_deadzone` applied (`0.0` if out of range).
pub fn GamepadSnapshot::axis(
  self : GamepadSnapshot,
  idx : Int32,
  deadzone~ : Double = 0.12,
) -> Double {
  if idx < 0 || idx >= self.axes.length() {
    0.0
  } else {
    apply_deadzone(self.axes[idx], deadzone~)
  }
}

///|
fn clone_snapshot(pad : GamepadSnapshot) -> GamepadSnapshot {
  { ..pad, buttons: pad.buttons.copy(), axes: pad.axes.copy(), }
}

///|
/// Platform driver contract for polling gamepads and triggering rumble actuators.
pub(open) trait GamepadDriver {
  fn is_supported(Self) -> Bool
  fn poll_pads(Self) -> Array[GamepadSnapshot]
  fn rumble(Self, Int32, RumbleSpec) -> Bool
  fn stop_rumble(Self, Int32) -> Bool
}

///|
/// Deterministic in-memory `GamepadDriver` for tests and headless environments.
pub struct MemoryGamepadDriver {
  priv supported : Bool
  priv pads : Map[Int32, GamepadSnapshot]
  priv active_rumbles : Map[Int32, RumbleSpec]
  priv rumble_log : Array[(Int32, RumbleSpec)]
}

///|
/// Create a new `MemoryGamepadDriver`.
pub fn MemoryGamepadDriver::new(
  supported~ : Bool = true,
) -> MemoryGamepadDriver {
  { supported, pads: Map([]), active_rumbles: Map([]), rumble_log: [], }
}

///|
/// Insert or replace a raw `GamepadSnapshot`.
pub fn MemoryGamepadDriver::set_pad(
  self : MemoryGamepadDriver,
  pad : GamepadSnapshot,
) -> Unit {
  self.pads.set(pad.index, clone_snapshot(pad))
}

///|
/// Connect a virtual controller with automatic `detect_gamepad_family` classification.
pub fn MemoryGamepadDriver::connect_pad(
  self : MemoryGamepadDriver,
  index : Int32,
  id : String,
  name : String,
  buttons~ : Array[Double] = [],
  axes~ : Array[Double] = [],
) -> GamepadSnapshot {
  let pad : GamepadSnapshot = {
    index,
    id,
    name,
    family: detect_gamepad_family(name),
    connected: true,
    buttons: buttons.copy(),
    axes: axes.copy(),
  }
  self.pads.set(index, pad)
  clone_snapshot(pad)
}

///|
/// Mark a connected controller as disconnected and stop any active rumble on it.
pub fn MemoryGamepadDriver::disconnect_pad(
  self : MemoryGamepadDriver,
  index : Int32,
) -> Bool {
  match self.pads.get(index) {
    Some(pad) => {
      self.pads.set(index, { ..pad, connected: false, })
      ignore(self.active_rumbles.remove(index))
      true
    }
    None => false
  }
}

///|
/// Inspect the currently active rumble specification for a controller slot.
pub fn MemoryGamepadDriver::active_rumble(
  self : MemoryGamepadDriver,
  index : Int32,
) -> RumbleSpec? {
  self.active_rumbles.get(index)
}

///|
/// Inspect all rumble requests executed on this driver.
pub fn MemoryGamepadDriver::rumble_history(
  self : MemoryGamepadDriver,
) -> Array[(Int32, RumbleSpec)] {
  self.rumble_log.copy()
}

///|
pub impl GamepadDriver for MemoryGamepadDriver with fn is_supported(self) {
  self.supported
}

///|
pub impl GamepadDriver for MemoryGamepadDriver with fn poll_pads(self) {
  if !self.supported {
    return []
  }
  let out : Array[GamepadSnapshot] = []
  self.pads.each(fn(_idx, pad) { out.push(clone_snapshot(pad)) })
  out.sort_by(fn(a, b) { a.index.compare(b.index) })
  out
}

///|
pub impl GamepadDriver for MemoryGamepadDriver with fn rumble(self, index, spec) {
  if !self.supported {
    return false
  }
  let clamped = spec.clamped()
  if clamped.duration_ms <= 0 {
    return false
  }
  match self.pads.get(index) {
    Some(pad) if pad.connected => {
      self.active_rumbles.set(index, clamped)
      self.rumble_log.push((index, clamped))
      true
    }
    _ => false
  }
}

///|
pub impl GamepadDriver for MemoryGamepadDriver with fn stop_rumble(self, index) {
  if !self.supported {
    return false
  }
  let had_rumble = self.active_rumbles.contains(index)
  ignore(self.active_rumbles.remove(index))
  had_rumble || self.pads.contains(index)
}

///|
/// Ergonomic capability host wrapping any `GamepadDriver`.
pub struct GamepadHost {
  priv driver : &GamepadDriver
}

///|
/// Construct a `GamepadHost` from a concrete driver.
pub fn[D : GamepadDriver] GamepadHost::new(driver : D) -> GamepadHost {
  { driver, }
}

///|
/// Construct a `GamepadHost` from a dynamic driver trait object.
pub fn GamepadHost::new_dyn(driver : &GamepadDriver) -> GamepadHost {
  { driver, }
}

///|
/// Report whether gamepad input is supported on this platform.
pub fn GamepadHost::is_supported(self : GamepadHost) -> Bool {
  self.driver.is_supported()
}

///|
/// Poll all known gamepad snapshots from the underlying driver.
pub fn GamepadHost::poll_pads(self : GamepadHost) -> Array[GamepadSnapshot] {
  self.driver.poll_pads()
}

///|
/// Poll only currently connected gamepads.
pub fn GamepadHost::connected_pads(
  self : GamepadHost,
) -> Array[GamepadSnapshot] {
  let out : Array[GamepadSnapshot] = []
  for pad in self.driver.poll_pads() {
    if pad.connected {
      out.push(pad)
    }
  }
  out
}

///|
/// Look up a specific gamepad snapshot by slot index.
pub fn GamepadHost::pad(self : GamepadHost, index : Int32) -> GamepadSnapshot? {
  for pad in self.driver.poll_pads() {
    if pad.index == index {
      return Some(pad)
    }
  }
  None
}

///|
/// Trigger dual-motor rumble on a connected controller slot.
pub fn GamepadHost::rumble(
  self : GamepadHost,
  index : Int32,
  spec : RumbleSpec,
) -> Bool {
  let clamped = spec.clamped()
  if clamped.duration_ms <= 0 {
    return false
  }
  self.driver.rumble(index, clamped)
}

///|
/// Stop any active rumble on a controller slot.
pub fn GamepadHost::stop_rumble(self : GamepadHost, index : Int32) -> Bool {
  self.driver.stop_rumble(index)
}
