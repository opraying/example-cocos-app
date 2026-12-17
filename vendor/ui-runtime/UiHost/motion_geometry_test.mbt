///|
test "matched_geometry nested cross-container exit records root-space frame and preserves exact dx delta" {
  let mock = @HostTesting.MockNativeHost::new(
    viewport_w=600.0,
    viewport_h=400.0,
  )
  let anim_calls : Array[(Int32, @Taffy.Rect, @Taffy.Rect)] = []
  mock.set_motion_ops(
    Some(
      @HostDriverCore.HostMotionOps::make(
        animate_frame=fn(node, from_rect, to_rect, _tr) {
          anim_calls.push((node, from_rect, to_rect))
        },
        animate_visuals=fn(_n, _prev, _next, _patch, _tr) { () },
        presentation_frame=fn(node) { mock.frame_of(node) },
      ),
    ),
  )
  let session = @UiHost.UiHostSession::new(mock.host_ops())

  session.begin_batch()
  let root_col = session.create_node(VStack)
  let top_bar = session.create_node(VStack)
  session.set_prop(top_bar, Padding(@UiHostCore.Insets::all(12.0)))
  let tab_row = session.create_node(HStack)
  session.set_prop(tab_row, Spacing(20.0))

  let tab0 = session.create_node(VStack)
  session.set_prop(tab0, Width(80.0))
  session.set_prop(tab0, Height(28.0))
  let tab1 = session.create_node(VStack)
  session.set_prop(tab1, Width(80.0))
  session.set_prop(tab1, Height(28.0))

  let pill0 = session.create_node(VStack)
  session.set_prop(pill0, Width(80.0))
  session.set_prop(pill0, Height(28.0))
  session.set_prop(pill0, CustomProp("__matched_geometry", Str("top-tab")))
  session.set_prop(
    pill0,
    CustomProp(
      "__matched_transition",
      Str(@UiHostCore.anim_timing(duration_ms=200.0, easing=EaseOut).encode()),
    ),
  )

  session.insert_before(session.root_node().id, root_col)
  session.insert_before(root_col, top_bar)
  session.insert_before(top_bar, tab_row)
  session.insert_before(tab_row, tab0)
  session.insert_before(tab_row, tab1)
  session.insert_before(tab0, pill0)
  session.end_batch()
  session.flush()

  let tab0_rect = mock.frame_of(session.host_node_of(tab0).unwrap()).unwrap()
  let tab1_rect = mock.frame_of(session.host_node_of(tab1).unwrap()).unwrap()
  assert_true(tab1_rect.x > tab0_rect.x)

  // Verify imperative presentation_frame_of returns root-space coordinates including top_bar padding.
  let pill0_abs = session.presentation_frame_of(pill0).unwrap()
  assert_eq(pill0_abs.x, 12.0 + tab0_rect.x)
  assert_eq(pill0_abs.y, 12.0)

  // Move matched_geometry pill from tab0 -> tab1 across nested containers.
  anim_calls.clear()
  session.begin_batch()
  let pill1 = session.create_node(VStack)
  session.set_prop(pill1, Width(80.0))
  session.set_prop(pill1, Height(28.0))
  session.set_prop(pill1, CustomProp("__matched_geometry", Str("top-tab")))
  session.set_prop(
    pill1,
    CustomProp(
      "__matched_transition",
      Str(@UiHostCore.anim_timing(duration_ms=200.0, easing=EaseOut).encode()),
    ),
  )
  session.destroy_node(pill0)
  session.insert_before(tab1, pill1)
  session.end_batch()
  session.flush()

  let pill1_host = session.host_node_of(pill1).unwrap()
  let matched = anim_calls.filter(fn(c) { c.0 == pill1_host })
  assert_eq(matched.length(), 1)
  let (_node, from_r, to_r) = matched[0]
  assert_eq(from_r.x, tab0_rect.x - tab1_rect.x)
  assert_eq(from_r.y, 0.0)
  assert_eq(to_r.x, 0.0)
  assert_eq(to_r.y, 0.0)

  // Verify imperative forwarding triggers HostMotionOps::animate_frame.
  let before_imp = anim_calls.length()
  assert_true(
    session.animate_frame_imperative(
      pill1,
      from_r,
      to_r,
      @UiHostCore.anim_timing(duration_ms=150.0, easing=EaseOut),
    ),
  )
  assert_eq(anim_calls.length(), before_imp + 1)

  session.dispose()
}

