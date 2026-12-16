///|
fn view_has_overflow_hit(view : @AppKit.NSView) -> Bool {
  overflow_hit_views.contains(view.as_object().raw_ptr().addr())
}

///|
test "Wave4 Issue 1: elevated z-20 dropdown inside grid cell paints above sibling API key cell and wins hitTest" {
  let win = make_vibrant_window(
    title="Wave4 Issue1",
    width=720.0,
    height=420.0,
    fit_screen=false,
  )
  let (surface, session) = mount_session(win)

  session.begin_batch()
  let grid = session.create_node(Grid)
  session.set_prop(grid, TestId("gal-forms-inputs"))
  session.set_class(grid, "w-[640px] p-4 grid grid-cols-2 gap-4 bg-white")

  let cell0 = session.create_node(VStack)
  session.set_prop(cell0, TestId("cell-workspace"))
  session.set_class(cell0, "flex flex-col gap-1.5")
  let tf0 = session.create_node(TextField)
  session.set_class(tf0, "h-9 bg-slate-100 rounded-md")

  let cell1 = session.create_node(VStack)
  session.set_prop(cell1, TestId("cell-region"))
  session.set_class(cell1, "flex flex-col gap-1.5")
  let rel = session.create_node(VStack)
  session.set_class(rel, "relative")
  let reg_btn = session.create_node(RowButton)
  session.set_prop(reg_btn, TestId("gal-region-btn"))
  session.set_class(reg_btn, "h-9 bg-slate-100 rounded-md")

  let cell2 = session.create_node(VStack)
  session.set_prop(cell2, TestId("cell-email"))
  session.set_class(cell2, "flex flex-col gap-1.5")
  let tf2 = session.create_node(TextField)
  session.set_class(tf2, "h-9 bg-slate-100 rounded-md")

  let cell3 = session.create_node(VStack)
  session.set_prop(cell3, TestId("cell-apikey"))
  session.set_class(cell3, "flex flex-col gap-1.5")
  let tf3 = session.create_node(TextField)
  session.set_prop(tf3, TestId("apikey-field"))
  session.set_class(tf3, "h-9 bg-slate-100 rounded-md")

  session.insert_before(session.root_node().id, grid)
  session.insert_before(grid, cell0)
  session.insert_before(cell0, tf0)
  session.insert_before(grid, cell1)
  session.insert_before(cell1, rel)
  session.insert_before(rel, reg_btn)
  session.insert_before(grid, cell2)
  session.insert_before(cell2, tf2)
  session.insert_before(grid, cell3)
  session.insert_before(cell3, tf3)
  session.end_batch()

  let grid_v = surface
    .view_of(surface.node_by_testid("gal-forms-inputs").unwrap())
    .unwrap()
  let cell1_v = surface
    .view_of(surface.node_by_testid("cell-region").unwrap())
    .unwrap()
  let cell3_v = surface
    .view_of(surface.node_by_testid("cell-apikey").unwrap())
    .unwrap()

  // Helper to locate a view's index in grid_v.subviews()
  fn subview_idx(parent : @AppKit.NSView, target : @AppKit.NSView) -> Int32 {
    let subs = parent.subviews()
    for i in 0..<subs.len() {
      let opt_v : @AppKit.NSView? = subs.get_as(i)
      if opt_v == Some(target) {
        return i
      }
    }
    -1
  }

  // Before popup opens, cell1 is behind cell3 (DOM order 1 < 3) and no container is marked overflowing.
  assert_true(subview_idx(grid_v, cell1_v) < subview_idx(grid_v, cell3_v))
  let cell0_v = surface
    .view_of(surface.node_by_testid("cell-workspace").unwrap())
    .unwrap()
  assert_false(view_has_overflow_hit(grid_v))
  assert_false(view_has_overflow_hit(cell0_v))
  assert_false(view_has_overflow_hit(cell1_v))
  assert_false(view_has_overflow_hit(cell3_v))

  // Mount gal-region-menu (`absolute z-20 top-full`) covering cell3 (API key) below it!
  session.begin_batch()
  let menu = session.create_node(VStack)
  session.set_prop(menu, TestId("gal-region-menu"))
  session.set_class(
    menu, "absolute z-20 top-full left-0 right-0 mt-1 h-[110px] bg-white rounded-lg shadow-lg",
  )
  session.insert_before(rel, menu)
  session.end_batch()

  // cell1 MUST now be painted AFTER (above) cell3 in AppKit subviews, and ONLY the
  // overflowing ancestor chain (cell1, grid) is in `overflow_hit_views` — non-overflowing
  // siblings (cell0, cell3) prune immediately on !in_bounds without scanning subviews!
  assert_true(subview_idx(grid_v, cell1_v) > subview_idx(grid_v, cell3_v))
  assert_true(view_has_overflow_hit(cell1_v))
  assert_true(view_has_overflow_hit(grid_v))
  assert_false(view_has_overflow_hit(cell0_v))
  assert_false(view_has_overflow_hit(cell3_v))

  let scans_before = overflow_hit_subview_scans.val
  assert_true(
    cell0_v.hit_test(@CoreFoundation.CGPoint::new(500.0, 500.0)) is None,
  )
  assert_eq(overflow_hit_subview_scans.val, scans_before)

  let menu_v = surface
    .view_of(surface.node_by_testid("gal-region-menu").unwrap())
    .unwrap()
  let apikey_v = surface
    .view_of(surface.node_by_testid("apikey-field").unwrap())
    .unwrap()

  // Hit-testing at the center of API key's frame MUST hit `gal-region-menu` (NOT API key)!
  let cv = win.content_view().unwrap()
  let apikey_center_in_win = view_point_in_window(apikey_v, 40.0, 18.0)
  let hit_open = cv.hit_test(cv.convert_point_from_view(apikey_center_in_win))
  assert_true(hit_open == Some(menu_v))

  // Unmount gal-region-menu -> DOM order restores cleanly, overflow_hit_views clears,
  // AND API key receives hitTest again!
  session.begin_batch()
  session.destroy_node(menu)
  session.end_batch()
  assert_true(subview_idx(grid_v, cell1_v) < subview_idx(grid_v, cell3_v))
  assert_false(view_has_overflow_hit(cell1_v))
  assert_false(view_has_overflow_hit(grid_v))
  let hit_closed = cv.hit_test(cv.convert_point_from_view(apikey_center_in_win))
  assert_true(hit_closed != Some(menu_v))

  session.dispose()
  surface.close()
}

