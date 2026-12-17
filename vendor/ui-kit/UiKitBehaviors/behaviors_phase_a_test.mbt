///|
test "OpenState handles uncontrolled, controlled, and dismiss reasons" {
  let st = @state.OpenState::new()
  assert_eq(st.is_open(), false)
  let t1 = st.toggle(reason=TriggerPress)
  assert_true(
    t1.changed && t1.next_open && t1.emit_open_change && !t1.emit_dismiss,
  )
  assert_eq(st.is_open(), true)

  let t2 = st.request(false, Cancel)
  assert_true(t2.changed && !t2.next_open && t2.emit_dismiss)
  assert_eq(st.is_open(), false)

  // Controlled mode never mutates internal state.
  let t3 = st.request(true, Agent, controlled=false)
  assert_true(t3.changed && t3.next_open && t3.emit_open_change)
  assert_eq(st.is_open(), false)
  assert_eq(st.is_open(controlled=true), true)
}

///|
test "PresenceState 4-phase lifecycle and reduce_motion skip" {
  let p = @state.PresenceState::new()
  assert_eq(p.is_mounted(), false)
  assert_eq(p.data_state(), "closed")

  assert_eq(p.sync(open=true), Starting)
  assert_true(p.is_mounted() && p.is_starting())
  assert_eq(p.data_state(), "open")
  assert_eq(p.on_enter_frame(), Open)

  assert_eq(p.sync(open=false), Ending)
  assert_true(p.is_mounted() && p.is_ending())
  assert_eq(p.data_state(), "closed")
  assert_eq(p.on_exit_complete(), Closed)
  assert_eq(p.is_mounted(), false)

  // Reduced motion jumps straight to Open / Closed.
  assert_eq(p.sync(open=true, reduce_motion=true), Open)
  assert_eq(p.sync(open=false, reduce_motion=true), Closed)
}

///|
test "overlay_place flips side and clamps within viewport margin" {
  // Anchor near bottom of 300px viewport -> flips from bottom to top.
  let res = @state.place_overlay(
    anchor=@state.OverlayRect::new(100.0, 260.0, 80.0, 30.0),
    popup_w=120.0,
    popup_h=100.0,
    viewport_w=400.0,
    viewport_h=300.0,
    side=Bottom,
    align=Start,
    offset=4.0,
    margin=8.0,
  )
  assert_eq(res.side, Top)
  assert_eq(res.y, 156.0)
  assert_eq(res.x, 100.0)

  // match_width adopts anchor width.
  let matched = @state.place_overlay(
    anchor=@state.OverlayRect::new(10.0, 20.0, 220.0, 32.0),
    popup_w=100.0,
    popup_h=80.0,
    viewport_w=400.0,
    viewport_h=300.0,
    match_width=true,
  )
  assert_eq(matched.width, 220.0)
}

///|
test "RovingFocus skips disabled items, wraps, and mirrors arrows in RTL" {
  let items = [
    @state.RovingItem::new("a"),
    @state.RovingItem::new("b", disabled=true),
    @state.RovingItem::new("c"),
  ]
  let rf = @state.RovingFocus::new(orientation=Horizontal, wrap=true)
  assert_true(rf.is_tab_stop("a", items))
  assert_eq(rf.handle_key("ArrowRight", items), Some("c"))
  assert_eq(rf.handle_key("ArrowRight", items), Some("a"))
  // RTL mirrors ArrowLeft -> next (skipping disabled "b" -> "c").
  assert_eq(rf.handle_key("ArrowLeft", items, rtl=true), Some("c"))
  assert_eq(rf.handle_key("Home", items), Some("a"))
  assert_eq(rf.handle_key("End", items), Some("c"))
}

///|
test "TypeaheadState prefix match, cycling, and timeout reset" {
  let items = [
    @state.TypeaheadItem::new("1", "Apple"),
    @state.TypeaheadItem::new("2", "Apricot", disabled=true),
    @state.TypeaheadItem::new("3", "Avocado"),
    @state.TypeaheadItem::new("4", "Banana"),
  ]
  let ta = @state.TypeaheadState::new(timeout_ms=500.0)
  assert_eq(ta.push("a", 100.0, items), Some("1"))
  // Repeated "a" cycles past disabled "2" to "3".
  assert_eq(ta.push("a", 200.0, items, current_id="1"), Some("3"))
  // After timeout, multi-char query "ap" resets cleanly and matches "Apple".
  assert_eq(ta.push("a", 900.0, items), Some("1"))
  assert_eq(ta.push("p", 950.0, items), Some("1"))
}

///|
test "KeyStroke resolves Apple mod, RTL direction, and editing gate" {
  let apple_env = @state.KeyEnv::new(apple=true, rtl=true)
  let win_env = @state.KeyEnv::new(apple=false, rtl=false)
  let cmd_k = @state.KeyStroke::parse("mod+k", apple=true)
  let ctrl_k = @state.KeyStroke::parse("mod+k", apple=false)
  assert_true(
    cmd_k.matches(@state.KeyEvent::new("k", meta=true, editing=true), apple_env),
  )
  assert_true(
    ctrl_k.matches(@state.KeyEvent::new("k", ctrl=true, editing=true), win_env),
  )
  // Unmodified non-Escape key is suppressed while editing under Auto.
  let plain_j = @state.KeyStroke::parse("j")
  assert_false(
    plain_j.matches(@state.KeyEvent::new("j", editing=true), win_env),
  )
  assert_true(
    plain_j.matches(
      @state.KeyEvent::new("j", editing=true),
      win_env,
      when_=Always,
    ),
  )
  // Directed ArrowRight mirrors to ArrowLeft in RTL.
  let right = @state.KeyStroke::parse("right")
  assert_true(
    right.matches(@state.KeyEvent::new("ArrowLeft"), apple_env, directed=true),
  )
}

///|
test "VirtualListModel Fenwick variable heights and visible_range" {
  let vl = @state.VirtualListModel::new(100, default_height=40.0)
  assert_eq(vl.total_height(), 4000.0)
  assert_eq(vl.offset_of(10), 400.0)
  vl.set_height(5, 100.0) // +60px
  assert_eq(vl.total_height(), 4060.0)
  assert_eq(vl.offset_of(6), 300.0)
  assert_eq(vl.index_at_offset(250.0), 5)
  let (s, e) = vl.visible_range(300.0, 200.0, overscan=2)
  assert_eq(s, 4)
  assert_eq(e, 13)
}
