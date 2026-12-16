///|
fn make_test_mouse_event(
  ty : @AppKit.NSEventType,
  loc : @CoreFoundation.CGPoint,
  timestamp : Double,
  win : @AppKit.NSWindow,
) -> @AppKit.NSEvent {
  @AppKit.NSEvent::mouse_event_with_type(
    ty,
    location=loc,
    modifier_flags=@Objc2Runtime.Bitflags::empty(),
    timestamp~,
    window_number=win.window_number(),
    context=None,
    event_number=0L,
    click_count=1L,
    pressure=1.0,
  ).unwrap()
}

///|
fn view_point_in_window(
  view : @AppKit.NSView,
  x : Double,
  y : Double,
) -> @CoreFoundation.CGPoint {
  view.convert_point_to_view(@CoreFoundation.CGPoint::new(x, y))
}

///|
test "APPKIT-01: decoration layers receive backing contentsScale and resync on scale change" {
  let win = make_vibrant_window(
    title="Wave3 APPKIT-01",
    width=400.0,
    height=300.0,
    fit_screen=false,
  )
  let (surface, session) = mount_session(win)
  let expected_scale = surface.backing_scale()
  assert_true(expected_scale >= 1.0)

  session.begin_batch()
  let box_id = session.create_node(VStack)
  session.set_prop(box_id, TestId("dec-box"))
  session.set_class(
    box_id, "w-[160px] h-[80px] rounded-lg border-2 border-dashed border-blue-500 shadow-lg outline-2 outline-red-500 bg-gradient-to-r from-blue-500 to-purple-500",
  )
  let border_box_id = session.create_node(VStack)
  session.set_prop(border_box_id, TestId("side-box"))
  session.set_class(
    border_box_id, "w-[120px] h-[60px] border-t-2 border-red-500 shadow-[inset_0_2px_4px_rgba(0,0,0,0.3)] bg-white",
  )
  session.insert_before(session.root_node().id, box_id)
  session.insert_before(session.root_node().id, border_box_id)
  session.end_batch()

  let box_hid = surface.node_by_testid("dec-box").unwrap()
  let box_node = surface.nodes.get(box_hid).unwrap()
  assert_eq(
    box_node.border_dash_layer.unwrap().as_calayer().contents_scale(),
    expected_scale,
  )
  let outer_sh = box_node.outer_shadow_layer.unwrap()
  assert_eq(outer_sh.contents_scale(), expected_scale)
  assert_eq(outer_sh.mask().unwrap().contents_scale(), expected_scale)
  for child in outer_sh.sublayers().unwrap().to_array() {
    assert_eq(child.contents_scale(), expected_scale)
  }
  assert_eq(
    box_node.outline_layer.unwrap().as_calayer().contents_scale(),
    expected_scale,
  )
  assert_eq(
    box_node.gradient_layer.unwrap().as_calayer().contents_scale(),
    expected_scale,
  )

  let side_hid = surface.node_by_testid("side-box").unwrap()
  let side_node = surface.nodes.get(side_hid).unwrap()
  let top_edge = side_node.border_layers.unwrap()[0].unwrap()
  assert_eq(top_edge.contents_scale(), expected_scale)
  let inset_sh = side_node.inset_shadow_layer.unwrap()
  assert_eq(inset_sh.contents_scale(), expected_scale)

  // Resync decoration layer scales cleanly when backing scale changes
  sync_node_decoration_scales(box_node, 1.0)
  assert_eq(
    box_node.border_dash_layer.unwrap().as_calayer().contents_scale(),
    1.0,
  )
  assert_eq(outer_sh.contents_scale(), 1.0)
  assert_eq(outer_sh.mask().unwrap().contents_scale(), 1.0)
  assert_eq(box_node.outline_layer.unwrap().as_calayer().contents_scale(), 1.0)
  assert_eq(box_node.gradient_layer.unwrap().as_calayer().contents_scale(), 1.0)

  session.dispose()
  surface.close()
}

///|
test "APPKIT-02: inner clip_container keeps outer shadow and outline unclipped with zero orphans" {
  let surface = AppKitSurface::new_headless(width=420.0, height=320.0)
  let session = @UiHost.UiHostSession::new(surface.host_ops())

  session.begin_batch()
  let parent_id = session.create_node(VStack)
  session.set_prop(parent_id, TestId("clip-parent"))
  session.set_class(parent_id, "w-full h-full p-6 gap-4 bg-white")

  let card_id = session.create_node(VStack)
  session.set_prop(card_id, TestId("clip-card"))
  session.set_class(
    card_id, "w-[180px] h-[90px] overflow-hidden shadow-lg outline-2 outline-blue-500 rounded-lg bg-white",
  )
  let child_lbl = session.create_node(Label)
  session.set_prop(child_lbl, TestId("clip-child"))
  session.set_prop(child_lbl, Text("Clipped inside"))

  let empty_card_id = session.create_node(VStack)
  session.set_prop(empty_card_id, TestId("empty-clip-card"))
  session.set_class(
    empty_card_id, "w-[140px] h-[60px] overflow-hidden shadow-lg outline-2 outline-red-500 rounded-lg bg-white",
  )

  session.insert_before(session.root_node().id, parent_id)
  session.insert_before(parent_id, card_id)
  session.insert_before(card_id, child_lbl)
  session.insert_before(parent_id, empty_card_id)
  session.end_batch()

  let parent_hid = surface.node_by_testid("clip-parent").unwrap()
  let card_hid = surface.node_by_testid("clip-card").unwrap()
  let child_hid = surface.node_by_testid("clip-child").unwrap()
  let empty_hid = surface.node_by_testid("empty-clip-card").unwrap()

  let parent_node = surface.nodes.get(parent_hid).unwrap()
  let card_node = surface.nodes.get(card_hid).unwrap()
  let child_node = surface.nodes.get(child_hid).unwrap()
  let empty_node = surface.nodes.get(empty_hid).unwrap()

  // Outer view layer is UNCLIPPED; inner clip_container holds the rounded clip and children.
  let cc = card_node.clip_container.unwrap()
  assert_false(card_node.view.layer().unwrap().masks_to_bounds())
  assert_true(cc.layer().unwrap().masks_to_bounds())
  assert_true(cc.layer().unwrap().corner_radius() > 0.0)
  assert_true(child_node.view.superview() == Some(cc))

  // Empty clipped+shadowed node also keeps outer layer unclipped.
  assert_true(empty_node.clip_container is Some(_))
  assert_false(empty_node.view.layer().unwrap().masks_to_bounds())

  // Outer shadow lives inside card_node.view.layer (z = -3.0), NEVER parked in parent_node.view.layer.
  let outer_sh = card_node.outer_shadow_layer.unwrap()
  assert_true(outer_sh.superlayer() == card_node.view.layer())
  assert_eq(outer_sh.z_position(), -3.0)
  let outline_l = card_node.outline_layer.unwrap().as_calayer()
  assert_true(outline_l.superlayer() == card_node.view.layer())
  assert_eq(outline_l.z_position(), 2.0)

  let mut parked_in_parent = 0
  match parent_node.view.layer().unwrap().sublayers() {
    Some(subs) =>
      for l in subs.to_array() {
        if l.z_position() == -0.25 {
          parked_in_parent += 1
        }
      }
    None => ()
  }
  assert_eq(parked_in_parent, 0)

  // Removing shadow + outline tears down clip_container and reparents child back to card_node.view.
  session.set_class(
    card_id, "w-[180px] h-[90px] overflow-hidden rounded-lg bg-white",
  )
  session.flush()
  assert_true(card_node.clip_container is None)
  assert_true(card_node.view.layer().unwrap().masks_to_bounds())
  assert_true(child_node.view.superview() == Some(card_node.view))

  // Detach & destroy empty_card_id: zero orphan shadow layers in parent.
  let parent_sublayer_count_before = match
    parent_node.view.layer().unwrap().sublayers() {
    Some(subs) => subs.to_array().length()
    None => 0
  }
  session.destroy_node(empty_card_id)
  session.flush()
  let parent_sublayer_count_after = match
    parent_node.view.layer().unwrap().sublayers() {
    Some(subs) => subs.to_array().length()
    None => 0
  }
  assert_true(parent_sublayer_count_after <= parent_sublayer_count_before)

  session.dispose()
  surface.close()
}