///|
test "Wave4 Issue 2: scrolled chromeless RowButton drag +250px down clears hover immediately, emits 0 Press and 0 bounce on mouseUp" {
  let win = make_vibrant_window(
    title="Wave4 Issue2",
    width=1280.0,
    height=800.0,
    chromeless=true,
    fit_screen=false,
  )
  let (surface, session) = mount_session(win)
  let btn_events : Array[@UiHostCore.HostEvent] = []

  session.begin_batch()
  let sc = session.create_node(Scroll)
  session.set_prop(sc, TestId("repro-scroll"))
  session.set_class(sc, "w-full h-full flex flex-col")

  let top_spacer = session.create_node(VStack)
  session.set_class(top_spacer, "w-full h-[600px] shrink-0")

  let btn = session.create_node(RowButton)
  session.set_prop(btn, TestId("gal-btn"))
  session.set_class(
    btn, "w-[140px] h-[36px] shrink-0 bg-blue-600 rounded-lg hover:[translate:0_-2px] active:[translate:0_2px] active:[scale:0.97]",
  )
  session.set_event_listener(btn, Some(fn(ev) { btn_events.push(ev) }))

  let lbl = session.create_node(Label)
  session.set_prop(lbl, TestId("gal-btn-lbl"))
  session.set_prop(lbl, Text("Primary"))
  session.set_class(lbl, "text-sm text-white")

  let bot_spacer = session.create_node(VStack)
  session.set_class(bot_spacer, "w-full h-[900px] shrink-0")

  session.insert_before(session.root_node().id, sc)
  session.insert_before(sc, top_spacer)
  session.insert_before(sc, btn)
  session.insert_before(sc, bot_spacer)
  session.insert_before(btn, lbl)
  session.end_batch()

  win.display_if_needed()
  let sc_hid = surface.node_by_testid("repro-scroll").unwrap()
  let sc_node = surface.nodes.get(sc_hid).unwrap()
  let sv = sc_node.scroll_view.unwrap()
  let clip = sc_node.clip_view.unwrap()
  clip.scroll_to_point(@CoreFoundation.CGPoint::new(0.0, 400.0))
  sv.reflect_scrolled_clip_view(clip)

  let btn_hid = surface.node_by_testid("gal-btn").unwrap()
  let btn_node = surface.nodes.get(btn_hid).unwrap()
  let btn_v = btn_node.view
  let lbl_v = surface
    .view_of(surface.node_by_testid("gal-btn-lbl").unwrap())
    .unwrap()

  // Simulate hover entering button
  btn_node.is_hovered = true
  surface.hovered_nodes[btn_hid] = true
  surface.dispatch_event(btn_hid, Hover(true))
  assert_true((btn_v.layer().unwrap().transform().m42 - -2.0).abs() < 0.01)

  // Hit child Label inside button -> mouseDown -> drag +12px -> drag +50px -> drag +250px -> mouseUp
  let w_lbl = view_point_in_window(btn_v, 15.0, 18.0)
  let w_12 = @CoreFoundation.CGPoint::new(w_lbl.x, w_lbl.y - 12.0)
  let w_250 = @CoreFoundation.CGPoint::new(w_lbl.x, w_lbl.y - 250.0)
  let cv = win.content_view().unwrap()
  assert_true(cv.hit_test(cv.convert_point_from_view(w_lbl)) == Some(lbl_v))

  lbl_v
  .as_nsresponder()
  .mouse_down(
    make_test_mouse_event(
      @AppKit.NSEventType::left_mouse_down(),
      w_lbl,
      1.0,
      win,
    ),
  )
  assert_true(btn_node.is_pressed)

  // +12px drag stays within symmetric 14px desktop PressRect
  lbl_v
  .as_nsresponder()
  .mouse_dragged(
    make_test_mouse_event(
      @AppKit.NSEventType::left_mouse_dragged(),
      w_12,
      1.016,
      win,
    ),
  )
  assert_true(btn_node.is_pressed)
  assert_false(btn_events.contains(PressOut))

  // +250px straight down cancels press AND immediately clears hover to neutral (0, 0)
  lbl_v
  .as_nsresponder()
  .mouse_dragged(
    make_test_mouse_event(
      @AppKit.NSEventType::left_mouse_dragged(),
      w_250,
      1.032,
      win,
    ),
  )
  assert_false(btn_node.is_pressed)
  assert_false(btn_node.is_hovered)
  assert_true(btn_v.layer().unwrap().transform().m42.abs() < 0.01)
  // Verify Hover(false) fired BEFORE PressOut so there was no lift-to-hover flash!
  let mut hover_false_idx = -1
  let mut press_out_idx = -1
  for i in 0..<btn_events.length() {
    if btn_events[i] == Hover(false) {
      hover_false_idx = i
    } else if btn_events[i] == PressOut {
      press_out_idx = i
    }
  }
  assert_true(hover_false_idx >= 0 && press_out_idx > hover_false_idx)

  // mouseUp at +250px emits ZERO Press, ZERO PressIn, ZERO extra Hover events!
  let count_before_up = btn_events.length()
  lbl_v
  .as_nsresponder()
  .mouse_up(
    make_test_mouse_event(
      @AppKit.NSEventType::left_mouse_up(),
      w_250,
      1.048,
      win,
    ),
  )
  assert_eq(btn_events.length(), count_before_up)
  assert_false(btn_events.contains(Press))
  assert_false(btn_node.is_hovered)

  // Verify 27px below bottom edge of 36px button is now OUTSIDE tightened 14px desktop PressRect
  let w_27_below = @CoreFoundation.CGPoint::new(w_lbl.x, w_lbl.y - 45.0)
  let lp_27 = btn_v.convert_layer_point_from_view(w_27_below)
  assert_false(point_in_press_rect(btn_v, lp_27))

  session.dispose()
  surface.close()
}

