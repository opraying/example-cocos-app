///|
/// Whitebox tests for IME preedit/cancel filtering on unregistered `ViewKind::Input`
/// nodes and non-regression coverage for registered `CtrlTextField` controls.

///|
priv struct ImeStubDriver {
  patches : Array[(Int32, ViewPropsPatch)]
}

///|
fn ImeStubDriver::new() -> ImeStubDriver {
  { patches: [], }
}

///|
impl ToolkitDriver for ImeStubDriver with fn platform_kind(_self) {
  MacOS
}

///|
impl ToolkitDriver for ImeStubDriver with fn create_node(_self, _id, _kind) {
  ()
}

///|
impl ToolkitDriver for ImeStubDriver with fn mount_node(
  _self,
  _parent,
  _child,
  _before,
) {
  ()
}

///|
impl ToolkitDriver for ImeStubDriver with fn unmount_node(_self, _id, _destroy) {
  ()
}

///|
impl ToolkitDriver for ImeStubDriver with fn patch_node_props(self, id, patch) {
  self.patches.push((id, patch))
}

///|
impl ToolkitDriver for ImeStubDriver with fn apply_layout_and_transform(
  _self,
  _id,
  _frame,
  _transform,
  _opacity,
) {
  ()
}

///|
impl ToolkitDriver for ImeStubDriver with fn measure_text(
  _self,
  _text,
  _font_size,
  _font_weight,
  _max_width,
) {
  (40.0, 16.0)
}

///|
impl ToolkitDriver for ImeStubDriver with fn viewport_metrics(_self) {
  (800.0, 600.0, 2.0)
}

///|
impl ToolkitDriver for ImeStubDriver with fn set_scroll_state(
  _self,
  _id,
  _ox,
  _oy,
  _zoom,
  _cw,
  _ch,
  _alpha,
  _vis,
) {
  ()
}

///|
impl ToolkitDriver for ImeStubDriver with fn apply_nav_layer(_self, _op) {
  ()
}

///|
impl ToolkitDriver for ImeStubDriver with fn present_overlay(_self, _op) {
  ()
}

///|
impl ToolkitDriver for ImeStubDriver with fn configure_input_and_focus(
  _self,
  _focus_id,
  _scope,
  _km_count,
) {
  ()
}

///|
impl ToolkitDriver for ImeStubDriver with fn sync_ax_node(_self, _id, _patch) {
  ()
}

///|
impl ToolkitDriver for ImeStubDriver with fn request_display_frame(
  _self,
  _active,
  _now_ms,
) {
  ()
}

///|
test "unregistered Input composing=true suppresses InputTextEvent" {
  let drv = ImeStubDriver::new()
  let coord = FabricCoordinator::new(drv)
  let inp = 10
  coord.create_node(inp, Input)
  coord.insert_node(1, inp)

  // Direct router preedit updates return false, mark composing_nodes, and push no events.
  assert_false(coord.elements.deliver_input_text(inp, "n", 0, composing=true))
  assert_true(coord.elements.composing_nodes.contains(inp))
  assert_false(coord.elements.deliver_input_text(inp, "ni", 1, composing=true))
  assert_true(coord.elements.composing_nodes.contains(inp))
  assert_eq(coord.take_guest_events(), [])

  // Coordinator HostInputEvent::TextEdit path also suppresses preedit updates.
  coord.push_input(
    HostInputEvent::TextEdit(
      node_id=inp,
      text="nih",
      edit_count=0,
      composing=true,
    ),
  )
  coord.flush_pending_inputs(16.0)
  assert_true(coord.elements.composing_nodes.contains(inp))
  assert_eq(coord.take_guest_events(), [])
}

///|
test "unregistered Input IME cancel suppresses InputTextEvent and clears composing state" {
  assert_true(ime_edit_ends_without_commit(true, false, 0))
  assert_true(ime_edit_ends_without_commit(true, false, -1))
  assert_false(ime_edit_ends_without_commit(true, false, 1))
  assert_false(ime_edit_ends_without_commit(false, false, 0))
  assert_false(ime_edit_ends_without_commit(true, true, 0))

  let drv = ImeStubDriver::new()
  let coord = FabricCoordinator::new(drv)
  let inp = 11
  coord.create_node(inp, Input)
  coord.insert_node(1, inp)

  // Cancel with edit_count=0 via coordinator queue.
  coord.push_input(
    HostInputEvent::TextEdit(
      node_id=inp,
      text="ni",
      edit_count=0,
      composing=true,
    ),
  )
  coord.push_input(
    HostInputEvent::TextEdit(
      node_id=inp,
      text="",
      edit_count=0,
      composing=false,
    ),
  )
  coord.flush_pending_inputs(16.0)
  assert_false(coord.elements.composing_nodes.contains(inp))
  assert_eq(coord.take_guest_events(), [])

  // Cancel with negative edit_count (-1) is also suppressed.
  assert_false(coord.elements.deliver_input_text(inp, "wo", 0, composing=true))
  assert_false(coord.elements.deliver_input_text(inp, "", -1, composing=false))
  assert_false(coord.elements.composing_nodes.contains(inp))
  assert_eq(coord.take_guest_events(), [])

  // Once cancel clears composing state, subsequent plain edits (counted or uncounted) emit normally.
  assert_true(coord.elements.deliver_input_text(inp, "raw", 0, composing=false))
  assert_true(coord.elements.deliver_input_text(inp, "ok", 1, composing=false))
  assert_eq(coord.take_guest_events(), [
    InputTextEvent(id=inp, text="raw", edit_count=0),
    InputTextEvent(id=inp, text="ok", edit_count=1),
  ])
}

