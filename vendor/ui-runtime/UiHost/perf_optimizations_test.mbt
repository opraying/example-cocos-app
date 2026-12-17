///|
test "perf: Custom(name) caches measure_leaf across probes and invalidates on CustomProp" {
  let mock = @HostTesting.MockNativeHost::new(
    viewport_w=400.0,
    viewport_h=300.0,
  )
  let session = @UiHost.UiHostSession::new(mock.host_ops())
  let custom_measures = Ref(0)
  let custom_w = Ref(80.0)
  session.define_view(
    "sparkline",
    @UiHostCore.HostCustomViewSpec::make(
      create=fn() { mock.alloc_custom_node("sparkline") },
      set_prop=fn(_node, prop) {
        match prop {
          CustomProp("points", _) => custom_w.val = 120.0
          _ => ()
        }
      },
      measure_leaf=fn(_node, _aw, _ah) {
        custom_measures.val += 1
        (custom_w.val, 24.0)
      },
    ),
  )

  session.begin_batch()
  let row = session.create_node(HStack)
  let spark = session.create_node(Custom("sparkline"))
  session.insert_before(session.root_node().id, row)
  session.insert_before(row, spark)
  session.end_batch()
  session.flush()

  assert_true(custom_measures.val >= 1)
  @HostTesting.assert_layout_cache_parity(session)
  let before_relayout = custom_measures.val

  // Subsequent forced relayout without prop changes hits leaf_measure_cache.
  session.relayout()
  assert_eq(custom_measures.val, before_relayout)
  @HostTesting.assert_layout_cache_parity(session)
  let before_prop = custom_measures.val

  // Mutating a CustomProp invalidates the cache and triggers re-measure.
  session.begin_batch()
  session.set_prop(spark, CustomProp("points", Str("1,2,3")))
  session.end_batch()
  session.flush()
  assert_true(custom_measures.val > before_prop)
  let frame = mock.frame_of(session.host_node_of(spark).unwrap()).unwrap()
  assert_eq(frame.w, 120.0)
  @HostTesting.assert_layout_cache_parity(session)
  session.dispose()
}

///|
test "perf: set_prop skips unchanged immutable props but forwards controlled TextField value" {
  let mock = @HostTesting.MockNativeHost::new(
    viewport_w=400.0,
    viewport_h=300.0,
  )
  let session = @UiHost.UiHostSession::new(mock.host_ops())
  session.begin_batch()
  let lbl = session.create_node(Label)
  let tf = session.create_node(TextField)
  session.set_prop(lbl, Text("Static"))
  session.set_prop(lbl, ClassName("text-sm"))
  session.set_prop(tf, Value("init"))
  session.insert_before(session.root_node().id, lbl)
  session.insert_before(session.root_node().id, tf)
  session.end_batch()
  session.flush()

  mock.reset_counters()
  session.begin_batch()
  session.set_prop(lbl, Text("Static"))
  session.set_prop(lbl, ClassName("text-sm"))
  session.end_batch()
  session.flush()
  assert_eq(mock.set_prop_count(), 0)

  // Changing an immutable prop applies normally.
  session.begin_batch()
  session.set_prop(lbl, Text("Updated"))
  session.end_batch()
  session.flush()
  assert_eq(mock.set_prop_count(), 1)

  // Controlled TextField.Value bypasses equality skip so native edits can be reset.
  mock.reset_counters()
  session.begin_batch()
  session.set_prop(tf, Value("init"))
  session.end_batch()
  session.flush()
  assert_eq(mock.set_prop_count(), 1)
  session.dispose()
}