///|
test "Wave4 Issue 3: Tab/Shift+Tab key-view loop skips disabled & parked views, supports tab_index, and wires NSAccessibility" {
  let win = make_vibrant_window(
    title="Wave4 Issue3",
    width=640.0,
    height=360.0,
    fit_screen=false,
  )
  let (surface, session) = mount_session(win)
  // Authoritative explicit key-view loop: autorecalculatesKeyViewLoop stays false
  // so window resize / setFrame never clobbers explicit DOM + tab_index order.
  assert_false(win.autorecalculates_key_view_loop())

  let ws_events : Array[@UiHostCore.HostEvent] = []
  let email_events : Array[@UiHostCore.HostEvent] = []

  session.begin_batch()
  let col = session.create_node(VStack)
  session.set_class(col, "w-full h-full p-4 gap-3 bg-white")

  let ws_tf = session.create_node(TextField)
  session.set_prop(ws_tf, TestId("tf-workspace"))
  session.set_prop(ws_tf, CustomProp("aria-label", Str("Workspace name")))
  session.set_class(ws_tf, "w-[220px] h-[32px]")
  session.set_event_listener(ws_tf, Some(fn(ev) { ws_events.push(ev) }))

  let region_btn = session.create_node(RowButton)
  session.set_prop(region_btn, TestId("ax-region-btn"))
  session.set_class(region_btn, "w-[220px] h-[32px] bg-slate-100 rounded-md")
  let region_lbl = session.create_node(Label)
  session.set_prop(region_lbl, Text("us-east · Virginia"))

  let email_tf = session.create_node(TextField)
  session.set_prop(email_tf, TestId("tf-email"))
  session.set_class(email_tf, "w-[220px] h-[32px]")
  session.set_event_listener(email_tf, Some(fn(ev) { email_events.push(ev) }))

  let apikey_tf = session.create_node(TextField)
  session.set_prop(apikey_tf, TestId("tf-apikey"))
  session.set_prop(apikey_tf, Disabled(true))
  session.set_class(apikey_tf, "w-[220px] h-[32px]")

  let parked_wrap = session.create_node(VStack)
  let parked_tf = session.create_node(TextField)
  session.set_prop(parked_tf, TestId("tf-parked"))
  session.set_class(parked_tf, "w-[220px] h-[32px]")

  // ARIA checkbox + tab nodes
  let aria_chk = session.create_node(RowButton)
  session.set_prop(aria_chk, TestId("ax-checkbox"))
  session.set_prop(aria_chk, CustomProp("role", Str("checkbox")))
  session.set_prop(aria_chk, CustomProp("aria-label", Str("Accept terms")))
  session.set_prop(aria_chk, CustomProp("aria-checked", Str("true")))

  let aria_tab = session.create_node(RowButton)
  session.set_prop(aria_tab, TestId("ax-tab"))
  session.set_prop(aria_tab, CustomProp("role", Str("tab")))
  session.set_prop(aria_tab, CustomProp("aria_label", Str("Gallery")))
  session.set_prop(aria_tab, CustomProp("aria_selected", Str("true")))

  let sw = session.create_node(Switch)
  session.set_prop(sw, TestId("ax-switch"))

  session.insert_before(session.root_node().id, col)
  session.insert_before(col, ws_tf)
  session.insert_before(col, region_btn)
  session.insert_before(region_btn, region_lbl)
  session.insert_before(col, email_tf)
  session.insert_before(col, apikey_tf)
  session.insert_before(col, parked_wrap)
  session.insert_before(parked_wrap, parked_tf)
  session.insert_before(col, aria_chk)
  session.insert_before(col, aria_tab)
  session.insert_before(col, sw)
  session.end_batch()

  // Park the keep_alive tab containing parked_tf!
  session.begin_batch()
  session.detach_node(parked_wrap)
  session.end_batch()

  let ws_hid = surface.node_by_testid("tf-workspace").unwrap()
  let email_hid = surface.node_by_testid("tf-email").unwrap()
  let apikey_hid = surface.node_by_testid("tf-apikey").unwrap()
  let parked_hid = surface.node_by_testid("tf-parked").unwrap()

  let ws_node = surface.nodes.get(ws_hid).unwrap()
  let email_node = surface.nodes.get(email_hid).unwrap()
  let apikey_node = surface.nodes.get(apikey_hid).unwrap()
  let parked_node = surface.nodes.get(parked_hid).unwrap()

  let ws_field = ws_node.field.unwrap().as_nsview()
  let email_field = email_node.field.unwrap().as_nsview()
  let apikey_field = apikey_node.field.unwrap().as_nsview()
  let parked_field = parked_node.field.unwrap().as_nsview()

  // Disabled API key and parked keep_alive input must NOT be valid key views.
  assert_false(apikey_field.can_become_key_view())
  assert_true(parked_field.next_valid_key_view() is None)

  // Next valid key view from Workspace name is Email (skipping Region RowButton, disabled API key, parked input)!
  assert_true(ws_field.next_valid_key_view() == Some(email_field))

  // Focusing Workspace name then invoking select_next_key_view moves focus straight to Email!
  assert_true(win.make_first_responder(Some(ws_field.as_nsresponder())))
  assert_eq(surface.focused_node, Some(ws_hid))
  assert_true(ws_events.contains(Focus(true)))

  // 1. Test REAL Tab keyDown on Workspace name's field editor -> moves directly to Email!
  match
    @AppKit.NSEvent::key_event_with_type(
      @AppKit.NSEventType::key_down(),
      location=@CoreFoundation.CGPoint::new(0.0, 0.0),
      modifier_flags=@Objc2Runtime.Bitflags::empty(),
      timestamp=5.0,
      window_number=win.window_number(),
      context=None,
      characters="\t",
      characters_ignoring_modifiers="\t",
      is_a_repeat=false,
      key_code=48,
    ) {
    Some(tab_ev) =>
      match win.first_responder() {
        Some(r) => r.key_down(tab_ev)
        None => fail("expected first responder on ws_field")
      }
    None => fail("failed to build Tab NSEvent")
  }
  assert_true(email_field.is_first_responder_or_field_editor())
  assert_eq(surface.focused_node, Some(email_hid))
  assert_true(ws_events.contains(Focus(false)))
  assert_true(email_events.contains(Focus(true)))

  // 2. Test REAL Shift+Tab (BackTab) keyDown on Email -> returns to Workspace name!
  assert_true(email_field.previous_valid_key_view() == Some(ws_field))
  match
    @AppKit.NSEvent::key_event_with_type(
      @AppKit.NSEventType::key_down(),
      location=@CoreFoundation.CGPoint::new(0.0, 0.0),
      modifier_flags=@AppKit.NSEventModifierFlags::shift(),
      timestamp=5.1,
      window_number=win.window_number(),
      context=None,
      characters="\u{19}",
      characters_ignoring_modifiers="\u{19}",
      is_a_repeat=false,
      key_code=48,
    ) {
    Some(btab_ev) =>
      match win.first_responder() {
        Some(r) => r.key_down(btab_ev)
        None => fail("expected first responder on email_field")
      }
    None => fail("failed to build Shift+Tab NSEvent")
  }
  assert_true(ws_field.is_first_responder_or_field_editor())
  assert_eq(surface.focused_node, Some(ws_hid))

  // 3. Also test select_key_view_following_view / select_key_view_preceding_view
  //    across a window resize!
  win.set_content_size(@CoreFoundation.CGSize::new(700.0, 380.0))
  win.select_key_view_following_view(ws_field)
  assert_true(email_field.is_first_responder_or_field_editor())
  assert_eq(surface.focused_node, Some(email_hid))
  win.select_key_view_preceding_view(email_field)
  assert_true(ws_field.is_first_responder_or_field_editor())
  assert_eq(surface.focused_node, Some(ws_hid))

  // Custom tab_index=0 view uses objc2@0.9.6 `set_can_become_key_view(Some(true))` to join Tab loop,
  // and positive tab_index=1 precedes tab_index=0 / default controls!
  let custom_hid = surface.node_by_testid("ax-region-btn").unwrap()
  let custom_node = surface.nodes.get(custom_hid).unwrap()
  let base_vis = @FabricStyle.NodeVisuals::default()
  let tab0_vis : @FabricStyle.NodeVisuals = {
    ..base_vis,
    view: { ..base_vis.view, tab_index: Some(0), },
  }
  surface.apply_visuals(
    custom_hid,
    tab0_vis,
    @FabricStyle.diff_visuals(None, tab0_vis).0,
  )
  surface.commit()
  assert_true(custom_node.view.can_become_key_view())
  assert_true(ws_field.next_valid_key_view() == Some(custom_node.view))
  assert_true(custom_node.view.next_valid_key_view() == Some(email_field))

  // Positive tab_index=1 moves custom_node ahead of default tab_index=0 controls:
  // loop becomes custom_node -> ws_field -> email_field -> custom_node!
  // Verify this explicit tab_index=1 order survives a subsequent window resize
  // (no AppKit auto-recalc clobber on setFrame / Tab)!
  let tab1_vis : @FabricStyle.NodeVisuals = {
    ..base_vis,
    view: { ..base_vis.view, tab_index: Some(1), },
  }
  surface.apply_visuals(
    custom_hid,
    tab1_vis,
    @FabricStyle.diff_visuals(Some(tab0_vis), tab1_vis).0,
  )
  surface.commit()
  let sw_hid = surface.node_by_testid("ax-switch").unwrap()
  let sw_ctrl = surface.nodes.get(sw_hid).unwrap().switch_.unwrap().as_nsview()
  let after_email = if sw_ctrl.can_become_key_view() {
    sw_ctrl
  } else {
    custom_node.view
  }
  assert_true(custom_node.view.next_valid_key_view() == Some(ws_field))
  assert_true(ws_field.next_valid_key_view() == Some(email_field))
  assert_true(email_field.next_valid_key_view() == Some(after_email))
  assert_true(sw_ctrl.next_valid_key_view() == Some(custom_node.view))

  // Resize window AFTER setting tab_index=1 -> key-view loop must NOT be clobbered!
  win.set_content_size(@CoreFoundation.CGSize::new(760.0, 400.0))
  assert_true(custom_node.view.next_valid_key_view() == Some(ws_field))
  assert_true(ws_field.next_valid_key_view() == Some(email_field))
  assert_true(email_field.next_valid_key_view() == Some(after_email))
  assert_true(sw_ctrl.next_valid_key_view() == Some(custom_node.view))
  win.select_key_view_following_view(custom_node.view)
  assert_true(ws_field.is_first_responder_or_field_editor())
  match
    @AppKit.NSEvent::key_event_with_type(
      @AppKit.NSEventType::key_down(),
      location=@CoreFoundation.CGPoint::new(0.0, 0.0),
      modifier_flags=@Objc2Runtime.Bitflags::empty(),
      timestamp=5.2,
      window_number=win.window_number(),
      context=None,
      characters="\t",
      characters_ignoring_modifiers="\t",
      is_a_repeat=false,
      key_code=48,
    ) {
    Some(tab_ev2) =>
      match win.first_responder() {
        Some(r) => r.key_down(tab_ev2)
        None => fail("expected first responder on ws_field after resize")
      }
    None => fail("failed to build Tab NSEvent")
  }
  assert_true(email_field.is_first_responder_or_field_editor())

  // tab_index=-1 removes custom_node from key view loop cleanly!
  let tab_neg_vis : @FabricStyle.NodeVisuals = {
    ..base_vis,
    view: { ..base_vis.view, tab_index: Some(-1), },
  }
  surface.apply_visuals(
    custom_hid,
    tab_neg_vis,
    @FabricStyle.diff_visuals(Some(tab1_vis), tab_neg_vis).0,
  )
  surface.commit()
  assert_false(custom_node.view.can_become_key_view())
  assert_true(ws_field.next_valid_key_view() == Some(email_field))

  // NSAccessibility assertions:
  // 1. RowButton automatically derives accessibilityLabel from child Label text!
  let region_ax = @AppKit.NSAccessibility::from_object(
    custom_node.view.as_object(),
  )
  assert_true(region_ax.is_accessibility_element())
  assert_eq(region_ax.accessibility_role(), Some("AXButton"))
  assert_eq(region_ax.accessibility_label(), Some("us-east · Virginia"))

  // 2. Explicit ARIA role + aria-label + aria-checked on checkbox RowButton
  let chk_v = surface
    .view_of(surface.node_by_testid("ax-checkbox").unwrap())
    .unwrap()
  let chk_ax = @AppKit.NSAccessibility::from_object(chk_v.as_object())
  assert_eq(chk_ax.accessibility_role(), Some("AXCheckBox"))
  assert_eq(chk_ax.accessibility_label(), Some("Accept terms"))
  assert_true(chk_ax.accessibility_value() is Some(_))

  // 3. Underscore `aria_label` / `aria_selected` (UiNativeReconciler format) on tab RowButton
  let tab_v = surface
    .view_of(surface.node_by_testid("ax-tab").unwrap())
    .unwrap()
  let tab_ax = @AppKit.NSAccessibility::from_object(tab_v.as_object())
  assert_eq(tab_ax.accessibility_role(), Some("AXRadioButton"))
  assert_eq(tab_ax.accessibility_label(), Some("Gallery"))
  assert_true(tab_ax.is_accessibility_selected())

  // 4. Wrapper containers (`TextField` host, `Switch` host) stay non-elements; inner controls carry aria-label & enabled
  let ws_host_ax = @AppKit.NSAccessibility::from_object(
    ws_node.view.as_object(),
  )
  assert_false(ws_host_ax.is_accessibility_element())
  let ws_field_ax = @AppKit.NSAccessibility::from_object(ws_field.as_object())
  assert_eq(ws_field_ax.accessibility_label(), Some("Workspace name"))
  assert_true(ws_field_ax.is_accessibility_enabled())
  let apikey_ax = @AppKit.NSAccessibility::from_object(apikey_field.as_object())
  assert_false(apikey_ax.is_accessibility_enabled())
  let sw_host = surface
    .view_of(surface.node_by_testid("ax-switch").unwrap())
    .unwrap()
  assert_false(
    @AppKit.NSAccessibility::from_object(sw_host.as_object()).is_accessibility_element(),
  )

  // 5. Clearing role / aria-selected / aria-label and recycling resets NSAccessibility cleanly!
  session.begin_batch()
  let ax_box = session.create_node(VStack)
  session.set_prop(ax_box, TestId("ax-reset-box"))
  session.set_prop(ax_box, CustomProp("role", Str("button")))
  session.set_prop(ax_box, CustomProp("aria-label", Str("Temp action")))
  session.set_prop(ax_box, CustomProp("aria-selected", Str("true")))
  session.insert_before(col, ax_box)
  session.end_batch()

  let ax_box_hid = surface.node_by_testid("ax-reset-box").unwrap()
  let ax_box_v = surface.view_of(ax_box_hid).unwrap()
  let ax_box_a11y = @AppKit.NSAccessibility::from_object(ax_box_v.as_object())
  assert_true(ax_box_a11y.is_accessibility_element())
  assert_eq(ax_box_a11y.accessibility_role(), Some("AXButton"))
  assert_eq(ax_box_a11y.accessibility_label(), Some("Temp action"))
  assert_true(ax_box_a11y.is_accessibility_selected())

  // Clear via remove_prop -> container returns to non-element with cleared role/label/selected
  session.begin_batch()
  session.remove_prop(ax_box, "custom:role")
  session.remove_prop(ax_box, "custom:aria-label")
  session.remove_prop(ax_box, "custom:aria-selected")
  session.end_batch()
  assert_false(ax_box_a11y.is_accessibility_element())
  assert_true(ax_box_a11y.accessibility_role() != Some("AXButton"))
  assert_true(ax_box_a11y.accessibility_label() is None)
  assert_false(ax_box_a11y.is_accessibility_selected())

  // Set again, recycle VStack via destroy_node + create_node -> zero leaked ARIA state!
  session.begin_batch()
  session.set_prop(ax_box, CustomProp("role", Str("button")))
  session.set_prop(ax_box, CustomProp("aria-label", Str("Leaked?")))
  session.set_prop(ax_box, CustomProp("aria-selected", Str("true")))
  session.end_batch()
  assert_true(ax_box_a11y.is_accessibility_element())
  session.begin_batch()
  session.destroy_node(ax_box)
  session.end_batch()
  session.begin_batch()
  let ax_box2 = session.create_node(VStack)
  session.set_prop(ax_box2, TestId("ax-reset-box-2"))
  session.insert_before(col, ax_box2)
  session.end_batch()
  assert_eq(surface.node_by_testid("ax-reset-box-2"), Some(ax_box_hid))
  assert_false(ax_box_a11y.is_accessibility_element())
  assert_true(ax_box_a11y.accessibility_role() != Some("AXButton"))
  assert_true(ax_box_a11y.accessibility_label() is None)
  assert_false(ax_box_a11y.is_accessibility_selected())

  session.dispose()
  surface.close()
}

