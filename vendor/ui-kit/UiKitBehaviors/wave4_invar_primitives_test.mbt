///|
/// Phase 6A Track 2 Verification:
/// - Exhaustive `explore_bfs` (`closed == true`) on `ExclusiveAction`, `SwipeActions`,
///   and `NavStackModel`
/// - Unit tests for `DwellTracker` and `format_shortcut` / `format_chord`

///|
#derive(Eq, Hash)
priv struct ExclusiveBfsState {
  busy : Bool
  rev : Int32
  h1_rev : Int32
  h2_rev : Int32
  h1_done_seen : Bool
  h2_done_seen : Bool
}

///|
priv enum ExclusiveBfsMsg {
  RunAction
  ResetAction
  FinishSlot1
  FinishSlot2
}

///|
test "explore_bfs exhaustively verifies ExclusiveAction out-of-order handles (closed == true)" {
  let init : ExclusiveBfsState = {
    busy: false,
    rev: 0,
    h1_rev: 0,
    h2_rev: 0,
    h1_done_seen: false,
    h2_done_seen: false,
  }
  let traces : Map[ExclusiveBfsState, Array[ExclusiveBfsMsg]] = Map([])
  traces[init] = []

  let replay = fn(
    hist : Array[ExclusiveBfsMsg],
  ) -> (
    @state.ExclusiveAction,
    @state.ExclusiveHandle?,
    @state.ExclusiveHandle?,
    Bool,
    Bool,
  ) {
    let act = @state.ExclusiveAction::new()
    let mut h1 : @state.ExclusiveHandle? = None
    let mut h2 : @state.ExclusiveHandle? = None
    let mut h1_ok = false
    let mut h2_ok = false
    for m in hist {
      match m {
        RunAction =>
          match act.run() {
            Some(h) =>
              if h1 is None || h1_ok {
                h1 = Some(h)
                h1_ok = false
              } else {
                h2 = Some(h)
                h2_ok = false
              }
            None => ()
          }
        ResetAction => act.reset()
        FinishSlot1 =>
          match h1 {
            Some(h) => if h.finish() { h1_ok = true }
            None => ()
          }
        FinishSlot2 =>
          match h2 {
            Some(h) => if h.finish() { h2_ok = true }
            None => ()
          }
      }
    }
    (act, h1, h2, h1_ok, h2_ok)
  }

  let res = @state.explore_bfs_pure(
    initial=init,
    messages=fn(s) {
      let out : Array[ExclusiveBfsMsg] = []
      if s.rev < 4 {
        out.push(RunAction)
        out.push(ResetAction)
      }
      if s.h1_rev > 0 {
        out.push(FinishSlot1)
      }
      if s.h2_rev > 0 {
        out.push(FinishSlot2)
      }
      out
    },
    step=fn(s, msg) {
      let hist = traces.get(s).unwrap_or([])
      let next_hist = hist.copy()
      next_hist.push(msg)
      let (act, h1, h2, h1_ok, h2_ok) = replay(next_hist)
      let next_s : ExclusiveBfsState = {
        busy: act.busy(),
        rev: act.generation(),
        h1_rev: match h1 {
          Some(h) => h.generation()
          None => 0
        },
        h2_rev: match h2 {
          Some(h) => h.generation()
          None => 0
        },
        h1_done_seen: h1_ok,
        h2_done_seen: h2_ok,
      }
      if !traces.contains(next_s) {
        traces[next_s] = next_hist
      }
      next_s
    },
    invariant=fn(s) {
      let (act, h1, h2, _, _) = replay(traces.get(s).unwrap_or([]))
      match h1 {
        Some(h) => {
          let expected_finished = !act.busy() ||
            act.generation() != h.generation()
          if h.finished() != expected_finished {
            return Some("h1.finished() disagreed with owner busy/generation")
          }
        }
        None => ()
      }
      match h2 {
        Some(h) => {
          let expected_finished = !act.busy() ||
            act.generation() != h.generation()
          if h.finished() != expected_finished {
            return Some("h2.finished() disagreed with owner busy/generation")
          }
        }
        None => ()
      }
      None
    },
    transition=fn(before, msg, after) {
      match msg {
        RunAction =>
          if before.busy &&
            (after.busy != before.busy || after.rev != before.rev) {
            return Some("run() bypassed busy single-in-flight guard")
          }
        FinishSlot1 => {
          if before.busy && before.h1_rev != before.rev && !after.busy {
            return Some("stale FinishSlot1 cleared busy of newer generation")
          }
          if (!before.busy || before.h1_rev != before.rev) &&
            after.h1_done_seen != before.h1_done_seen {
            return Some("stale/double FinishSlot1 returned true")
          }
        }
        FinishSlot2 => {
          if before.busy && before.h2_rev != before.rev && !after.busy {
            return Some("stale FinishSlot2 cleared busy of newer generation")
          }
          if (!before.busy || before.h2_rev != before.rev) &&
            after.h2_done_seen != before.h2_done_seen {
            return Some("stale/double FinishSlot2 returned true")
          }
        }
        ResetAction =>
          if after.busy || after.rev <= before.rev {
            return Some("reset() failed to clear busy and advance rev")
          }
      }
      None
    },
    max_depth=16,
    max_states=8192,
  )
  match res {
    Passed(explored_states~, closed~) => {
      println(
        "[wave4/explore_bfs] ExclusiveAction: explored_states=" +
        explored_states.to_string() +
        " closed=" +
        closed.to_string(),
      )
      assert_true(closed)
      assert_eq(explored_states, 33)
    }
    Failed(reason~, shortest_trace~, ..) =>
      fail(
        "ExclusiveAction BFS failed (" +
        reason +
        ") trace_len=" +
        shortest_trace.length().to_string(),
      )
  }
}

