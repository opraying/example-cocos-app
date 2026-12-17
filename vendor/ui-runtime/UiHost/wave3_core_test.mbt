///|
test "B-P0-09: UiHostSession::dispose tears down mounted & detached OS views, cancels motion, blurs focus, and resets active state" {
  let mock = @HostTesting.MockNativeHost::new(
    viewport_w=400.0,
    viewport_h=300.0,
  )
  let cancelled : Array[Int32] = []
  mock.set_motion_ops(
    Some(
      @HostDriverCore.HostMotionOps::make(
        animate_frame=fn(_n, _f, _t, _tr) { () },
        animate_visuals=fn(_n, _p, _nx, _pa, _tr) { () },
        animate_presence_enter=fn(_n, _fx, _tr) { () },
        retire_node=fn(_n, _fx, _tr, _fin) { false },
        cancel_node=fn(n) { cancelled.push(n) },
      ),
    ),
  )
  let session = @UiHost.UiHostSession::new(mock.host_ops())

  session.begin_batch()
  let col = session.create_node(VStack)
  let input = session.create_node(TextField)
  session.set_prop(input, TestId("dispose-input"))
  session.set_prop(input, Value("hello"))
  let btn = session.create_node(RowButton)
  session.set_prop(btn, TestId("dispose-btn"))
  session.set_class(btn, "bg-blue-500 hover:bg-blue-600 active:bg-blue-700")
  session.set_event_listener(btn, has_events=true, Some(fn(_ev) { () }))
  let lbl = session.create_node(Label)
  session.set_prop(lbl, Text("Child"))
  let detached = session.create_node(Label)
  session.set_prop(detached, Text("Detached"))

  session.insert_before(session.root_id(), col)
  session.insert_before(col, input)
  session.insert_before(col, btn)
  session.insert_before(btn, lbl)
  session.end_batch()

  let input_nid = mock.node_by_testid("dispose-input").unwrap()
  let btn_nid = mock.node_by_testid("dispose-btn").unwrap()
  mock.focus(input_nid, true)
  mock.hover(btn_nid, true)
  mock.press_in(btn_nid)
  assert_eq(mock.focused_node(), Some(input_nid))
  assert_eq(mock.live_node_count(), 5)

  let av = @UiHostCore.AnimValue::new(0.0, registry=session.anim_registry())
  av.timing(1.0, duration_ms=200.0, easing=Linear)
  assert_true(session.has_active_animations())

  session.dispose()
  assert_eq(session.node_count(), 0)
  assert_eq(mock.live_node_count(), 0)
  assert_eq(mock.children_of(mock.root_id()).length(), 0)
  assert_eq(mock.focused_node(), None)
  assert_true(cancelled.length() >= 5)
  assert_false(session.has_active_animations())
  // Idempotent on repeat dispose
  session.dispose()
  assert_eq(mock.live_node_count(), 0)
  ignore(detached)
}

///|
test "B-P0-01-UIHOST: relayout_boundaries drains fixed boundary subtree and updates child frames without full-root relayout" {
  let mock = @HostTesting.MockNativeHost::new(
    viewport_w=500.0,
    viewport_h=400.0,
  )
  let session = @UiHost.UiHostSession::new(mock.host_ops())

  session.begin_batch()
  let root_col = session.create_node(VStack)
  session.set_class(root_col, "flex flex-col w-full h-full")

  let untouched = session.create_node(VStack)
  session.set_prop(untouched, TestId("untouched-sib"))
  session.set_class(untouched, "w-[200px] h-[100px] shrink-0")

  let boundary = session.create_node(VStack)
  session.set_prop(boundary, TestId("fixed-boundary"))
  session.set_class(boundary, "flex flex-col w-[240px] h-[160px] shrink-0")

  let child_a = session.create_node(VStack)
  session.set_prop(child_a, TestId("child-a"))
  session.set_class(child_a, "w-[100px] h-[30px] shrink-0")

  let child_b = session.create_node(VStack)
  session.set_prop(child_b, TestId("child-b"))
  session.set_class(child_b, "w-[100px] h-[30px] shrink-0")

  let reported_b_y : Ref[Double] = Ref(-1.0)
  session.set_layout_listener(child_b, Some(fn(r) { reported_b_y.val = r.y }))

  session.insert_before(session.root_id(), root_col)
  session.insert_before(root_col, untouched)
  session.insert_before(root_col, boundary)
  session.insert_before(boundary, child_a)
  session.insert_before(boundary, child_b)
  session.end_batch()

  let sib_nid = mock.node_by_testid("untouched-sib").unwrap()
  let bnd_nid = mock.node_by_testid("fixed-boundary").unwrap()
  let a_nid = mock.node_by_testid("child-a").unwrap()
  let b_nid = mock.node_by_testid("child-b").unwrap()
  assert_eq(mock.frame_of(b_nid).unwrap().y, 30.0)
  assert_eq(reported_b_y.val, 30.0)

  mock.reset_counters()
  session.begin_batch()
  session.set_class(child_a, "w-[100px] h-[55px] shrink-0")
  session.end_batch()

  // Child frames inside boundary updated + layout listener fired
  assert_eq(mock.frame_of(a_nid).unwrap().h, 55.0)
  assert_eq(mock.frame_of(b_nid).unwrap().y, 55.0)
  assert_eq(reported_b_y.val, 55.0)
  // Untouched sibling and boundary itself were NOT re-framed
  assert_eq(mock.frame_updates_of(sib_nid), 0)
  assert_eq(mock.frame_updates_of(bnd_nid), 0)
  assert_eq(mock.set_frame_count(), 2)

  session.dispose()
}

