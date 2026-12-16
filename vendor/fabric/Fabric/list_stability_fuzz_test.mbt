///|
/// Deterministic SplitMix64 120 Hz 1,000-step list stability fuzz test (`VirtualListState` +
/// `ListFlipTracker` + `ListSightTracker` + `WorkMeter`), `ListSightTracker` unit tests,
/// and 60-frame `FrameBudgetScheduler` anti-starvation & stale-generation tests.

///|
priv struct LsfRng {
  mut state : UInt64
}

///|
fn LsfRng::new(seed : UInt64) -> LsfRng {
  { state: seed, }
}

///|
fn LsfRng::next_u64(self : LsfRng) -> UInt64 {
  self.state = self.state + 0x9e3779b97f4a7c15UL
  let mut z = self.state
  z = (z ^ (z >> 30)) * 0xbf58476d1ce4e5b9UL
  z = (z ^ (z >> 27)) * 0x94d049bb133111ebUL
  z ^ (z >> 31)
}

///|
fn LsfRng::next_bound(self : LsfRng, bound : Int32) -> Int32 {
  if bound <= 0 {
    return 0
  }
  (self.next_u64() % bound.to_uint64()).to_int()
}

///|
test "ListSightTracker: live vs settled dedup and !is_ready / is_entering guards" {
  let tracker : @Fabric.ListSightTracker[Int32] = @Fabric.ListSightTracker::new()
  let items_unsettled : Array[@Fabric.SightItem[Int32]] = [
    @Fabric.SightItem::new(10, 0.0, 50.0, is_ready=true, is_entering=false),
    @Fabric.SightItem::new(11, 50.0, 100.0, is_ready=false, is_entering=false),
    @Fabric.SightItem::new(12, 100.0, 150.0, is_ready=true, is_entering=true),
  ]
  let live = tracker.compute_live(
    items_unsettled[:],
    0.0,
    200.0,
    foot_key=Some(12),
  )
  assert_eq(live.first, Some(10))
  assert_eq(live.last, Some(12))
  assert_eq(live.whole, [10])
  assert_true(live.at_foot)
  assert_true(!live.foot_whole)
  assert_true(tracker.last_settled() is None)
  assert_eq(tracker.live_count(), 1)

  // Settled commit excludes unready/entering items from `whole` and `foot_whole`.
  let (s1, changed1) = tracker.commit_settled(
    items_unsettled[:],
    0.0,
    200.0,
    foot_key=Some(12),
  )
  assert_true(changed1)
  assert_eq(s1.whole, [10])
  assert_true(s1.at_foot)
  assert_true(!s1.foot_whole)
  assert_eq(tracker.settled_count(), 1)

  // Identical settled report deduplicates without incrementing settled_count.
  let (_, changed_dup) = tracker.commit_settled(
    items_unsettled[:],
    0.0,
    200.0,
    foot_key=Some(12),
  )
  assert_true(!changed_dup)
  assert_eq(tracker.settled_count(), 1)

  // Foot becomes ready & finishes entering, while partial top clip excludes item 10 from whole.
  let items_settled : Array[@Fabric.SightItem[Int32]] = [
    @Fabric.SightItem::new(10, 0.0, 50.0, is_ready=true, is_entering=false),
    @Fabric.SightItem::new(11, 50.0, 100.0, is_ready=true, is_entering=false),
    @Fabric.SightItem::new(12, 100.0, 150.0, is_ready=true, is_entering=false),
  ]
  let (s2, changed2) = tracker.commit_settled(
    items_settled[:],
    10.0,
    160.0,
    foot_key=Some(12),
  )
  assert_true(changed2)
  assert_eq(s2.first, Some(10))
  assert_eq(s2.last, Some(12))
  assert_eq(s2.whole, [11, 12])
  assert_true(s2.at_foot)
  assert_true(s2.foot_whole)
}

