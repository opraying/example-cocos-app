///|
test "UiHostSession::host_surface recovers matching typed surface and isolates mismatched SurfaceSlot" {
  let mock = @HostTesting.MockNativeHost::new()
  let session = @UiHost.UiHostSession::new(mock.host_ops())
  let wrong_slot : @UiHostCore.SurfaceSlot[@HostTesting.MockNativeHost] = @UiHostCore.SurfaceSlot::new(
    "other-mock",
  )
  let other_type_slot : @UiHostCore.SurfaceSlot[String] = @UiHostCore.SurfaceSlot::new(
    "string-surface",
  )
  assert_true(session.host_surface(wrong_slot) is None)
  assert_true(session.host_surface(other_type_slot) is None)
  match session.host_surface(@HostTesting.surface_slot) {
    Some(recovered) => {
      recovered.define_view(
        "probe",
        @UiHostCore.HostCustomViewSpec::make(
          create=fn() { 1 },
          measure_leaf=fn(_, _, _) { (10.0, 10.0) },
          destroy=fn(_) { () },
        ),
      )
      assert_true(mock.has_custom_view("probe"))
    }
    None => fail("expected mock surface to be recovered from UiHostSession")
  }
  session.dispose()
  assert_true(session.host_surface(@HostTesting.surface_slot) is None)
}