///|
test "G-01: descendant_style_dirty prunes untouched subtrees while preserving global, inherited, focus-within, and positional invalidation" {
  let mock = @HostTesting.MockNativeHost::new(
    viewport_w=400.0,
    viewport_h=600.0,
  )
  let session = @UiHost.UiHostSession::new(mock.host_ops())

  session.begin_batch()
  let root_col = session.create_node(VStack)
  session.set_class(root_col, "flex flex-col w-full bg-white dark:bg-slate-900")
  session.set_prop(root_col, TestId("g01-root"))

  let rows : Array[Int32] = []
  let labels : Array[Int32] = []
  for i in 0..<24 {
    let row = session.create_node(HStack)
    session.set_class(
      row, "flex flex-row h-8 bg-slate-100 first:bg-green-500 focus-within:bg-sky-500",
    )
    let lbl = session.create_node(Label)
    session.set_prop(lbl, Text("Row \{i}"))
    session.set_class(lbl, "text-sm bg-blue-500 text-slate-900")
    session.insert_before(row, lbl)
    session.insert_before(root_col, row)
    rows.push(row)
    labels.push(lbl)
  }
  // Ancestor with inherited text color -> unstyled child label
  let inh_parent = session.create_node(VStack)
  session.set_class(inh_parent, "text-red-500")
  let inh_child = session.create_node(Label)
  session.set_prop(inh_child, Text("Inherited"))
  session.set_prop(inh_child, TestId("inh-child"))
  session.insert_before(inh_parent, inh_child)
  session.insert_before(root_col, inh_parent)

  // Focusable input inside row 10 for focus-within check
  let focus_input = session.create_node(TextField)
  session.set_prop(focus_input, TestId("fw-input"))
  session.set_prop(focus_input, Value(""))
  session.insert_before(rows[10], focus_input)

  session.insert_before(session.root_id(), root_col)
  session.end_batch()

  let passes_after_mount = session.layout_pass_count()
  mock.reset_counters()

  // 1) Single-leaf visual edit skips all 23 other rows and skips layout
  session.begin_batch()
  session.set_class(labels[5], "text-sm bg-red-500 text-slate-900")
  session.end_batch()
  assert_eq(mock.visual_patch_count(), 1)
  assert_eq(mock.set_frame_count(), 0)
  assert_eq(session.layout_pass_count(), passes_after_mount)

  // 2) Inherited text color change propagates to unstyled child label
  let inh_nid = mock.node_by_testid("inh-child").unwrap()
  let before_inh_color = mock.visuals_of(inh_nid).unwrap().text.color
  assert_true(before_inh_color.r() > 180)
  session.begin_batch()
  session.set_class(inh_parent, "text-emerald-500")
  session.end_batch()
  let after_inh_color = mock.visuals_of(inh_nid).unwrap().text.color
  assert_true(after_inh_color.g() > after_inh_color.r())

  // 3) focus-within updates ancestor row 10 without patching unrelated rows
  mock.reset_counters()
  let fw_nid = mock.node_by_testid("fw-input").unwrap()
  mock.focus(fw_nid, true)
  let row10_nid = session.host_node_of(rows[10]).unwrap()
  let row10_vis = mock.visuals_of(row10_nid).unwrap()
  assert_true(row10_vis.view.background.b() > 180)
  assert_true(mock.visual_patch_count() <= 3)

  // 4) Global dark mode invalidates root & dark:* subtrees accurately
  session.set_dark_mode(true)
  let root_nid = mock.node_by_testid("g01-root").unwrap()
  assert_true(mock.visuals_of(root_nid).unwrap().view.background.r() < 40)

  // 5) Positional `first:` updates when inserting a new first child
  let new_first = session.create_node(HStack)
  session.set_class(
    new_first, "flex flex-row h-8 bg-slate-100 first:bg-green-500",
  )
  session.begin_batch()
  session.insert_before(root_col, new_first, before_id=rows[0])
  session.end_batch()
  let old_first_nid = session.host_node_of(rows[0]).unwrap()
  let new_first_nid = session.host_node_of(new_first).unwrap()
  assert_true(mock.visuals_of(new_first_nid).unwrap().view.background.g() > 150)
  // Old first child dropped green `first:` background back to slate-100
  assert_true(mock.visuals_of(old_first_nid).unwrap().view.background.r() > 200)

  session.dispose()
}

///|
test "B-P1-16: AnimValue ticks batch into 1 commit/frame, bypass style_pass, resist Tailwind clobber, and isolate sessions" {
  let mock_a = @HostTesting.MockNativeHost::new(
    viewport_w=400.0,
    viewport_h=400.0,
  )
  let mock_b = @HostTesting.MockNativeHost::new(
    viewport_w=400.0,
    viewport_h=400.0,
  )
  let session_a = @UiHost.UiHostSession::new(mock_a.host_ops())
  let session_b = @UiHost.UiHostSession::new(mock_b.host_ops())

  let g = @Reactive.Graph::new()
  let anims : Array[@UiHostCore.AnimValue] = []
  let boxes : Array[Int32] = []
  let effects : Array[@Reactive.Owner] = []

  session_a.begin_batch()
  let col = session_a.create_node(VStack)
  session_a.set_class(col, "flex flex-col w-full bg-white dark:bg-black")
  session_a.insert_before(session_a.root_id(), col)
  for i in 0..<25 {
    let av = @UiHostCore.AnimValue::new(0.0, graph=g)
    anims.push(av)
    let box = session_a.create_node(VStack)
    session_a.set_class(
      box, "w-[40px] h-[20px] opacity-50 translate-x-4 bg-slate-200 dark:bg-slate-800",
    )
    session_a.set_prop(box, TestId("anim-box-\{i}"))
    session_a.insert_before(col, box)
    boxes.push(box)
    let eff = g.effect(fn() {
      let v = av.get()
      session_a.begin_batch()
      session_a.set_prop(box, Opacity(v))
      session_a.set_prop(box, TranslateX(v * 100.0))
      session_a.end_batch()
    })
    effects.push(eff)
  }
  session_a.end_batch()

  // Start all 25 animations (linear 0.0 -> 1.0 over 100ms)
  for av in anims {
    av.timing(1.0, duration_ms=100.0, easing=Linear)
  }
  // Per-session isolation: session_a is active, unrelated session_b is NOT!
  assert_true(session_a.has_active_animations())
  assert_false(session_b.has_active_animations())

  mock_a.reset_counters()
  for _frame in 0..<4 {
    assert_true(session_a.advance_frame_ms(20.0))
  }
  // 4 frames => EXACTLY 4 commits (NOT 4 * 25 = 100) and ZERO apply_visuals churn!
  assert_eq(mock_a.commit_count(), 4)
  assert_eq(mock_a.visual_patch_count(), 0)

  let box0_nid = mock_a.node_by_testid("anim-box-0").unwrap()
  assert_true((mock_a.opacity_of(box0_nid) - 0.8).abs() < 1.0e-3)
  let (tx0, _, _, _) = mock_a.transform_of(box0_nid)
  assert_true((tx0 - 80.0).abs() < 1.0e-2)

  // Trigger a full style pass via dark mode toggle: Tailwind's `opacity-50 translate-x-4`
  // must NOT clobber the active animated channels!
  session_a.set_dark_mode(true)
  let vis_after_dark = mock_a.visuals_of(box0_nid).unwrap()
  assert_true((vis_after_dark.view.opacity - 0.8).abs() < 1.0e-3)
  assert_true((vis_after_dark.view.transform.tx - 80.0).abs() < 1.0e-2)

  // Removing the animated prop restores Tailwind's `opacity-50` cleanly
  for eff in effects {
    eff.dispose()
  }
  session_a.begin_batch()
  session_a.remove_prop(boxes[0], "opacity")
  session_a.end_batch()
  let vis_restored = mock_a.visuals_of(box0_nid).unwrap()
  assert_true((vis_restored.view.opacity - 0.5).abs() < 1.0e-3)

  session_a.dispose()
  session_b.dispose()
}

///|
test "B-P1-HOST-01: set_layout_listener fires on non-interactive nodes and when attached post-layout" {
  let mock = @HostTesting.MockNativeHost::new(
    viewport_w=360.0,
    viewport_h=240.0,
  )
  let session = @UiHost.UiHostSession::new(mock.host_ops())

  let pre_rect : Ref[@Taffy.Rect?] = Ref(None)
  session.begin_batch()
  let box_pre = session.create_node(VStack)
  session.set_class(box_pre, "w-[120px] h-[44px]")
  // Non-interactive: has_events stays false!
  session.set_layout_listener(box_pre, Some(fn(r) { pre_rect.val = Some(r) }))

  let box_post = session.create_node(VStack)
  session.set_class(box_post, "w-[180px] h-[52px]")

  session.insert_before(session.root_id(), box_pre)
  session.insert_before(session.root_id(), box_post)
  session.end_batch()

  assert_eq(pre_rect.val.unwrap().w, 120.0)
  assert_eq(pre_rect.val.unwrap().h, 44.0)

  // Attach listener AFTER initial layout and verify flush delivers it
  let post_rect : Ref[@Taffy.Rect?] = Ref(None)
  session.set_layout_listener(box_post, Some(fn(r) { post_rect.val = Some(r) }))
  session.flush()
  assert_eq(post_rect.val.unwrap().w, 180.0)
  assert_eq(post_rect.val.unwrap().h, 52.0)

  session.dispose()
}