///|
test "Wave4 Issue 4: live-scroll suppresses hover storms, O(1) press cancel, and opaque shadow mask elision" {
  let win = make_vibrant_window(
    title="Wave4 Issue4",
    width=480.0,
    height=320.0,
    fit_screen=false,
  )
  let (surface, session) = mount_session(win)
  let hover_events : Array[@UiHostCore.HostEvent] = []

  session.begin_batch()
  let sc = session.create_node(Scroll)
  session.set_prop(sc, TestId("s4-scroll"))
  session.set_class(sc, "w-full h-full flex flex-col gap-3 p-4")

  let hover_btn = session.create_node(RowButton)
  session.set_prop(hover_btn, TestId("s4-hover-btn"))
  session.set_class(
    hover_btn, "w-[180px] h-[40px] rounded-lg bg-white hover:bg-slate-100 shadow-lg",
  )
  session.set_event_listener(hover_btn, Some(fn(ev) { hover_events.push(ev) }))

  let translucent_card = session.create_node(VStack)
  session.set_prop(translucent_card, TestId("s4-translucent"))
  session.set_class(
    translucent_card, "w-[180px] h-[60px] rounded-lg bg-white/50 shadow-lg",
  )

  session.insert_before(session.root_node().id, sc)
  session.insert_before(sc, hover_btn)
  session.insert_before(sc, translucent_card)
  session.end_batch()

  // 1. Opaque shadow mask elision: opaque card has mask == None + shadow_bg_cover_layer at z=-2.0!
  let opaque_hid = surface.node_by_testid("s4-hover-btn").unwrap()
  let opaque_node = surface.nodes.get(opaque_hid).unwrap()
  assert_true(opaque_node.bg_opaque)
  assert_true(opaque_node.outer_shadow_layer.unwrap().mask() is None)
  let cov = opaque_node.shadow_bg_cover_layer.unwrap()
  assert_eq(cov.z_position(), -2.0)

  // Translucent card keeps the even-odd knockout mask (and has no cover layer)!
  let trans_hid = surface.node_by_testid("s4-translucent").unwrap()
  let trans_node = surface.nodes.get(trans_hid).unwrap()
  assert_false(trans_node.bg_opaque)
  assert_true(trans_node.outer_shadow_layer.unwrap().mask() is Some(_))
  assert_true(trans_node.shadow_bg_cover_layer is None)

  // Reducing opacity on the opaque node dynamically restores the knockout mask!
  session.set_prop(hover_btn, Opacity(0.5))
  assert_false(opaque_node.bg_opaque)
  assert_true(opaque_node.outer_shadow_layer.unwrap().mask() is Some(_))
  assert_true(opaque_node.shadow_bg_cover_layer is None)
  session.set_prop(hover_btn, Opacity(1.0))
  assert_true(opaque_node.bg_opaque)
  assert_true(opaque_node.outer_shadow_layer.unwrap().mask() is None)
  assert_true(opaque_node.shadow_bg_cover_layer is Some(_))

  // 2. Live scroll suppresses hover storms and clears active hover immediately!
  opaque_node.is_hovered = true
  surface.hovered_nodes[opaque_hid] = true
  surface.dispatch_event(opaque_hid, Hover(true))
  hover_events.clear()

  let sc_hid = surface.node_by_testid("s4-scroll").unwrap()
  let sv = surface.nodes.get(sc_hid).unwrap().scroll_view.unwrap()
  let start_note = @AppKit.ns_scroll_view_will_start_live_scroll_notification().unwrap_or(
    "NSScrollViewWillStartLiveScrollNotification",
  )
  let end_note = @AppKit.ns_scroll_view_did_end_live_scroll_notification().unwrap_or(
    "NSScrollViewDidEndLiveScrollNotification",
  )
  @Foundation.NSNotificationCenter::default_center().post_notification_name(
    start_note,
    object=sv.as_nsobject(),
  )
  assert_eq(surface.active_live_scrolls, 1)
  assert_false(opaque_node.is_hovered)
  assert_true(hover_events.contains(Hover(false)))

  // O(1) active press count is 0 when idle.
  assert_eq(active_interactive_press_count.val, 0)
  cancel_all_interactive_presses()

  // End live scroll decrements active_live_scrolls cleanly back to 0.
  @Foundation.NSNotificationCenter::default_center().post_notification_name(
    end_note,
    object=sv.as_nsobject(),
  )
  assert_eq(surface.active_live_scrolls, 0)

  session.dispose()
  surface.close()
}