///|
test "retiring node clears TestId immediately and finalizes when parent is destroyed" {
  let mock = @HostTesting.MockNativeHost::new(
    viewport_w=400.0,
    viewport_h=300.0,
  )
  let retire_cbs : Array[(Int32, () -> Unit)] = []
  let cancelled : Array[Int32] = []
  mock.set_motion_ops(
    Some(
      @HostDriverCore.HostMotionOps::make(
        animate_frame=fn(_n, _from, _to, _tr) { () },
        animate_visuals=fn(_n, _prev, _next, _patch, _tr) { () },
        retire_node=fn(node, _fx, _tr, finalize) {
          retire_cbs.push((node, finalize))
          true
        },
        cancel_node=fn(node) { cancelled.push(node) },
      ),
    ),
  )
  let session = @UiHost.UiHostSession::new(mock.host_ops())

  session.begin_batch()
  let container = session.create_node(VStack)
  let card = session.create_node(VStack)
  session.set_prop(card, Width(120.0))
  session.set_prop(card, Height(40.0))
  session.set_prop(card, TestId("retiring-card"))
  session.set_prop(card, CustomProp("__presence_exit", Str("fade")))
  session.set_prop(
    card,
    CustomProp(
      "__presence_transition",
      Str(@UiHostCore.anim_timing(duration_ms=200.0, easing=EaseOut).encode()),
    ),
  )
  session.insert_before(session.root_node().id, container)
  session.insert_before(container, card)
  session.end_batch()
  session.flush()

  let container_host = session.host_node_of(container).unwrap()
  let card_host = session.host_node_of(card).unwrap()
  assert_eq(mock.node_by_testid("retiring-card"), Some(card_host))

  // 1. Retiring card must clear TestId immediately before completion callback fires.
  session.begin_batch()
  session.destroy_node(card)
  session.end_batch()
  assert_eq(retire_cbs.length(), 1)
  assert_eq(mock.node_by_testid("retiring-card"), None)
  // Retiring child stays physically under container until finalize() or parent teardown.
  assert_eq(mock.children_of(container_host), [card_host])

  // 2. Destroying the parent container while card is mid-retire must immediately finalize
  //    the retiring child (cancelling its CA animation, detaching, destroying) before
  //    container is recycled or destroyed.
  let destroys_before = mock.destroyed_count()
  session.begin_batch()
  session.destroy_node(container)
  session.end_batch()
  assert_true(cancelled.contains(card_host))
  assert_eq(mock.children_of(container_host), [])
  let destroys_after_parent = mock.destroyed_count()
  assert_true(destroys_after_parent >= destroys_before + 1)

  // 3. Stale compositor completion callback firing later is an idempotent no-op.
  (retire_cbs[0].1)()
  assert_eq(mock.destroyed_count(), destroys_after_parent)

  session.dispose()
}