///|
test "B-P1-HOST-02: definite Length x Length leaves skip host.measure_leaf on mount and text edit" {
  let mock = @HostTesting.MockNativeHost::new(
    viewport_w=400.0,
    viewport_h=300.0,
  )
  let custom_measures : Ref[Int32] = Ref(0)
  mock.define_view(
    "fixed-widget",
    @UiHostCore.HostCustomViewSpec::make(
      create=fn() { mock.alloc_custom_node("fixed-widget") },
      measure_leaf=fn(_n, _aw, _ah) {
        custom_measures.val += 1
        (50.0, 20.0)
      },
    ),
  )
  let session = @UiHost.UiHostSession::new(mock.host_ops())

  session.begin_batch()
  let col = session.create_node(VStack)
  let lbl_prop = session.create_node(Label)
  session.set_prop(lbl_prop, Text("Prop fixed"))
  session.set_prop(lbl_prop, Width(140.0))
  session.set_prop(lbl_prop, Height(36.0))
  session.set_prop(lbl_prop, TestId("lbl-prop"))

  let lbl_tw = session.create_node(Label)
  session.set_prop(lbl_tw, Text("Tailwind fixed"))
  session.set_class(lbl_tw, "w-[160px] h-[40px]")
  session.set_prop(lbl_tw, TestId("lbl-tw"))

  let cust = session.create_node(Custom("fixed-widget"))
  session.set_prop(cust, Width(100.0))
  session.set_prop(cust, Height(50.0))
  session.set_prop(cust, TestId("cust-fixed"))

  session.insert_before(session.root_id(), col)
  session.insert_before(col, lbl_prop)
  session.insert_before(col, lbl_tw)
  session.insert_before(col, cust)
  session.end_batch()

  assert_eq(mock.measure_count(), 0)
  assert_eq(custom_measures.val, 0)
  assert_eq(
    mock.frame_of(mock.node_by_testid("lbl-prop").unwrap()).unwrap().w,
    140.0,
  )
  assert_eq(
    mock.frame_of(mock.node_by_testid("lbl-tw").unwrap()).unwrap().w,
    160.0,
  )
  assert_eq(
    mock.frame_of(mock.node_by_testid("cust-fixed").unwrap()).unwrap().h,
    50.0,
  )

  // Text edits on definite-sized leaves still skip host.measure_leaf
  session.begin_batch()
  session.set_prop(lbl_prop, Text("Much longer replacement text"))
  session.set_prop(lbl_tw, Text("Another long text string"))
  session.end_batch()
  assert_eq(mock.measure_count(), 0)
  assert_eq(custom_measures.val, 0)

  session.dispose()
}

///|
test "B-P1-17: end_batch re-entrancy loop runs follow-up commit cleanly and finalizes visuals/motion post-layout" {
  let mock = @HostTesting.MockNativeHost::new(
    viewport_w=400.0,
    viewport_h=300.0,
  )
  let trace : Array[String] = []
  let base_ops = mock.host_ops()
  let wrapped_motion : @HostDriverCore.HostMotionOps[Int32] = @HostDriverCore.HostMotionOps::make(
    animate_frame=fn(_n, _f, _t, _tr) { trace.push("animate_frame") },
    animate_visuals=fn(_n, _p, _nx, _pa, _tr) { trace.push("animate_visuals") },
    animate_presence_enter=fn(_n, _fx, _tr) { () },
    retire_node=fn(_n, _fx, _tr, _fin) { false },
    cancel_node=fn(_n) { () },
  )
  let ops : @HostDriverCore.HostOps[Int32] = @HostDriverCore.HostOps::make(
    root_node=base_ops.root_node,
    create_node=base_ops.create_node,
    insert_before=base_ops.insert_before,
    detach_node=base_ops.detach_node,
    destroy_node=base_ops.destroy_node,
    set_prop=base_ops.set_prop,
    set_listener=base_ops.set_listener,
    run_host_effect=base_ops.run_host_effect,
    set_window_title=base_ops.set_window_title,
    commit=fn() {
      trace.push("commit")
      (base_ops.commit)()
    },
    engine_layout=base_ops.engine_layout,
    viewport_size=base_ops.viewport_size,
    titlebar_safe_insets=base_ops.titlebar_safe_insets,
    measure_leaf=base_ops.measure_leaf,
    set_frame=fn(n, x, y, w, h) {
      trace.push("set_frame")
      (base_ops.set_frame)(n, x, y, w, h)
    },
    set_scroll_content_size=base_ops.set_scroll_content_size,
    set_scroll_offset=base_ops.set_scroll_offset,
    bring_to_front=base_ops.bring_to_front,
    set_popover_frame=base_ops.set_popover_frame,
    apply_visuals=fn(n, v, p) {
      trace.push("apply_visuals")
      (base_ops.apply_visuals)(n, v, p)
    },
    set_tracked_states=base_ops.set_tracked_states,
    motion=wrapped_motion,
  )
  let session = @UiHost.UiHostSession::new(ops)

  // 1) Post-layout visual ordering: set_frame runs BEFORE deferred apply_visuals
  session.begin_batch()
  let box_a = session.create_node(VStack)
  session.set_class(box_a, "w-[120px] h-[40px] bg-blue-500 transition-colors")
  session.set_prop(box_a, TestId("ord-a"))
  let box_b = session.create_node(VStack)
  session.set_class(box_b, "w-[120px] h-[40px] bg-slate-200")
  session.set_prop(box_b, TestId("ord-b"))

  // 2) Re-entrant batch inside layout_listener triggers a follow-up commit inside outer end_batch
  let triggered = Ref(false)
  session.set_layout_listener(
    box_a,
    Some(fn(_r) {
      if !triggered.val {
        triggered.val = true
        session.begin_batch()
        session.set_class(box_b, "w-[120px] h-[88px] bg-slate-200")
        session.end_batch()
      }
    }),
  )
  session.insert_before(session.root_id(), box_a)
  session.insert_before(session.root_id(), box_b)
  session.end_batch()

  // Verify set_frame occurred before apply_visuals on initial commit
  let mut first_frame_idx = -1
  let mut first_vis_idx = -1
  for i in 0..<trace.length() {
    if first_frame_idx < 0 && trace[i] == "set_frame" {
      first_frame_idx = i
    }
    if first_vis_idx < 0 && trace[i] == "apply_visuals" {
      first_vis_idx = i
    }
  }
  assert_true(first_frame_idx >= 0 && first_vis_idx > first_frame_idx)

  // Verify follow-up re-entrant batch already committed box_b's new height
  assert_eq(mock.commit_count(), 2)
  assert_eq(
    mock.frame_of(mock.node_by_testid("ord-b").unwrap()).unwrap().h,
    88.0,
  )

  // 3) Simultaneous size + color change runs set_frame BEFORE apply_visuals & animate_visuals
  trace.clear()
  session.begin_batch()
  session.set_class(box_a, "w-[200px] h-[60px] bg-red-500 transition-colors")
  session.end_batch()
  let mut sf_idx = -1
  let mut av_idx = -1
  let mut anim_v_idx = -1
  for i in 0..<trace.length() {
    if sf_idx < 0 && trace[i] == "set_frame" {
      sf_idx = i
    }
    if av_idx < 0 && trace[i] == "apply_visuals" {
      av_idx = i
    }
    if anim_v_idx < 0 && trace[i] == "animate_visuals" {
      anim_v_idx = i
    }
  }
  assert_true(sf_idx >= 0 && av_idx > sf_idx && anim_v_idx > sf_idx)

  session.dispose()
}

