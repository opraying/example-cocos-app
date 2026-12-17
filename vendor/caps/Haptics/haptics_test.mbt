///|
test "HapticsHost records impact and selection events" {
  let drv = @haptics.MemoryHapticsDriver::new()
  let host = @haptics.HapticsHost::new(drv)
  assert_eq(host.is_supported(), true)
  assert_eq(host.impact(@haptics.HapticStyle::Medium), true)
  assert_eq(host.selection(), true)
  assert_eq(drv.recorded(), [
    @haptics.HapticStyle::Medium,
    @haptics.HapticStyle::Selection,
  ])
}
