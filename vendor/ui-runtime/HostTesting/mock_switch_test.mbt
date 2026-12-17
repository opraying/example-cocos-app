///|
test "HostTesting register_switch_view supports controlled_props and get_checked/set_checked commands" {
  let host = @HostTesting.MockNativeHost::new()
  let session = @UiHost.UiHostSession::new(host.host_ops())
  @HostTesting.register_switch_view(host, session)
  assert_true(session.has_native_view("switch"))

  let emitted : Array[Bool] = []
  session.begin_batch()
  let root = session.root_node().id
  let sw = session.create_node(Custom("switch"))
  session.set_prop(sw, Checked(false))
  session.set_node_events(sw, true)
  session.insert_before(root, sw)
  session.end_batch()
  let _ = session.add_global_event_sink(fn(id, ev) {
    if id == sw {
      match ev {
        ChangeBool(b) => emitted.push(b)
        _ => ()
      }
    }
  })

  assert_true(session.is_controlled_prop(Custom("switch"), "checked"))
  assert_true(session.is_controlled_prop(Custom("switch"), "custom:checked"))
  assert_eq(session.run_op("get_checked", target_id=sw), Ok(Bool(false)))

  // Controlled: set_checked proposes true via ChangeBool without mutating state until parent updates.
  assert_eq(
    session.run_op("set_checked", target_id=sw, arg=Bool(true)),
    Ok(Bool(false)),
  )
  assert_eq(emitted, [true])
  assert_eq(session.run_op("get_checked", target_id=sw), Ok(Bool(false)))

  // Parent applies Checked(true); disabled ignores further commands.
  session.set_prop(sw, Checked(true))
  assert_eq(session.run_op("get_checked", target_id=sw), Ok(Bool(true)))
  session.set_prop(sw, Disabled(true))
  assert_eq(
    session.run_op("set_checked", target_id=sw, arg=Bool(false)),
    Ok(Bool(true)),
  )
  assert_eq(emitted, [true])

  session.dispose()
}