///|
test "B-P0-17/18/19 + B-P1-06 + B-P0-20: z_index ordering, 4-mode pointerEvents, Disabled(true) mid-press, and NaN/Inf frame guard" {
  let mock = @HostTesting.MockNativeHost::new(
    viewport_w=400.0,
    viewport_h=300.0,
  )
  let session = @UiHost.UiHostSession::new(mock.host_ops())

  // 1) z_index sibling ordering + bring_to_front syncs MockNativeHost children_of
  session.begin_batch()
  let z_parent = session.create_node(ZStack)
  session.set_prop(z_parent, TestId("z-parent"))
  session.set_class(z_parent, "w-[200px] h-[100px]")

  let hi = session.create_node(VStack)
  session.set_prop(hi, TestId("z-hi"))
  session.set_class(hi, "z-50 w-[50px] h-[50px]")

  let mid = session.create_node(VStack)
  session.set_prop(mid, TestId("z-mid"))
  session.set_class(mid, "z-10 w-[50px] h-[50px]")

  let lo = session.create_node(VStack)
  session.set_prop(lo, TestId("z-lo"))
  session.set_class(lo, "z-0 w-[50px] h-[50px]")

  session.insert_before(session.root_id(), z_parent)
  session.insert_before(z_parent, hi)
  session.insert_before(z_parent, mid)
  session.insert_before(z_parent, lo)
  session.end_batch()

  let zp_nid = mock.node_by_testid("z-parent").unwrap()
  let hi_nid = mock.node_by_testid("z-hi").unwrap()
  let mid_nid = mock.node_by_testid("z-mid").unwrap()
  let lo_nid = mock.node_by_testid("z-lo").unwrap()
  assert_eq(mock.children_of(zp_nid), [lo_nid, mid_nid, hi_nid])

  // Raise lo to z-50: stable ascending order puts lo after hi
  session.begin_batch()
  session.set_class(lo, "z-50 w-[50px] h-[50px]")
  session.end_batch()
  assert_eq(mock.children_of(zp_nid), [mid_nid, hi_nid, lo_nid])

  // 2) 4-mode pointerEvents (none, box-none, box-only, auto)
  let hits : Array[String] = []
  session.begin_batch()
  let p_none = session.create_node(VStack)
  session.set_class(p_none, "pointer-events-none w-[80px] h-[40px]")
  session.set_prop(p_none, TestId("pe-none"))
  session.set_event_listener(
    p_none,
    has_events=true,
    Some(fn(ev) { if ev == Press { hits.push("none-p") } }),
  )
  let c_none = session.create_node(RowButton)
  session.set_prop(c_none, TestId("pe-none-c"))
  session.set_event_listener(
    c_none,
    has_events=true,
    Some(fn(ev) { if ev == Press { hits.push("none-c") } }),
  )
  session.insert_before(p_none, c_none)

  let p_box_none = session.create_node(VStack)
  session.set_class(p_box_none, "pointer-events-box-none w-[80px] h-[40px]")
  session.set_prop(p_box_none, TestId("pe-box-none"))
  session.set_event_listener(
    p_box_none,
    has_events=true,
    Some(fn(ev) { if ev == Press { hits.push("bn-p") } }),
  )
  let c_box_none = session.create_node(RowButton)
  session.set_prop(c_box_none, TestId("pe-box-none-c"))
  session.set_event_listener(
    c_box_none,
    has_events=true,
    Some(fn(ev) { if ev == Press { hits.push("bn-c") } }),
  )
  session.insert_before(p_box_none, c_box_none)

  let p_box_only = session.create_node(VStack)
  session.set_class(p_box_only, "pointer-events-box-only w-[80px] h-[40px]")
  session.set_prop(p_box_only, TestId("pe-box-only"))
  session.set_event_listener(
    p_box_only,
    has_events=true,
    Some(fn(ev) { if ev == Press { hits.push("bo-p") } }),
  )
  let c_box_only = session.create_node(RowButton)
  session.set_prop(c_box_only, TestId("pe-box-only-c"))
  session.set_event_listener(
    c_box_only,
    has_events=true,
    Some(fn(ev) { if ev == Press { hits.push("bo-c") } }),
  )
  session.insert_before(p_box_only, c_box_only)

  session.insert_before(session.root_id(), p_none)
  session.insert_before(session.root_id(), p_box_none)
  session.insert_before(session.root_id(), p_box_only)
  session.end_batch()

  mock.click(mock.node_by_testid("pe-none").unwrap())
  mock.click(mock.node_by_testid("pe-none-c").unwrap())
  mock.click(mock.node_by_testid("pe-box-none").unwrap())
  mock.click(mock.node_by_testid("pe-box-none-c").unwrap())
  mock.click(mock.node_by_testid("pe-box-only").unwrap())
  mock.click(mock.node_by_testid("pe-box-only-c").unwrap())
  assert_eq(hits, ["bn-c", "bo-p"])

  // 3) B-P1-06: Disabled(true) mid-press cancels press & emits PressOut immediately
  let btn_events : Array[@UiHostCore.HostEvent] = []
  session.begin_batch()
  let dis_btn = session.create_node(RowButton)
  session.set_prop(dis_btn, TestId("dis-btn"))
  session.set_class(dis_btn, "bg-blue-500 active:bg-red-500 w-[80px] h-[32px]")
  session.set_event_listener(
    dis_btn,
    has_events=true,
    Some(fn(ev) { btn_events.push(ev) }),
  )
  session.insert_before(session.root_id(), dis_btn)
  session.end_batch()

  let dis_nid = mock.node_by_testid("dis-btn").unwrap()
  mock.press_in(dis_nid)
  assert_eq(btn_events, [PressIn])
  assert_true(session.get_node(dis_btn).unwrap().pressed)

  session.begin_batch()
  session.set_prop(dis_btn, Disabled(true))
  session.end_batch()
  assert_eq(btn_events, [PressIn, PressOut])
  assert_false(session.get_node(dis_btn).unwrap().pressed)
  // Further presses while disabled are blocked
  mock.click(dis_nid)
  mock.press_in(dis_nid)
  assert_eq(btn_events, [PressIn, PressOut])

  session.dispose()

  // 4) B-P0-20: NaN / Inf frame guard guarantees zero non-finite coords reach host.set_frame
  let non_finite_frames : Ref[Int32] = Ref(0)
  let total_frames : Ref[Int32] = Ref(0)
  let next_id : Ref[Int32] = Ref(1)
  let guard_ops = @HostDriverCore.HostOps::make(
    root_node=fn() { 0 },
    create_node=fn(_k) {
      let id = next_id.val
      next_id.val += 1
      id
    },
    insert_before=fn(_p, _c, _a) { () },
    detach_node=fn(_c) { () },
    destroy_node=fn(_n) { () },
    set_prop=fn(_n, _p) { () },
    set_listener=fn(_n, _cb) { () },
    run_host_effect=fn(_k, _t, _a) { "" },
    set_window_title=fn(_t) { () },
    engine_layout=true,
    viewport_size=fn() { (400.0, 300.0, 1.0) },
    measure_leaf=fn(_n, _aw, _ah) { (0.0 / 0.0, 1.0 / 0.0) },
    set_frame=fn(_n, x, y, w, h) {
      total_frames.val += 1
      if x.is_nan() ||
        x.is_inf() ||
        y.is_nan() ||
        y.is_inf() ||
        w.is_nan() ||
        w.is_inf() ||
        h.is_nan() ||
        h.is_inf() ||
        w < 0.0 ||
        h < 0.0 {
        non_finite_frames.val += 1
      }
    },
  )
  let guard_sess = @UiHost.UiHostSession::new(guard_ops)
  guard_sess.begin_batch()
  let bad_leaf = guard_sess.create_node(Label)
  guard_sess.set_prop(bad_leaf, Text("Bad"))
  let bad_box = guard_sess.create_node(VStack)
  guard_sess.set_prop(bad_box, Width(0.0 / 0.0))
  guard_sess.set_prop(bad_box, Height(1.0 / 0.0))
  guard_sess.insert_before(guard_sess.root_id(), bad_leaf)
  guard_sess.insert_before(guard_sess.root_id(), bad_box)
  guard_sess.end_batch()
  assert_true(total_frames.val >= 2)
  assert_eq(non_finite_frames.val, 0)
  guard_sess.dispose()
}

