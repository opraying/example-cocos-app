///|
fn make_wave4_order_host(
  viewport : Ref[(Double, Double, Double)],
) -> (
  @HostDriverCore.HostOps[Int32],
  Map[Int32, Array[Int32]],
  Map[Int32, @FabricStyle.NodeVisuals],
  Ref[Int32],
) {
  let next_id : Ref[Int32] = Ref(1)
  let child_orders : Map[Int32, Array[Int32]] = Map([(0, [])])
  let parents : Map[Int32, Int32] = Map([])
  let visuals : Map[Int32, @FabricStyle.NodeVisuals] = Map([])
  let patch_count : Ref[Int32] = Ref(0)
  fn remove_id(arr : Array[Int32], target : Int32) -> Unit {
    for i in 0..<arr.length() {
      if arr[i] == target {
        ignore(arr.remove(i))
        return
      }
    }
  }

  let ops : @HostDriverCore.HostOps[Int32] = @HostDriverCore.HostOps::make(
    root_node=fn() { 0 },
    create_node=fn(_kind) {
      let id = next_id.val
      next_id.val += 1
      child_orders[id] = []
      id
    },
    insert_before=fn(parent, child, anchor) {
      match parents.get(child) {
        Some(old_p) =>
          match child_orders.get(old_p) {
            Some(arr) => remove_id(arr, child)
            None => ()
          }
        None => ()
      }
      parents[child] = parent
      let arr = match child_orders.get(parent) {
        Some(a) => a
        None => {
          let fresh : Array[Int32] = []
          child_orders[parent] = fresh
          fresh
        }
      }
      match anchor {
        Some(aid) => {
          let mut inserted = false
          for i in 0..<arr.length() {
            if arr[i] == aid {
              arr.insert(i, child)
              inserted = true
              break
            }
          }
          if !inserted {
            arr.push(child)
          }
        }
        None => arr.push(child)
      }
    },
    detach_node=fn(child) {
      match parents.get(child) {
        Some(old_p) => {
          match child_orders.get(old_p) {
            Some(arr) => remove_id(arr, child)
            None => ()
          }
          parents.remove(child)
        }
        None => ()
      }
    },
    destroy_node=fn(id) {
      child_orders.remove(id)
      parents.remove(id)
      visuals.remove(id)
    },
    set_prop=fn(_id, _prop) { () },
    set_listener=fn(_id, _cb) { () },
    run_host_effect=fn(_k, _t, _a) { "" },
    set_window_title=fn(_t) { () },
    bring_to_front=fn(parent, child) {
      match child_orders.get(parent) {
        Some(arr) => {
          remove_id(arr, child)
          arr.push(child)
        }
        None => ()
      }
    },
    apply_visuals=fn(id, vis, _patch) {
      visuals[id] = vis
      patch_count.val += 1
    },
    viewport_size=fn() { viewport.val },
  )
  (ops, child_orders, visuals, patch_count)
}