///|
test "Wave4 Issue 5: AppKit window resize updates device hub dimensions and triggers responsive breakpoint relayout" {
  let win = make_vibrant_window(
    title="Wave4 Issue5",
    width=1280.0,
    height=720.0,
    min_width=400.0,
    min_height=300.0,
    fit_screen=false,
  )
  let hub = @UiHostCore.HostDeviceHub::new()
  let (surface, session) = mount_session(win, device_hub=hub)

  session.begin_batch()
  let grid = session.create_node(Grid)
  session.set_prop(grid, TestId("r5-grid"))
  session.set_class(grid, "w-full grid grid-cols-1 sm:grid-cols-2 gap-4 p-4")
  let c1 = session.create_node(VStack)
  session.set_prop(c1, TestId("r5-c1"))
  session.set_class(c1, "h-[40px] bg-white")
  let c2 = session.create_node(VStack)
  session.set_prop(c2, TestId("r5-c2"))
  session.set_class(c2, "h-[40px] bg-white")
  session.insert_before(session.root_node().id, grid)
  session.insert_before(grid, c1)
  session.insert_before(grid, c2)
  session.end_batch()

  // At 1280px (>= 640px `sm:`), c1 and c2 are side-by-side (same Y).
  let f1_wide = surface.frame_by_testid("r5-c1").unwrap()
  let f2_wide = surface.frame_by_testid("r5-c2").unwrap()
  assert_true((f1_wide.y - f2_wide.y).abs() < 1.0)
  assert_true(f2_wide.x > f1_wide.x + 100.0)

  // Resize window within same breakpoint (1280 -> 1320): stays 2-column and updates hub dims!
  win.set_content_size(@CoreFoundation.CGSize::new(1320.0, 720.0))
  assert_true((hub.state().dimensions.width - 1320.0).abs() < 1.0)
  let f1_mid = surface.frame_by_testid("r5-c1").unwrap()
  let f2_mid = surface.frame_by_testid("r5-c2").unwrap()
  assert_true((f1_mid.y - f2_mid.y).abs() < 1.0)

  // Resize window across `sm` breakpoint (1320 -> 500): collapses to 1-column (c2 stacked below c1)!
  win.set_content_size(@CoreFoundation.CGSize::new(500.0, 720.0))
  assert_true((hub.state().dimensions.width - 500.0).abs() < 1.0)
  let f1_narrow = surface.frame_by_testid("r5-c1").unwrap()
  let f2_narrow = surface.frame_by_testid("r5-c2").unwrap()
  assert_true(f2_narrow.y > f1_narrow.y + 30.0)

  session.dispose()
  surface.close()
}

///|
test "text measure cache scales to 900+ distinct labels without thrashing and short-circuits unconstrained fits" {
  let surface = AppKitSurface::new_headless(width=800.0, height=600.0)
  let session = @UiHost.UiHostSession::new(surface.host_ops())
  surface.trim_caches()

  // 1. Short-circuit unconstrained fits on wrapping Paragraphs:
  //    Measure unconstrained (None), then narrower widths that still fit (400, 300).
  //    Only the first measurement should miss the AppKit text cache.
  session.begin_batch()
  let p = session.create_node(Paragraph)
  session.set_prop(p, TestId("tm-short-wrap"))
  session.set_prop(p, Text("Short label"))
  session.set_class(p, "text-[14px]")
  session.insert_before(session.root_node().id, p)
  session.end_batch()

  surface.trim_caches()
  let (_, m0) = surface.text_measure_cache_stats()
  let p_hid = surface.node_by_testid("tm-short-wrap").unwrap()
  let sz_un = surface.measure_leaf(p_hid, None, None)
  let (_, m1) = surface.text_measure_cache_stats()
  assert_eq(m1, m0 + 1L)
  let sz_400 = surface.measure_leaf(p_hid, Some(400.0), None)
  let sz_300 = surface.measure_leaf(p_hid, Some(300.0), None)
  assert_eq(sz_400, sz_un)
  assert_eq(sz_300, sz_un)
  let (_, m2) = surface.text_measure_cache_stats()
  assert_eq(m2, m1)

  // 2. 950 distinct labels (> old 512 half-cap): measuring all 950 twice should
  //    incur only 950 misses (zero second-pass thrashing).
  surface.trim_caches()
  let (_, mb0) = surface.text_measure_cache_stats()
  session.begin_batch()
  let ids : Array[Int32] = []
  for i in 0..<950 {
    let lbl = session.create_node(Paragraph)
    session.set_prop(lbl, TestId("tm-950-\{i}"))
    session.set_prop(lbl, Text("Distinct item #\{i}"))
    session.set_class(lbl, "text-[13px]")
    session.insert_before(session.root_node().id, lbl)
    ids.push(lbl)
  }
  session.end_batch()
  let (_, mb1) = surface.text_measure_cache_stats()
  // Re-measure all 950 via a second set of nodes with identical text (cross-node cache).
  session.begin_batch()
  for i in 0..<950 {
    let lbl2 = session.create_node(Paragraph)
    session.set_prop(lbl2, TestId("tm-950-dup-\{i}"))
    session.set_prop(lbl2, Text("Distinct item #\{i}"))
    session.set_class(lbl2, "text-[13px]")
    session.insert_before(session.root_node().id, lbl2)
  }
  session.end_batch()
  let (hb2, mb2) = surface.text_measure_cache_stats()
  assert_eq(mb2, mb1)
  assert_true(hb2 >= 950L)
  assert_true(mb1 - mb0 <= 1900L)

  session.dispose()
  surface.close()
}