///|
test "APPKIT-03: transform retention across display/frame updates, CALayer hitTest, and 4-mode PointerEvents" {
  let win = make_vibrant_window(
    title="Wave3 APPKIT-03",
    width=480.0,
    height=320.0,
    fit_screen=false,
  )
  let (surface, session) = mount_session(win)

  session.begin_batch()
  let root_col = session.create_node(VStack)
  session.set_class(root_col, "w-full h-full p-6 gap-4 bg-white")

  let row_btn = session.create_node(RowButton)
  session.set_prop(row_btn, TestId("tr-btn"))
  session.set_class(
    row_btn, "w-[100px] h-[40px] bg-blue-500 translate-x-10 scale-150",
  )

  let lbl = session.create_node(Label)
  session.set_prop(lbl, TestId("tr-lbl"))
  session.set_prop(lbl, Text("Transformed Label"))
  session.set_class(lbl, "w-[120px] h-[24px] translate-x-10 scale-150")

  let pct_box = session.create_node(VStack)
  session.set_prop(pct_box, TestId("tr-pct"))
  session.set_class(pct_box, "w-[100px] h-[40px] -translate-x-1/2 skew-x-12")

  let pe_none = session.create_node(VStack)
  session.set_prop(pe_none, TestId("pe-none"))
  session.set_class(pe_none, "w-[60px] h-[20px] pointer-events-none")

  let pe_box_none = session.create_node(VStack)
  session.set_prop(pe_box_none, TestId("pe-box-none"))
  session.set_class(pe_box_none, "w-[60px] h-[20px] pointer-events-box-none")

  let pe_box_only = session.create_node(VStack)
  session.set_prop(pe_box_only, TestId("pe-box-only"))
  session.set_class(pe_box_only, "w-[60px] h-[20px] pointer-events-box-only")

  session.insert_before(session.root_node().id, root_col)
  session.insert_before(root_col, row_btn)
  session.insert_before(root_col, lbl)
  session.insert_before(root_col, pct_box)
  session.insert_before(root_col, pe_none)
  session.insert_before(root_col, pe_box_none)
  session.insert_before(root_col, pe_box_only)
  session.end_batch()

  let btn_v = surface
    .view_of(surface.node_by_testid("tr-btn").unwrap())
    .unwrap()
  let lbl_v = surface
    .view_of(surface.node_by_testid("tr-lbl").unwrap())
    .unwrap()
  let pct_v = surface
    .view_of(surface.node_by_testid("tr-pct").unwrap())
    .unwrap()

  // Trigger AppKit display / layout / setFrame cycles that previously wiped layer.transform.
  lbl_v.display_if_needed()
  lbl_v.update_layer()
  let old_fr = btn_v.frame()
  btn_v.set_frame(
    @CoreFoundation.CGRect::new(
      old_fr.origin.x + 1.0,
      old_fr.origin.y,
      old_fr.size.width,
      old_fr.size.height,
    ),
  )
  btn_v.set_frame(old_fr)

  let btn_t = btn_v.layer().unwrap().transform()
  let lbl_t = lbl_v.layer().unwrap().transform()
  assert_true((btn_t.m11 - 1.5).abs() < 0.01)
  assert_true((lbl_t.m11 - 1.5).abs() < 0.01)

  // Verify %-relative translate + skew_x resolved through transform_ops.
  let pct_t = pct_v.layer().unwrap().transform()
  assert_true(pct_t.m21.abs() > 0.1)
  assert_true((pct_t.m41 + 50.0).abs() < 10.0)

  // Hit-testing in transformed layer space: untransformed frame x=[24..124],
  // translate-x-10 (+40) + scale-150 around center (74) -> visual x=[39..189], center x=114.
  // Point x=170 is OUTSIDE untransformed frame [24..124] but INSIDE transformed frame [39..189]!
  let cv = win.content_view().unwrap()
  let hit_pt_in_root = @CoreFoundation.CGPoint::new(
    old_fr.origin.x + 145.0,
    old_fr.origin.y + old_fr.size.height * 0.5,
  )
  let hit_pt = cv.convert_point_from_view(
    hit_pt_in_root,
    view=btn_v.superview().unwrap(),
  )
  let hit = cv.hit_test(hit_pt)
  assert_true(hit == Some(btn_v))

  // Verify all 4 PointerEvents modes wired onto NSView.
  assert_true(
    surface
    .view_of(surface.node_by_testid("pe-none").unwrap())
    .unwrap()
    .pointer_events() ==
    @AppKit.PointerEvents::None_,
  )
  assert_true(
    surface
    .view_of(surface.node_by_testid("pe-box-none").unwrap())
    .unwrap()
    .pointer_events() ==
    @AppKit.PointerEvents::BoxNone,
  )
  assert_true(
    surface
    .view_of(surface.node_by_testid("pe-box-only").unwrap())
    .unwrap()
    .pointer_events() ==
    @AppKit.PointerEvents::BoxOnly,
  )

  session.dispose()
  surface.close()
}

///|
test "APPKIT-04: immediate NSTextField/NSSearchField focus, field-editor blur, secure swap focus retention" {
  let win = make_vibrant_window(
    title="Wave3 APPKIT-04",
    width=440.0,
    height=260.0,
    fit_screen=false,
  )
  let (surface, session) = mount_session(win)
  let tf_events : Array[@UiHostCore.HostEvent] = []
  let sf_events : Array[@UiHostCore.HostEvent] = []

  session.begin_batch()
  let col = session.create_node(VStack)
  session.set_class(col, "w-full h-full p-4 gap-3 bg-white")
  let tf_id = session.create_node(TextField)
  session.set_prop(tf_id, TestId("f-tf"))
  session.set_prop(tf_id, Value("secret-value"))
  session.set_class(tf_id, "w-[220px] h-[32px] rounded-lg")
  session.set_event_listener(tf_id, Some(fn(ev) { tf_events.push(ev) }))

  let sf_id = session.create_node(SearchField)
  session.set_prop(sf_id, TestId("f-sf"))
  session.set_class(sf_id, "w-[220px] h-[32px] rounded-lg")
  session.set_event_listener(sf_id, Some(fn(ev) { sf_events.push(ev) }))

  session.insert_before(session.root_node().id, col)
  session.insert_before(col, tf_id)
  session.insert_before(col, sf_id)
  session.end_batch()

  let tf_hid = surface.node_by_testid("f-tf").unwrap()
  let tf_node = surface.nodes.get(tf_hid).unwrap()
  let tf = tf_node.field.unwrap()
  let sf_hid = surface.node_by_testid("f-sf").unwrap()
  let sf_node = surface.nodes.get(sf_hid).unwrap()
  let sf = sf_node.field.unwrap()

  // Direct make_first_responder emits immediate Focus(true) BEFORE any keystroke.
  assert_true(win.make_first_responder(Some(tf.as_nsresponder())))
  assert_true(tf_events.contains(Focus(true)))
  assert_true(tf.as_nsview().is_first_responder_or_field_editor())

  // Clear tracked focused_node to prove native_blur detects the NSTextView field editor directly.
  surface.focused_node = None
  assert_eq(session.run_host_effect("native_blur", target_id=tf_id, ""), "true")
  assert_false(tf.as_nsview().is_first_responder_or_field_editor())
  assert_true(tf_events.contains(Focus(false)))

  // SearchField also emits immediate Focus(true) and blurs cleanly.
  assert_true(win.make_first_responder(Some(sf.as_nsresponder())))
  assert_true(sf_events.contains(Focus(true)))
  assert_eq(session.run_host_effect("native_blur", target_id=sf_id, ""), "true")

  // Focus preservation across swap_text_field_secure + subviews()[0] invariant.
  assert_true(win.make_first_responder(Some(tf.as_nsresponder())))
  tf.set_selection_range(2, 4)
  session.set_prop(tf_id, CustomProp("__secure", Bool(true)))
  session.flush()
  let swapped = tf_node.field.unwrap()
  assert_true(@AppKit.NSSecureTextField::cast(swapped.as_object()) is Some(_))
  assert_true(swapped.as_nsview().is_first_responder_or_field_editor())
  let sub0 : @AppKit.NSView = tf_node.view.subviews().get_as(0).unwrap()
  assert_true(sub0 == swapped.as_nsview())

  session.dispose()
  surface.close()
}

