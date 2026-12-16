///|
/// Regression (0.1.19): a transparent-background label skipped the background
/// pass that used to create its layer, so the second `text-shadow` layer
/// (the label's CALayer shadow) was silently dropped.
test "second text-shadow layer rides the label CALayer without a background" {
  let surface = AppKitSurface::new_headless(width=320.0, height=200.0)
  let k = @UiHost.UiHostSession::new(surface.host_ops())
  let id = k.create_node(Label)
  k.set_raw_prop(id, "text", Str("Hard edge"))
  k.set_class(
    id, "text-2xl font-bold text-black [text-shadow:2px_2px_0_#ff0000,-1px_-1px_0_#00ffff]",
  )
  k.insert_before(k.root_id(), id)
  k.flush()
  let view = surface.view_of(k.host_node_of(id).unwrap()).unwrap()
  let layer = view.layer().unwrap()
  assert_true(layer.shadow_opacity() > 0.99)
  let off = layer.shadow_offset()
  assert_eq((off.width, off.height), (-1.0, -1.0))
  // Dropping to one shadow clears the layer shadow.
  k.set_class(id, "text-2xl [text-shadow:2px_2px_0_#ff0000]")
  k.flush()
  assert_eq(layer.shadow_opacity(), 0.0)
  surface.close()
}
