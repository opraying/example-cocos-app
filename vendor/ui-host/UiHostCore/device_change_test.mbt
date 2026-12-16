///|
test "DeviceChange::apply dispatches to every HostDeviceHub setter" {
  let hub = @UiHostCore.HostDeviceHub::new()
  let log : Array[String] = []
  let _ = hub.on_dimensions(fn(d) { log.push("dims \{d.width}x\{d.height}") })
  let _ = hub.on_safe_area(fn(i) { log.push("safe \{i.top}") })
  let _ = hub.on_color_scheme(fn(s) { log.push("scheme \{s}") })
  let _ = hub.on_accessibility(fn(a) { log.push("a11y \{a.reduce_motion}") })
  let _ = hub.on_keyboard(fn(k) { log.push("kb \{k.visible}") })
  let _ = hub.on_direction(fn(d) { log.push("dir \{d}") })
  let _ = hub.on_app_state(fn(s) { log.push("app \{s}") })
  let _ = hub.on_window_active(fn(a) { log.push("active \{a}") })
  let _ = hub.on_design_system(fn(_) { log.push("design") })
  let _ = hub.on_scoped_design(fn(scope, _, dark) {
    log.push("scoped \{scope} dark=\{dark == Some(true)}")
  })
  let design = @TailwindTokens.default_design_system()
  hub.apply_all([
    Dimensions({ width: 320.0, height: 200.0, scale: 2.0, }),
    SafeArea({ top: 44.0, right: 0.0, bottom: 34.0, left: 0.0, }),
    ColorScheme(Dark),
    Accessibility({
      ..@UiHostCore.AccessibilityState::default(),
      reduce_motion: true,
    }),
    Keyboard({ visible: true, height: 300.0, animation_duration_ms: 250.0, }),
    LayoutDirection(Rtl),
    AppState(Background),
    WindowActive(false),
    StatusBarStyle(LightContent),
    DesignSystem(design),
    ScopedDesign(scope="sidebar", design~, dark=Some(true)),
  ])
  let s = hub.state()
  assert_eq(s.dimensions, { width: 320.0, height: 200.0, scale: 2.0, })
  assert_eq(s.safe_area.top, 44.0)
  assert_eq(s.color_scheme, Dark)
  assert_true(s.accessibility.reduce_motion)
  assert_true(s.keyboard.visible)
  assert_true(hub.is_rtl())
  assert_eq(s.app_state, Background)
  assert_eq(hub.window_active(), false)
  assert_eq(s.status_bar, LightContent)
  assert_true(hub.scoped_design("sidebar") is Some((_, Some(true))))
  assert_eq(log, [
    "dims 320x200", "safe 44", "scheme Dark", "a11y true", "kb true", "dir Rtl",
    "app Background", "active false", "design", "scoped sidebar dark=true",
  ])
}

///|
test "DeviceChange::apply keeps the setters' unchanged-value short-circuit" {
  let hub = @UiHostCore.HostDeviceHub::new()
  let mut fired = 0
  let _ = hub.on_color_scheme(fn(_) { fired += 1 })
  hub.apply(ColorScheme(Light))
  assert_eq(fired, 0)
  hub.apply(ColorScheme(Dark))
  hub.apply(ColorScheme(Dark))
  assert_eq(fired, 1)
  hub.apply_all([])
  assert_eq(hub.state().color_scheme, Dark)
}