///|
test "APPKIT-05: NSScrollView enforces overlay scroller style and emits live-scroll events" {
  let surface = AppKitSurface::new_headless(width=360.0, height=240.0)
  let session = @UiHost.UiHostSession::new(surface.host_ops())
  let events : Array[@UiHostCore.HostEvent] = []

  session.begin_batch()
  let sc_id = session.create_node(Scroll)
  session.set_prop(sc_id, TestId("sc-ov"))
  session.set_class(sc_id, "w-[300px] h-[180px]")
  session.set_event_listener(sc_id, Some(fn(ev) { events.push(ev) }))
  session.insert_before(session.root_node().id, sc_id)
  session.end_batch()

  let sc_hid = surface.node_by_testid("sc-ov").unwrap()
  let sc_node = surface.nodes.get(sc_hid).unwrap()
  let sv = sc_node.scroll_view.unwrap()
  assert_eq(sv.scroller_style(), @AppKit.NSScrollerStyle::overlay())

  // Simulate system preference switching scrollers to legacy -> observer re-forces overlay.
  sv.set_scroller_style(@AppKit.NSScrollerStyle::legacy())
  let style_note = @AppKit.ns_preferred_scroller_style_did_change_notification().unwrap_or(
    "NSPreferredScrollerStyleDidChangeNotification",
  )
  @Foundation.NSNotificationCenter::default_center().post_notification_name(
    style_note,
  )
  assert_eq(sv.scroller_style(), @AppKit.NSScrollerStyle::overlay())

  // Simulate live scroll begin/end notifications.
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
  assert_true(sc_node.user_scrolling)
  assert_true(events.contains(Custom("scroll_begin", [])))

  @Foundation.NSNotificationCenter::default_center().post_notification_name(
    end_note,
    object=sv.as_nsobject(),
  )
  assert_false(sc_node.user_scrolling)
  assert_true(events.contains(Custom("scroll_end", [])))

  session.dispose()
  surface.close()
}

///|
test "APPKIT-07: NSEvent ms timestamps, PanEnabled, PressRect retention, PressedOpacity, Disabled, and cursor" {
  let win = make_vibrant_window(
    title="Wave3 APPKIT-07",
    width=480.0,
    height=320.0,
    fit_screen=false,
  )
  let (surface, session) = mount_session(win)
  let pan_events : Array[@UiHostCore.HostEvent] = []
  let row_events : Array[@UiHostCore.HostEvent] = []

  session.begin_batch()
  let col = session.create_node(VStack)
  session.set_class(col, "w-full h-full p-4 gap-3 bg-white")

  let pan_box = session.create_node(VStack)
  session.set_prop(pan_box, TestId("pan-box"))
  session.set_prop(pan_box, PanEnabled(true))
  session.set_class(pan_box, "w-[160px] h-[60px] bg-slate-100")
  session.set_event_listener(pan_box, Some(fn(ev) { pan_events.push(ev) }))

  let row_btn = session.create_node(RowButton)
  session.set_prop(row_btn, TestId("press-row"))
  session.set_prop(row_btn, Surface(Card))
  session.set_prop(row_btn, PressedSurface(SelectedRow))
  session.set_prop(row_btn, PressedOpacity(0.5))
  session.set_class(row_btn, "w-[160px] h-[80px] cursor-pointer")
  session.set_event_listener(row_btn, Some(fn(ev) { row_events.push(ev) }))

  let pan_row_events : Array[@UiHostCore.HostEvent] = []
  let pan_row = session.create_node(RowButton)
  session.set_prop(pan_row, TestId("pan-row"))
  session.set_prop(pan_row, PanEnabled(true))
  session.set_prop(pan_row, PanThreshold(4.0))
  session.set_class(pan_row, "w-[160px] h-[40px]")
  session.set_event_listener(pan_row, Some(fn(ev) { pan_row_events.push(ev) }))

  session.insert_before(session.root_node().id, col)
  session.insert_before(col, pan_box)
  session.insert_before(col, row_btn)
  session.insert_before(col, pan_row)
  session.end_batch()

  // 1. VStack + PanEnabled(true) receives mouse events with ms timestamps (s * 1000).
  let pan_v = surface
    .view_of(surface.node_by_testid("pan-box").unwrap())
    .unwrap()
  assert_true(
    pan_v.first_mouse_behavior() == @AppKit.FirstMouseBehavior::Accept,
  )
  let p0 = view_point_in_window(pan_v, 20.0, 20.0)
  let p1 = view_point_in_window(pan_v, 36.0, 20.0)
  let p2 = view_point_in_window(pan_v, 52.0, 20.0)
  pan_v
  .as_nsresponder()
  .mouse_down(
    make_test_mouse_event(@AppKit.NSEventType::left_mouse_down(), p0, 10.0, win),
  )
  pan_v
  .as_nsresponder()
  .mouse_dragged(
    make_test_mouse_event(
      @AppKit.NSEventType::left_mouse_dragged(),
      p1,
      10.016,
      win,
    ),
  )
  pan_v
  .as_nsresponder()
  .mouse_up(
    make_test_mouse_event(@AppKit.NSEventType::left_mouse_up(), p2, 10.032, win),
  )

  let mut saw_pan_gesture = false
  let mut saw_pan_end = false
  for ev in pan_events {
    match ev {
      Pan(phase, g) => {
        saw_pan_gesture = true
        if phase == End {
          saw_pan_end = true
          // Velocity should be ~1.0 px/ms (16px / 16ms), NOT ~1000 px/ms!
          assert_true(g.vx > 0.5 && g.vx < 2.0)
        }
      }
      _ => ()
    }
  }
  assert_true(saw_pan_gesture)
  assert_true(saw_pan_end)

  // Also verify raw HostEvent timestamps on a Custom view are in ms (s * 1000).
  let raw_ts : Array[Double] = []
  let (raw_hid, raw_v) = surface.create_custom_view(name="ts-check")
  raw_v.set_frame(@CoreFoundation.CGRect::new(0.0, 0.0, 100.0, 40.0))
  surface.root_nsview().add_subview(raw_v)
  surface.set_listener(
    raw_hid,
    Some(fn(ev) {
      match ev {
        PointerDown(_, _, ts) | PointerMove(_, _, ts) | PointerUp(_, _, ts) =>
          raw_ts.push(ts)
        _ => ()
      }
    }),
  )
  let rp0 = view_point_in_window(raw_v, 10.0, 10.0)
  let rp1 = view_point_in_window(raw_v, 26.0, 10.0)
  raw_v
  .as_nsresponder()
  .mouse_down(
    make_test_mouse_event(
      @AppKit.NSEventType::left_mouse_down(),
      rp0,
      10.0,
      win,
    ),
  )
  raw_v
  .as_nsresponder()
  .mouse_dragged(
    make_test_mouse_event(
      @AppKit.NSEventType::left_mouse_dragged(),
      rp1,
      10.016,
      win,
    ),
  )
  raw_v
  .as_nsresponder()
  .mouse_up(
    make_test_mouse_event(
      @AppKit.NSEventType::left_mouse_up(),
      rp1,
      10.032,
      win,
    ),
  )
  assert_eq(raw_ts.length(), 3)
  assert_true((raw_ts[0] - 10000.0).abs() < 0.5)
  assert_true((raw_ts[1] - 10016.0).abs() < 0.5)
  assert_true((raw_ts[2] - 10032.0).abs() < 0.5)

  // 2. RowButton PressRect retention (12px drag stays active; leave emits PressOut;
  //    re-enter emits PressIn; release inside emits Press) + PressedOpacity + cursor.
  let row_v = surface
    .view_of(surface.node_by_testid("press-row").unwrap())
    .unwrap()
  assert_true(row_v.cursor() == Some(@AppKit.NSCursor::pointing_hand()))
  win.reset_cursor_rects()

  let r_down = view_point_in_window(row_v, 40.0, 40.0)
  let r_drag_in = view_point_in_window(row_v, 52.0, 40.0)
  let r_drag_out = view_point_in_window(row_v, 300.0, 40.0)
  let r_drag_back = view_point_in_window(row_v, 60.0, 40.0)
  row_v
  .as_nsresponder()
  .mouse_down(
    make_test_mouse_event(
      @AppKit.NSEventType::left_mouse_down(),
      r_down,
      20.0,
      win,
    ),
  )
  assert_true((row_v.alpha_value() - 0.5).abs() < 0.01)

  row_v
  .as_nsresponder()
  .mouse_dragged(
    make_test_mouse_event(
      @AppKit.NSEventType::left_mouse_dragged(),
      r_drag_in,
      20.016,
      win,
    ),
  )
  // Still inside PressRect after +12px drag: must NOT have emitted PressOut yet.
  assert_false(row_events.contains(PressOut))

  // Drag far outside PressRect -> emits PressOut and restores alpha.
  row_v
  .as_nsresponder()
  .mouse_dragged(
    make_test_mouse_event(
      @AppKit.NSEventType::left_mouse_dragged(),
      r_drag_out,
      20.032,
      win,
    ),
  )
  assert_true(row_events.contains(PressOut))
  assert_true((row_v.alpha_value() - 1.0).abs() < 0.01)

  // Drag back inside PressRect -> re-activates PressIn, release emits Press.
  row_v
  .as_nsresponder()
  .mouse_dragged(
    make_test_mouse_event(
      @AppKit.NSEventType::left_mouse_dragged(),
      r_drag_back,
      20.048,
      win,
    ),
  )
  assert_true((row_v.alpha_value() - 0.5).abs() < 0.01)
  row_v
  .as_nsresponder()
  .mouse_up(
    make_test_mouse_event(
      @AppKit.NSEventType::left_mouse_up(),
      r_drag_back,
      20.064,
      win,
    ),
  )
  assert_true(row_events.contains(Press))
  assert_true((row_v.alpha_value() - 1.0).abs() < 0.01)

  // 3. Disabled(true) switches firstMouseBehavior to Reject and cancels an active press.
  row_events.clear()
  row_v
  .as_nsresponder()
  .mouse_down(
    make_test_mouse_event(
      @AppKit.NSEventType::left_mouse_down(),
      r_down,
      21.0,
      win,
    ),
  )
  session.set_prop(row_btn, Disabled(true))
  session.flush()
  assert_true(row_events.contains(PressOut))
  assert_true(
    row_v.first_mouse_behavior() == @AppKit.FirstMouseBehavior::Reject,
  )
  // Releasing mouseUp after Disabled(true) cancellation must NOT emit Press.
  row_v
  .as_nsresponder()
  .mouse_up(
    make_test_mouse_event(
      @AppKit.NSEventType::left_mouse_up(),
      r_down,
      21.016,
      win,
    ),
  )
  assert_false(row_events.contains(Press))
  session.set_prop(row_btn, Disabled(false))
  session.flush()
  assert_true(
    row_v.first_mouse_behavior() == @AppKit.FirstMouseBehavior::Accept,
  )

  // 4. RowButton + PanEnabled(true) forwards Pointer* into PanRecognizer.
  let pan_row_v = surface
    .view_of(surface.node_by_testid("pan-row").unwrap())
    .unwrap()
  let pr0 = view_point_in_window(pan_row_v, 20.0, 20.0)
  let pr1 = view_point_in_window(pan_row_v, 44.0, 20.0)
  pan_row_v
  .as_nsresponder()
  .mouse_down(
    make_test_mouse_event(
      @AppKit.NSEventType::left_mouse_down(),
      pr0,
      30.0,
      win,
    ),
  )
  pan_row_v
  .as_nsresponder()
  .mouse_dragged(
    make_test_mouse_event(
      @AppKit.NSEventType::left_mouse_dragged(),
      pr1,
      30.016,
      win,
    ),
  )
  pan_row_v
  .as_nsresponder()
  .mouse_up(
    make_test_mouse_event(
      @AppKit.NSEventType::left_mouse_up(),
      pr1,
      30.032,
      win,
    ),
  )
  let mut saw_row_pan = false
  for ev in pan_row_events {
    if ev is Pan(_, _) {
      saw_row_pan = true
    }
  }
  assert_true(saw_row_pan)

  session.dispose()
  surface.close()
}