///|
test "Wave4.2 regression: click_through_window_testid flushes scroll CALayer geometry after scroll_rect_to_visible" {
  let win = make_vibrant_window(
    title="Wave4.2 ScrollClick",
    width=640.0,
    height=480.0,
    chromeless=true,
    fit_screen=false,
  )
  let (surface, session) = mount_session(win)
  let btn_events : Array[@UiHostCore.HostEvent] = []

  session.begin_batch()
  let sc = session.create_node(Scroll)
  session.set_prop(sc, TestId("scroll-click-sv"))
  session.set_class(sc, "w-full h-full flex flex-col")

  let btn = session.create_node(RowButton)
  session.set_prop(btn, TestId("top-btn"))
  session.set_class(btn, "w-[140px] h-[36px] shrink-0 bg-blue-600 rounded-lg")
  session.set_event_listener(btn, Some(fn(ev) { btn_events.push(ev) }))

  let spacer = session.create_node(VStack)
  session.set_class(spacer, "w-full h-[2400px] shrink-0")

  session.insert_before(session.root_node().id, sc)
  session.insert_before(sc, btn)
  session.insert_before(sc, spacer)
  session.end_batch()

  win.display_if_needed()
  let sc_hid = surface.node_by_testid("scroll-click-sv").unwrap()
  let sc_node = surface.nodes.get(sc_hid).unwrap()
  let sv = sc_node.scroll_view.unwrap()
  let clip = sc_node.clip_view.unwrap()
  clip.scroll_to_point(@CoreFoundation.CGPoint::new(0.0, 2000.0))
  sv.reflect_scrolled_clip_view(clip)
  win.display_if_needed()

  assert_true(surface.click_through_window_testid("top-btn"))
  assert_true(btn_events.contains(Press))

  session.dispose()
  surface.close()
}

///|
test "Wave4.2 regression: scroll_into_view does not replay stale pending_reveals across click_through_window_testid" {
  let win = make_vibrant_window(
    title="Wave4.2 StaleReveal",
    width=640.0,
    height=480.0,
    chromeless=true,
    fit_screen=false,
  )
  let (surface, session) = mount_session(win)
  let btn_events : Array[@UiHostCore.HostEvent] = []

  session.begin_batch()
  let sc = session.create_node(Scroll)
  session.set_prop(sc, TestId("stale-reveal-sv"))
  session.set_class(sc, "w-full h-full flex flex-col")

  let btn = session.create_node(RowButton)
  session.set_prop(btn, TestId("top-btn"))
  session.set_class(
    btn, "w-[140px] h-[36px] shrink-0 bg-blue-600 rounded-lg active:[translate:0_2px]",
  )
  session.set_event_listener(btn, Some(fn(ev) { btn_events.push(ev) }))

  let spacer = session.create_node(VStack)
  session.set_class(spacer, "w-full h-[2400px] shrink-0")

  let bottom = session.create_node(VStack)
  session.set_prop(bottom, TestId("bottom-target"))
  session.set_class(bottom, "w-full h-[120px] shrink-0 bg-slate-200")

  session.insert_before(session.root_node().id, sc)
  session.insert_before(sc, btn)
  session.insert_before(sc, spacer)
  session.insert_before(sc, bottom)
  session.end_batch()

  win.display_if_needed()
  let res = session.run_op("scroll_into_view", target_id=bottom, arg=Str("16"))
  assert_eq(res, Ok(Str("true")))
  assert_false(surface.pending_reveals.is_empty())

  assert_true(surface.click_through_window_testid("top-btn"))
  assert_true(btn_events.contains(Press))
  assert_true(surface.pending_reveals.is_empty())

  session.dispose()
  surface.close()
}

///|
test "AXPress: RowButton accessibilityPerformPress and Space keyDown emit Press" {
  let win = make_vibrant_window(
    title="AXPress",
    width=640.0,
    height=360.0,
    fit_screen=false,
  )
  let (surface, session) = mount_session(win)
  let btn_events : Array[@UiHostCore.HostEvent] = []

  session.begin_batch()
  let col = session.create_node(VStack)
  session.set_class(col, "w-full h-full p-4 gap-3 bg-white")
  let btn = session.create_node(RowButton)
  session.set_prop(btn, TestId("ax-press-btn"))
  session.set_class(btn, "w-[220px] h-[32px] bg-slate-100 rounded-md")
  session.set_event_listener(btn, Some(fn(ev) { btn_events.push(ev) }))
  let lbl = session.create_node(Label)
  session.set_prop(lbl, Text("Press me"))
  session.insert_before(session.root_node().id, col)
  session.insert_before(col, btn)
  session.insert_before(btn, lbl)
  session.end_batch()

  // Assistive-tech activation path: the custom interactive view must
  // answer accessibilityPerformPress by synthesizing a press cycle.
  let btn_view = surface
    .view_of(surface.node_by_testid("ax-press-btn").unwrap())
    .unwrap()
  let ax = @AppKit.NSAccessibility::from_object(btn_view.as_object())
  assert_true(ax.accessibility_perform_press())
  assert_true(btn_events.contains(Press))

  // Keyboard activation: focused RowButton + Space keyDown presses too.
  btn_events.clear()
  ignore(win.make_first_responder(Some(btn_view.as_nsresponder())))
  match
    @AppKit.NSEvent::key_event_with_type(
      @AppKit.NSEventType::key_down(),
      location=@CoreFoundation.CGPoint::new(0.0, 0.0),
      modifier_flags=@Objc2Runtime.Bitflags::empty(),
      timestamp=5.0,
      window_number=win.window_number(),
      context=None,
      characters=" ",
      characters_ignoring_modifiers=" ",
      is_a_repeat=false,
      key_code=49,
    ) {
    Some(space_ev) => btn_view.as_nsresponder().key_down(space_ev)
    None => fail("failed to build Space NSEvent")
  }
  assert_true(btn_events.contains(Press))

  session.dispose()
  surface.close()
}

