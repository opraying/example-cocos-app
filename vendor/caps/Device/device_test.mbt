///|
test "DeviceHost alternate app icons, brightness clamping, and PNG capture" {
  let drv = @device.MemoryDeviceDriver::new(brightness=0.5)
  drv.set_allowed_icons(Some(["DarkIcon", "GoldIcon"]))
  let host = @device.DeviceHost::new(drv)

  assert_eq(host.supports_alternate_icons(), true)
  assert_eq(host.current_app_icon(), None)
  assert_eq(host.set_app_icon(Some("DarkIcon")), Ok(()))
  assert_eq(host.current_app_icon(), Some("DarkIcon"))
  assert_true(host.set_app_icon(Some("UnknownIcon")) is Err(_))
  assert_eq(host.set_app_icon(None), Ok(()))
  assert_eq(host.current_app_icon(), None)

  // Brightness clamping [0.0, 1.0]
  assert_eq(host.brightness(), 0.5)
  assert_eq(host.set_brightness(1.8), true)
  assert_eq(host.brightness(), 1.0)
  assert_eq(host.set_brightness(-0.4), true)
  assert_eq(host.brightness(), 0.0)
  assert_eq(host.set_brightness(0.42), true)
  assert_eq(host.brightness(), 0.42)

  // Screen capture PNG
  let png = match
    host.capture_screen_png(@device.ScreenCaptureTarget::Window(7)) {
    Ok(b) => b
    Err(msg) => fail("expected PNG bytes, got err: \{msg}")
  }
  assert_true(png.length() >= 8)
  assert_eq(png[0], b'\x89')
  assert_eq(png[1], b'P')
  assert_eq(png[2], b'N')
  assert_eq(png[3], b'G')
  assert_eq(drv.captured_targets(), [@device.ScreenCaptureTarget::Window(7)])
}

///|
test "OrientationLockStack handles out-of-order scope disposal cleanly" {
  let drv = @device.MemoryDeviceDriver::new()
  let host = @device.DeviceHost::new(drv)

  assert_eq(
    host.effective_orientation_lock(),
    @device.OrientationLock::Unspecified,
  )
  // Push root -> video -> modal
  assert_eq(
    host.push_orientation_lock("root", @device.OrientationLock::Portrait),
    @device.OrientationLock::Portrait,
  )
  assert_eq(
    host.push_orientation_lock("video", @device.OrientationLock::Landscape),
    @device.OrientationLock::Landscape,
  )
  assert_eq(
    host.push_orientation_lock(
      "modal",
      @device.OrientationLock::PortraitUpsideDown,
    ),
    @device.OrientationLock::PortraitUpsideDown,
  )
  assert_eq(drv.orientation_scope_count(), 3)

  // Out-of-order pop of middle scope ("video") leaves "modal" active
  assert_eq(
    host.pop_orientation_lock("video"),
    @device.OrientationLock::PortraitUpsideDown,
  )
  assert_eq(drv.orientation_scope_count(), 2)

  // Popping "modal" now falls back directly to "root" (NOT deleted "video")
  assert_eq(
    host.pop_orientation_lock("modal"),
    @device.OrientationLock::Portrait,
  )
  assert_eq(drv.orientation_scope_count(), 1)

  // Updating an existing scope moves it cleanly without duplicating entries
  assert_eq(
    host.push_orientation_lock("root", @device.OrientationLock::LandscapeLeft),
    @device.OrientationLock::LandscapeLeft,
  )
  assert_eq(drv.orientation_scope_count(), 1)

  // Popping unknown scope is a safe no-op
  assert_eq(
    host.pop_orientation_lock("nonexistent"),
    @device.OrientationLock::LandscapeLeft,
  )

  // Popping final scope restores Unspecified
  assert_eq(
    host.pop_orientation_lock("root"),
    @device.OrientationLock::Unspecified,
  )
  assert_eq(drv.orientation_scope_count(), 0)
}