///|
test "APPKIT-08: Retina device-scale ceiling and shared cross-node TextMeasureCache" {
  let surface = AppKitSurface::new_headless(width=420.0, height=280.0)
  assert_eq(surface.backing_scale(), 2.0)

  // Unit checks for device-scale ceiling helpers at 2x scale.
  assert_eq(ceil_to_scale_eps(50.1, 2.0), 50.5)
  assert_eq(ceil_to_scale_eps(50.6, 2.0), 51.0)
  assert_eq(align_line_height_to_scale(18.2, 2.0), 18.5)
  assert_eq(align_line_height_to_scale(20.0, 2.0), 20.0)

  let session = @UiHost.UiHostSession::new(surface.host_ops())
  session.begin_batch()
  let col = session.create_node(VStack)
  session.set_class(col, "w-[360px] flex-col gap-2")

  let lh_lbl = session.create_node(Label)
  session.set_prop(lh_lbl, TestId("lh-lbl"))
  session.set_prop(lh_lbl, Text("Pixel grid"))
  session.set_class(lh_lbl, "text-[13px] leading-[18.2px]")

  let l1 = session.create_node(Label)
  session.set_prop(l1, TestId("tm-1"))
  session.set_prop(l1, Text("Shared cache line"))
  session.set_class(l1, "text-[14px] text-red-500")

  let l2 = session.create_node(Label)
  session.set_prop(l2, TestId("tm-2"))
  session.set_prop(l2, Text("Shared cache line"))
  session.set_class(l2, "text-[14px] text-blue-500")

  let s1 = session.create_node(Label)
  session.set_prop(s1, TestId("tm-sel-1"))
  session.set_prop(s1, Selectable(true))
  session.set_prop(s1, Text("Selectable shared line"))
  session.set_class(s1, "text-[14px] text-green-600")

  let s2 = session.create_node(Label)
  session.set_prop(s2, TestId("tm-sel-2"))
  session.set_prop(s2, Selectable(true))
  session.set_prop(s2, Text("Selectable shared line"))
  session.set_class(s2, "text-[14px] text-purple-600")

  session.insert_before(session.root_node().id, col)
  session.insert_before(col, lh_lbl)
  session.insert_before(col, l1)
  session.insert_before(col, l2)
  session.insert_before(col, s1)
  session.insert_before(col, s2)
  session.end_batch()

  let lh_hid = surface.node_by_testid("lh-lbl").unwrap()
  let (_lw, lh) = surface.measure_leaf(lh_hid, Some(300.0), None)
  assert_eq(lh, 18.5)

  // Clear cache and measure l1 (miss) then l2 (cross-node hit ignoring color).
  surface.trim_caches()
  let (_, misses0) = surface.text_measure_cache_stats()
  let (hits0, _) = surface.text_measure_cache_stats()
  let l1_hid = surface.node_by_testid("tm-1").unwrap()
  let l2_hid = surface.node_by_testid("tm-2").unwrap()
  let m1 = surface.measure_leaf(l1_hid, Some(300.0), None)
  let (hits1, misses1) = surface.text_measure_cache_stats()
  assert_eq(misses1, misses0 + 1L)
  assert_eq(hits1, hits0)

  let m2 = surface.measure_leaf(l2_hid, Some(300.0), None)
  let (hits2, misses2) = surface.text_measure_cache_stats()
  assert_eq(m2, m1)
  assert_eq(misses2, misses1)
  assert_eq(hits2, hits1 + 1L)

  // Same cross-node hit for selectable NSTextField labels.
  let s1_hid = surface.node_by_testid("tm-sel-1").unwrap()
  let s2_hid = surface.node_by_testid("tm-sel-2").unwrap()
  let sm1 = surface.measure_leaf(s1_hid, Some(300.0), None)
  let (hits3, misses3) = surface.text_measure_cache_stats()
  assert_eq(misses3, misses2 + 1L)
  let sm2 = surface.measure_leaf(s2_hid, Some(300.0), None)
  let (hits4, misses4) = surface.text_measure_cache_stats()
  assert_eq(sm2, sm1)
  assert_eq(misses4, misses3)
  assert_eq(hits4, hits3 + 1L)

  session.dispose()
  surface.close()
}

