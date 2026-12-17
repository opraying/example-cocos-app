///|
fn fuzz_next_u32(seed : Ref[UInt32]) -> UInt32 {
  // Xorshift32
  let mut x = seed.val
  x = x ^ (x << 13)
  x = x ^ (x >> 17)
  x = x ^ (x << 5)
  seed.val = x
  x
}

///|
fn fuzz_rand_int(seed : Ref[UInt32], bound : Int32) -> Int32 {
  if bound <= 1 {
    return 0
  }
  (fuzz_next_u32(seed) % bound.reinterpret_as_uint()).reinterpret_as_int()
}

///|
fn fuzz_is_ancestor(
  session : UiHostSession[Int32],
  cand_anc : Int32,
  node : Int32,
) -> Bool {
  let mut cur : Int32? = Some(node)
  while cur is Some(id) {
    if id == cand_anc {
      return true
    }
    cur = session.parent_of(id)
  }
  false
}

///|
fn fuzz_collect_subtree(
  session : UiHostSession[Int32],
  id : Int32,
  out : Array[Int32],
) -> Unit {
  out.push(id)
  for c in session.children_of(id) {
    fuzz_collect_subtree(session, c, out)
  }
}

///|
test "FUZZ UiHost: random tree mutations, reparenting, resizes, measure_content_size, and cache parity" {
  let seed : Ref[UInt32] = Ref(0x13579BDFU)
  let vp : Ref[(Double, Double, Double)] = Ref((960.0, 720.0, 2.0))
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
    measure_leaf=fn(_id, avail_w, _avail_h) {
      let max_w = match avail_w {
        Some(w) => if w < 40.0 { 40.0 } else { w }
        None => 160.0
      }
      let lines = (160.0 / max_w).ceil().max(1.0)
      (max_w.min(160.0), lines * 18.0)
    },
    leaf_baseline=fn(_id) { Some(14.0) },
  )
  let session = UiHostSession::new(host)
  let kinds : Array[@UiHostCore.NativeKind] = [
    VStack,
    HStack,
    ZStack,
    Grid,
    Scroll,
    Popover,
    Label,
    Paragraph,
  ]
  let classes : Array[String] = [
    "", "flex flex-col gap-2 p-2", "flex flex-row gap-1 items-center", "w-40 h-24",
    "flex-1 p-1", "grid grid-cols-2 gap-2", "text-sm font-medium", "line-clamp-2",
    "hidden",
  ]
  let live_ids : Array[Int32] = []
  let container_ids : Array[Int32] = []

  for step in 0..<400 {
    let op = fuzz_rand_int(seed, 10)
    if op < 4 || live_ids.length() < 8 {
      // Create and insert node
      let kind = kinds[fuzz_rand_int(seed, kinds.length())]
      let id = session.create_node(kind)
      let cls = classes[fuzz_rand_int(seed, classes.length())]
      if !cls.is_empty() {
        session.set_class(id, cls)
      }
      if kind == Label || kind == Paragraph {
        session.set_prop(id, Text("Node \{step}"))
        if fuzz_rand_int(seed, 2) == 0 {
          session.set_prop(id, Wrap(Wrap))
        } else {
          session.set_prop(id, Wrap(NoWrap))
        }
      }
      let parent = if container_ids.is_empty() || fuzz_rand_int(seed, 5) == 0 {
        0
      } else {
        container_ids[fuzz_rand_int(seed, container_ids.length())]
      }
      session.insert_before(parent, id)
      live_ids.push(id)
      if kind.is_container() {
        container_ids.push(id)
      }
    } else if op == 4 && !container_ids.is_empty() && !live_ids.is_empty() {
      // Reparent a random node to a non-descendant container (or root 0)
      let id = live_ids[fuzz_rand_int(seed, live_ids.length())]
      let target_parent = if fuzz_rand_int(seed, 4) == 0 {
        0
      } else {
        container_ids[fuzz_rand_int(seed, container_ids.length())]
      }
      if !fuzz_is_ancestor(session, id, target_parent) {
        session.insert_before(target_parent, id)
      }
    } else if op == 5 && live_ids.length() > 4 {
      // Destroy a random node and its subtree
      let id = live_ids[fuzz_rand_int(seed, live_ids.length())]
      let removed : Array[Int32] = []
      fuzz_collect_subtree(session, id, removed)
      session.destroy_node(id)
      live_ids.retain(fn(x) { !removed.contains(x) })
      container_ids.retain(fn(x) { !removed.contains(x) })
    } else if op == 6 && !live_ids.is_empty() {
      // Mutate props/class
      let id = live_ids[fuzz_rand_int(seed, live_ids.length())]
      match session.node_kind_of(id) {
        Some(Label) | Some(Paragraph) => {
          session.set_prop(id, Text("Updated text \{step} for wrapping check"))
          session.set_prop(
            id,
            Wrap(if fuzz_rand_int(seed, 2) == 0 { Wrap } else { NoWrap }),
          )
        }
        _ => ()
      }
      let cls = classes[fuzz_rand_int(seed, classes.length())]
      session.set_class(id, cls)
    } else if op == 7 {
      // Viewport resize (mostly same scale=2.0, occasionally scale=1.0)
      let w = 600.0 + fuzz_rand_int(seed, 600).to_double()
      let h = 400.0 + fuzz_rand_int(seed, 400).to_double()
      let sc = if fuzz_rand_int(seed, 8) == 0 { 1.0 } else { 2.0 }
      vp.val = (w, h, sc)
    } else if op == 8 {
      let (mw, mh) = session.measure_content_size(max_width=500.0)
      assert_true(!mw.is_nan() && !mh.is_nan() && mw >= 0.0 && mh >= 0.0)
    } else {
      session.relayout()
    }

    if step % 5 == 0 {
      session.flush()
      assert_eq(session.node_count(), live_ids.length())
      for id in live_ids {
        assert_true(session.nodes_by_id.contains(id))
        match session.frame_of_id(id) {
          Some(f) =>
            assert_true(
              !f.x.is_nan() &&
              !f.y.is_nan() &&
              !f.w.is_nan() &&
              !f.h.is_nan() &&
              f.w >= 0.0 &&
              f.h >= 0.0,
            )
          None => ()
        }
      }
    }

    // Periodically verify cached incremental layout matches fresh relayout()
    if step % 50 == 49 {
      session.flush()
      let before_frames : Array[(Int32, @Taffy.Rect?)] = []
      for id in live_ids {
        before_frames.push((id, session.frame_of_id(id)))
      }
      session.relayout(force=true)
      for pair in before_frames {
        let (id, prev_f) = pair
        assert_eq(session.frame_of_id(id), prev_f)
      }
    }
  }

  // Tear down all remaining nodes and verify zero leaked entries
  for cid in session.children_of(0).copy() {
    session.destroy_node(cid)
  }
  session.flush()
  assert_eq(session.node_count(), 0)
  assert_true(session.nodes_by_id.is_empty())
  session.dispose()
}