///|
test "Wave 3.1a additive contracts: ViewRecyclePool + retiring_nodes guard + DisplayMode + side-effect-free measure" {
  let mock = @HostTesting.MockNativeHost::new(
    viewport_w=400.0,
    viewport_h=300.0,
    recycle=true,
  )
  let pending_finalizes : Array[() -> Unit] = []
  mock.set_motion_ops(
    Some(
      @HostDriverCore.HostMotionOps::make(
        animate_frame=fn(_n, _f, _t, _tr) { () },
        animate_visuals=fn(_n, _p, _nx, _pa, _tr) { () },
        animate_presence_enter=fn(_n, _fx, _tr) { () },
        retire_node=fn(_n, _fx, _tr, fin) {
          pending_finalizes.push(fin)
          true
        },
        cancel_node=fn(_n) { () },
      ),
    ),
  )
  let session = @UiHost.UiHostSession::new(mock.host_ops())

  // 1) Side-effect-free measure() BEFORE first flush (even on un-flushed Tailwind tree!)
  let root_box = session.create_node(VStack)
  session.set_class(root_box, "flex flex-col w-[180px] h-[90px]")
  let lbl = session.create_node(Label)
  session.set_prop(lbl, Text("Hello"))
  session.set_prop(lbl, TestId("rec-lbl"))
  session.set_class(lbl, "bg-red-500 w-[100px] h-[24px]")
  session.insert_before(root_box, lbl)
  session.insert_before(session.root_id(), root_box)

  let (pre_w, pre_h) = session.measure(400.0, 300.0)
  assert_eq(pre_w, 180.0)
  assert_eq(pre_h, 90.0)
  assert_eq(session.layout_pass_count(), 0)
  assert_eq(mock.set_frame_count(), 0)
  assert_eq(mock.commit_count(), 0)
  assert_eq(session.frame_of_id(root_box), None)

  // Flush & verify measure() after flush still has zero side effects
  session.flush()
  let passes_before = session.layout_pass_count()
  let frames_before = mock.set_frame_count()
  let commits_before = mock.commit_count()
  let saved_frame = session.frame_of_id(root_box)
  let (post_w, post_h) = session.measure(400.0, 300.0)
  assert_eq(post_w, 180.0)
  assert_eq(post_h, 90.0)
  assert_eq(session.layout_pass_count(), passes_before)
  assert_eq(mock.set_frame_count(), frames_before)
  assert_eq(mock.commit_count(), commits_before)
  assert_eq(session.frame_of_id(root_box), saved_frame)

  // 2) ViewRecyclePool: destroy recycles clean OS handle; create reuses with 0 leaked state
  let old_handle = session.host_node_of(lbl).unwrap()
  let created_before = mock.created_count()
  session.destroy_node(lbl)
  assert_eq(mock.recycled_count(), 1)
  assert_eq(mock.pooled_count(), 1)
  assert_eq(session.recycle_pool_stats().pooled, 1)

  let lbl2 = session.create_node(Label)
  let reused_handle = session.host_node_of(lbl2).unwrap()
  assert_eq(reused_handle, old_handle)
  assert_eq(mock.created_count(), created_before)
  assert_eq(mock.reused_count(), 1)
  assert_eq(session.recycle_pool_stats().hits, 1L)
  // Zero leaked props or visuals on reused view
  assert_eq(mock.prop_of(reused_handle, "text"), None)
  assert_eq(mock.prop_of(reused_handle, "testid"), None)
  assert_eq(mock.visuals_of(reused_handle), None)

  // 3) retiring_nodes guard: exiting/animating nodes NEVER enter the recycle pool
  let exiting = session.create_node(VStack)
  session.set_prop(
    exiting,
    CustomProp(
      "__presence_exit",
      Str(@UiHostCore.PresenceEffect::Fade.encode()),
    ),
  )
  session.insert_before(root_box, exiting)
  session.flush()
  let recycled_before_exit = mock.recycled_count()
  let destroyed_before_exit = mock.destroyed_count()
  session.destroy_node(exiting)
  assert_eq(pending_finalizes.length(), 1)
  assert_eq(mock.recycled_count(), recycled_before_exit)
  assert_eq(mock.pooled_count(), 0)
  // Finalize destroys directly without pooling
  pending_finalizes[0]()
  assert_eq(mock.recycled_count(), recycled_before_exit)
  assert_eq(mock.destroyed_count(), destroyed_before_exit + 1)
  assert_eq(mock.pooled_count(), 0)

  // 4) DisplayMode: Visible -> Suspended -> Visible -> Hidden -> Visible
  session.insert_before(root_box, lbl2)
  session.set_prop(lbl2, TestId("mode-lbl"))
  session.set_prop(lbl2, Text("Alive"))
  let clicks = Ref(0)
  session.set_event_listener(
    lbl2,
    has_events=true,
    Some(fn(ev) { if ev == Press { clicks.val += 1 } }),
  )
  session.flush()
  assert_eq(session.display_mode(), Visible)
  let commits_vis = mock.commit_count()

  // Suspended pauses commits and animation ticks while keeping OS views mounted
  session.set_display_mode(Suspended)
  assert_eq(session.display_mode(), Suspended)
  assert_true(mock.live_node_count() > 0)
  session.begin_batch()
  session.set_prop(lbl2, Text("Updated while suspended"))
  session.end_batch()
  assert_eq(mock.commit_count(), commits_vis)
  assert_false(session.advance_frame_ms(16.0))

  // Resume to Visible flushes deferred work
  session.set_display_mode(Visible)
  assert_true(mock.commit_count() > commits_vis)

  // Hidden tears down ALL live & pooled OS views (0 live views) while retaining session tree
  session.set_display_mode(Hidden)
  assert_eq(session.display_mode(), Hidden)
  assert_eq(mock.live_node_count(), 0)
  assert_eq(mock.pooled_count(), 0)
  assert_eq(mock.children_of(mock.root_id()).length(), 0)
  assert_eq(session.node_count(), 2)

  // Returning to Visible re-materializes OS views, props, frames, and listeners!
  session.set_display_mode(Visible)
  assert_eq(mock.live_node_count(), 2)
  let remat_nid = mock.node_by_testid("mode-lbl").unwrap()
  assert_eq(mock.text_of(remat_nid), "Updated while suspended")
  assert_true(mock.frame_of(remat_nid) is Some(_))
  mock.click(remat_nid)
  assert_eq(clicks.val, 1)

  // drain_recycle_pool destroys pooled handles cleanly
  session.destroy_node(lbl2)
  assert_eq(mock.pooled_count(), 1)
  session.drain_recycle_pool()
  assert_eq(mock.pooled_count(), 0)

  session.dispose()
  assert_eq(mock.live_node_count(), 0)
}