///|
test "compositor motion enforces 0-tick stepping, reduce_motion suppression, keyframe sync, and cancel_motion_of" {
  let mock = @HostTesting.MockNativeHost::new(
    viewport_w=400.0,
    viewport_h=300.0,
  )
  let frame_calls : Ref[Int32] = { val: 0, }
  let visual_calls : Ref[Int32] = { val: 0, }
  let enter_calls : Ref[Int32] = { val: 0, }
  let retire_calls : Ref[Int32] = { val: 0, }
  let cancelled : Array[Int32] = []
  let keyframe_log : Array[(Int32, String?)] = []
  mock.set_motion_ops(
    Some(
      @HostDriverCore.HostMotionOps::make(
        animate_frame=fn(_n, _from, _to, _tr) { frame_calls.val += 1 },
        animate_visuals=fn(_n, _prev, _next, _patch, _tr) {
          visual_calls.val += 1
        },
        animate_presence_enter=fn(_n, _fx, _tr) { enter_calls.val += 1 },
        retire_node=fn(_n, _fx, _tr, _finalize) {
          retire_calls.val += 1
          true
        },
        presentation_frame=fn(node) { mock.frame_of(node) },
        cancel_node=fn(node) { cancelled.push(node) },
        sync_keyframe_animation=fn(node, anim) {
          keyframe_log.push((node, anim))
        },
      ),
    ),
  )
  let session = @UiHost.UiHostSession::new(mock.host_ops())

  session.begin_batch()
  let card = session.create_node(VStack)
  session.set_prop(card, Width(100.0))
  session.set_prop(card, Height(40.0))
  session.set_prop(
    card,
    ClassName("bg-blue-500 transition-all duration-200 animate-spin"),
  )
  session.set_prop(
    card,
    CustomProp(
      "__motion_transition",
      Str(@UiHostCore.anim_timing(duration_ms=150.0, easing=EaseOut).encode()),
    ),
  )
  session.set_prop(card, CustomProp("__motion_layout", Bool(true)))
  session.set_prop(card, CustomProp("__presence_enter", Str("fade")))
  session.set_prop(card, CustomProp("__presence_exit", Str("fade")))
  session.insert_before(session.root_node().id, card)
  session.end_batch()
  session.flush()

  assert_false(session.has_active_animations())
  assert_false(session.advance_frame_ms(16.0))
  assert_eq(enter_calls.val, 1)
  let card_host = session.host_node_of(card).unwrap()
  assert_eq(keyframe_log, [(card_host, Some("spin 1s linear infinite"))])

  // Visual + layout update stays 0-tick on main thread and delegates to compositor.
  session.begin_batch()
  session.configure_next_layout_animation(
    @UiHostCore.LayoutAnimationConfig::ease_in_ease_out(duration_ms=180.0),
  )
  session.set_prop(card, Height(90.0))
  session.set_prop(
    card,
    ClassName(
      "bg-emerald-500 opacity-75 transition-all duration-200 animate-spin",
    ),
  )
  session.end_batch()
  session.flush()
  assert_false(session.has_active_animations())
  assert_eq(frame_calls.val, 1)
  assert_eq(visual_calls.val, 1)

  // cancel_motion_of forwards to HostMotionOps::cancel_node
  session.cancel_motion_of(card)
  assert_true(cancelled.contains(card_host))

  // reduce_motion = true clears active keyframe animations and suppresses future compositor calls.
  let frames_before_rm = frame_calls.val
  let visuals_before_rm = visual_calls.val
  session.set_reduce_motion(true)
  assert_eq(keyframe_log[keyframe_log.length() - 1], (card_host, None))
  session.begin_batch()
  session.set_prop(card, Height(120.0))
  session.set_prop(
    card,
    ClassName(
      "bg-rose-500 opacity-50 transition-all duration-200 animate-pulse",
    ),
  )
  session.destroy_node(card)
  session.end_batch()
  session.flush()
  assert_eq(frame_calls.val, frames_before_rm)
  assert_eq(visual_calls.val, visuals_before_rm)
  assert_eq(retire_calls.val, 0)
  session.dispose()
}