///|
test "Wave4 Issue 1: CSS stacking-context z-index propagation elevates grid cell, restores on unmount, and isolates behind opacity/overflow-hidden" {
  let vp : Ref[(Double, Double, Double)] = Ref((1280.0, 800.0, 2.0))
  let (ops, child_orders, _visuals, _patches) = make_wave4_order_host(vp)
  let session = UiHostSession::new(ops)

  // Mirror mbt-design-studio gal-forms-inputs:
  // grid -> [cell0 (Workspace), cell1 (Region) -> [lbl, relative -> [region_btn]], cell2 (Email), cell3 (API key)]
  session.begin_batch()
  let grid = session.create_node(Grid)
  session.set_class(grid, "grid grid-cols-2 gap-4")

  let cell0 = session.create_node(VStack)
  session.set_class(cell0, "flex flex-col gap-1.5")

  let cell1 = session.create_node(VStack)
  session.set_class(cell1, "flex flex-col gap-1.5")
  let region_lbl = session.create_node(Label)
  session.set_prop(region_lbl, Text("Region"))
  let relative_box = session.create_node(VStack)
  session.set_class(relative_box, "relative")
  let region_btn = session.create_node(RowButton)
  session.set_class(region_btn, "h-9 px-3 rounded-lg bg-white")

  let cell2 = session.create_node(VStack)
  session.set_class(cell2, "flex flex-col gap-1.5")

  let cell3 = session.create_node(VStack)
  session.set_class(cell3, "flex flex-col gap-1.5")

  session.insert_before(session.root_id(), grid)
  session.insert_before(grid, cell0)
  session.insert_before(grid, cell1)
  session.insert_before(grid, cell2)
  session.insert_before(grid, cell3)
  session.insert_before(cell1, region_lbl)
  session.insert_before(cell1, relative_box)
  session.insert_before(relative_box, region_btn)
  session.end_batch()

  let grid_h = session.get_node(grid).unwrap().node
  let c0_h = session.get_node(cell0).unwrap().node
  let c1_h = session.get_node(cell1).unwrap().node
  let c2_h = session.get_node(cell2).unwrap().node
  let c3_h = session.get_node(cell3).unwrap().node

  // Initially in DOM order [0, 1, 2, 3].
  assert_eq(child_orders.get(grid_h).unwrap(), [c0_h, c1_h, c2_h, c3_h])
  assert_eq(session.get_node(cell1).unwrap().propagated_z_index, 0)

  // Mount gal-region-menu (absolute z-20) inside relative_box -> propagates through
  // relative_box and cell1, elevating cell1 ABOVE cell3 (API key)!
  session.begin_batch()
  let menu = session.create_node(VStack)
  session.set_class(menu, "absolute z-20 top-full left-0 right-0 bg-white")
  session.insert_before(relative_box, menu)
  session.end_batch()

  assert_eq(session.get_node(relative_box).unwrap().propagated_z_index, 20)
  assert_eq(session.get_node(cell1).unwrap().propagated_z_index, 20)
  assert_eq(child_orders.get(grid_h).unwrap(), [c0_h, c2_h, c3_h, c1_h])

  // Stacking-context isolation: adding `overflow-hidden` on cell1 traps z-20 inside cell1
  // and restores grid to DOM order [0, 1, 2, 3].
  session.begin_batch()
  session.set_class(cell1, "flex flex-col gap-1.5 overflow-hidden")
  session.end_batch()
  assert_eq(session.get_node(cell1).unwrap().propagated_z_index, 0)
  assert_eq(child_orders.get(grid_h).unwrap(), [c0_h, c1_h, c2_h, c3_h])

  // Removing `overflow-hidden` re-propagates z-20 and elevates cell1 again!
  session.begin_batch()
  session.set_class(cell1, "flex flex-col gap-1.5")
  session.end_batch()
  assert_eq(session.get_node(cell1).unwrap().propagated_z_index, 20)
  assert_eq(child_orders.get(grid_h).unwrap(), [c0_h, c2_h, c3_h, c1_h])

  // Stacking-context isolation via `opacity-50` on relative_box also traps z-20!
  session.begin_batch()
  session.set_class(relative_box, "relative opacity-50")
  session.end_batch()
  assert_eq(session.get_node(relative_box).unwrap().propagated_z_index, 0)
  assert_eq(session.get_node(cell1).unwrap().propagated_z_index, 0)
  assert_eq(child_orders.get(grid_h).unwrap(), [c0_h, c1_h, c2_h, c3_h])

  // Restore opacity to 1.0 -> elevates again, then unmount menu -> cleanly restores [0, 1, 2, 3]!
  session.begin_batch()
  session.set_class(relative_box, "relative")
  session.end_batch()
  assert_eq(child_orders.get(grid_h).unwrap(), [c0_h, c2_h, c3_h, c1_h])

  session.begin_batch()
  session.destroy_node(menu)
  session.end_batch()
  assert_eq(session.get_node(relative_box).unwrap().propagated_z_index, 0)
  assert_eq(session.get_node(cell1).unwrap().propagated_z_index, 0)
  assert_false(session.get_node(grid).unwrap().has_custom_z_order)
  assert_eq(child_orders.get(grid_h).unwrap(), [c0_h, c1_h, c2_h, c3_h])

  session.dispose()
}