///|
test "perf: scroll sticky header avoids redundant bring_to_front while remaining pinned" {
  let mock = @HostTesting.MockNativeHost::new(
    viewport_w=320.0,
    viewport_h=120.0,
  )
  let base_ops = mock.host_ops()
  let bring_calls = Ref(0)
  let ops = @HostDriverCore.HostOps::make(
    root_node=base_ops.root_node,
    create_node=base_ops.create_node,
    insert_before=base_ops.insert_before,
    detach_node=base_ops.detach_node,
    destroy_node=base_ops.destroy_node,
    set_prop=base_ops.set_prop,
    set_listener=base_ops.set_listener,
    run_host_effect=base_ops.run_host_effect,
    set_window_title=base_ops.set_window_title,
    commit=base_ops.commit,
    engine_layout=base_ops.engine_layout,
    viewport_size=base_ops.viewport_size,
    titlebar_safe_insets=base_ops.titlebar_safe_insets,
    measure_leaf=base_ops.measure_leaf,
    leaf_baseline=base_ops.leaf_baseline,
    set_frame=base_ops.set_frame,
    set_scroll_content_size=base_ops.set_scroll_content_size,
    set_scroll_offset=base_ops.set_scroll_offset,
    bring_to_front=fn(p, c) {
      bring_calls.val += 1
      (base_ops.bring_to_front)(p, c)
    },
    set_popover_frame=base_ops.set_popover_frame,
    apply_visuals=base_ops.apply_visuals,
    apply_layout=base_ops.apply_layout,
    set_tracked_states=base_ops.set_tracked_states,
    custom_views=base_ops.custom_views,
    should_recycle=base_ops.should_recycle,
    prepare_for_recycle=base_ops.prepare_for_recycle,
    on_reuse_recycled=base_ops.on_reuse_recycled,
  )
  let session = @UiHost.UiHostSession::new(ops)

  session.begin_batch()
  let scroll = session.create_node(Scroll)
  session.set_prop(scroll, Width(320.0))
  session.set_prop(scroll, Height(120.0))
  let filler_top = session.create_node(VStack)
  session.set_prop(filler_top, Height(20.0))
  let sticky_hdr = session.create_node(VStack)
  session.set_prop(sticky_hdr, Height(24.0))
  session.set_prop(sticky_hdr, Sticky(true))
  let filler_bot = session.create_node(VStack)
  session.set_prop(filler_bot, Height(260.0))
  session.insert_before(session.root_node().id, scroll)
  session.insert_before(scroll, filler_top)
  session.insert_before(scroll, sticky_hdr)
  session.insert_before(scroll, filler_bot)
  session.end_batch()
  session.flush()
  assert_eq(bring_calls.val, 0)

  // Scrolling past nat_start (20.0) pins the header once.
  session.set_prop(scroll, ScrollOffsetY(30.0))
  assert_eq(bring_calls.val, 1)

  // Subsequent scroll ticks while still pinned do not repeat bring_to_front.
  session.set_prop(scroll, ScrollOffsetY(40.0))
  session.set_prop(scroll, ScrollOffsetY(50.0))
  assert_eq(bring_calls.val, 1)

  // Scrolling back unpins, and re-entering triggers bring_to_front once more.
  session.set_prop(scroll, ScrollOffsetY(0.0))
  assert_eq(bring_calls.val, 1)
  session.set_prop(scroll, ScrollOffsetY(35.0))
  assert_eq(bring_calls.val, 2)
  session.dispose()
}

///|
test "perf: system_view_fallback stepper caches part sizes between measure_leaf and set_frame" {
  let mock = @HostTesting.MockNativeHost::new(
    viewport_w=300.0,
    viewport_h=200.0,
  )
  let spec = @UiHost.system_view_fallback_spec(mock.host_ops(), "stepper").unwrap()
  let node = (spec.create)()
  mock.reset_counters()

  let _ = (spec.measure_leaf)(node, None, None)
  let after_measure = mock.measure_count()
  assert_true(after_measure > 0)

  // `set_frame` reuses cached part measurements without extra host.measure_leaf calls.
  (spec.set_frame)(node, 0.0, 0.0, 120.0, 32.0)
  assert_eq(mock.measure_count(), after_measure)

  // Mutating a prop invalidates cached part sizes so the next set_frame/measure re-measures.
  (spec.set_prop)(node, NumValue(5.0))
  (spec.set_frame)(node, 0.0, 0.0, 120.0, 32.0)
  assert_true(mock.measure_count() > after_measure)
  (spec.destroy)(node)
}