///|
test "scroll container offsets presentation_frame_of and cross-container matched_geometry" {
  let mock = @HostTesting.MockNativeHost::new(
    viewport_w=500.0,
    viewport_h=400.0,
  )
  let anim_calls : Array[(Int32, @Taffy.Rect, @Taffy.Rect)] = []
  mock.set_motion_ops(
    Some(
      @HostDriverCore.HostMotionOps::make(
        animate_frame=fn(node, from_rect, to_rect, _tr) {
          anim_calls.push((node, from_rect, to_rect))
        },
        animate_visuals=fn(_n, _prev, _next, _patch, _tr) { () },
        presentation_frame=fn(node) { mock.frame_of(node) },
      ),
    ),
  )
  let session = @UiHost.UiHostSession::new(mock.host_ops())

  session.begin_batch()
  let root_col = session.create_node(VStack)
  let scroller = session.create_node(Scroll)
  session.set_prop(scroller, Width(240.0))
  session.set_prop(scroller, Height(160.0))
  let spacer = session.create_node(VStack)
  session.set_prop(spacer, Width(240.0))
  session.set_prop(spacer, Height(180.0))
  let item_in_scroll = session.create_node(VStack)
  session.set_prop(item_in_scroll, Width(100.0))
  session.set_prop(item_in_scroll, Height(40.0))
  session.set_prop(
    item_in_scroll,
    CustomProp("__matched_geometry", Str("hero-scroll")),
  )
  session.set_prop(item_in_scroll, ScrollOffsetY(0.0))
  let target_box = session.create_node(VStack)
  session.set_prop(target_box, Width(240.0))
  session.set_prop(target_box, Height(80.0))

  session.insert_before(session.root_node().id, root_col)
  session.insert_before(root_col, scroller)
  session.insert_before(scroller, spacer)
  session.insert_before(scroller, item_in_scroll)
  session.insert_before(root_col, target_box)
  session.end_batch()
  session.flush()

  // Scroll down 120px: item_in_scroll was at content y=180, so visible root-space y must be 60.
  session.begin_batch()
  session.set_prop(scroller, ScrollOffsetY(120.0))
  session.end_batch()
  let abs_scrolled = session.presentation_frame_of(item_in_scroll).unwrap()
  assert_eq(abs_scrolled.y, 60.0)

  // Move matched_geometry node out of scrolled container into target_box (which sits at y=160).
  anim_calls.clear()
  session.begin_batch()
  let item_out = session.create_node(VStack)
  session.set_prop(item_out, Width(100.0))
  session.set_prop(item_out, Height(40.0))
  session.set_prop(
    item_out,
    CustomProp("__matched_geometry", Str("hero-scroll")),
  )
  session.set_prop(
    item_out,
    CustomProp(
      "__matched_transition",
      Str(@UiHostCore.anim_timing(duration_ms=200.0, easing=EaseOut).encode()),
    ),
  )
  session.destroy_node(item_in_scroll)
  session.insert_before(target_box, item_out)
  session.end_batch()
  session.flush()

  let item_out_host = session.host_node_of(item_out).unwrap()
  let matched = anim_calls.filter(fn(c) { c.0 == item_out_host })
  assert_eq(matched.length(), 1)
  // From visible y=60 into target_box at y=160 => local from_rect.y = 60 - 160 = -100.0.
  assert_eq(matched[0].1.y, -100.0)
  assert_eq(matched[0].2.y, 0.0)
  session.dispose()
}

///|
test "Wave5C [P0-2/P2-3]: per-node __motion_transition survives Hidden -> Visible display_mode toggle" {
  let mock = @HostTesting.MockNativeHost::new(
    viewport_w=400.0,
    viewport_h=300.0,
  )
  let anim_calls : Array[(Int32, @Taffy.Rect, @Taffy.Rect)] = []
  mock.set_motion_ops(
    Some(
      @HostDriverCore.HostMotionOps::make(
        animate_frame=fn(node, from_rect, to_rect, _tr) {
          anim_calls.push((node, from_rect, to_rect))
        },
        animate_visuals=fn(_n, _prev, _next, _patch, _tr) { () },
        presentation_frame=fn(node) { mock.frame_of(node) },
      ),
    ),
  )
  let session = @UiHost.UiHostSession::new(mock.host_ops())

  session.begin_batch()
  let root_col = session.create_node(VStack)
  let box = session.create_node(VStack)
  session.set_prop(box, Width(80.0))
  session.set_prop(box, Height(32.0))
  session.set_prop(
    box,
    CustomProp(
      "__motion_transition",
      Str(@UiHostCore.anim_timing(duration_ms=200.0, easing=EaseOut).encode()),
    ),
  )
  session.insert_before(session.root_node().id, root_col)
  session.insert_before(root_col, box)
  session.end_batch()
  session.flush()

  // Toggle Hidden -> Visible and verify layout transition still fires on frame change.
  session.set_display_mode(Hidden)
  session.set_display_mode(Visible)
  anim_calls.clear()
  session.begin_batch()
  session.set_prop(box, Width(160.0))
  session.end_batch()
  session.flush()

  let box_host = session.host_node_of(box).unwrap()
  let fired = anim_calls.filter(fn(c) { c.0 == box_host })
  assert_eq(fired.length(), 1)
  assert_eq(fired[0].1.w, 80.0)
  assert_eq(fired[0].2.w, 160.0)
  session.dispose()
}