///|
test "Wave4 Issue 4: O(1) sticky_child_count and refresh_child_count tracking on Scroll nodes" {
  let vp : Ref[(Double, Double, Double)] = Ref((800.0, 600.0, 2.0))
  let (ops, _orders, _visuals, _patches) = make_wave4_order_host(vp)
  let session = UiHostSession::new(ops)

  session.begin_batch()
  let sc = session.create_node(Scroll)
  let row = session.create_node(VStack)
  session.insert_before(session.root_id(), sc)
  session.insert_before(sc, row)
  session.end_batch()

  let sc_live = session.get_node(sc).unwrap()
  assert_eq(sc_live.sticky_child_count, 0)
  assert_eq(sc_live.refresh_child_count, 0)

  // Setting Sticky(true) on attached child increments sticky_child_count.
  session.set_prop(row, Sticky(true))
  assert_eq(sc_live.sticky_child_count, 1)
  session.set_prop(row, Sticky(false))
  assert_eq(sc_live.sticky_child_count, 0)
  session.set_prop(row, Sticky(true))
  assert_eq(sc_live.sticky_child_count, 1)
  session.remove_prop(row, "sticky")
  assert_eq(sc_live.sticky_child_count, 0)

  // Attaching RefreshControl increments refresh_child_count; detaching decrements it.
  let rc = session.create_node(RefreshControl)
  session.insert_before(sc, rc)
  assert_eq(sc_live.refresh_child_count, 1)
  session.detach_node(rc)
  assert_eq(sc_live.refresh_child_count, 0)

  session.dispose()
}

///|
test "Wave4 Issue 5: same-breakpoint resize skips run_style_pass (0 nodes restyled); cross-breakpoint bumps style_epoch and adapts parked tabs" {
  let vp : Ref[(Double, Double, Double)] = Ref((1280.0, 800.0, 2.0))
  let (ops, _orders, visuals, patch_count) = make_wave4_order_host(vp)
  let session = UiHostSession::new(ops)

  session.begin_batch()
  let root_col = session.create_node(VStack)
  session.set_class(root_col, "flex flex-col w-full h-full")
  session.insert_before(session.root_id(), root_col)

  // Responsive grid node with standard Tailwind breakpoints (`sm:` / `lg:` / `xl:`)
  let resp_grid = session.create_node(Grid)
  session.set_class(
    resp_grid, "grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-3 xl:grid-cols-4 gap-4",
  )
  session.insert_before(root_col, resp_grid)

  // 20 static cards with zero viewport dependencies
  let cards : Array[Int32] = []
  for _i in 0..<20 {
    let c = session.create_node(VStack)
    session.set_class(c, "p-4 rounded-lg bg-white border border-slate-200")
    session.insert_before(resp_grid, c)
    cards.push(c)
  }

  // Parked keep_alive tab with a breakpoint-dependent bg color
  let parked_tab = session.create_node(VStack)
  session.set_class(parked_tab, "flex flex-col")
  let parked_box = session.create_node(VStack)
  session.set_class(parked_box, "bg-blue-500 lg:bg-red-500")
  session.insert_before(root_col, parked_tab)
  session.insert_before(parked_tab, parked_box)
  session.end_batch()

  assert_eq(session.vp_breakpoint_node_count(), 2)
  assert_eq(session.vp_unit_node_count(), 0)
  // At 1280px (>= 1024px `lg`), parked_box starts red (`bg-red-500`).
  let parked_h = session.get_node(parked_box).unwrap().node
  assert_true(visuals.get(parked_h).unwrap().view.background.r() > 200)

  // Park tab_b
  session.begin_batch()
  session.detach_node(parked_tab)
  session.end_batch()

  // Stamp sentinel last_pos_mask on every live node and reset patch counter
  let sentinel : UInt32 = 0x5A5AU
  session.get_node(resp_grid).unwrap().last_pos_mask = sentinel
  for id in cards {
    session.get_node(id).unwrap().last_pos_mask = sentinel
  }
  patch_count.val = 0
  let epoch0 = session.style_epoch()

  // Resize within same breakpoint bucket [1280..1535]: 1280 -> 1320 -> 1440 -> 1500
  for next_w in [1320.0, 1440.0, 1500.0] {
    vp.val = (next_w, 820.0, 2.0)
    session.relayout()
    session.flush()
  }
  // ZERO nodes re-styled, style_epoch unchanged!
  assert_eq(session.style_epoch(), epoch0)
  assert_eq(patch_count.val, 0)
  assert_eq(session.get_node(resp_grid).unwrap().last_pos_mask, sentinel)
  for id in cards {
    assert_eq(session.get_node(id).unwrap().last_pos_mask, sentinel)
  }

  // Cross breakpoint: 1500 (xl, bucket 4) -> 1000 (md, bucket 2)
  vp.val = (1000.0, 820.0, 2.0)
  session.relayout()
  let epoch1 = session.style_epoch()
  assert_eq(epoch1, epoch0 + 1UL)
  assert_true(session.get_node(resp_grid).unwrap().last_pos_mask != sentinel)

  // Unpark parked_tab -> because style_epoch bumped on cross-breakpoint resize,
  // parked_box automatically adapts to 1000px (`bg-blue-500`, NOT `lg:bg-red-500`)!
  session.begin_batch()
  session.insert_before(root_col, parked_tab)
  session.end_batch()
  assert_eq(session.get_node(parked_box).unwrap().last_style_epoch, epoch1)
  let adapted_bg = visuals.get(parked_h).unwrap().view.background
  assert_true(adapted_bg.b() > 200 && adapted_bg.r() < 100)

  // Adding a viewport-unit node (`w-[50vw]`) increments vp_unit_node_count ->
  // even same-bucket resizes now trigger restyle; destroying it decrements back to 0.
  let vw_node = session.create_node(VStack)
  session.set_class(vw_node, "w-[50vw] h-[40px]")
  session.insert_before(root_col, vw_node)
  session.flush()
  assert_eq(session.vp_unit_node_count(), 1)
  let epoch2 = session.style_epoch()
  vp.val = (900.0, 820.0, 2.0)
  session.relayout()
  assert_eq(session.style_epoch(), epoch2 + 1UL)

  session.destroy_node(vw_node)
  assert_eq(session.vp_unit_node_count(), 0)

  session.dispose()
}