///|
test "FrameBudgetScheduler: Superseded, Cancelled, Gone, OverLimit guards" {
  let mut now = 0.0
  let sched = @Fabric.FrameBudgetScheduler::new(default_budget_ms=4.0, clock=fn() {
    now
  })
  let mut gen = 1L
  let mut alive = true
  let ready_log : Array[String] = []
  let end_log : Array[(String, @Fabric.PrepEnd)] = []

  // Task A superseded mid-step before Ready commits.
  let mut a_steps = 0
  let _ = sched.enqueue(
    priority=5,
    generation=gen,
    current_generation=fn() { gen },
    step=fn() {
      now += 0.5
      a_steps += 1
      if a_steps == 1 {
        More
      } else {
        gen += 1L
        Ready("stale-a")
      }
    },
    on_ready=fn(v) { ready_log.push(v) },
    on_end=fn(r) { end_log.push(("a", r)) },
  )

  // Task B whose owner dies during step.
  let _ = sched.enqueue(
    priority=5,
    step=fn() {
      now += 0.5
      alive = false
      Ready("gone-b")
    },
    owner_alive=fn() { alive },
    on_ready=fn(v) { ready_log.push(v) },
    on_end=fn(r) { end_log.push(("b", r)) },
  )

  // Task C explicitly cancelled.
  let h_c = sched.enqueue(
    priority=5,
    step=fn() {
      now += 0.5
      Ready("cancel-c")
    },
    on_ready=fn(v) { ready_log.push(v) },
    on_end=fn(r) { end_log.push(("c", r)) },
  )
  assert_true(sched.cancel(h_c))

  // Task D exceeds max_steps -> OverLimit.
  let _ = sched.enqueue(
    priority=1,
    max_steps=2,
    step=fn() {
      now += 0.25
      More
    },
    on_ready=fn(v) { ready_log.push(v) },
    on_end=fn(r) { end_log.push(("d", r)) },
  )

  // Task E completes cleanly.
  let _ = sched.enqueue(
    priority=0,
    step=fn() {
      now += 0.25
      Ready("ok-e")
    },
    on_ready=fn(v) { ready_log.push(v) },
    on_end=fn(r) { end_log.push(("e", r)) },
  )

  for _ in 0..<5 {
    ignore(sched.run_frame(budget_ms=10.0))
  }
  assert_eq(ready_log, ["ok-e"])
  assert_eq(sched.total_superseded(), 1L)
  assert_eq(sched.total_gone(), 1L)
  assert_true(end_log.contains(("a", @Fabric.PrepEnd::Superseded)))
  assert_true(end_log.contains(("b", @Fabric.PrepEnd::Gone)))
  assert_true(end_log.contains(("c", @Fabric.PrepEnd::Cancelled)))
  assert_true(end_log.contains(("d", @Fabric.PrepEnd::OverLimit)))
}

///|
test "FrameBudgetScheduler: 60-frame multi-lane anti-starvation with 0 stale commits" {
  let mut now = 0.0
  let sched = @Fabric.FrameBudgetScheduler::new(default_budget_ms=2.0, clock=fn() {
    now
  })
  let gen = 1L
  let mut low_ready = 0
  let mut high_ready = 0
  let mut stale_ready = 0
  let mut stale_ended = 0

  // Continuous low-priority tasks taking 3 steps each (each step = 1.0 ms).
  for _ in 0..<4 {
    let mut rem = 3
    let _ = sched.enqueue(
      priority=0,
      generation=gen,
      current_generation=fn() { gen },
      step=fn() {
        now += 1.0
        rem -= 1
        if rem <= 0 {
          Ready(1)
        } else {
          More
        }
      },
      on_ready=fn(_) { low_ready += 1 },
    )
  }

  let mut total_promoted = 0
  for frame in 0..<60 {
    // Flood high-priority lane on the first 10 frames so low-priority lanes get preempted.
    if frame < 10 {
      let mut h_rem = 3
      let _ = sched.enqueue(
        priority=10,
        generation=gen,
        current_generation=fn() { gen },
        step=fn() {
          now += 1.0
          h_rem -= 1
          if h_rem <= 0 {
            Ready(1)
          } else {
            More
          }
        },
        on_ready=fn(_) { high_ready += 1 },
      )
    }
    // Enqueue a stale-generation task periodically and ensure it never commits.
    if frame == 5 || frame == 25 {
      let old_gen = gen
      let _ = sched.enqueue(
        priority=10,
        generation=old_gen,
        current_generation=fn() { gen + 1L },
        step=fn() {
          now += 0.25
          Ready(99)
        },
        on_ready=fn(_) { stale_ready += 1 },
        on_end=fn(reason) {
          if reason == @Fabric.PrepEnd::Superseded {
            stale_ended += 1
          }
        },
      )
    }
    let rep = sched.run_frame(budget_ms=2.0)
    total_promoted += rep.starved_promoted
  }
  assert_eq(low_ready, 4)
  assert_eq(high_ready, 10)
  assert_eq(stale_ready, 0)
  assert_eq(stale_ended, 2)
  assert_true(total_promoted > 0)
  assert_eq(sched.active_count(), 0)
  println(
    "FRAME_BUDGET_60F: frames=60 high_ready=\{high_ready} low_ready=\{low_ready} starved_promoted=\{total_promoted} stale_ready=\{stale_ready} stale_ended=\{stale_ended}",
  )
}

