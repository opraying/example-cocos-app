///|
test "DeviceHost splash screen hold/hide and system bars configuration" {
  let drv = @device.MemoryDeviceDriver::new()
  let host = @device.DeviceHost::new(drv)

  assert_eq(host.is_splash_held(), false)
  assert_eq(host.hold_splash_screen(), true)
  assert_eq(host.is_splash_held(), true)
  assert_eq(host.hide_splash_screen(), true)
  assert_eq(host.is_splash_held(), false)

  // Default system bars
  assert_eq(host.system_bars(), @device.SystemBarsSpec::default())
  assert_eq(host.system_bars().style, @device.SystemBarStyle::Auto)
  assert_eq(host.system_bars().hide_status_bar, false)
  assert_eq(host.system_bars().hide_navigation_bar, false)

  // Custom system bars
  let spec = @device.SystemBarsSpec::new(
    style=@device.SystemBarStyle::LightContent,
    hide_status_bar=true,
    hide_navigation_bar=false,
    status_bar_color_hex=Some("#101820"),
    nav_bar_color_hex=Some("#000000"),
  )
  assert_eq(host.set_system_bars(spec), true)
  assert_eq(host.system_bars(), spec)
}

///|
test "DeviceHost user screenshot detection subscribe, dispatch, and unsubscribe" {
  let drv = @device.MemoryDeviceDriver::new()
  let host = @device.DeviceHost::new(drv)
  let log1 : Array[@device.ScreenshotEvent] = []
  let log2 : Array[@device.ScreenshotEvent] = []

  let id1 = host.on_user_screenshot(fn(ev) { log1.push(ev) })
  let id2 = host.on_user_screenshot(fn(ev) { log2.push(ev) })
  assert_true(id1 > 0 && id2 > id1)
  assert_eq(drv.screenshot_listener_count(), 2)

  let ev1 = @device.ScreenshotEvent::new(
    timestamp_ms=1700000001000L,
    display_id=1,
  )
  drv.simulate_screenshot(ev1)
  assert_eq(log1, [ev1])
  assert_eq(log2, [ev1])

  // Unsubscribe listener 1; listener 2 still receives events
  assert_eq(host.off_user_screenshot(id1), true)
  assert_eq(host.off_user_screenshot(id1), false)
  assert_eq(host.off_user_screenshot(-1), false)
  assert_eq(drv.screenshot_listener_count(), 1)

  let ev2 = @device.ScreenshotEvent::new(
    timestamp_ms=1700000002000L,
    display_id=2,
  )
  drv.simulate_screenshot(ev2)
  assert_eq(log1.length(), 1)
  assert_eq(log2, [ev1, ev2])
}

///|
test "DeviceHost foldable posture query and fold change notifications" {
  let drv = @device.MemoryDeviceDriver::new()
  let host = @device.DeviceHost::new(drv)

  assert_eq(host.fold_info(), @device.FoldFeatureInfo::flat())
  assert_eq(host.fold_info().posture, @device.DevicePosture::Flat)
  assert_eq(host.fold_info().hinge_rect, None)

  let changes : Array[@device.FoldFeatureInfo] = []
  let sub = host.on_fold_change(fn(info) { changes.push(info) })
  assert_true(sub > 0)
  assert_eq(drv.fold_listener_count(), 1)

  let tabletop = @device.FoldFeatureInfo::new(
    posture=@device.DevicePosture::Tabletop,
    hinge_rect=Some(@device.ExclusionRect::new(0.0, 420.0, 840.0, 24.0)),
    is_separating=true,
    occlusion_type="full",
  )
  drv.simulate_fold_change(tabletop)
  assert_eq(host.fold_info(), tabletop)
  assert_eq(changes, [tabletop])

  let book = @device.FoldFeatureInfo::new(
    posture=@device.DevicePosture::Book,
    hinge_rect=Some(@device.ExclusionRect::new(410.0, 0.0, 20.0, 900.0)),
    is_separating=true,
    occlusion_type="none",
  )
  assert_eq(host.off_fold_change(sub), true)
  assert_eq(host.off_fold_change(sub), false)
  drv.simulate_fold_change(book)
  assert_eq(host.fold_info(), book)
  assert_eq(changes.length(), 1)
}

///|
struct LegacyDeviceDriverCompat {}

///|
impl @device.DeviceDriver for LegacyDeviceDriverCompat

///|
test "Legacy DeviceDriver implementors keep honest no-op defaults" {
  let host = @device.DeviceHost::new(LegacyDeviceDriverCompat::{ })

  assert_eq(host.hold_splash_screen(), false)
  assert_eq(host.hide_splash_screen(), false)
  assert_eq(host.is_splash_held(), false)
  assert_eq(
    host.set_system_bars(
      @device.SystemBarsSpec::new(
        style=@device.SystemBarStyle::DarkContent,
        hide_status_bar=true,
      ),
    ),
    false,
  )
  assert_eq(host.system_bars(), @device.SystemBarsSpec::default())
  assert_eq(host.on_user_screenshot(fn(_ev) { () }), -1)
  assert_eq(host.off_user_screenshot(1), false)
  assert_eq(host.fold_info(), @device.FoldFeatureInfo::flat())
  assert_eq(host.on_fold_change(fn(_info) { () }), -1)
  assert_eq(host.off_fold_change(1), false)
}

///|
test "DeviceHost::dispatch_op splash, system_bars, and fold_info roundtrip" {
  let drv = @device.MemoryDeviceDriver::new()
  let host = @device.DeviceHost::new(drv)

  let r_hold = host.dispatch_op("hold_splash", "{}")
  assert_true(r_hold.contains("\"ok\":true"))
  assert_true(r_hold.contains("\"held\":true"))

  let r_check = host.dispatch_op("is_splash_held", "{}")
  assert_true(r_check.contains("\"held\":true"))

  let r_hide = host.dispatch_op("hide_splash", "{}")
  assert_true(r_hide.contains("\"held\":false"))

  let r_bars = host.dispatch_op(
    "set_system_bars", "{\"style\":\"dark_content\",\"hide_status_bar\":true,\"hide_navigation_bar\":true,\"status_bar_color_hex\":\"#ffffff\"}",
  )
  assert_true(r_bars.contains("\"ok\":true"))
  assert_true(r_bars.contains("\"applied\":true"))
  assert_true(r_bars.contains("\"style\":\"dark_content\""))
  assert_true(r_bars.contains("\"hide_status_bar\":true"))
  assert_true(r_bars.contains("\"status_bar_color_hex\":\"#ffffff\""))

  let r_bars_get = host.dispatch_op("system_bars", "{}")
  assert_true(r_bars_get.contains("\"hide_navigation_bar\":true"))

  let r_bars_bad = host.dispatch_op("set_system_bars", "{\"style\":\"neon\"}")
  assert_true(r_bars_bad.contains("\"ok\":false"))

  drv.simulate_fold_change(
    @device.FoldFeatureInfo::new(
      posture=@device.DevicePosture::HalfOpened,
      hinge_rect=Some(@device.ExclusionRect::new(0.0, 300.0, 600.0, 16.0)),
      is_separating=true,
      occlusion_type="full",
    ),
  )
  let r_fold = host.dispatch_op("fold_info", "{}")
  assert_true(r_fold.contains("\"ok\":true"))
  assert_true(r_fold.contains("\"posture\":\"half_opened\""))
  assert_true(r_fold.contains("\"is_separating\":true"))
  assert_true(r_fold.contains("\"occlusion_type\":\"full\""))
}