///|
test "Wave4D AppKitNodeTable dense + sparse spillover get/set/remove/each" {
  let table = AppKitNodeTable::new()
  let dummy = make_flipped_container_view()
  let n0 = make_base_node(0, Root, dummy)
  let n42 = make_base_node(42, VStack, dummy)
  let n16383 = make_base_node(16383, Label, dummy)
  let n16384 = make_base_node(16384, Label, dummy)
  let n20000 = make_base_node(20000, VStack, dummy)
  let nneg = make_base_node(-1, Spacer, dummy)

  assert_eq(table.length(), 0)
  assert_true(table.get(0) is None)
  table.set(0, n0)
  table.set(42, n42)
  table.set(16383, n16383)
  table.set(16384, n16384)
  table.set(20000, n20000)
  table.set(-1, nneg)
  assert_eq(table.length(), 6)

  // Overwrite existing dense + sparse keys preserves count.
  table.set(42, make_base_node(42, HStack, dummy))
  table.set(16384, make_base_node(16384, HStack, dummy))
  assert_eq(table.length(), 6)

  assert_eq(table.get(0).unwrap().kind, Root)
  assert_eq(table.get(42).unwrap().kind, HStack)
  assert_eq(table.get(16383).unwrap().kind, Label)
  assert_eq(table.get(16384).unwrap().kind, HStack)
  assert_eq(table.get(20000).unwrap().kind, VStack)
  assert_eq(table.get(-1).unwrap().kind, Spacer)
  assert_true(table.get(9999) is None)

  let seen : Array[Int32] = []
  table.each(fn(id, _) { seen.push(id) })
  assert_eq(seen.length(), 6)
  assert_true(seen.contains(0))
  assert_true(seen.contains(42))
  assert_true(seen.contains(16383))
  assert_true(seen.contains(16384))
  assert_true(seen.contains(20000))
  assert_true(seen.contains(-1))

  // Remove existing and missing keys.
  table.remove(9999)
  table.remove(99999)
  assert_eq(table.length(), 6)
  table.remove(42)
  table.remove(16384)
  table.remove(-1)
  assert_eq(table.length(), 3)
  assert_true(table.get(42) is None)
  assert_true(table.get(16384) is None)
  assert_true(table.get(-1) is None)
  assert_true(table.get(16383) is Some(_))
}

///|
test "Wave4D smart overflow_hit dirty filter handles child move and parent shrink transitions" {
  let surface = AppKitSurface::new_headless(width=400.0, height=300.0)
  let box = surface.create_node(VStack)
  let child = surface.create_node(VStack)
  surface.insert_before(0, box, None)
  surface.insert_before(box, child, None)

  let clipped_box = surface.create_node(VStack)
  let clipped_child = surface.create_node(VStack)
  surface.nodes.get(clipped_box).unwrap().clips_to_bounds = true
  surface.insert_before(0, clipped_box, None)
  surface.insert_before(clipped_box, clipped_child, None)

  // Initial inside-bounds layout: both stay false.
  surface.set_frame(box, 0.0, 0.0, 100.0, 100.0)
  surface.set_frame(child, 10.0, 10.0, 40.0, 40.0)
  surface.set_frame(clipped_box, 120.0, 0.0, 100.0, 100.0)
  surface.set_frame(clipped_child, 10.0, 10.0, 200.0, 200.0)
  surface.commit()
  let box_node = surface.nodes.get(box).unwrap()
  let clipped_node = surface.nodes.get(clipped_box).unwrap()
  assert_false(box_node.has_overflow_hit_descendant)
  assert_false(view_has_overflow_hit(box_node.view))
  assert_false(clipped_node.has_overflow_hit_descendant)
  assert_false(view_has_overflow_hit(clipped_node.view))

  // 1) Child moves outside parent -> false -> true.
  surface.set_frame(child, 80.0, 10.0, 50.0, 40.0)
  surface.commit()
  assert_true(box_node.has_overflow_hit_descendant)
  assert_true(view_has_overflow_hit(box_node.view))

  // 2) Child moves back inside parent -> true -> false.
  surface.set_frame(child, 10.0, 10.0, 40.0, 40.0)
  surface.commit()
  assert_false(box_node.has_overflow_hit_descendant)
  assert_false(view_has_overflow_hit(box_node.view))

  // 3) Parent shrinks smaller than child -> false -> true.
  surface.set_frame(box, 0.0, 0.0, 30.0, 100.0)
  surface.commit()
  assert_true(box_node.has_overflow_hit_descendant)
  assert_true(view_has_overflow_hit(box_node.view))

  // 4) Parent grows back larger than child -> true -> false.
  surface.set_frame(box, 0.0, 0.0, 100.0, 100.0)
  surface.commit()
  assert_false(box_node.has_overflow_hit_descendant)
  assert_false(view_has_overflow_hit(box_node.view))

  // Clipping parent stays false throughout.
  surface.set_frame(clipped_box, 120.0, 0.0, 20.0, 20.0)
  surface.commit()
  assert_false(clipped_node.has_overflow_hit_descendant)
  assert_false(view_has_overflow_hit(clipped_node.view))

  surface.close()
}

///|
test "Wave4E [P0-1][P1-1] batched auxiliary subview teardown before commit and double-buffered flush safety" {
  let surface = AppKitSurface::new_headless(width=400.0, height=300.0)
  let box = surface.create_node(VStack)
  surface.insert_before(0, box, None)
  surface.set_frame(box, 0.0, 0.0, 120.0, 80.0)
  surface.commit()

  surface.set_prop(box, CornerRadius(12.0))
  surface.set_prop(box, Surface(Card))
  surface.set_prop(box, Border(true))
  let node = surface.nodes.get(box).unwrap()
  assert_true(node.backdrop_view is Some(_))
  assert_true(node.border_box is Some(_))

  surface.set_frame(box, 0.0, 0.0, 160.0, 96.0)
  let cc = make_flipped_container_view()
  surface.queue_batched_frame(cc, 0.0, 0.0, 160.0, 96.0, true)
  let queued = surface.batch_frame_len
  assert_true(queued >= 4)
  assert_true(surface.batch_frame_refs[0] is Some(_))

  // Tear down auxiliary views BEFORE commit() while raw pointers remain queued.
  surface.set_prop(box, Surface(None))
  surface.set_prop(box, Border(false))
  assert_true(node.backdrop_view is None)
  assert_true(node.border_box is None)

  surface.commit()
  assert_eq(surface.batch_frame_len, 0)
  for i in 0..<queued {
    assert_true(surface.batch_frame_scratch_refs[i] is None)
  }

  surface.close()
}

///|
test "Wave4E [P1-3] TranslateX/TranslateY updates parent overflow_hit_descendant (false -> true -> false)" {
  let surface = AppKitSurface::new_headless(width=400.0, height=300.0)
  let parent = surface.create_node(VStack)
  let child = surface.create_node(VStack)
  surface.insert_before(0, parent, None)
  surface.insert_before(parent, child, None)
  surface.set_frame(parent, 0.0, 0.0, 100.0, 100.0)
  surface.set_frame(child, 10.0, 10.0, 40.0, 40.0)
  surface.commit()

  let p_node = surface.nodes.get(parent).unwrap()
  assert_false(p_node.has_overflow_hit_descendant)
  assert_false(view_has_overflow_hit(p_node.view))

  surface.set_prop(child, TranslateX(80.0))
  assert_true(p_node.has_overflow_hit_descendant)
  assert_true(view_has_overflow_hit(p_node.view))

  surface.set_prop(child, TranslateX(0.0))
  assert_false(p_node.has_overflow_hit_descendant)
  assert_false(view_has_overflow_hit(p_node.view))

  surface.set_prop(child, TranslateY(-20.0))
  assert_true(p_node.has_overflow_hit_descendant)
  assert_true(view_has_overflow_hit(p_node.view))

  surface.set_prop(child, TranslateY(0.0))
  assert_false(p_node.has_overflow_hit_descendant)
  assert_false(view_has_overflow_hit(p_node.view))

  surface.close()
}

