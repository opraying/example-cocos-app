///|
test "DesignHub notifies active and scoped design system subscribers" {
  let hub = @HostDriverCore.DesignHub::new()
  let log : Array[String] = []
  let unsub_design = hub.on_design_system(fn(_d) { log.push("design") })
  let unsub_scoped = hub.on_scoped_design(fn(scope, _d, dark) {
    log.push("scoped:\{scope}:\{dark == Some(true)}")
  })
  let d = @TailwindTokens.default_design_system()
  hub.set_design_system(d)
  hub.set_scoped_design_system("sidebar", d, dark=true)
  assert_eq(hub.active_design_system(), d)
  assert_true(hub.scoped_design_system("sidebar") is Some((_, Some(true))))
  assert_eq(hub.scoped_designs_snapshot().length(), 1)
  unsub_design()
  unsub_scoped()
  hub.set_design_system(d)
  assert_eq(log.length(), 2)
}