///|
test "bring_to_front syncs parent.children and ViewRecyclePool cleanly resets recycled AppKit views" {
  let surface = AppKitSurface::new_headless(width=400.0, height=280.0)
  let session = @UiHost.UiHostSession::new(surface.host_ops())

  session.begin_batch()
  let parent_id = session.create_node(VStack)
  session.set_prop(parent_id, TestId("z-parent"))
  let a_id = session.create_node(RowButton)
  session.set_prop(a_id, TestId("z-a"))
  session.set_class(
    a_id, "w-[120px] h-[40px] shadow-lg rotate-12 opacity-50 pointer-events-none cursor-pointer bg-blue-500",
  )
  let b_id = session.create_node(Label)
  session.set_prop(b_id, TestId("z-b"))
  session.set_prop(b_id, Text("Dirty Label"))
  session.set_class(b_id, "text-lg opacity-50")
  let tf_id = session.create_node(TextField)
  session.set_prop(tf_id, TestId("z-tf"))
  let sc_id = session.create_node(Scroll)
  session.set_prop(sc_id, TestId("z-sc"))

  session.insert_before(session.root_node().id, parent_id)
  session.insert_before(parent_id, a_id)
  session.insert_before(parent_id, b_id)
  session.insert_before(parent_id, tf_id)
  session.insert_before(parent_id, sc_id)
  session.end_batch()

  let parent_hid = surface.node_by_testid("z-parent").unwrap()
  let a_hid = surface.node_by_testid("z-a").unwrap()
  let b_hid = surface.node_by_testid("z-b").unwrap()

  // bring_to_front reorders both native subview AND parent.children.
  surface.bring_to_front(parent_hid, a_hid)
  let kids = surface.nodes.get(parent_hid).unwrap().children
  assert_eq(kids[kids.length() - 1], a_hid)

  // Unmount all 4 children: RowButton and static Label recycle; TextField & Scroll opt out.
  session.begin_batch()
  session.destroy_node(a_id)
  session.destroy_node(b_id)
  session.destroy_node(tf_id)
  session.destroy_node(sc_id)
  session.end_batch()

  let st1 = session.recycle_pool_stats()
  assert_eq(st1.recycled, 2L)
  assert_eq(st1.pooled, 2)

  // Re-create a clean RowButton and Label -> reused from pool with zero leaked state!
  session.begin_batch()
  let a2_id = session.create_node(RowButton)
  session.set_prop(a2_id, TestId("z-a2"))
  session.set_class(a2_id, "w-[100px] h-[30px]")
  let b2_id = session.create_node(Label)
  session.set_prop(b2_id, TestId("z-b2"))
  session.set_prop(b2_id, Text("Clean Label"))
  session.insert_before(parent_id, a2_id)
  session.insert_before(parent_id, b2_id)
  session.end_batch()

  let st2 = session.recycle_pool_stats()
  assert_eq(st2.hits, 2L)
  assert_eq(surface.node_by_testid("z-a2"), Some(a_hid))
  assert_eq(surface.node_by_testid("z-b2"), Some(b_hid))

  let reused_a = surface.nodes.get(a_hid).unwrap()
  assert_true(reused_a.outer_shadow_layer is None)
  assert_eq(reused_a.rotate_deg, 0.0)
  assert_eq(reused_a.opacity, 1.0)
  assert_true((reused_a.view.alpha_value() - 1.0).abs() < 0.01)
  assert_true(reused_a.view.pointer_events() == @AppKit.PointerEvents::Auto)
  assert_true(reused_a.view.cursor() is None)

  let reused_b = surface.nodes.get(b_hid).unwrap()
  assert_eq(reused_b.label_text, "Clean Label")
  assert_eq(reused_b.opacity, 1.0)

  session.dispose()
  surface.close()
}

///|
test "Wave 3.1b audit regressions: tab_index Some(-1)/Some(0) cleanup and Button recycle reset" {
  let surface = AppKitSurface::new_headless(width=400.0, height=280.0)
  let session = @UiHost.UiHostSession::new(surface.host_ops())

  session.begin_batch()
  let parent_id = session.create_node(VStack)
  let btn_id = session.create_node(Button)
  session.set_prop(btn_id, TestId("rec-btn"))
  session.set_prop(btn_id, Title("Accent"))
  session.set_prop(btn_id, Variant("accent"))
  session.set_prop(btn_id, FontSize(22.0))
  let tab_box_id = session.create_node(VStack)
  session.set_prop(tab_box_id, TestId("tab-box"))
  session.set_class(tab_box_id, "w-[120px] h-[40px] rounded-lg")
  session.insert_before(session.root_node().id, parent_id)
  session.insert_before(parent_id, btn_id)
  session.insert_before(parent_id, tab_box_id)
  session.end_batch()

  // 1. tab_index = Some(-1) installs overrides; returning to None clears BOTH overrides.
  let tab_hid = surface.node_by_testid("tab-box").unwrap()
  let tab_node = surface.nodes.get(tab_hid).unwrap()
  let base_vis = @FabricStyle.NodeVisuals::default()
  let neg_vis : @FabricStyle.NodeVisuals = {
    ..base_vis,
    view: { ..base_vis.view, tab_index: Some(-1), },
  }
  surface.apply_visuals(
    tab_hid,
    neg_vis,
    @FabricStyle.diff_visuals(None, neg_vis).0,
  )
  assert_true(tab_node.tab_index_override)
  assert_false(tab_node.tab_index_focusable)
  assert_false(tab_node.view.as_nsresponder().accepts_first_responder())
  assert_false(tab_node.view.needs_panel_to_become_key())

  // Clear back to None -> tab_index_override must clear even when tab_index was -1.
  surface.apply_visuals(
    tab_hid,
    base_vis,
    @FabricStyle.diff_visuals(Some(neg_vis), base_vis).0,
  )
  assert_false(tab_node.tab_index_override)
  assert_false(tab_node.tab_index_focusable)

  // tab_index = Some(0) on a rounded view sets focus ring corner radius; returning to None clears it.
  let pos_vis : @FabricStyle.NodeVisuals = {
    ..base_vis,
    view: {
      ..base_vis.view,
      tab_index: Some(0),
      corner_radii: Some(@TailwindTokens.CornerRadiiSpec::all(8.0)),
    },
  }
  surface.apply_visuals(
    tab_hid,
    pos_vis,
    @FabricStyle.diff_visuals(Some(base_vis), pos_vis).0,
  )
  assert_true(tab_node.tab_index_override)
  assert_true(tab_node.tab_index_focusable)
  assert_true(tab_node.view.as_nsresponder().accepts_first_responder())
  assert_true(tab_node.focus_ring_rad_set)
  surface.apply_visuals(
    tab_hid,
    base_vis,
    @FabricStyle.diff_visuals(Some(pos_vis), base_vis).0,
  )
  assert_false(tab_node.tab_index_override)
  assert_false(tab_node.tab_index_focusable)
  assert_false(tab_node.focus_ring_rad_set)

  // Apply tab_index = Some(-1) right before recycle -> prepare_for_recycle clears override cleanly.
  surface.apply_visuals(
    tab_hid,
    neg_vis,
    @FabricStyle.diff_visuals(Some(base_vis), neg_vis).0,
  )
  assert_true(tab_node.tab_index_override)

  // 2. Customize Button bezel_color, control_size, and font, then recycle & reuse.
  let btn_hid = surface.node_by_testid("rec-btn").unwrap()
  let btn_node = surface.nodes.get(btn_hid).unwrap()
  let btn = btn_node.button.unwrap()
  btn.as_nscontrol().set_control_size(@AppKit.NSControlSize::mini())
  assert_true(btn.bezel_color() is Some(_))
  assert_eq(btn.as_nscontrol().control_size(), @AppKit.NSControlSize::mini())
  assert_true(
    (btn.as_nscontrol().font().unwrap().point_size() - 22.0).abs() < 0.01,
  )

  session.begin_batch()
  session.destroy_node(btn_id)
  session.destroy_node(tab_box_id)
  session.end_batch()
  assert_eq(session.recycle_pool_stats().recycled, 2L)
  assert_false(tab_node.tab_index_override)
  assert_false(tab_node.tab_index_focusable)

  // Reuse recycled Button and VStack: verify bezel_color, control_size, font, and tab_index are reset.
  session.begin_batch()
  let btn2_id = session.create_node(Button)
  session.set_prop(btn2_id, TestId("rec-btn-2"))
  session.set_prop(btn2_id, Title("Plain"))
  let tab2_id = session.create_node(VStack)
  session.set_prop(tab2_id, TestId("tab-box-2"))
  session.insert_before(parent_id, btn2_id)
  session.insert_before(parent_id, tab2_id)
  session.end_batch()

  assert_eq(session.recycle_pool_stats().hits, 2L)
  assert_eq(surface.node_by_testid("rec-btn-2"), Some(btn_hid))
  assert_eq(surface.node_by_testid("tab-box-2"), Some(tab_hid))
  assert_true(btn.bezel_color() is None)
  assert_eq(btn.as_nscontrol().control_size(), @AppKit.NSControlSize::regular())
  assert_true(
    (btn.as_nscontrol().font().unwrap().point_size() - 13.0).abs() < 0.01,
  )
  assert_false(tab_node.tab_index_override)
  assert_false(tab_node.tab_index_focusable)

  session.dispose()
  surface.close()
}