///|
test "Wave4E [P1-4][P2-3] AppKitTextMeasureKey distinguishes text_decoration & label_align and floors avail_w_q" {
  let surface = AppKitSurface::new_headless(width=400.0, height=300.0)
  let lbl = surface.create_node(Label)
  surface.set_prop(lbl, Text("Sample"))
  let node = surface.nodes.get(lbl).unwrap()

  node.text_decoration = 0
  node.label_align = @AppKit.NSTextAlignment::left()
  let k_plain = build_text_measure_key(node, false, false, 10.04125, 2.0)
  assert_eq(k_plain.avail_w_q, 160L)

  node.text_decoration = 1
  let k_ul = build_text_measure_key(node, false, false, 10.04125, 2.0)
  node.text_decoration = 2
  let k_strike = build_text_measure_key(node, false, false, 10.04125, 2.0)
  node.text_decoration = 0
  node.label_align = appkit_text_alignment_center()
  let k_center = build_text_measure_key(node, false, false, 10.04125, 2.0)
  node.label_align = appkit_text_alignment_right()
  let k_right = build_text_measure_key(node, false, false, 10.04125, 2.0)

  assert_true(k_plain != k_ul)
  assert_true(k_plain != k_strike)
  assert_true(k_ul != k_strike)
  assert_true(k_plain != k_center)
  assert_true(k_plain != k_right)
  assert_true(k_center != k_right)

  surface.close()
}

///|
test "Wave4E [P1-5] width-bracket skipped when text_max_lines > 1 and trailing spaces do not poison unwrapped cache" {
  let surface = AppKitSurface::new_headless(width=400.0, height=300.0)
  let lbl = surface.create_node(Label)
  let node = surface.nodes.get(lbl).unwrap()

  label_measures_store(node, 200.0, 120.0, 32.0, false)
  node.text_max_lines = 0
  assert_eq(label_measures_lookup(node, 150.0), Some((120.0, 32.0)))
  node.text_max_lines = 2
  assert_eq(label_measures_lookup(node, 150.0), None)
  assert_eq(label_measures_lookup(node, 200.0), Some((120.0, 32.0)))

  // Clamped trailing whitespace at avail=35 must not poison unconstrained width.
  let lbl2 = surface.create_node(Paragraph)
  surface.set_prop(lbl2, Text("Hello   "))
  let node2 = surface.nodes.get(lbl2).unwrap()
  let (cw, _) = measure_static_label(surface, node2, Some(35.0))
  assert_true(cw <= 35.5)
  assert_true(node2.unwrapped_w < 0.0)
  let (uw, _) = measure_static_label(surface, node2, None)
  assert_true(uw > 36.0)

  surface.close()
}

///|
test "Wave4E [P1-6] ImageFit(Cover) invalidates last_applied_eff_radius" {
  let surface = AppKitSurface::new_headless(width=400.0, height=300.0)
  let img = surface.create_node(Image)
  surface.insert_before(0, img, None)
  surface.set_frame(img, 0.0, 0.0, 80.0, 80.0)
  surface.commit()

  let node = surface.nodes.get(img).unwrap()
  node.last_applied_eff_radius = 8.0
  surface.set_prop(img, ImageFit(Cover))
  assert_eq(node.image_fit, @UiHostCore.ImageFit::Cover)
  assert_eq(node.last_applied_eff_radius, 0.0)

  surface.close()
}

///|
test "Wave4E [P2-2] free_node_ids recycles destroyed IDs inside dense table" {
  let surface = AppKitSurface::new_headless(width=400.0, height=300.0)
  for _ in 0..<100 {
    let id = surface.create_node(VStack)
    assert_true(id > 0 && id < APPKIT_NODE_TABLE_DENSE_CAP)
    surface.destroy_node(id)
  }
  assert_true(surface.next_node_id.val <= 4)
  assert_true(surface.nodes.sparse.is_empty())
  assert_true(surface.nodes.dense.length() <= 2)

  surface.close()
}

///|
test "Wave5A [P3] two-sided multi-line width bracket hits both growing and shrinking inside [w, upper)" {
  let surface = AppKitSurface::new_headless(width=400.0, height=300.0)
  let p = surface.create_node(Paragraph)
  surface.set_prop(
    p,
    Text("The quick brown fox jumps over the lazy dog in a crisp layout."),
  )
  let node = surface.nodes.get(p).unwrap()

  let (w0, h0) = measure_static_label(surface, node, Some(180.0))
  assert_true(node.last_wrap_upper > 180.0)
  assert_true(w0 <= 180.0)

  // Clear cross-node surface cache so hits must come from node's two-sided bracket.
  surface.text_measure_hot.clear()
  surface.text_measure_warm.clear()

  let mid_shrink = (w0 + 180.0) * 0.5
  if mid_shrink >= w0 {
    let hit_s = label_measures_lookup(node, mid_shrink)
    assert_eq(hit_s, Some((w0, h0)))
  }
  let mid_grow = 180.0 + (node.last_wrap_upper - 180.0) * 0.5
  let hit_g = label_measures_lookup(node, mid_grow)
  assert_eq(hit_g, Some((w0, h0)))

  // Beyond upper bound misses node bracket.
  assert_eq(label_measures_lookup(node, node.last_wrap_upper + 0.5), None)

  // text_max_lines > 1 opts out of bracket shortcut as required.
  node.text_max_lines = 2
  assert_eq(label_measures_lookup(node, mid_grow), None)

  surface.close()
}

///|
test "Wave5A [P4] has_key_view_link lifecycle and detach_node overflow_hit fast skip" {
  let surface = AppKitSurface::new_headless(width=400.0, height=300.0)
  let parent = surface.create_node(VStack)
  let b1 = surface.create_node(Button)
  let b2 = surface.create_node(Button)
  let box = surface.create_node(VStack)
  surface.insert_before(0, parent, None)
  surface.insert_before(parent, b1, None)
  surface.insert_before(parent, b2, None)
  surface.insert_before(parent, box, None)
  surface.commit()

  let nb1 = surface.nodes.get(b1).unwrap()
  let nb2 = surface.nodes.get(b2).unwrap()
  let nbox = surface.nodes.get(box).unwrap()
  assert_true(nb1.has_key_view_link)
  assert_true(nb2.has_key_view_link)
  assert_false(nbox.has_key_view_link)

  // Detaching non-overflowing child leaves parent overflow_hit false;
  // detaching overflowing child clears parent overflow_hit.
  surface.set_frame(parent, 0.0, 0.0, 100.0, 100.0)
  surface.set_frame(b1, 0.0, 0.0, 50.0, 30.0)
  surface.set_frame(box, 80.0, 0.0, 50.0, 30.0)
  surface.commit()
  let nparent = surface.nodes.get(parent).unwrap()
  assert_true(nparent.has_overflow_hit_descendant)

  surface.detach_node(b1)
  assert_false(nb1.has_key_view_link)
  assert_true(nparent.has_overflow_hit_descendant)

  surface.detach_node(box)
  assert_false(nparent.has_overflow_hit_descendant)

  surface.destroy_node(b2)
  assert_false(surface.nodes.get(b2) is Some(_))

  surface.close()
}

///|
test "Wave5C [P2-1]: cross-node text_measure_hot preserves wrap_upper bracket for identical siblings" {
  let surface = AppKitSurface::new_headless(width=400.0, height=300.0)
  let text = "The quick brown fox jumps over the lazy dog in a crisp layout."
  let p1 = surface.create_node(Paragraph)
  surface.set_prop(p1, Text(text))
  let n1 = surface.nodes.get(p1).unwrap()
  let (w1, h1) = measure_static_label(surface, n1, Some(180.0))
  assert_true(n1.last_wrap_upper > 180.0)

  let p2 = surface.create_node(Paragraph)
  surface.set_prop(p2, Text(text))
  let n2 = surface.nodes.get(p2).unwrap()
  let (w2, h2) = measure_static_label(surface, n2, Some(180.0))
  assert_eq((w2, h2), (w1, h1))
  assert_eq(n2.last_wrap_upper, n1.last_wrap_upper)
  let mid_grow = 180.0 + (n2.last_wrap_upper - 180.0) * 0.5
  assert_eq(label_measures_lookup(n2, mid_grow), Some((w2, h2)))

  surface.close()
}