///|
test "UiHost HostNode caches leaf_measure and leaf_baseline across repeated Taffy probes and invalidates on content change" {
  let next_id : Ref[Int32] = { val: 1, }
  let measure_calls : Ref[Int32] = { val: 0, }
  let baseline_calls : Ref[Int32] = { val: 0, }
  let host = @HostDriverCore.HostOps::make(
    root_node=fn() { 0 },
    create_node=fn(_kind) {
      let id = next_id.val
      next_id.val += 1
      id
    },
    insert_before=fn(_p, _c, _b) { () },
    detach_node=fn(_id) { () },
    destroy_node=fn(_id) { () },
    set_prop=fn(_id, _p) { () },
    set_listener=fn(_id, _l) { () },
    run_host_effect=fn(_k, _t, _a) { "" },
    set_window_title=fn(_t) { () },
    schedule_flush=fn(_cb) { () },
    schedule_frame=fn(_cb) { () },
    commit=fn() { () },
    engine_layout=true,
    viewport_size=fn() { (400.0, 300.0, 2.0) },
    measure_leaf=fn(_id, _aw, _ah) {
      measure_calls.val += 1
      (80.0, 20.0)
    },
    leaf_baseline=fn(_id) {
      baseline_calls.val += 1
      Some(14.0)
    },
  )
  let session = UiHostSession::new(host)
  let col = session.create_node(VStack)
  session.set_class(col, "flex flex-col w-full")
  let lbl = session.create_node(Label)
  session.set_prop(lbl, Text("Hello"))
  session.insert_before(session.root_node().id, col)
  session.insert_before(col, lbl)
  session.flush()

  let calls_after_mount = measure_calls.val
  let base_after_mount = baseline_calls.val
  assert_eq(base_after_mount, 1)

  // Forced relayout without content change reuses per-node leaf_measure_cache & leaf_baseline_cache.
  session.relayout()
  assert_eq(measure_calls.val, calls_after_mount)
  assert_eq(baseline_calls.val, base_after_mount)

  // Updating Text invalidates both caches.
  session.set_prop(lbl, Text("Hello World"))
  session.flush()
  assert_true(measure_calls.val > calls_after_mount)
  assert_eq(baseline_calls.val, base_after_mount + 1)

  session.dispose()
}