///|
test "Phase 11 drag fix 1: moving split divider preserves monotonic PanGesture.dx without feedback cancellation" {
  let win = make_vibrant_window(
    title="Phase 11 Moving Split Divider",
    width=600.0,
    height=300.0,
    fit_screen=false,
  )
  let (surface, session) = mount_session(win)

  session.begin_batch()
  let row = session.create_node(HStack)
  session.set_class(row, "flex flex-row w-full h-full items-stretch bg-white")

  let left_pane = session.create_node(VStack)
  session.set_prop(left_pane, TestId("split-left"))
  session.set_class(left_pane, "w-[200px] h-full shrink-0 bg-slate-100")

  let splitter = session.create_node(VStack)
  session.set_prop(splitter, TestId("split-divider"))
  session.set_prop(splitter, PanEnabled(true))
  session.set_prop(splitter, PanThreshold(2.0))
  session.set_prop(splitter, PanAxis(Horizontal))
  session.set_class(splitter, "w-[8px] h-full shrink-0 bg-slate-400")

  let right_pane = session.create_node(VStack)
  session.set_prop(right_pane, TestId("split-right"))
  session.set_class(right_pane, "flex-1 h-full bg-slate-50")

  session.insert_before(session.root_node().id, row)
  session.insert_before(row, left_pane)
  session.insert_before(row, splitter)
  session.insert_before(row, right_pane)
  session.end_batch()

  let start_w = Ref(200.0)
  let seen_dxs : Array[Double] = []
  let mut saw_end = false
  session.set_event_listener(
    splitter,
    Some(fn(ev) {
      match ev {
        Pan(Start, g) => {
          start_w.val = 200.0
          seen_dxs.push(g.dx)
          let next_w = (start_w.val + g.dx).to_int()
          session.begin_batch()
          session.set_class(
            left_pane,
            "w-[\{next_w}px] h-full shrink-0 bg-slate-100",
          )
          session.end_batch()
        }
        Pan(Move, g) => {
          seen_dxs.push(g.dx)
          let next_w = (start_w.val + g.dx).to_int()
          session.begin_batch()
          session.set_class(
            left_pane,
            "w-[\{next_w}px] h-full shrink-0 bg-slate-100",
          )
          session.end_batch()
        }
        Pan(End, g) => {
          seen_dxs.push(g.dx)
          saw_end = true
        }
        _ => ()
      }
    }),
  )

  let split_v = surface
    .view_of(surface.node_by_testid("split-divider").unwrap())
    .unwrap()
  let start_frame_x = split_v.frame().origin.x
  assert_true((start_frame_x - 200.0).abs() < 0.5)

  // Drag using fixed window X steps (+10, +25, +45) while splitter frame itself moves right each step!
  let w0 = view_point_in_window(split_v, 4.0, 100.0)
  let w1 = @CoreFoundation.CGPoint::new(w0.x + 10.0, w0.y)
  let w2 = @CoreFoundation.CGPoint::new(w0.x + 25.0, w0.y)
  let w3 = @CoreFoundation.CGPoint::new(w0.x + 45.0, w0.y)

  split_v
  .as_nsresponder()
  .mouse_down(
    make_test_mouse_event(@AppKit.NSEventType::left_mouse_down(), w0, 1.0, win),
  )
  split_v
  .as_nsresponder()
  .mouse_dragged(
    make_test_mouse_event(
      @AppKit.NSEventType::left_mouse_dragged(),
      w1,
      1.016,
      win,
    ),
  )
  split_v
  .as_nsresponder()
  .mouse_dragged(
    make_test_mouse_event(
      @AppKit.NSEventType::left_mouse_dragged(),
      w2,
      1.032,
      win,
    ),
  )
  split_v
  .as_nsresponder()
  .mouse_dragged(
    make_test_mouse_event(
      @AppKit.NSEventType::left_mouse_dragged(),
      w3,
      1.048,
      win,
    ),
  )
  split_v
  .as_nsresponder()
  .mouse_up(
    make_test_mouse_event(@AppKit.NSEventType::left_mouse_up(), w3, 1.064, win),
  )

  assert_true(saw_end)
  assert_true(seen_dxs.length() >= 4)
  // Expect monotonic dx progression (~10 -> ~25 -> ~45), zero cancellation!
  assert_true((seen_dxs[0] - 10.0).abs() < 0.5)
  assert_true((seen_dxs[1] - 25.0).abs() < 0.5)
  assert_true((seen_dxs[2] - 45.0).abs() < 0.5)
  assert_true((split_v.frame().origin.x - 245.0).abs() < 0.5)

  session.dispose()
  surface.close()
}

