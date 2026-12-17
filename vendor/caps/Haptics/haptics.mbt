///|
/// Portable haptic feedback capability (`caps/haptics`, `supported_targets = "native+js"`).

///|
#derive(Eq, Debug)
pub(all) enum HapticStyle {
  Light
  Medium
  Heavy
  Selection
  Success
  Warning
  Error
}

///|
pub(open) trait HapticsDriver {
  fn is_supported(Self) -> Bool
  fn trigger(Self, HapticStyle) -> Bool
}

///|
pub struct NoopHapticsDriver(Unit)

///|
pub fn NoopHapticsDriver::new() -> NoopHapticsDriver {
  NoopHapticsDriver(())
}

///|
pub impl HapticsDriver for NoopHapticsDriver with fn is_supported(_self) {
  false
}

///|
pub impl HapticsDriver for NoopHapticsDriver with fn trigger(_self, _style) {
  false
}

///|
pub struct MemoryHapticsDriver {
  priv supported : Bool
  priv events : Array[HapticStyle]
}

///|
pub fn MemoryHapticsDriver::new(
  supported~ : Bool = true,
) -> MemoryHapticsDriver {
  { supported, events: [], }
}

///|
pub fn MemoryHapticsDriver::recorded(
  self : MemoryHapticsDriver,
) -> Array[HapticStyle] {
  self.events.copy()
}

///|
pub impl HapticsDriver for MemoryHapticsDriver with fn is_supported(self) {
  self.supported
}

///|
pub impl HapticsDriver for MemoryHapticsDriver with fn trigger(self, style) {
  if !self.supported {
    return false
  }
  self.events.push(style)
  true
}

///|
pub struct HapticsHost(&HapticsDriver)

///|
pub fn[D : HapticsDriver] HapticsHost::new(driver : D) -> HapticsHost {
  HapticsHost(driver)
}

///|
pub fn HapticsHost::new_dyn(driver : &HapticsDriver) -> HapticsHost {
  HapticsHost(driver)
}

///|
pub fn HapticsHost::is_supported(self : HapticsHost) -> Bool {
  self.0.is_supported()
}

///|
pub fn HapticsHost::impact(self : HapticsHost, style : HapticStyle) -> Bool {
  self.0.trigger(style)
}

///|
pub fn HapticsHost::selection(self : HapticsHost) -> Bool {
  self.0.trigger(Selection)
}
