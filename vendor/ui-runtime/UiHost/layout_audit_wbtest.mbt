///|
test "UiHostSession::audit_layout_tree detects negative sizes and NaN/Inf geometry" {
  let next_id = Ref(1)
  let ops : @HostDriverCore.HostOps[Int32] = @HostDriverCore.HostOps::make(
    root_node=fn() { 0 },
    create_node=fn(_kind) {
      let id = next_id.val
      next_id.val += 1
      id
    },
    insert_before=fn(_p, _c, _a) { () },
    detach_node=fn(_c) { () },
    destroy_node=fn(_id) { () },
    set_prop=fn(_id, _prop) { () },
    set_listener=fn(_id, _cb) { () },
    run_host_effect=fn(_k, _t, _a) { "" },
    set_window_title=fn(_t) { () },
    viewport_size=fn() { (400.0, 300.0, 1.0) },
  )
  let session = UiHostSession::new(ops)

  session.begin_batch()
  let root_col = session.create_node(VStack)
  session.set_class(root_col, "flex flex-col gap-2 w-full h-full")

  let neg_box = session.create_node(Button)
  session.set_prop(neg_box, Title("Neg"))
  session.set_prop(neg_box, TestId("neg-box"))

  let nan_box = session.create_node(Button)
  session.set_prop(nan_box, Title("NaN"))
  session.set_prop(nan_box, TestId("nan-box"))

  let inf_box = session.create_node(Button)
  session.set_prop(inf_box, Title("Inf"))
  session.set_prop(inf_box, TestId("inf-box"))

  session.insert_before(session.root_node().id, root_col)
  session.insert_before(root_col, neg_box)
  session.insert_before(root_col, nan_box)
  session.insert_before(root_col, inf_box)
  session.end_batch()

  session.get_node(neg_box).unwrap().last_frame = Some(
    @Taffy.Rect::new(x=0.0, y=0.0, w=-12.0, h=20.0),
  )
  session.get_node(nan_box).unwrap().last_frame = Some(
    @Taffy.Rect::new(x=0.0 / 0.0, y=0.0, w=20.0, h=20.0),
  )
  session.get_node(inf_box).unwrap().last_frame = Some(
    @Taffy.Rect::new(x=0.0, y=0.0, w=20.0, h=1.0 / 0.0),
  )

  let report = session.audit_layout_tree()
  assert_true(report.has_issues())
  assert_eq(report.non_finite_count, 2)
  assert_eq(report.negative_size_count, 1)
  assert_true(report.format_summary().contains("non_finite=2"))
  assert_true(report.format_summary().contains("negative=1"))

  let mut saw_neg = false
  let mut saw_nan = false
  let mut saw_inf = false
  for issue in report.issues {
    match issue.kind {
      NegativeSize if issue.testid == "neg-box" => saw_neg = true
      NonFiniteGeometry if issue.testid == "nan-box" => saw_nan = true
      NonFiniteGeometry if issue.testid == "inf-box" => saw_inf = true
      _ => ()
    }
  }
  assert_true(saw_neg)
  assert_true(saw_nan)
  assert_true(saw_inf)

  session.dispose()

  // Stale cached `last_frame` on an engine_layout=true session diverges from fresh recomputation
  let eng_ops : @HostDriverCore.HostOps[Int32] = @HostDriverCore.HostOps::make(
    root_node=fn() { 0 },
    create_node=fn(_kind) {
      let id = next_id.val
      next_id.val += 1
      id
    },
    insert_before=fn(_p, _c, _a) { () },
    detach_node=fn(_c) { () },
    destroy_node=fn(_id) { () },
    set_prop=fn(_id, _prop) { () },
    set_listener=fn(_id, _cb) { () },
    run_host_effect=fn(_k, _t, _a) { "" },
    set_window_title=fn(_t) { () },
    engine_layout=true,
    viewport_size=fn() { (400.0, 300.0, 1.0) },
  )
  let eng_session = UiHostSession::new(eng_ops)
  eng_session.begin_batch()
  let box_node = eng_session.create_node(Button)
  eng_session.set_prop(box_node, Title("Parity"))
  eng_session.set_class(box_node, "w-[120px] h-[36px]")
  eng_session.insert_before(eng_session.root_id(), box_node)
  eng_session.end_batch()
  let live = eng_session.get_node(box_node).unwrap()
  let orig = live.last_frame.unwrap()
  live.last_frame = Some(
    @Taffy.Rect::new(x=orig.x + 11.0, y=orig.y, w=orig.w, h=orig.h),
  )
  let fresh = eng_session.compute_fresh_layout_rects()
  assert_eq(fresh.get(box_node), Some(orig))
  assert_true(fresh.get(box_node) != live.last_frame)
  eng_session.dispose()
}