///|
test "120 Hz 1,000-step list stability fuzz: anchor drift <= 0.5pt, 0 gaps/overlaps, 0 unready foot_whole" {
  let rng = LsfRng::new(0x517cc1b727220a95UL)
  let gap = 6.0
  let pad_start = 8.0
  let pad_end = 12.0
  let viewport_h = 640.0
  let est_h = 56.0
  let lsf_tol = 0.5
  let mut next_key : Int32 = 1000

  let keys : Array[Int32] = []
  let heights : Array[Double] = []
  let measured : Array[Bool] = []
  let ready : Array[Bool] = []
  let entering : Array[Bool] = []

  let vlist = @Fabric.VirtualListState::new(
    1,
    count=120,
    estimated_size=est_h,
    gap~,
    padding_start=pad_start,
    padding_end=pad_end,
  )
  for i in 0..<120 {
    let k = next_key
    next_key += 1
    let h = 36.0 + (rng.next_bound(90) |> Int32::to_double)
    keys.push(k)
    heights.push(h)
    measured.push(true)
    ready.push(true)
    entering.push(false)
    ignore(vlist.set_item_size(i, h))
  }

  let sync_vlist = fn(vl : @Fabric.VirtualListState) {
    vl.set_count(keys.length())
    for i in 0..<keys.length() {
      if measured[i] {
        ignore(vl.set_item_size(i, heights[i]))
      } else {
        ignore(vl.reset_item_size(i))
      }
    }
  }

  let meter = @Fabric.WorkMeter::new(enabled=true)
  let flip : @Fabric.ListFlipTracker[Int32] = @Fabric.ListFlipTracker::new()
  let sight : @Fabric.ListSightTracker[Int32] = @Fabric.ListSightTracker::new()

  let mut scroll_y = 600.0
  let mut time_ms = 0.0
  let dt_ms = 1000.0 / 120.0
  let mut max_anchor_drift = 0.0
  let mut gap_overlap_violations = 0
  let mut unready_whole_violations = 0
  let mut unready_foot_violations = 0
  let mut offscreen_delta_ok = 0
  let mut anchor_checks = 0

  for step in 0..<1000 {
    time_ms += dt_ms
    meter.begin_seg_at(time_ms.to_int64())

    // Save visible anchor BEFORE structural / height mutations.
    let anchor_before = vlist.anchor_at(scroll_y)
    let anchor_key_before : (Int32, Double)? = match anchor_before {
      Some((a_idx, a_in)) =>
        if a_idx >= 0 && a_idx < keys.length() {
          Some((keys[a_idx], a_in))
        } else {
          None
        }
      None => None
    }
    let before_keys = keys.copy()
    let win_before = vlist.visible_window(scroll_y, viewport_h)
    let before_showing : Array[Int32] = []
    for idx = win_before.start_index; idx < win_before.end_index; idx = idx + 1 {
      if idx >= 0 && idx < keys.length() {
        before_showing.push(keys[idx])
      }
    }

    // Stream 1: Head/tail inserts and deletes (preserving anchor).
    let op = rng.next_bound(5)
    let mut head_prepend = false
    if op == 0 {
      // Off-viewport head prepend
      let add_n = 1 + rng.next_bound(3)
      for _ in 0..<add_n {
        let k = next_key
        next_key += 1
        let h = 40.0 + rng.next_bound(70).to_double()
        ignore(keys.insert(0, k))
        ignore(heights.insert(0, h))
        ignore(measured.insert(0, true))
        ignore(ready.insert(0, true))
        ignore(entering.insert(0, step % 3 == 0))
      }
      head_prepend = true
    } else if op == 1 && keys.length() > 40 {
      // Off-viewport tail append
      let k = next_key
      next_key += 1
      let h = 44.0 + rng.next_bound(80).to_double()
      keys.push(k)
      heights.push(h)
      measured.push(false)
      ready.push(false)
      entering.push(true)
    } else if op == 2 && keys.length() > 45 {
      // Off-viewport head delete if index 0 is strictly above scroll_y
      if win_before.start_index > 2 {
        ignore(keys.remove(0))
        ignore(heights.remove(0))
        ignore(measured.remove(0))
        ignore(ready.remove(0))
        ignore(entering.remove(0))
      }
    } else if op == 3 && keys.length() > 45 {
      // Tail delete
      let last_i = keys.length() - 1
      if last_i > win_before.end_index + 1 {
        ignore(keys.pop())
        ignore(heights.pop())
        ignore(measured.pop())
        ignore(ready.pop())
        ignore(entering.pop())
      }
    }
    sync_vlist(vlist)

    // Restore anchor after head insert/delete so visible anchor stays locked <= 0.5pt.
    match anchor_key_before {
      Some((ak, a_in)) => {
        let mut found_idx = -1
        for i in 0..<keys.length() {
          if keys[i] == ak {
            found_idx = i
            break
          }
        }
        if found_idx >= 0 {
          let max_off_pre = (vlist.content_len() - viewport_h).max(0.0)
          let desired = vlist.item_offset(found_idx) + a_in
          let restored = vlist.restore_anchor(
            found_idx,
            a_in,
            viewport_extent=viewport_h,
          )
          scroll_y = restored
          // Only verify anchor drift when target wasn't clamped by scroll bounds.
          if desired >= 0.0 && desired <= max_off_pre {
            let drift = (vlist.item_offset(found_idx) + a_in - scroll_y).abs()
            if drift > max_anchor_drift {
              max_anchor_drift = drift
            }
            anchor_checks += 1
            assert_true(drift <= lsf_tol)
          }
        }
      }
      None => ()
    }

    // Stream 3: Variable height measurement & anchor adjustment above viewport.
    if keys.length() > 5 {
      let m_idx = rng.next_bound(keys.length())
      let new_h = 32.0 + rng.next_bound(120).to_double()
      let m_off_before = vlist.item_offset(m_idx)
      let adj = vlist.measure_item(
        m_idx,
        new_h,
        current_offset=scroll_y,
        viewport_extent=viewport_h,
      )
      heights[m_idx] = new_h
      measured[m_idx] = true
      if m_off_before + new_h < scroll_y {
        let max_after_m = (vlist.content_len() - viewport_h).max(0.0)
        scroll_y = (scroll_y + adj).clamp(min=0.0, max=max_after_m)
      }
    }

    // Stream 2: Overlapping FLIP preservation classification.
    let win_mid = vlist.visible_window(scroll_y, viewport_h)
    let after_showing : Array[Int32] = []
    for idx = win_mid.start_index; idx < win_mid.end_index; idx = idx + 1 {
      if idx >= 0 && idx < keys.length() {
        after_showing.push(keys[idx])
      }
    }
    if step % 10 == 0 {
      flip.begin_flips(2)
    }
    let kind = flip.reconcile_keys(keys[:], after_showing[:])
    if head_prepend &&
      before_showing[:] == after_showing[:] &&
      !after_showing.is_empty() {
      assert_eq(kind, @Fabric.FlipQuietKind::QuietDelta)
      offscreen_delta_ok += 1
    }

    // Stream 4: 120Hz scroll delta clamped to [0, max_scroll].
    let max_scroll = (vlist.content_len() - viewport_h).max(0.0)
    let delta = match rng.next_bound(4) {
      0 => -35.0
      1 => 42.0
      2 => if step % 3 == 0 { max_scroll - scroll_y } else { 0.0 }
      _ => (rng.next_bound(41) - 20).to_double() * 2.5
    }
    scroll_y = (scroll_y + delta).clamp(min=0.0, max=max_scroll)

    // Verify 0 geometry gaps or overlaps in the visible window.
    let win_after = vlist.visible_window(scroll_y, viewport_h)
    let n_keys = keys.length()
    if n_keys > 0 && win_after.end_index > win_after.start_index {
      for idx = win_after.start_index
          idx < win_after.end_index - 1
          idx = idx + 1 {
        let end_i = vlist.item_offset(idx) + vlist.item_extent(idx) + gap
        let start_next = vlist.item_offset(idx + 1)
        if (end_i - start_next).abs() > 0.001 {
          gap_overlap_violations += 1
        }
      }
      let first_off = vlist.item_offset(win_after.start_index) - pad_start
      if (first_off - win_after.top_spacer).abs() > 0.001 {
        gap_overlap_violations += 1
      }
    }

    // Stream 5: Readiness/entering toggles & ListSightTracker live/settled check.
    if keys.length() > 0 {
      let toggle_idx = rng.next_bound(keys.length())
      ready[toggle_idx] = rng.next_bound(4) != 0
      entering[toggle_idx] = rng.next_bound(5) == 0
    }
    let foot_k : Int32? = if keys.is_empty() {
      None
    } else {
      Some(keys[keys.length() - 1])
    }
    let sight_items = vlist.build_sight_items(
      keys[:],
      scroll_y,
      viewport_h,
      is_ready=fn(i, _k) { ready[i] },
      is_entering=fn(i, _k) { entering[i] },
    )
    let live_s = sight.compute_live(
      sight_items[:],
      scroll_y,
      scroll_y + viewport_h,
      foot_key=foot_k,
    )
    for wk in live_s.whole {
      for item in sight_items {
        if item.key == wk && (!item.is_ready || item.is_entering) {
          unready_whole_violations += 1
        }
      }
    }
    if live_s.foot_whole {
      let tail_i = keys.length() - 1
      if tail_i >= 0 && (!ready[tail_i] || entering[tail_i]) {
        unready_foot_violations += 1
      }
    }
    if step % 8 == 0 {
      let (settled_s, _) = sight.commit_settled(
        sight_items[:],
        scroll_y,
        scroll_y + viewport_h,
        foot_key=foot_k,
      )
      if settled_s.foot_whole {
        let tail_i = keys.length() - 1
        if tail_i >= 0 && (!ready[tail_i] || entering[tail_i]) {
          unready_foot_violations += 1
        }
      }
    }

    meter.bump(ListReconciles)
    ignore(before_keys)
    ignore(meter.end_seg_at(time_ms.to_int64()))
  }

  assert_eq(gap_overlap_violations, 0)
  assert_eq(unready_whole_violations, 0)
  assert_eq(unready_foot_violations, 0)
  assert_true(max_anchor_drift <= lsf_tol)
  assert_true(anchor_checks > 500)
  println(
    "LIST_FUZZ_120HZ_1000: steps=1000 items=\{keys.length()} anchor_checks=\{anchor_checks} max_drift=\{max_anchor_drift} gap_overlap=\{gap_overlap_violations} unready_whole=\{unready_whole_violations} unready_foot=\{unready_foot_violations} offscreen_deltas=\{offscreen_delta_ok} segs=\{meter.count(Segs)}",
  )
}
