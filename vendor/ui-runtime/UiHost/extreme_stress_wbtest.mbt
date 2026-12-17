///|
test "EXTREME_STRESS UiHost: 5000-node container mount+destroy, 50-level deep nesting, 5000-node churn" {
  let vp : Ref[(Double, Double, Double)] = Ref((1280.0, 800.0, 2.0))
  let next_id : Ref[Int32] = Ref(1)
  let host = @HostDriverCore.HostOps::make(
    engine_layout=true,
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
    apply_visuals=fn(_id, _vis, _patch) { () },
    viewport_size=fn() { vp.val },
    measure_leaf=fn(_id, _aw, _ah) { (80.0, 20.0) },
    leaf_baseline=fn(_id) { Some(14.0) },
  )
  let session = UiHostSession::new(host)

  // 1. 5,000-node single container mount + flush + destroy_node(container)
  let t0 = @env.now()
  session.begin_batch()
  let big_list = session.create_node(VStack)
  session.set_class(big_list, "flex flex-col gap-1")
  session.insert_before(0, big_list)
  let mut create_ms = 0
  let mut prop_ms = 0
  let mut insert_ms = 0
  let ids : Array[Int32] = Array(capacity=4999)
  let tc0 = @env.now()
  for _i in 0..<4999 {
    ids.push(session.create_node(Label))
  }
  let tc1 = @env.now()
  create_ms = (tc1 - tc0).to_int()
  for i in 0..<4999 {
    session.set_prop(ids[i], Text("Row \{i}"))
  }
  let tp1 = @env.now()
  prop_ms = (tp1 - tc1).to_int()
  for i in 0..<4999 {
    session.insert_before(big_list, ids[i])
  }
  let t_build = @env.now()
  insert_ms = (t_build - tp1).to_int()
  session.end_batch()
  let t1 = @env.now()
  let build_5k_ms = (t_build - t0).to_int()
  let flush_5k_ms = (t1 - t_build).to_int()
  let mount_5k_ms = (t1 - t0).to_int()
  assert_eq(session.node_count(), 5000)

  let d0 = @env.now()
  session.begin_batch()
  session.destroy_node(big_list)
  session.end_batch()
  let d1 = @env.now()
  let destroy_5k_ms = (d1 - d0).to_int()
  assert_eq(session.node_count(), 0)

  // 2. 50-level deep nesting + resize + destroy
  let n0 = @env.now()
  session.begin_batch()
  let mut parent : Int32 = 0
  let mut top_deep : Int32 = 0
  let mut leaf_deep : Int32 = 0
  for depth in 0..<50 {
    let box_id = session.create_node(VStack)
    session.set_class(box_id, "flex flex-col flex-1 p-0.5")
    session.insert_before(parent, box_id)
    if depth == 0 {
      top_deep = box_id
    }
    parent = box_id
  }
  leaf_deep = session.create_node(Label)
  session.set_prop(leaf_deep, Text("Deep leaf"))
  session.insert_before(parent, leaf_deep)
  session.end_batch()
  vp.val = (1024.0, 768.0, 2.0)
  session.flush()
  let n1 = @env.now()
  let deep_50_ms = (n1 - n0).to_int()
  match session.frame_of_id(leaf_deep) {
    Some(f) =>
      assert_true(!f.w.is_nan() && !f.h.is_nan() && f.w >= 0.0 && f.h >= 0.0)
    None => fail("deep leaf should have frame")
  }
  session.destroy_node(top_deep)
  session.flush()
  assert_eq(session.node_count(), 0)

  // 3. 5,000-node churn (50 frames x 100 nodes)
  let c0 = @env.now()
  for _f in 0..<50 {
    session.begin_batch()
    let grp = session.create_node(VStack)
    session.insert_before(0, grp)
    for _i in 0..<99 {
      let lbl = session.create_node(Label)
      session.set_prop(lbl, Text("Churn"))
      session.insert_before(grp, lbl)
    }
    session.end_batch()
    session.begin_batch()
    session.destroy_node(grp)
    session.end_batch()
  }
  let c1 = @env.now()
  let churn_5k_ms = (c1 - c0).to_int()
  assert_eq(session.node_count(), 0)
  assert_true(session.nodes_by_id.is_empty())

  println(
    "EXTREME_STRESS mount_5k_ms=\{mount_5k_ms} (build=\{build_5k_ms} [create=\{create_ms}, prop=\{prop_ms}, insert=\{insert_ms}], flush=\{flush_5k_ms}) destroy_5k_ms=\{destroy_5k_ms} deep_50_ms=\{deep_50_ms} churn_5k_ms=\{churn_5k_ms}",
  )
  session.dispose()
}