///|
/// `HostOps` whose `measure_leaf` models text: max-content `nat_w` × `line_h`,
/// wrapping greedily (`ceil(nat_w / w)` lines) when the available width is
/// narrower. Every call is logged.
fn text_measure_host(
  nat_w : Double,
  line_h : Double,
  calls : Array[(Double?, Double?)],
) -> @HostDriverCore.HostOps[Int32] {
  let next_id : Ref[Int32] = { val: 1, }
  @HostDriverCore.HostOps::make(
    root_node=fn() { 0 },
    create_node=fn(_kind) {
      let id = next_id.val
      next_id.val += 1
      id
    },
    insert_before=fn(_p, _c, _b) { () },
    detach_node=fn(_id) { () },
    destroy_node=fn(_id) { () },
    set_prop=fn(_id, _p) { () },
    set_listener=fn(_id, _l) { () },
    run_host_effect=fn(_k, _t, _a) { "" },
    set_window_title=fn(_t) { () },
    schedule_flush=fn(_cb) { () },
    schedule_frame=fn(_cb) { () },
    commit=fn() { () },
    engine_layout=true,
    viewport_size=fn() { (1280.0, 4000.0, 2.0) },
    measure_leaf=fn(_id, aw, ah) {
      calls.push((aw, ah))
      match aw {
        Some(w) if w < nat_w => (w, (nat_w / w).ceil() * line_h)
        _ => (nat_w, line_h)
      }
    },
    leaf_baseline=fn(_id) { Some(line_h - 4.0) },
  )
}

///|
test "UiHost measures each single-line label once per content epoch across Taffy's probes" {
  let calls : Array[(Double?, Double?)] = []
  let session = UiHostSession::new(text_measure_host(40.0, 17.0, calls))
  let col = session.create_node(VStack)
  session.set_class(col, "p-1")
  session.insert_before(session.root_node().id, col)
  let labels : Array[Int32] = []
  for r in 0..<10 {
    let row = session.create_node(HStack)
    session.set_class(row, "p-1")
    session.insert_before(col, row)
    for c in 0..<9 {
      let lbl = session.create_node(Label)
      session.set_class(lbl, "text-sm")
      session.set_prop(lbl, Text("item \{r * 9 + c}"))
      session.insert_before(row, lbl)
      labels.push(lbl)
    }
  }
  session.flush()
  // One max-content measurement per label answers every probe (each probe's
  // available box holds 40 × 17).
  assert_eq(calls.length(), labels.length())
  for c in calls {
    assert_eq(c, (None, None))
  }
  let f = session.frame_of_id(labels[0]).unwrap()
  assert_eq((f.w, f.h), (40.0, 17.0))

  // Unrelated relayouts (forced, and a padding change that moves every
  // probe's available box) measure nothing.
  calls.clear()
  session.relayout()
  assert_eq(calls.length(), 0)
  session.set_class(col, "p-3")
  session.flush()
  assert_eq(calls.length(), 0)

  // A text change re-measures that label only.
  session.set_prop(labels[3], Text("changed"))
  session.flush()
  assert_eq(calls.length(), 1)
  session.dispose()
}

///|
test "UiHost still measures wrapping text with its width constraint when it does not fit" {
  let calls : Array[(Double?, Double?)] = []
  let session = UiHostSession::new(text_measure_host(300.0, 20.0, calls))
  let box_ = session.create_node(VStack)
  session.set_class(box_, "w-32 items-start")
  session.insert_before(session.root_node().id, box_)
  let p = session.create_node(Paragraph)
  session.set_prop(p, Text("a long paragraph that wraps"))
  session.insert_before(box_, p)
  session.flush()
  // 300 > 128: the max-content size does not fit, so the constrained probe
  // reaches the host and the paragraph wraps to 3 lines.
  assert_true(calls.contains((None, None)))
  assert_true(
    calls.iter().any(fn(c) { c.0 is Some(w) && w > 0.0 && w < 300.0 }),
  )
  let f = session.frame_of_id(p).unwrap()
  assert_eq((f.w, f.h), (128.0, 60.0))

  // A new width constraint re-measures (the max-content size stays cached).
  calls.clear()
  session.set_class(box_, "w-64 items-start")
  session.flush()
  assert_true(calls.length() > 0)
  assert_true(!calls.contains((None, None)))
  let f2 = session.frame_of_id(p).unwrap()
  assert_eq((f2.w, f2.h), (256.0, 40.0))

  // Wide enough again: answered from the cached max-content size.
  calls.clear()
  session.set_class(box_, "w-96 items-start")
  session.flush()
  assert_eq(calls.length(), 0)
  let f3 = session.frame_of_id(p).unwrap()
  assert_eq((f3.w, f3.h), (300.0, 20.0))
  session.dispose()
}