///|
test "unregistered Input normal commits emit InputTextEvent with per-node isolation and cleanup" {
  let drv = ImeStubDriver::new()
  let coord = FabricCoordinator::new(drv)
  let a = 12
  let b = 13
  coord.create_node(a, Input)
  coord.insert_node(1, a)
  coord.create_node(b, Input)
  coord.insert_node(1, b)

  // Node `a` starts composing; node `b` receives a plain uncounted edit without interference.
  assert_false(coord.elements.deliver_input_text(a, "ni", 0, composing=true))
  assert_true(coord.elements.deliver_input_text(b, "plain", 0, composing=false))
  assert_true(coord.elements.composing_nodes.contains(a))
  assert_eq(coord.take_guest_events(), [
    InputTextEvent(id=b, text="plain", edit_count=0),
  ])

  // Node `a` commits with edit_count > 0 via coordinator queue.
  coord.push_input(
    HostInputEvent::TextEdit(
      node_id=a,
      text="你好",
      edit_count=1,
      composing=false,
    ),
  )
  coord.flush_pending_inputs(16.0)
  assert_false(coord.elements.composing_nodes.contains(a))
  assert_eq(coord.take_guest_events(), [
    InputTextEvent(id=a, text="你好", edit_count=1),
  ])

  // Direct plain counted commit without prior composition.
  assert_true(coord.elements.deliver_input_text(a, "hello", 2, composing=false))
  assert_eq(coord.take_guest_events(), [
    InputTextEvent(id=a, text="hello", edit_count=2),
  ])

  // delete_node and reset_for_reload clear composing_nodes.
  assert_false(coord.elements.deliver_input_text(a, "ka", 0, composing=true))
  assert_true(coord.elements.composing_nodes.contains(a))
  coord.delete_node(a)
  assert_false(coord.elements.composing_nodes.contains(a))

  assert_false(coord.elements.deliver_input_text(b, "ki", 0, composing=true))
  assert_true(coord.elements.composing_nodes.contains(b))
  coord.reset_for_reload()
  assert_false(coord.elements.composing_nodes.contains(b))
}

///|
test "registered CtrlTextField preserves composing, stale edit_count, disabled, and change events" {
  let drv = ImeStubDriver::new()
  let coord = FabricCoordinator::new(drv)
  let field = 20
  coord.create_node(field, Input)
  coord.insert_node(1, field)
  coord.elements.register_control(field, CtrlTextField)

  // Active composition suppresses events and blocks guest overwrite.
  assert_false(
    coord.elements.deliver_input_text(field, "ni", 0, composing=true),
  )
  assert_true(coord.elements.controls.get(field).unwrap().composing)
  assert_false(
    coord.elements.apply_guest_input_value(field, "override", 1, drv),
  )
  assert_eq(coord.take_guest_events(), [])

  // Counted commit emits both InputTextEvent and ComponentEvent("change").
  assert_true(
    coord.elements.deliver_input_text(field, "你好", 2, composing=false),
  )
  let ctrl = coord.elements.controls.get(field).unwrap()
  assert_false(ctrl.composing)
  assert_eq(ctrl.edit_count, 2)
  assert_eq(ctrl.text, "你好")
  assert_eq(coord.take_guest_events(), [
    InputTextEvent(id=field, text="你好", edit_count=2),
    ComponentEvent(
      root_id=field,
      name="change",
      checked=None,
      number=None,
      string_val=Some("你好"),
    ),
  ])

  // Stale edit_count is rejected without changing control state or emitting events.
  assert_false(
    coord.elements.deliver_input_text(field, "stale", 1, composing=false),
  )
  assert_eq(ctrl.edit_count, 2)
  assert_eq(ctrl.text, "你好")
  assert_eq(coord.take_guest_events(), [])

  // Newer guest programmatic write succeeds once composition has ended.
  assert_true(coord.elements.apply_guest_input_value(field, "guest", 3, drv))
  assert_eq(ctrl.edit_count, 3)
  assert_eq(ctrl.text, "guest")
  assert_eq(drv.patches.length(), 1)
  assert_eq(drv.patches[0].1.input_value, Some("guest"))

  // Disabled control drops text edits and preserves state.
  assert_true(
    coord.elements.set_prop(field, "disabled", ElementPropValue::bool(true)),
  )
  assert_false(
    coord.elements.deliver_input_text(field, "blocked", 4, composing=false),
  )
  assert_eq(ctrl.edit_count, 3)
  assert_eq(ctrl.text, "guest")
  assert_eq(coord.take_guest_events(), [])
}
