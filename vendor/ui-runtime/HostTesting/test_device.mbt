///|
/// Fake `DeviceHub` driver for headless native tests (`@effect/ui-native/testing/TestDevice`).
pub struct TestDevice {
  priv hub : @UiHostCore.HostDeviceHub
}

///|
/// Create a `TestDevice` with an optional initial `DeviceState`.
pub fn TestDevice::new(
  initial~ : @UiHostCore.DeviceState = @UiHostCore.DeviceState::default(),
) -> TestDevice {
  { hub: @UiHostCore.HostDeviceHub::new(initial~), }
}

///|
/// Access the underlying `@UiHostCore.HostDeviceHub` to pass into components under test.
pub fn TestDevice::hub(self : TestDevice) -> @UiHostCore.HostDeviceHub {
  self.hub
}

///|
/// Simulate an OS dark/light mode change.
pub fn TestDevice::set_color_scheme(
  self : TestDevice,
  scheme : @UiHostCore.ColorScheme,
) -> Unit {
  self.hub.set_color_scheme(scheme)
}

///|
/// Simulate an OS window resize.
pub fn TestDevice::set_dimensions(
  self : TestDevice,
  width : Double,
  height : Double,
  scale~ : Double = 1.0,
) -> Unit {
  self.hub.set_dimensions({ width, height, scale, })
}

///|
/// Simulate an OS foreground/background transition.
pub fn TestDevice::set_app_state(
  self : TestDevice,
  state : @UiHostCore.AppLifecycleState,
) -> Unit {
  self.hub.set_app_state(state)
}

///|
/// Simulate an incoming OS deep link URL.
pub fn TestDevice::open_deep_link(self : TestDevice, url : String) -> Unit {
  self.hub.emit_deep_link(url)
}

///|
/// Simulate showing or hiding the on-screen keyboard with `height` and `animation_duration_ms`.
pub fn TestDevice::set_keyboard(
  self : TestDevice,
  visible~ : Bool,
  height~ : Double = 0.0,
  animation_duration_ms~ : Double = 250.0,
) -> Unit {
  self.hub.set_keyboard({ visible, height, animation_duration_ms, })
}

///|
/// Simulate OS accessibility preference changes (`reduce_motion`, `screen_reader`, `bold_text`, `high_contrast`).
pub fn TestDevice::set_accessibility(
  self : TestDevice,
  reduce_motion~ : Bool = false,
  screen_reader~ : Bool = false,
  bold_text~ : Bool = false,
  high_contrast~ : Bool = false,
) -> Unit {
  self.hub.set_accessibility({
    reduce_motion,
    screen_reader,
    bold_text,
    high_contrast,
  })
}

///|
/// Simulate switching OS layout reading direction (`Ltr` / `Rtl`).
pub fn TestDevice::set_layout_direction(
  self : TestDevice,
  direction : @UiHostCore.LayoutDirection,
) -> Unit {
  self.hub.set_layout_direction(direction)
}

///|
/// Simulate updating the status bar style on the test device.
pub fn TestDevice::set_status_bar_style(
  self : TestDevice,
  style : @UiHostCore.StatusBarStyle,
) -> Unit {
  self.hub.set_status_bar_style(style)
}

///|
/// Simulate a platform Back press, returning `true` if a `back_handler_sub` or `NativeRouter` consumed it.
pub fn TestDevice::press_back(self : TestDevice) -> Bool {
  self.hub.trigger_back()
}