///|
#derive(Eq, Hash)
priv struct SwipeBfsState {
  offset : Double
  open_side : Int32 // 0=None, 1=Left, 2=Right
  dragging : Bool
}

///|
priv enum SwipeBfsMsg {
  DragSmallHoriz
  DragVertYield
  DragRightOpen
  DragRightOvershoot
  DragLeftOpen
  DragLeftOvershoot
  EndDragSlow
  EndDragFlingRight
  EndDragFlingLeft
  OpenLeft
  OpenRight
  Close
}

///|
fn run_swipe_bfs(
  left_w : Double,
  right_w : Double,
) -> (Int32, Bool) raise Error {
  let init : SwipeBfsState = { offset: 0.0, open_side: 0, dragging: false, }
  let traces : Map[SwipeBfsState, Array[SwipeBfsMsg]] = Map([])
  traces[init] = []

  let replay = fn(hist : Array[SwipeBfsMsg]) -> @state.SwipeActions {
    let sw = @state.SwipeActions::new(
      left_width=left_w,
      right_width=right_w,
      threshold=0.45,
      velocity_threshold=450.0,
      slop=6.0,
    )
    for m in hist {
      match m {
        DragSmallHoriz => ignore(sw.drag_step(4.0, 0.0))
        DragVertYield => ignore(sw.drag_step(10.0, 8.0))
        DragRightOpen => ignore(sw.drag_step(46.0, 2.0))
        DragRightOvershoot => ignore(sw.drag_step(156.0, 0.0))
        DragLeftOpen => ignore(sw.drag_step(-56.0, 2.0))
        DragLeftOvershoot => ignore(sw.drag_step(-156.0, 0.0))
        EndDragSlow => ignore(sw.end_drag(vx=0.0))
        EndDragFlingRight => ignore(sw.end_drag(vx=600.0))
        EndDragFlingLeft => ignore(sw.end_drag(vx=-600.0))
        OpenLeft => sw.open(Left)
        OpenRight => sw.open(Right)
        Close => sw.close()
      }
    }
    sw
  }

  let msgs = [
    DragSmallHoriz,
    DragVertYield,
    DragRightOpen,
    DragRightOvershoot,
    DragLeftOpen,
    DragLeftOvershoot,
    EndDragSlow,
    EndDragFlingRight,
    EndDragFlingLeft,
    OpenLeft,
    OpenRight,
    Close,
  ]

  let res = @state.explore_bfs_pure(
    initial=init,
    messages=fn(_s) { msgs },
    step=fn(s, msg) {
      let hist = traces.get(s).unwrap_or([])
      let next_hist = hist.copy()
      next_hist.push(msg)
      let sw = replay(next_hist)
      let next_s : SwipeBfsState = {
        offset: sw.offset(),
        open_side: match sw.open_side() {
          None => 0
          Some(Left) => 1
          Some(Right) => 2
        },
        dragging: sw.dragging(),
      }
      if !traces.contains(next_s) {
        traces[next_s] = next_hist
      }
      next_s
    },
    invariant=fn(s) {
      if left_w <= 0.0 && (s.offset > 0.0 || s.open_side == 1) {
        return Some("left_width=0 allowed positive offset or Left open")
      }
      if right_w <= 0.0 && (s.offset < 0.0 || s.open_side == 2) {
        return Some("right_width=0 allowed negative offset or Right open")
      }
      if !s.dragging {
        if s.open_side == 0 && s.offset != 0.0 {
          return Some("closed SwipeActions has non-zero offset")
        }
        if s.open_side == 1 && (s.offset - left_w).abs() > 1.0e-9 {
          return Some("Left open offset != left_width")
        }
        if s.open_side == 2 && (s.offset + right_w).abs() > 1.0e-9 {
          return Some("Right open offset != -right_width")
        }
      }
      None
    },
    transition=fn(before, msg, after) {
      match msg {
        DragVertYield if !before.dragging =>
          if after.dragging || after.offset != before.offset {
            return Some("vertical/diagonal gesture claimed horizontal swipe")
          }
        DragSmallHoriz if !before.dragging =>
          if after.dragging || after.offset != before.offset {
            return Some("sub-slop gesture claimed swipe prematurely")
          }
        _ => ()
      }
      None
    },
    max_depth=12,
    max_states=8192,
  )
  match res {
    Passed(explored_states~, closed~) => (explored_states, closed)
    Failed(reason~, shortest_trace~, ..) =>
      fail(
        "SwipeActions BFS failed (" +
        reason +
        ") trace_len=" +
        shortest_trace.length().to_string(),
      )
  }
}

