///|
test "HostAppKit hides container NSView and descendant views when class=\"hidden\"" {
  let surface = AppKitSurface::new_headless(width=420.0, height=280.0)
  let session = @UiHost.UiHostSession::new(surface.host_ops())
  session.begin_batch()
  let box_id = session.create_node(@UiHostCore.NativeKind::VStack)
  session.set_prop(box_id, TestId("hid-box"))
  session.set_class(box_id, "w-full flex-col")
  let lbl_id = session.create_node(@UiHostCore.NativeKind::Label)
  session.set_prop(lbl_id, Text("Home screen"))
  session.set_prop(lbl_id, TestId("hid-lbl"))
  session.insert_before(box_id, lbl_id)
  session.insert_before(session.root_node().id, box_id)
  session.end_batch()

  let box_s = surface.node_by_testid("hid-box").unwrap()
  let lbl_s = surface.node_by_testid("hid-lbl").unwrap()
  let box_view = surface.nodes.get(box_s).unwrap().view
  let lbl_view = surface.nodes.get(lbl_s).unwrap().view
  assert_false(box_view.is_hidden())
  assert_false(lbl_view.is_hidden_or_has_hidden_ancestor())

  session.set_class(box_id, "hidden")
  session.flush()
  assert_true(box_view.is_hidden())
  assert_true(lbl_view.is_hidden_or_has_hidden_ancestor())

  session.set_class(box_id, "w-full flex-col")
  session.flush()
  assert_false(box_view.is_hidden())
  assert_false(lbl_view.is_hidden_or_has_hidden_ancestor())

  session.dispose()
  surface.close()
}