///|
test "Phase 11 drag fix 2: PointerEvents::None_ on Custom canvas passes hitTest to container and Image pans cleanly" {
  let win = make_vibrant_window(
    title="Phase 11 PointerEvents None + Image/Custom Pan",
    width=480.0,
    height=320.0,
    fit_screen=false,
  )
  let (surface, session) = mount_session(win)
  let stage_pans : Array[Double] = []
  let custom_pans : Array[Double] = []
  let img_pans : Array[Double] = []

  session.begin_batch()
  let root = session.create_node(VStack)
  session.set_class(root, "flex flex-col w-full h-full gap-2 p-2 bg-white")

  // 1) Container with a PointerEvents::None_ Custom("canvas") overlay
  let stage = session.create_node(VStack)
  session.set_prop(stage, TestId("pan-stage"))
  session.set_prop(stage, PanEnabled(true))
  session.set_prop(stage, PanThreshold(2.0))
  session.set_class(stage, "relative w-[200px] h-[100px] shrink-0 bg-slate-100")
  session.set_event_listener(
    stage,
    Some(fn(ev) { if ev is Pan(Move, g) { stage_pans.push(g.dx) } }),
  )

  let overlay_canvas = session.create_node(Custom("canvas"))
  session.set_prop(overlay_canvas, TestId("pe-none-canvas"))
  session.set_class(
    overlay_canvas, "w-[200px] h-[100px] shrink-0 pointer-events-none",
  )

  // 2) Directly pannable Custom("canvas") and Image leaves
  let pan_canvas = session.create_node(Custom("canvas"))
  session.set_prop(pan_canvas, TestId("pan-custom-canvas"))
  session.set_prop(pan_canvas, PanEnabled(true))
  session.set_prop(pan_canvas, PanThreshold(2.0))
  session.set_class(pan_canvas, "w-[160px] h-[60px] shrink-0 bg-slate-200")
  session.set_event_listener(
    pan_canvas,
    Some(fn(ev) { if ev is Pan(Move, g) { custom_pans.push(g.dx) } }),
  )

  let pan_img = session.create_node(Image)
  session.set_prop(pan_img, TestId("pan-image"))
  session.set_prop(pan_img, PanEnabled(true))
  session.set_prop(pan_img, PanThreshold(2.0))
  session.set_class(pan_img, "w-[160px] h-[60px] shrink-0")
  session.set_event_listener(
    pan_img,
    Some(fn(ev) { if ev is Pan(Move, g) { img_pans.push(g.dx) } }),
  )

  session.insert_before(session.root_node().id, root)
  session.insert_before(root, stage)
  session.insert_before(stage, overlay_canvas)
  session.insert_before(root, pan_canvas)
  session.insert_before(root, pan_img)
  session.end_batch()

  let cv = win.content_view().unwrap()
  let stage_v = surface
    .view_of(surface.node_by_testid("pan-stage").unwrap())
    .unwrap()
  let canvas_pe_v = surface
    .view_of(surface.node_by_testid("pe-none-canvas").unwrap())
    .unwrap()
  let pan_canvas_v = surface
    .view_of(surface.node_by_testid("pan-custom-canvas").unwrap())
    .unwrap()
  let pan_img_v = surface
    .view_of(surface.node_by_testid("pan-image").unwrap())
    .unwrap()

  // HitTest inside stage over the PointerEvents::None_ Custom canvas must return stage_v!
  let st_win = view_point_in_window(stage_v, 50.0, 50.0)
  let hit = cv.hit_test(cv.convert_point_from_view(st_win))
  assert_true(hit == Some(stage_v))
  assert_false(hit == Some(canvas_pe_v))

  // Drag hit view (stage_v) -> stage crosses threshold on w_mid then emits Pan(Move) on st_win1
  let st_mid = @CoreFoundation.CGPoint::new(st_win.x + 6.0, st_win.y)
  let st_win1 = @CoreFoundation.CGPoint::new(st_win.x + 18.0, st_win.y)
  stage_v
  .as_nsresponder()
  .mouse_down(
    make_test_mouse_event(
      @AppKit.NSEventType::left_mouse_down(),
      st_win,
      2.0,
      win,
    ),
  )
  stage_v
  .as_nsresponder()
  .mouse_dragged(
    make_test_mouse_event(
      @AppKit.NSEventType::left_mouse_dragged(),
      st_mid,
      2.008,
      win,
    ),
  )
  stage_v
  .as_nsresponder()
  .mouse_dragged(
    make_test_mouse_event(
      @AppKit.NSEventType::left_mouse_dragged(),
      st_win1,
      2.016,
      win,
    ),
  )
  stage_v
  .as_nsresponder()
  .mouse_up(
    make_test_mouse_event(
      @AppKit.NSEventType::left_mouse_up(),
      st_win1,
      2.032,
      win,
    ),
  )
  assert_true(stage_pans.length() >= 1 && (stage_pans[0] - 18.0).abs() < 0.5)

  // Drag Custom("canvas") with PanEnabled(true) directly
  let c0 = view_point_in_window(pan_canvas_v, 20.0, 20.0)
  let c_mid = @CoreFoundation.CGPoint::new(c0.x + 6.0, c0.y)
  let c1 = @CoreFoundation.CGPoint::new(c0.x + 22.0, c0.y)
  pan_canvas_v
  .as_nsresponder()
  .mouse_down(
    make_test_mouse_event(@AppKit.NSEventType::left_mouse_down(), c0, 3.0, win),
  )
  pan_canvas_v
  .as_nsresponder()
  .mouse_dragged(
    make_test_mouse_event(
      @AppKit.NSEventType::left_mouse_dragged(),
      c_mid,
      3.008,
      win,
    ),
  )
  pan_canvas_v
  .as_nsresponder()
  .mouse_dragged(
    make_test_mouse_event(
      @AppKit.NSEventType::left_mouse_dragged(),
      c1,
      3.016,
      win,
    ),
  )
  pan_canvas_v
  .as_nsresponder()
  .mouse_up(
    make_test_mouse_event(@AppKit.NSEventType::left_mouse_up(), c1, 3.032, win),
  )
  assert_true(custom_pans.length() >= 1 && (custom_pans[0] - 22.0).abs() < 0.5)

  // HitTest on Image with PanEnabled(true) hits pan_img_v (not internal NSImageView) and pans
  let i0 = view_point_in_window(pan_img_v, 20.0, 20.0)
  let img_hit = cv.hit_test(cv.convert_point_from_view(i0))
  assert_true(img_hit == Some(pan_img_v))
  let i_mid = @CoreFoundation.CGPoint::new(i0.x + 6.0, i0.y)
  let i1 = @CoreFoundation.CGPoint::new(i0.x + 16.0, i0.y)
  pan_img_v
  .as_nsresponder()
  .mouse_down(
    make_test_mouse_event(@AppKit.NSEventType::left_mouse_down(), i0, 4.0, win),
  )
  pan_img_v
  .as_nsresponder()
  .mouse_dragged(
    make_test_mouse_event(
      @AppKit.NSEventType::left_mouse_dragged(),
      i_mid,
      4.008,
      win,
    ),
  )
  pan_img_v
  .as_nsresponder()
  .mouse_dragged(
    make_test_mouse_event(
      @AppKit.NSEventType::left_mouse_dragged(),
      i1,
      4.016,
      win,
    ),
  )
  pan_img_v
  .as_nsresponder()
  .mouse_up(
    make_test_mouse_event(@AppKit.NSEventType::left_mouse_up(), i1, 4.032, win),
  )
  assert_true(img_pans.length() >= 1 && (img_pans[0] - 16.0).abs() < 0.5)

  session.dispose()
  surface.close()
}

///|
test "Wave3D APPKIT-W3D-01: in-place resize reuses outer shadow, outline, and border layers" {
  let win = make_vibrant_window(
    title="Wave3D In-Place Decoration Resize",
    width=400.0,
    height=300.0,
    fit_screen=false,
  )
  let (surface, session) = mount_session(win)

  session.begin_batch()
  let box_id = session.create_node(VStack)
  session.set_prop(box_id, TestId("w3d-dec-box"))
  session.set_class(
    box_id, "w-[160px] h-[80px] rounded-lg border-t-2 border-blue-500 shadow-lg outline-2 outline-red-500 bg-white",
  )
  session.insert_before(session.root_node().id, box_id)
  session.end_batch()

  let hid = surface.node_by_testid("w3d-dec-box").unwrap()
  let node = surface.nodes.get(hid).unwrap()
  let outer_host = node.outer_shadow_layer.unwrap()
  let outer_sub0 = node.outer_shadow_sublayers[0]
  let outline_l = node.outline_layer.unwrap()
  let top_edge = node.border_layers.unwrap()[0].unwrap()
  assert_eq(node.last_w, 160.0)
  assert_eq(node.last_h, 80.0)

  session.begin_batch()
  session.set_class(
    box_id, "w-[240px] h-[100px] rounded-lg border-t-2 border-blue-500 shadow-lg outline-2 outline-red-500 bg-white",
  )
  session.end_batch()

  assert_eq(node.last_w, 240.0)
  assert_eq(node.last_h, 100.0)
  assert_true(physical_equal(node.outer_shadow_layer.unwrap(), outer_host))
  assert_true(physical_equal(node.outer_shadow_sublayers[0], outer_sub0))
  assert_true(physical_equal(node.outline_layer.unwrap(), outline_l))
  assert_true(physical_equal(node.border_layers.unwrap()[0].unwrap(), top_edge))

  session.dispose()
  surface.close()
}