///|
test "B-P1-16: interleaved 2-session begin_batch/end_batch/dispose preserves active AnimRegistry scope" {
  let mock1 = @HostTesting.MockNativeHost::new(
    viewport_w=300.0,
    viewport_h=200.0,
  )
  let mock2 = @HostTesting.MockNativeHost::new(
    viewport_w=300.0,
    viewport_h=200.0,
  )
  let session1 = @UiHost.UiHostSession::new(mock1.host_ops())
  let session2 = @UiHost.UiHostSession::new(mock2.host_ops())

  // Case 1: out-of-order end_batch (s1 begins, s2 begins, s1 ends, s2 reads av2, s2 ends)
  let av2 = @UiHostCore.AnimValue::new(0.0)
  session1.begin_batch()
  session2.begin_batch()
  session1.end_batch()
  ignore(av2.get())
  session2.end_batch()

  av2.timing(1.0, duration_ms=100.0, easing=Linear)
  assert_false(session1.has_active_animations())
  assert_true(session2.has_active_animations())
  av2.stop()
  assert_false(session2.has_active_animations())

  // Case 2: out-of-order dispose while another session's batch is open
  let av3 = @UiHostCore.AnimValue::new(0.0)
  session1.begin_batch()
  session2.begin_batch()
  session1.dispose()
  ignore(av3.get())
  session2.end_batch()

  av3.timing(1.0, duration_ms=100.0, easing=Linear)
  assert_false(session1.has_active_animations())
  assert_true(session2.has_active_animations())
  av3.stop()
  assert_false(session2.has_active_animations())

  // Stack must be completely empty after both sessions finish: standalone AnimValue stays unbound
  let av_global = @UiHostCore.AnimValue::new(0.0)
  ignore(av_global.get())
  av_global.timing(1.0, duration_ms=100.0, easing=Linear)
  assert_false(session2.has_active_animations())
  av_global.stop()

  session2.dispose()
}

///|
test "G-01 keep_alive: parked subtree receives updated design tokens, CSS vars, accent color, and border radius on unpark" {
  let base_design = @TailwindTokens.cupertino_glass_design_system().extend_spec(
    name="keep-alive-base",
    tokens_patch={
      ..@TailwindTokens.DesignTokensPatch::empty(),
      light: Some(
        Map([
          ("primary", @TailwindTokens.rgba_u32(0, 122, 255, a=255)),
          ("accent", @TailwindTokens.rgba_u32(0, 122, 255, a=255)),
        ]),
      ),
      radii: Some(Map([("md", 8.0), ("control", 8.0)])),
      numbers: Some(Map([("radius-control", 8.0)])),
      vars: Some(Map([("accent", "#007aff")])),
    },
  )
  let rose_sharp_design = base_design.extend_spec(
    name="keep-alive-rose-sharp",
    tokens_patch={
      ..@TailwindTokens.DesignTokensPatch::empty(),
      light: Some(
        Map([
          ("primary", @TailwindTokens.rgba_u32(225, 29, 72, a=255)),
          ("accent", @TailwindTokens.rgba_u32(225, 29, 72, a=255)),
        ]),
      ),
      radii: Some(Map([("md", 0.0), ("control", 0.0)])),
      numbers: Some(Map([("radius-control", 0.0)])),
      vars: Some(Map([("accent", "#e11d48")])),
    },
  )
  let emerald_design = base_design.extend_spec(name="keep-alive-emerald", tokens_patch={
    ..@TailwindTokens.DesignTokensPatch::empty(),
    light: Some(
      Map([
        ("primary", @TailwindTokens.rgba_u32(22, 163, 74, a=255)),
        ("accent", @TailwindTokens.rgba_u32(22, 163, 74, a=255)),
      ]),
    ),
    radii: Some(Map([("md", 12.0), ("control", 12.0)])),
    numbers: Some(Map([("radius-control", 12.0)])),
    vars: Some(Map([("accent", "#16a34a")])),
  })

  let mock = @HostTesting.MockNativeHost::new(
    viewport_w=640.0,
    viewport_h=480.0,
  )
  let dev = @HostTesting.TestDevice::new()
  let design_hub = @HostDriverCore.DesignHub::new(design=base_design)
  let session = @UiHost.UiHostSession::new(
    mock.host_ops(),
    device=dev.hub(),
    design_hub~,
  )

  // Mount root with Tab A (active) and Tab B (same-mode container `flex flex-col`
  // whose `child_inherited` does NOT change when accent/radius tokens change).
  session.begin_batch()
  let root_col = session.create_node(VStack)
  session.set_class(root_col, "flex flex-col w-full h-full")

  let tab_a = session.create_node(VStack)
  session.set_class(tab_a, "flex flex-col")
  let tab_a_panel = session.create_node(VStack)
  session.set_class(tab_a_panel, "flex flex-col p-2")
  let tab_a_btn = session.create_node(RowButton)
  session.set_prop(tab_a_btn, TestId("tab-a-btn"))
  session.set_class(tab_a_btn, "h-10 w-[120px] bg-primary rounded-md")

  let tab_b = session.create_node(VStack)
  session.set_class(tab_b, "flex flex-col")
  let tab_b_panel = session.create_node(VStack)
  session.set_class(tab_b_panel, "flex flex-col p-2")
  let tab_b_btn = session.create_node(RowButton)
  session.set_prop(tab_b_btn, TestId("tab-b-btn"))
  session.set_class(tab_b_btn, "h-10 w-[120px] bg-primary rounded-md")
  let tab_b_var = session.create_node(VStack)
  session.set_prop(tab_b_var, TestId("tab-b-var"))
  session.set_class(
    tab_b_var, "h-8 w-[80px] bg-(--accent) rounded-(--radius-control)",
  )

  session.insert_before(session.root_id(), root_col)
  session.insert_before(root_col, tab_a)
  session.insert_before(tab_a, tab_a_panel)
  session.insert_before(tab_a_panel, tab_a_btn)
  session.insert_before(root_col, tab_b)
  session.insert_before(tab_b, tab_b_panel)
  session.insert_before(tab_b_panel, tab_b_btn)
  session.insert_before(tab_b_panel, tab_b_var)
  session.end_batch()

  let a_btn_nid = mock.node_by_testid("tab-a-btn").unwrap()
  let b_btn_nid = mock.node_by_testid("tab-b-btn").unwrap()
  let b_var_nid = mock.node_by_testid("tab-b-var").unwrap()

  // Initial base design: blue accent (0, 122, 255) & 8px radius
  let b_btn_init = mock.visuals_of(b_btn_nid).unwrap()
  assert_eq(b_btn_init.view.background.r(), 0)
  assert_eq(b_btn_init.view.background.g(), 122)
  assert_eq(b_btn_init.view.background.b(), 255)
  assert_eq(b_btn_init.view.corner_radii.unwrap().tl, 8.0)

  let b_var_init = mock.visuals_of(b_var_nid).unwrap()
  assert_eq(b_var_init.view.background.r(), 0)
  assert_eq(b_var_init.view.background.g(), 122)
  assert_eq(b_var_init.view.background.b(), 255)
  assert_eq(b_var_init.view.corner_radii.unwrap().tl, 8.0)

  // Park Tab B (keep_alive detach without destroy) and flush
  session.begin_batch()
  session.detach_node(tab_b)
  session.end_batch()

  // Update design tokens & CSS vars while Tab B is parked (same light mode, unchanged root color/font)
  design_hub.set_design_system(rose_sharp_design)
  let a_btn_rose = mock.visuals_of(a_btn_nid).unwrap()
  assert_eq(a_btn_rose.view.background.r(), 225)
  assert_eq(a_btn_rose.view.background.g(), 29)
  assert_eq(a_btn_rose.view.background.b(), 72)

  // Unpark Tab B (park Tab A) and flush -> Tab B's deeply nested descendants MUST update immediately!
  session.begin_batch()
  session.detach_node(tab_a)
  session.insert_before(root_col, tab_b)
  session.end_batch()

  let b_btn_after = mock.visuals_of(b_btn_nid).unwrap()
  assert_eq(b_btn_after.view.background.r(), 225)
  assert_eq(b_btn_after.view.background.g(), 29)
  assert_eq(b_btn_after.view.background.b(), 72)
  let b_btn_rad = match b_btn_after.view.corner_radii {
    Some(cr) => cr.tl
    None => 0.0
  }
  assert_eq(b_btn_rad, 0.0)

  let b_var_after = mock.visuals_of(b_var_nid).unwrap()
  assert_eq(b_var_after.view.background.r(), 225)
  assert_eq(b_var_after.view.background.g(), 29)
  assert_eq(b_var_after.view.background.b(), 72)
  let b_var_rad = match b_var_after.view.corner_radii {
    Some(cr) => cr.tl
    None => 0.0
  }
  assert_eq(b_var_rad, 0.0)

  // Reverse direction via direct `set_design_system`: update while Tab A is parked, then unpark Tab A
  session.set_design_system(emerald_design)
  session.begin_batch()
  session.detach_node(tab_b)
  session.insert_before(root_col, tab_a)
  session.end_batch()

  let a_btn_emerald = mock.visuals_of(a_btn_nid).unwrap()
  assert_eq(a_btn_emerald.view.background.r(), 22)
  assert_eq(a_btn_emerald.view.background.g(), 163)
  assert_eq(a_btn_emerald.view.background.b(), 74)
  assert_eq(a_btn_emerald.view.corner_radii.unwrap().tl, 12.0)

  session.dispose()
}