///|
test "explore_bfs exhaustively verifies SwipeActions (closed == true)" {
  let (both_states, both_closed) = run_swipe_bfs(60.0, 80.0)
  let (right_only_states, right_only_closed) = run_swipe_bfs(0.0, 80.0)
  println(
    "[wave4/explore_bfs] SwipeActions: both=" +
    both_states.to_string() +
    " (closed=" +
    both_closed.to_string() +
    ") right_only=" +
    right_only_states.to_string() +
    " (closed=" +
    right_only_closed.to_string() +
    ")",
  )
  assert_true(both_closed)
  assert_true(right_only_closed)
  assert_eq(both_states, 39)
  assert_eq(right_only_states, 19)
}

///|
#derive(Eq, Hash)
priv struct NavBfsState {
  routes : Array[Int32]
  parked : Array[Bool]
  mode : Int32 // 0=Idle, 1=Pushing, 2=Popping, 3=Dragging, 4=Cancelling
  progress : Double
}

///|
priv enum NavBfsMsg {
  Push1
  Push2
  BeginPop
  BeginDrag
  DragSmall
  DragCommit
  ReleaseSlow
  ReleaseFlick
  Settle
  PopImmediate
}

///|
test "explore_bfs exhaustively verifies NavStackModel (closed == true)" {
  let init : NavBfsState = {
    routes: [0],
    parked: [false],
    mode: 0,
    progress: 0.0,
  }
  let traces : Map[NavBfsState, Array[NavBfsMsg]] = Map([])
  traces[init] = []

  let replay = fn(hist : Array[NavBfsMsg]) -> @state.NavStackModel[Int32] {
    let nav = @state.NavStackModel::new(0)
    for m in hist {
      match m {
        Push1 => ignore(nav.push(1))
        Push2 => ignore(nav.push(2))
        BeginPop => ignore(nav.begin_pop())
        BeginDrag => ignore(nav.begin_drag())
        DragSmall => ignore(nav.drag_progress(0.2))
        DragCommit => ignore(nav.drag_progress(0.5))
        ReleaseSlow => ignore(nav.release_drag(50.0))
        ReleaseFlick => ignore(nav.release_drag(600.0))
        Settle => ignore(nav.settle())
        PopImmediate => ignore(nav.pop_immediate())
      }
    }
    nav
  }

  let res = @state.explore_bfs_pure(
    initial=init,
    messages=fn(s) {
      let out : Array[NavBfsMsg] = [
        BeginPop,
        BeginDrag,
        DragSmall,
        DragCommit,
        ReleaseSlow,
        ReleaseFlick,
        Settle,
        PopImmediate,
      ]
      if s.routes.length() < 4 {
        out.push(Push1)
        out.push(Push2)
      }
      out
    },
    step=fn(s, msg) {
      let hist = traces.get(s).unwrap_or([])
      let next_hist = hist.copy()
      next_hist.push(msg)
      let nav = replay(next_hist)
      let items = nav.items()
      let next_s : NavBfsState = {
        routes: items.map(fn(e) { e.route }),
        parked: items.map(fn(e) { e.parked }),
        mode: match nav.mode() {
          Idle => 0
          Pushing => 1
          Popping => 2
          Dragging => 3
          Cancelling => 4
        },
        progress: nav.progress(),
      }
      if !traces.contains(next_s) {
        traces[next_s] = next_hist
      }
      next_s
    },
    invariant=fn(s) {
      let nav = replay(traces.get(s).unwrap_or([]))
      let items = nav.items()
      let n = items.length()
      if n < 1 {
        return Some("NavStackModel depth < 1 (root popped)")
      }
      for i = 0; i < n; i = i + 1 {
        if i > 0 && items[i].serial <= items[i - 1].serial {
          return Some("serial not strictly monotonic")
        }
        let expect_parked = i < n - 2
        if items[i].parked != expect_parked {
          return Some("top-2 active / deeper parked invariant violated")
        }
      }
      if n == 1 && s.mode >= 2 {
        return Some("root-only stack entered pop/drag/cancel mode")
      }
      None
    },
    max_depth=16,
    max_states=16384,
  )
  match res {
    Passed(explored_states~, closed~) => {
      println(
        "[wave4/explore_bfs] NavStackModel: explored_states=" +
        explored_states.to_string() +
        " closed=" +
        closed.to_string(),
      )
      assert_true(closed)
      assert_eq(explored_states, 141)
    }
    Failed(reason~, shortest_trace~, ..) =>
      fail(
        "NavStackModel BFS failed (" +
        reason +
        ") trace_len=" +
        shortest_trace.length().to_string(),
      )
  }
}