///|
test "DeviceHost edge gestures, pointer lock, provenance, disk, identity, settings" {
  let drv = @device.MemoryDeviceDriver::new()
  let host = @device.DeviceHost::new(drv)

  let edges = @device.ScreenEdgeMask::new(bottom=true, left=true)
  let rects = [@device.ExclusionRect::new(0.0, 200.0, 40.0, 120.0)]
  assert_eq(host.set_deferred_system_gestures(edges, rects), true)
  assert_eq(drv.deferred_edges(), edges)
  assert_eq(drv.exclusion_rects(), rects)

  assert_eq(host.is_pointer_locked(), false)
  assert_eq(host.set_pointer_lock(true), true)
  assert_eq(host.is_pointer_locked(), true)
  assert_eq(host.set_pointer_lock(false), true)
  assert_eq(host.is_pointer_locked(), false)

  drv.set_install_provenance(
    @device.InstallProvenance::new(
      source=@device.InstallSourceKind::TestFlight,
      installer_package=Some("com.apple.TestFlight"),
      installed_at_ms=1710000000000L,
      updated_at_ms=1710000500000L,
    ),
  )
  let prov = host.install_provenance()
  assert_eq(prov.source, @device.InstallSourceKind::TestFlight)
  assert_eq(prov.installer_package, Some("com.apple.TestFlight"))

  let disk = host.disk_space()
  assert_true(disk.total_bytes >= disk.available_bytes)
  assert_eq(host.device_identity().device_model, "CapsSim1,1")

  assert_eq(host.open_app_settings(), true)
  assert_eq(drv.settings_open_count(), 1)
}

///|
struct MinimalDeviceDriver {}

///|
impl @device.DeviceDriver for MinimalDeviceDriver

///|
test "DeviceDriver defaults and DeviceHost::dispatch_op roundtrip" {
  // Verify a minimal driver with 0 overrides compiles and uses safe defaults
  let minimal_host = @device.DeviceHost::new(MinimalDeviceDriver::{ })
  assert_eq(minimal_host.supports_alternate_icons(), false)
  assert_eq(minimal_host.current_app_icon(), None)
  assert_true(minimal_host.set_app_icon(Some("Alt")) is Err(_))
  assert_eq(minimal_host.brightness(), 1.0)
  assert_eq(minimal_host.set_brightness(0.5), false)
  assert_true(
    minimal_host.capture_screen_png(@device.ScreenCaptureTarget::AppView)
    is Err(_),
  )
  assert_eq(
    minimal_host.effective_orientation_lock(),
    @device.OrientationLock::Unspecified,
  )
  assert_eq(minimal_host.is_pointer_locked(), false)
  assert_eq(minimal_host.open_app_settings(), false)

  // Verify JSON RPC dispatch_op
  let host = @device.DeviceHost::new(@device.MemoryDeviceDriver::new())
  let r1 = host.dispatch_op("set_brightness", "{\"level\": 2.5}")
  assert_true(r1.contains("\"ok\":true"))
  assert_true(r1.contains("\"brightness\":1"))

  let r2 = host.dispatch_op(
    "pushOrientationLock", "{\"scope_id\":\"game\",\"lock\":\"landscape\"}",
  )
  assert_true(r2.contains("\"effective\":\"landscape\""))

  let r3 = host.dispatch_op("pop_orientation_lock", "{\"scope_id\":\"game\"}")
  assert_true(r3.contains("\"effective\":\"unspecified\""))

  let r4 = host.dispatch_op("capture_screen_png", "{\"target\":\"app_view\"}")
  assert_true(r4.contains("\"ok\":true"))
  assert_true(r4.contains("\"png_base64\":"))

  let r5 = host.dispatch_op("install_provenance", "{}")
  assert_true(r5.contains("\"source\":\"development\""))

  let r6 = host.dispatch_op("unknown_op", "{}")
  assert_true(r6.contains("\"ok\":false"))
}