///|
test "G-01 keep_alive: nested double-park updates outer tab and later-unparked inner sub-panel" {
  let base_design = @TailwindTokens.cupertino_glass_design_system().extend_spec(
    name="double-park-base",
    tokens_patch={
      ..@TailwindTokens.DesignTokensPatch::empty(),
      light: Some(
        Map([("primary", @TailwindTokens.rgba_u32(0, 122, 255, a=255))]),
      ),
      radii: Some(Map([("md", 8.0)])),
    },
  )
  let updated_design = base_design.extend_spec(name="double-park-rose", tokens_patch={
    ..@TailwindTokens.DesignTokensPatch::empty(),
    light: Some(
      Map([("primary", @TailwindTokens.rgba_u32(225, 29, 72, a=255))]),
    ),
    radii: Some(Map([("md", 0.0)])),
  })

  let mock = @HostTesting.MockNativeHost::new(
    viewport_w=500.0,
    viewport_h=400.0,
  )
  let session = @UiHost.UiHostSession::new(mock.host_ops(), design=base_design)

  session.begin_batch()
  let root_col = session.create_node(VStack)
  session.set_class(root_col, "flex flex-col w-full h-full")
  let tab_b = session.create_node(VStack)
  session.set_class(tab_b, "flex flex-col")
  let panel = session.create_node(VStack)
  session.set_class(panel, "flex flex-col")
  let direct_btn = session.create_node(RowButton)
  session.set_prop(direct_btn, TestId("dp-direct-btn"))
  session.set_class(direct_btn, "h-9 w-[100px] bg-primary rounded-md")

  let sub_panel_c = session.create_node(VStack)
  session.set_class(sub_panel_c, "flex flex-col")
  let deep_btn = session.create_node(RowButton)
  session.set_prop(deep_btn, TestId("dp-deep-btn"))
  session.set_class(deep_btn, "h-9 w-[100px] bg-primary rounded-md")

  session.insert_before(session.root_id(), root_col)
  session.insert_before(root_col, tab_b)
  session.insert_before(tab_b, panel)
  session.insert_before(panel, direct_btn)
  session.insert_before(panel, sub_panel_c)
  session.insert_before(sub_panel_c, deep_btn)
  session.end_batch()

  let direct_nid = mock.node_by_testid("dp-direct-btn").unwrap()
  let deep_nid = mock.node_by_testid("dp-deep-btn").unwrap()
  assert_eq(mock.visuals_of(direct_nid).unwrap().view.background.b(), 255)
  assert_eq(mock.visuals_of(deep_nid).unwrap().view.background.b(), 255)

  // Park inner Sub-panel C first, then park outer Tab B
  session.begin_batch()
  session.detach_node(sub_panel_c)
  session.end_batch()
  session.begin_batch()
  session.detach_node(tab_b)
  session.end_batch()

  // Update theme while BOTH Tab B and Sub-panel C are parked
  session.set_design_system(updated_design)

  // Unpark outer Tab B -> Tab B and direct_btn update cleanly
  session.begin_batch()
  session.insert_before(root_col, tab_b)
  session.end_batch()

  let direct_after = mock.visuals_of(direct_nid).unwrap()
  assert_eq(direct_after.view.background.r(), 225)
  assert_eq(direct_after.view.background.g(), 29)
  assert_eq(direct_after.view.background.b(), 72)

  // Unpark inner Sub-panel C later -> Sub-panel C and deep_btn ALSO update cleanly!
  session.begin_batch()
  session.insert_before(panel, sub_panel_c)
  session.end_batch()

  let deep_after = mock.visuals_of(deep_nid).unwrap()
  assert_eq(deep_after.view.background.r(), 225)
  assert_eq(deep_after.view.background.g(), 29)
  assert_eq(deep_after.view.background.b(), 72)
  let deep_rad = match deep_after.view.corner_radii {
    Some(cr) => cr.tl
    None => 0.0
  }
  assert_eq(deep_rad, 0.0)

  session.dispose()
}