///|
test "DwellTracker holds countdown within slop radius, restarts outside slop, and resets on off" {
  let d = @state.DwellTracker::new(400.0, 5.0)
  assert_false(d.waiting())
  assert_false(d.triggered())
  assert_false(d.at(100.0, 100.0, 1000.0))
  assert_true(d.waiting())
  // Micro-jitter within slop (dx=3, dy=4 -> dist=5 <= 5) keeps t0=1000
  assert_false(d.at(103.0, 104.0, 1399.0))
  assert_true(d.waiting())
  assert_true(d.at(102.0, 97.0, 1400.0))
  assert_false(d.waiting())
  assert_true(d.triggered())

  // Leaving slop radius restarts countdown from new anchor/timestamp
  assert_false(d.at(120.0, 100.0, 1500.0))
  assert_true(d.waiting())
  assert_false(d.triggered())
  assert_true(d.at(121.0, 101.0, 1900.0))

  d.off()
  assert_false(d.waiting())
  assert_false(d.triggered())
}

///|
test "format_shortcut and format_chord map Cmd->Ctrl on non-Apple and preserve HIG order" {
  let cmd_k = @state.ShortcutMods::new(meta=true)
  assert_eq(@state.format_shortcut(cmd_k, "k", apple=true), "⌘K")
  assert_eq(@state.format_shortcut(cmd_k, "k", apple=false), "Ctrl+K")

  let all_mods = @state.ShortcutMods::new(
    ctrl=true,
    alt=true,
    shift=true,
    meta=true,
  )
  assert_eq(@state.format_shortcut(all_mods, "p", apple=true), "⌃⌥⇧⌘P")
  assert_eq(
    @state.format_shortcut(all_mods, "p", apple=false),
    "Ctrl+Alt+Shift+Win+P",
  )
  // Explicit ctrl+meta preserves meta -> Win on non-Apple
  assert_eq(@state.platform_mods(all_mods, apple=false), all_mods)
  assert_eq(
    @state.platform_mods(cmd_k, apple=false),
    @state.ShortcutMods::new(ctrl=true),
  )

  let chord = [
    (@state.ShortcutMods::new(meta=true), "k"),
    (@state.ShortcutMods::new(), "arrowleft"),
  ]
  assert_eq(@state.format_chord(chord, apple=true), "⌘K ←")
  assert_eq(@state.format_chord(chord, apple=false), "Ctrl+K Left")
  assert_eq(
    @state.format_shortcut(
      @state.ShortcutMods::new(meta=true),
      "F19",
      apple=false,
    ),
    "Ctrl+F19",
  )

  // Verify SwipeActions rubber-band & zero-jump claim + NavStack edge swipe
  let sw = @state.SwipeActions::new(left_width=60.0, right_width=80.0, slop=6.0)
  assert_true(sw.drag_step(-10.0, 0.0))
  // Slop deducted: eff_dx = -4.0 (no jump to -10.0)
  assert_eq(sw.offset(), -4.0)
  let over = @state.swipe_rubber_band(120.0)
  assert_true(over > 20.9 && over < 21.1)
  assert_true(@state.should_commit_pop(0.42, 0.0))
  assert_true(@state.should_commit_pop(0.10, 500.0))
  assert_false(@state.should_commit_pop(0.41, 499.0))
  assert_true(@state.claims_nav_edge_swipe(12.0, 10.0, 5.0))
  assert_false(@state.claims_nav_edge_swipe(40.0, 20.0, 0.0))
}