///|
test "Wave4 Issue 7: same-scale viewport resize skips unchanged fixed-size Scroll subpass and preserves leaf caches" {
  let vp : Ref[(Double, Double, Double)] = Ref((800.0, 600.0, 2.0))
  let next_id : Ref[Int32] = Ref(1)
  let measure_calls = Ref(0)
  let baseline_calls = Ref(0)
  let scroll_size_calls = Ref(0)
  let host : @HostDriverCore.HostOps[Int32] = @HostDriverCore.HostOps::make(
    root_node=fn() { 0 },
    create_node=fn(_kind) {
      let id = next_id.val
      next_id.val += 1
      id
    },
    insert_before=fn(_p, _c, _b) { () },
    detach_node=fn(_id) { () },
    destroy_node=fn(_id) { () },
    set_prop=fn(_id, _p) { () },
    set_listener=fn(_id, _l) { () },
    run_host_effect=fn(_k, _t, _a) { "" },
    set_window_title=fn(_t) { () },
    schedule_flush=fn(_cb) { () },
    schedule_frame=fn(_cb) { () },
    commit=fn() { () },
    engine_layout=true,
    viewport_size=fn() { vp.val },
    set_scroll_content_size=fn(_id, _w, _h) { scroll_size_calls.val += 1 },
    measure_leaf=fn(_id, _aw, _ah) {
      measure_calls.val += 1
      (80.0, 20.0)
    },
    leaf_baseline=fn(_id) {
      baseline_calls.val += 1
      Some(14.0)
    },
  )
  let session = UiHostSession::new(host)
  session.begin_batch()
  let row = session.create_node(HStack)
  session.set_class(row, "flex flex-row w-full h-full")
  session.insert_before(0, row)

  // Fixed-size Scroll sidebar whose frame does not change on viewport resize.
  let fixed_scroll = session.create_node(Scroll)
  session.set_class(fixed_scroll, "flex flex-col w-60 h-60")
  session.insert_before(row, fixed_scroll)
  let s_lbl = session.create_node(Label)
  session.set_prop(s_lbl, Text("Sidebar"))
  session.insert_before(fixed_scroll, s_lbl)

  let main_lbl = session.create_node(Label)
  session.set_prop(main_lbl, Text("Main"))
  session.set_class(main_lbl, "flex-1")
  session.insert_before(row, main_lbl)
  session.end_batch()

  let m0 = measure_calls.val
  let b0 = baseline_calls.val
  let s0 = scroll_size_calls.val
  assert_eq(s0, 1)

  // Resize viewport at same scale: fixed_scroll frame is unchanged -> subpass skipped,
  // and leaf_baseline_cache / leaf_measure_cache are preserved.
  vp.val = (840.0, 620.0, 2.0)
  session.begin_batch()
  session.end_batch()
  assert_eq(baseline_calls.val, b0)
  assert_eq(scroll_size_calls.val, s0)
  assert_true(measure_calls.val <= m0 + 1)

  // Non-dependent axis resize on fixed-width vertical Scroll (row with fixed w-60 Scroll):
  // make Scroll h-full so height changes when viewport height changes while width stays fixed.
  session.set_class(fixed_scroll, "flex flex-col w-60 h-full")
  session.end_batch()
  // Height-only viewport resize on same fixed width: descendant inside Scroll skips relayout.
  vp.val = (840.0, 900.0, 2.0)
  let s_before_h = scroll_size_calls.val
  let m_before_h = measure_calls.val
  session.begin_batch()
  session.end_batch()
  assert_eq(measure_calls.val, m_before_h)
  assert_true(scroll_size_calls.val > s_before_h)

  // Scale change (2.0 -> 1.0) on fixed-width Scroll clears leaf measure cache and re-runs subpass.
  let m_before_scale = measure_calls.val
  let s_live = session.get_node(s_lbl).unwrap()
  let sc_live = session.get_node(fixed_scroll).unwrap()
  assert_eq(sc_live.last_scroll_scale, 2.0)
  assert_true(!s_live.lm0_ew.is_nan())
  vp.val = (840.0, 900.0, 1.0)
  session.begin_batch()
  session.end_batch()
  assert_true(measure_calls.val > m_before_scale)
  assert_eq(sc_live.last_scroll_scale, 1.0)
  assert_eq(s_live.last_frame.unwrap().w, 240.0)

  session.dispose()
}