///|
test "G-01 keep_alive: parked subtree updates responsive layout on viewport resize and reparenting across inherited/scoped parents" {
  let mock = @HostTesting.MockNativeHost::new(
    viewport_w=900.0,
    viewport_h=600.0,
  )
  let session = @UiHost.UiHostSession::new(mock.host_ops())

  let scope_a_design = @TailwindTokens.default_design_system().extend_spec(
    name="scope-a",
    tokens_patch={
      ..@TailwindTokens.DesignTokensPatch::empty(),
      light: Some(
        Map([("primary", @TailwindTokens.rgba_u32(37, 99, 235, a=255))]),
      ),
    },
  )
  let scope_b_design = @TailwindTokens.default_design_system().extend_spec(
    name="scope-b",
    tokens_patch={
      ..@TailwindTokens.DesignTokensPatch::empty(),
      light: Some(
        Map([("primary", @TailwindTokens.rgba_u32(234, 88, 12, a=255))]),
      ),
    },
  )
  session.set_scoped_design_system("scope-a", scope_a_design)
  session.set_scoped_design_system("scope-b", scope_b_design)

  session.begin_batch()
  let root_col = session.create_node(VStack)
  session.set_class(root_col, "flex flex-col w-full h-full")

  // 1) Responsive card inside parked tab
  let resp_tab = session.create_node(VStack)
  session.set_class(resp_tab, "flex flex-col")
  let resp_card = session.create_node(VStack)
  session.set_prop(resp_card, TestId("resp-card"))
  session.set_class(resp_card, "w-[120px] md:w-[320px] h-[40px] shrink-0")

  // 2) Unstyled wrapper moved between inherited text-color parents
  let parent_red = session.create_node(VStack)
  session.set_class(parent_red, "text-red-500")
  let parent_emerald = session.create_node(VStack)
  session.set_class(parent_emerald, "text-emerald-500")
  let unstyled_wrap = session.create_node(VStack)
  let inh_lbl = session.create_node(Label)
  session.set_prop(inh_lbl, TestId("reparent-inh-lbl"))
  session.set_prop(inh_lbl, Text("Moved"))

  // 3) Scoped subtree moved between scope-a and scope-b
  let scope_a_box = session.create_node(VStack)
  session.set_prop(scope_a_box, CustomProp("theme_scope", Str("scope-a")))
  let scope_b_box = session.create_node(VStack)
  session.set_prop(scope_b_box, CustomProp("theme_scope", Str("scope-b")))
  let scoped_wrap = session.create_node(VStack)
  let scoped_chip = session.create_node(VStack)
  session.set_prop(scoped_chip, TestId("reparent-scoped-chip"))
  session.set_class(scoped_chip, "w-[40px] h-[20px] bg-primary")

  session.insert_before(session.root_id(), root_col)
  session.insert_before(root_col, resp_tab)
  session.insert_before(resp_tab, resp_card)
  session.insert_before(root_col, parent_red)
  session.insert_before(root_col, parent_emerald)
  session.insert_before(parent_red, unstyled_wrap)
  session.insert_before(unstyled_wrap, inh_lbl)
  session.insert_before(root_col, scope_a_box)
  session.insert_before(root_col, scope_b_box)
  session.insert_before(scope_a_box, scoped_wrap)
  session.insert_before(scoped_wrap, scoped_chip)
  session.end_batch()

  let resp_nid = mock.node_by_testid("resp-card").unwrap()
  let inh_nid = mock.node_by_testid("reparent-inh-lbl").unwrap()
  let scoped_nid = mock.node_by_testid("reparent-scoped-chip").unwrap()

  assert_eq(mock.frame_of(resp_nid).unwrap().w, 320.0)
  assert_true(mock.visuals_of(inh_nid).unwrap().text.color.r() > 180)
  assert_eq(mock.visuals_of(scoped_nid).unwrap().view.background.b(), 235)

  // Park resp_tab, resize viewport below `md:` (900 -> 500), flush, then unpark resp_tab
  session.begin_batch()
  session.detach_node(resp_tab)
  session.end_batch()

  mock.set_viewport(500.0, 600.0)
  session.flush()

  session.begin_batch()
  session.insert_before(root_col, resp_tab)
  session.end_batch()
  assert_eq(mock.frame_of(resp_nid).unwrap().w, 120.0)

  // Reparent unstyled_wrap from parent_red to parent_emerald (no global epoch bump)
  session.begin_batch()
  session.detach_node(unstyled_wrap)
  session.insert_before(parent_emerald, unstyled_wrap)
  session.end_batch()
  let moved_color = mock.visuals_of(inh_nid).unwrap().text.color
  assert_true(moved_color.g() > moved_color.r())

  // Reparent scoped_wrap from scope-a to scope-b (no global epoch bump)
  session.begin_batch()
  session.detach_node(scoped_wrap)
  session.insert_before(scope_b_box, scoped_wrap)
  session.end_batch()
  let moved_bg = mock.visuals_of(scoped_nid).unwrap().view.background
  assert_eq(moved_bg.r(), 234)
  assert_eq(moved_bg.g(), 88)
  assert_eq(moved_bg.b(), 12)

  session.dispose()
}

///|
test "relayout() after a viewport resize is incremental: a fixed-size panel keeps its subtree, frames match relayout(force=true)" {
  let mock = @HostTesting.MockNativeHost::new(
    viewport_w=500.0,
    viewport_h=400.0,
  )
  let session = @UiHost.UiHostSession::new(mock.host_ops())
  session.begin_batch()
  let root_col = session.create_node(VStack)
  session.set_class(root_col, "flex flex-col w-full h-full")
  let wide = session.create_node(VStack)
  session.set_prop(wide, TestId("wide"))
  session.set_class(wide, "h-[50px] shrink-0")
  let panel = session.create_node(VStack)
  session.set_prop(panel, TestId("panel"))
  session.set_class(panel, "flex flex-col p-2 w-[240px] h-[160px] shrink-0")
  let label_a = session.create_node(Label)
  session.set_prop(label_a, TestId("label-a"))
  session.set_prop(label_a, Text("first"))
  let label_b = session.create_node(Label)
  session.set_prop(label_b, TestId("label-b"))
  session.set_prop(label_b, Text("second"))
  session.insert_before(session.root_id(), root_col)
  session.insert_before(root_col, wide)
  session.insert_before(root_col, panel)
  session.insert_before(panel, label_a)
  session.insert_before(panel, label_b)
  session.end_batch()
  let wide_nid = mock.node_by_testid("wide").unwrap()
  let panel_nid = mock.node_by_testid("panel").unwrap()
  let a_nid = mock.node_by_testid("label-a").unwrap()
  let b_nid = mock.node_by_testid("label-b").unwrap()
  assert_eq(mock.frame_of(wide_nid).unwrap().w, 500.0)
  let panel_before = mock.frame_of(panel_nid)
  let a_before = mock.frame_of(a_nid)
  let b_before = mock.frame_of(b_nid)
  mock.reset_counters()
  mock.set_viewport(520.0, 400.0)
  session.relayout()
  // The stretched sibling follows the viewport ...
  assert_eq(mock.frame_of(wide_nid).unwrap().w, 520.0)
  // ... the fixed-size panel and its labels are neither re-measured nor re-framed.
  assert_eq(mock.measure_count(), 0)
  assert_eq(mock.frame_updates_of(panel_nid), 0)
  assert_eq(mock.frame_updates_of(a_nid), 0)
  assert_eq(mock.frame_updates_of(b_nid), 0)
  assert_eq(mock.frame_of(panel_nid), panel_before)
  assert_eq(mock.frame_of(a_nid), a_before)
  assert_eq(mock.frame_of(b_nid), b_before)
  // A from-scratch pass lands on the same frames.
  let ids = [wide_nid, panel_nid, a_nid, b_nid]
  let incremental = ids.map(fn(n) { mock.frame_of(n) })
  session.relayout(force=true)
  assert_eq(ids.map(fn(n) { mock.frame_of(n) }), incremental)
  // Nothing changed: a plain relayout() is a no-op.
  mock.reset_counters()
  session.relayout()
  assert_eq(mock.set_frame_count(), 0)
  assert_eq(mock.measure_count(), 0)
  session.dispose()
}