///|
test "Wave3D APPKIT-W3D-02: in_live_resize defers off-screen scroll child frame until flush" {
  let win = make_vibrant_window(
    title="Wave3D Live Resize Defer",
    width=400.0,
    height=320.0,
    fit_screen=false,
  )
  let (surface, session) = mount_session(win)

  session.begin_batch()
  let scroll_id = session.create_node(Scroll)
  session.set_prop(scroll_id, TestId("w3d-scroll"))
  session.set_class(scroll_id, "w-[320px] h-[240px] flex flex-col")

  let near_id = session.create_node(VStack)
  session.set_prop(near_id, TestId("w3d-near"))
  session.set_class(near_id, "w-[200px] h-[40px] shrink-0 bg-white")

  let spacer_id = session.create_node(VStack)
  session.set_class(spacer_id, "w-[200px] h-[900px] shrink-0")

  let far_id = session.create_node(VStack)
  session.set_prop(far_id, TestId("w3d-far"))
  session.set_class(far_id, "w-[200px] h-[60px] shrink-0 bg-white")

  session.insert_before(session.root_node().id, scroll_id)
  session.insert_before(scroll_id, near_id)
  session.insert_before(scroll_id, spacer_id)
  session.insert_before(scroll_id, far_id)
  session.end_batch()

  let near_node = surface.nodes
    .get(surface.node_by_testid("w3d-near").unwrap())
    .unwrap()
  let far_node = surface.nodes
    .get(surface.node_by_testid("w3d-far").unwrap())
    .unwrap()
  assert_eq(near_node.last_w, 200.0)
  assert_eq(far_node.last_w, 200.0)
  assert_true(far_node.last_y >= 900.0)

  surface.in_live_resize = true
  session.begin_batch()
  session.set_class(near_id, "w-[260px] h-[40px] shrink-0 bg-white")
  session.set_class(far_id, "w-[260px] h-[60px] shrink-0 bg-white")
  session.end_batch()

  assert_eq(near_node.last_w, 260.0)
  assert_false(near_node.has_deferred_frame)
  assert_true(far_node.has_deferred_frame)
  assert_eq(far_node.last_w, 200.0)

  surface.in_live_resize = false
  surface.flush_deferred_frames()
  assert_false(far_node.has_deferred_frame)
  assert_eq(far_node.last_w, 260.0)

  session.dispose()
  surface.close()
}

///|
test "Wave3E P0-1: in_live_resize deferred child flushes on set_scroll_offset and reveal_node, and deferred ancestor keeps child deferred" {
  let win = make_vibrant_window(
    title="Wave3E Deferred Flush",
    width=420.0,
    height=320.0,
    fit_screen=false,
  )
  let (surface, session) = mount_session(win)

  session.begin_batch()
  let scroll_id = session.create_node(Scroll)
  session.set_prop(scroll_id, TestId("w3e-scroll"))
  session.set_class(scroll_id, "w-[320px] h-[240px] flex flex-col")

  let spacer_id = session.create_node(VStack)
  session.set_class(spacer_id, "w-[200px] h-[900px] shrink-0")

  let far_parent_id = session.create_node(VStack)
  session.set_prop(far_parent_id, TestId("w3e-far-parent"))
  session.set_class(far_parent_id, "w-[200px] h-[80px] shrink-0 flex flex-col")

  let far_child_id = session.create_node(VStack)
  session.set_prop(far_child_id, TestId("w3e-far-child"))
  session.set_class(far_child_id, "w-[120px] h-[30px] shrink-0 bg-white")

  session.insert_before(session.root_node().id, scroll_id)
  session.insert_before(scroll_id, spacer_id)
  session.insert_before(scroll_id, far_parent_id)
  session.insert_before(far_parent_id, far_child_id)
  session.end_batch()

  let sc_hid = surface.node_by_testid("w3e-scroll").unwrap()
  let fp_node = surface.nodes
    .get(surface.node_by_testid("w3e-far-parent").unwrap())
    .unwrap()
  let fc_hid = surface.node_by_testid("w3e-far-child").unwrap()
  let fc_node = surface.nodes.get(fc_hid).unwrap()

  // Start live resize and shrink far_parent & far_child offscreen: BOTH stay deferred.
  surface.in_live_resize = true
  session.begin_batch()
  session.set_class(far_parent_id, "w-[240px] h-[80px] shrink-0 flex flex-col")
  session.set_class(far_child_id, "w-[150px] h-[30px] shrink-0 bg-white")
  session.end_batch()
  assert_true(fp_node.has_deferred_frame)
  assert_true(fc_node.has_deferred_frame)
  assert_eq(fc_node.last_w, 120.0)

  // Programmatic scroll via set_scroll_offset must flush deferred frames immediately.
  surface.set_scroll_offset(sc_hid, 0.0, 200.0)
  assert_false(fp_node.has_deferred_frame)
  assert_false(fc_node.has_deferred_frame)
  assert_eq(fp_node.last_w, 240.0)
  assert_eq(fc_node.last_w, 150.0)

  // Reset scroll to top (drain pending_scrolls via commit before next batch), defer again, then test reveal_node flushes before convertRect.
  surface.set_scroll_offset(sc_hid, 0.0, 0.0)
  surface.commit()
  session.begin_batch()
  session.set_class(far_parent_id, "w-[260px] h-[80px] shrink-0 flex flex-col")
  session.set_class(far_child_id, "w-[170px] h-[30px] shrink-0 bg-white")
  session.end_batch()
  assert_true(fp_node.has_deferred_frame)
  assert_true(fc_node.has_deferred_frame)
  assert_true(surface.reveal_node(fc_hid, 16.0))
  assert_false(fp_node.has_deferred_frame)
  assert_false(fc_node.has_deferred_frame)
  assert_eq(fc_node.last_w, 170.0)

  surface.in_live_resize = false
  session.dispose()
  surface.close()
}

///|
test "Wave3E P1-3: sync_appkit_shadows negative-spread tiny size keeps sublayer count and reuses in-place" {
  let win = make_vibrant_window(
    title="Wave3E Shadow Reuse",
    width=300.0,
    height=200.0,
    fit_screen=false,
  )
  let (surface, session) = mount_session(win)

  session.begin_batch()
  let box_id = session.create_node(VStack)
  session.set_prop(box_id, TestId("w3e-neg-shadow"))
  session.set_class(
    box_id, "w-[4px] h-[4px] shadow-[0_4px_12px_-6px_rgba(0,0,0,0.4)] bg-white/50",
  )
  session.insert_before(session.root_node().id, box_id)
  session.end_batch()

  let hid = surface.node_by_testid("w3e-neg-shadow").unwrap()
  let node = surface.nodes.get(hid).unwrap()
  assert_eq(node.outer_shadow_sublayers.length(), 1)
  let sub0 = node.outer_shadow_sublayers[0]
  assert_true(sub0.is_hidden())

  // Growing past spread*2 shows and reuses the exact same sublayer in-place.
  session.begin_batch()
  session.set_class(
    box_id, "w-[80px] h-[40px] shadow-[0_4px_12px_-6px_rgba(0,0,0,0.4)] bg-white/50",
  )
  session.end_batch()
  assert_eq(node.outer_shadow_sublayers.length(), 1)
  assert_true(physical_equal(node.outer_shadow_sublayers[0], sub0))
  assert_false(sub0.is_hidden())

  // Collapsing to zero size cleanly clears shadow layers/masks without stale state.
  session.begin_batch()
  session.set_class(
    box_id, "w-[0px] h-[0px] shadow-[0_4px_12px_-6px_rgba(0,0,0,0.4)] bg-white/50",
  )
  session.end_batch()
  assert_eq(node.outer_shadow_sublayers.length(), 0)
  assert_true(node.outer_shadow_mask_layer is None)

  session.dispose()
  surface.close()
}
