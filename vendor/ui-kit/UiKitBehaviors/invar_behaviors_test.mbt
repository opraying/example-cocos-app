///|
/// Tests and bounded BFS model-checking proofs (`explore_bfs`) for:
/// - `HoverIntent` (4-direction safe-triangle submenu movement grace tracker)
/// - `OverlayStack` (multi-layer ESC / outside-click / modal trapping)
/// - `FocusRecovery` (scope restoration & list removal fallback)
/// - Async out-of-order command settlement interleavings & shortest counterexamples

///|
test "HoverIntent holds diagonal submenu aim across sibling item and commits on leave-triangle or timeout" {
  let panel : @state.AimRect = { x: 120.0, y: 80.0, w: 140.0, h: 180.0, }
  let hi = @state.HoverIntent::new(grace_ms=300.0, dwell_ms=0.0)

  // Enter "file" item at (80, 120), opening submenu panel to the right.
  assert_eq(
    hi.on_enter("file", { x: 80.0, y: 120.0, }, 100.0, submenu_panel=panel),
    Some("file"),
  )
  assert_eq(hi.active_id(), Some("file"))

  // Leave "file" and enter sibling "edit" while moving diagonally toward submenu.
  assert_eq(hi.on_leave("file", 110.0), Some("file"))
  assert_eq(hi.on_enter("edit", { x: 95.0, y: 125.0, }, 120.0), Some("file"))
  assert_eq(hi.pending_id(), Some("edit"))
  assert_true(hi.is_holding(120.0))

  // Continue diagonally inside the safe triangle -> still holds "file".
  assert_eq(hi.on_move({ x: 112.0, y: 132.0, }, 180.0), Some("file"))
  assert_true(hi.is_holding(180.0))

  // Land inside submenu panel -> cancels pending switch to "edit".
  assert_eq(hi.on_move({ x: 130.0, y: 140.0, }, 200.0), Some("file"))
  assert_eq(hi.pending_id(), None)
  assert_false(hi.is_holding(200.0))

  // Moving vertically outside safe triangle switches immediately to "view".
  assert_eq(
    hi.on_enter("file", { x: 80.0, y: 120.0, }, 300.0, submenu_panel=panel),
    Some("file"),
  )
  assert_eq(hi.on_enter("view", { x: 80.0, y: 260.0, }, 310.0), Some("view"))
  assert_eq(hi.pending_id(), None)

  // Pausing motionless on sibling past grace_ms commits via tick().
  assert_eq(
    hi.on_enter("file", { x: 80.0, y: 120.0, }, 400.0, submenu_panel=panel),
    Some("file"),
  )
  assert_eq(hi.on_enter("edit", { x: 96.0, y: 125.0, }, 410.0), Some("file"))
  assert_eq(hi.tick(650.0), Some("file"))
  assert_eq(hi.tick(710.0), Some("edit"))

  // Top/Bottom safe triangle geometry (horizontal menubar dropdown below).
  let dropdown : @state.AimRect = { x: 60.0, y: 100.0, w: 180.0, h: 200.0, }
  assert_true(
    @state.in_safe_triangle(dropdown, { x: 120.0, y: 60.0, }, {
      x: 150.0,
      y: 90.0,
    }),
  )
  assert_false(
    @state.in_safe_triangle(dropdown, { x: 120.0, y: 60.0, }, {
      x: 260.0,
      y: 60.0,
    }),
  )

  // Dwell delay holds fresh activation until elapsed.
  let dwell = @state.HoverIntent::new(grace_ms=200.0, dwell_ms=150.0)
  assert_eq(dwell.on_enter("item-a", { x: 10.0, y: 10.0, }, 1000.0), None)
  assert_eq(dwell.tick(1100.0), None)
  assert_eq(dwell.tick(1150.0), Some("item-a"))
}

///|
test "OverlayStack arbitrates ESC, outside-click, modal trapping, and cascading dismiss" {
  let s0 = @state.OverlayStack::new()
  assert_true(s0.is_empty())
  assert_true(s0.can_interact(None))

  let dlg = @state.OverlayEntry::new("dlg", role=Dialog)
  let pop = @state.OverlayEntry::new("pop", role=Popover, parent_id="dlg")
  let ctx = @state.OverlayEntry::new("ctx", role=ContextMenu)

  let s1 = s0.push(dlg).push(pop).push(ctx)
  assert_eq(s1.len(), 3)
  assert_eq(s1.active_trap_layer(), Some("dlg"))
  assert_true(s1.is_modal_trapped())
  assert_false(s1.can_interact(None))
  assert_true(s1.can_interact(Some("dlg")))
  assert_true(s1.can_interact(Some("pop")))

  // Clicking inside topmost layer ("ctx") does not dismiss anything.
  let (s1b, inside_out) = s1.handle_outside_click(Some("ctx"))
  assert_eq(s1b, s1)
  assert_true(inside_out.consumed)
  assert_eq(inside_out.dismissed_ids, [])

  // ESC dismisses topmost only ("ctx").
  let (s2, esc1) = s1.handle_escape()
  assert_eq(esc1.dismissed_ids, ["ctx"])
  assert_eq(s2.top().map(fn(e) { e.id }), Some("pop"))

  // Clicking on "dlg" outside "pop" dismisses "pop" without dismissing "dlg".
  let (s3, out_pop) = s2.handle_outside_click(Some("dlg"))
  assert_eq(out_pop.dismissed_ids, ["pop"])
  assert_eq(out_pop.reason, Some(@state.PressOutside))
  assert_eq(s3.len(), 1)
  assert_eq(s3.top().map(fn(e) { e.id }), Some("dlg"))

  // AlertDialog blocks ESC and outside-click from reaching "dlg" underneath.
  let alert = @state.OverlayEntry::new("alert", role=AlertDialog)
  let s4 = s3.push(alert)
  assert_eq(s4.active_trap_layer(), Some("alert"))
  assert_false(s4.can_interact(Some("dlg")))
  let (s4_esc, esc_alert) = s4.handle_escape()
  assert_eq(s4_esc, s4)
  assert_true(esc_alert.trapped && esc_alert.consumed)
  let (s4_click, click_alert) = s4.handle_outside_click(None)
  assert_eq(s4_click, s4)
  assert_true(click_alert.trapped && click_alert.consumed)

  // Cascading dismiss of parent "dlg" also removes child "pop".
  let s5 = s0.push(dlg).push(pop)
  let (s6, cascade) = s5.dismiss("dlg")
  assert_eq(cascade.dismissed_ids, ["pop", "dlg"])
  assert_true(s6.is_empty())
}

///|
test "FocusRecovery restores nested scopes, handles out-of-order parent unmount, and recovers removed list items" {
  let item = fn(id) { @state.FocusItem::new(id) }
  let base_avail = [item("root"), item("trig"), item("dlg-in"), item("pop-btn")]
  let fr0 = @state.FocusRecovery::new(
    initial_focus="trig",
    root_fallback="root",
  )
  let fr1 = fr0.push_scope("dlg", initial_focus="dlg-in")
  let fr2 = fr1.push_scope("pop", initial_focus="pop-btn")
  assert_eq(fr2.active_id(), Some("pop-btn"))

  // Normal LIFO pop of "pop" restores "dlg-in".
  let (fr3, r3) = fr2.pop_scope("pop", base_avail)
  assert_eq(r3, Some("dlg-in"))
  assert_eq(fr3.active_id(), Some("dlg-in"))

  // If "trig" unmounted while "dlg" was open, closing "dlg" falls back to "root".
  let no_trig = [item("root")]
  let (fr4, r4) = fr3.pop_scope("dlg", no_trig)
  assert_eq(r4, Some("root"))
  assert_eq(fr4.active_id(), Some("root"))

  // Out-of-order parent scope unmount: "dlg" closes while "pop" remains mounted;
  // "pop" keeps focus on "pop-btn" and inherits "trig" as its restore target.
  let only_pop_and_trig = [item("root"), item("trig"), item("pop-btn")]
  let (fr_ooo, r_ooo) = fr2.pop_scope("dlg", only_pop_and_trig)
  assert_eq(r_ooo, Some("pop-btn"))
  let (fr_after_pop, r_final) = fr_ooo.pop_scope("pop", [
    item("root"),
    item("trig"),
  ])
  assert_eq(r_final, Some("trig"))
  assert_eq(fr_after_pop.active_id(), Some("trig"))

  // Deterministic list removal: removing middle focuses next; removing last focuses prev.
  let list_fr = @state.FocusRecovery::new(root_fallback="root").focus("b", list_ids=[
    "a", "b", "c",
  ])
  let (list_after_mid, rec_mid) = list_fr.reconcile_list([item("a"), item("c")])
  assert_eq(rec_mid, Some("c"))
  let (list_after_last, rec_last) = list_after_mid.reconcile_list([item("a")])
  assert_eq(rec_last, Some("a"))
  let (list_after_empty, rec_empty) = list_after_last.reconcile_list([], available=[
    item("root"),
  ])
  assert_eq(rec_empty, Some("root"))
  assert_eq(list_after_empty.active_id(), Some("root"))
}

///|
#derive(Eq, Debug)
priv enum OverlayBfsMsg {
  OpenDlg
  OpenAlert
  OpenPopUnderDlg
  OpenCtx
  PressEsc
  ClickBg
  ClickDlg
  DismissDlg
}

///|
test "explore_bfs exhaustively verifies OverlayStack invariants (closed == true)" {
  let step = fn(
    s : @state.OverlayStack,
    msg : OverlayBfsMsg,
  ) -> @state.OverlayStack {
    match msg {
      OpenDlg => s.push(@state.OverlayEntry::new("dlg", role=Dialog))
      OpenAlert => s.push(@state.OverlayEntry::new("alert", role=AlertDialog))
      OpenPopUnderDlg =>
        s.push(@state.OverlayEntry::new("pop", role=Popover, parent_id="dlg"))
      OpenCtx => s.push(@state.OverlayEntry::new("ctx", role=ContextMenu))
      PressEsc => s.handle_escape().0
      ClickBg => s.handle_outside_click(None).0
      ClickDlg => s.handle_outside_click(Some("dlg")).0
      DismissDlg => s.dismiss("dlg").0
    }
  }
  let msgs = [
    OpenDlg,
    OpenAlert,
    OpenPopUnderDlg,
    OpenCtx,
    PressEsc,
    ClickBg,
    ClickDlg,
    DismissDlg,
  ]
  let res = @state.explore_bfs_pure(
    initial=@state.OverlayStack::new(),
    messages=fn(_s) { msgs },
    step~,
    invariant=fn(s) {
      match s.invariants_ok() {
        Some(err) => return Some(err)
        None => ()
      }
      if s.is_modal_trapped() && s.can_interact(None) {
        return Some("background interactive while modal trapped")
      }
      match s.active_trap_layer() {
        Some(tid) =>
          if !s.can_interact(Some(tid)) {
            return Some("active trap layer not interactive: " + tid)
          }
        None => ()
      }
      None
    },
    transition=fn(before, msg, after) {
      match msg {
        PressEsc => {
          match before.top() {
            Some(t) if !t.dismiss_on_escape =>
              if after != before {
                return Some("ESC bypassed non-dismissible top layer")
              }
            _ => ()
          }
          if after.len() + 1 < before.len() {
            return Some("ESC dismissed more than one layer")
          }
        }
        ClickBg | ClickDlg => {
          match before.top() {
            Some(t) if !t.dismiss_on_outside_click =>
              if after != before {
                return Some("outside click dismissed non-dismissible top layer")
              }
            Some(t) if msg == ClickDlg && t.id == "dlg" =>
              if after != before {
                return Some("click inside top dlg dismissed dlg")
              }
            _ => ()
          }
          if after.len() + 1 < before.len() {
            return Some("outside click dismissed more than one layer")
          }
        }
        _ => ()
      }
      None
    },
    max_depth=12,
    max_states=4096,
  )
  match res {
    Passed(explored_states~, closed~) => {
      println(
        "[explore_bfs] OverlayStack: explored_states=" +
        explored_states.to_string() +
        " closed=" +
        closed.to_string(),
      )
      assert_true(closed)
      assert_eq(explored_states, 35)
    }
    Failed(reason~, ..) => abort("OverlayStack BFS failed: " + reason)
  }
}

///|
#derive(Eq, Hash)
priv struct FocusBfsState {
  fr : @state.FocusRecovery
  trig_on : Bool
  dlg_on : Bool
  d1_on : Bool
  i0_on : Bool
  i1_on : Bool
}

///|
priv enum FocusBfsMsg {
  FocusTrig
  FocusI0
  FocusI1
  OpenFocusDlg
  CloseFocusDlg
  UnmountD1
  ToggleI0
  ToggleI1
  ToggleTrig
}

///|
fn focus_bfs_avail(s : FocusBfsState) -> Array[@state.FocusItem] {
  let out : Array[@state.FocusItem] = [@state.FocusItem::new("root")]
  if s.trig_on {
    out.push(@state.FocusItem::new("trig"))
  }
  if s.dlg_on && s.d1_on {
    out.push(@state.FocusItem::new("d1"))
  }
  if s.i0_on {
    out.push(@state.FocusItem::new("i0"))
  }
  if s.i1_on {
    out.push(@state.FocusItem::new("i1"))
  }
  out
}

///|
fn focus_bfs_list(s : FocusBfsState) -> Array[@state.FocusItem] {
  let out : Array[@state.FocusItem] = []
  if s.i0_on {
    out.push(@state.FocusItem::new("i0"))
  }
  if s.i1_on {
    out.push(@state.FocusItem::new("i1"))
  }
  out
}

///|
test "explore_bfs exhaustively verifies FocusRecovery invariants (closed == true)" {
  let init : FocusBfsState = {
    fr: @state.FocusRecovery::new(initial_focus="trig", root_fallback="root"),
    trig_on: true,
    dlg_on: false,
    d1_on: false,
    i0_on: true,
    i1_on: true,
  }
  let step = fn(s : FocusBfsState, msg : FocusBfsMsg) -> FocusBfsState {
    match msg {
      FocusTrig => if s.trig_on { { ..s, fr: s.fr.focus("trig"), } } else { s }
      FocusI0 =>
        if s.i0_on {
          let ids = focus_bfs_list(s).map(fn(it) { it.id })
          { ..s, fr: s.fr.focus("i0", list_ids=ids), }
        } else {
          s
        }
      FocusI1 =>
        if s.i1_on {
          let ids = focus_bfs_list(s).map(fn(it) { it.id })
          { ..s, fr: s.fr.focus("i1", list_ids=ids), }
        } else {
          s
        }
      OpenFocusDlg => {
        let next_base = { ..s, dlg_on: true, d1_on: true, }
        let next_fr = next_base.fr.push_scope(
          "dlg",
          initial_focus="d1",
          fallback="root",
        )
        { ..next_base, fr: next_fr, }
      }
      CloseFocusDlg => {
        let next_base = { ..s, dlg_on: false, d1_on: false, }
        let avail = focus_bfs_avail(next_base)
        let (next_fr, _) = next_base.fr.pop_scope("dlg", avail)
        { ..next_base, fr: next_fr, }
      }
      UnmountD1 => {
        let next_base = { ..s, d1_on: false, }
        let avail = focus_bfs_avail(next_base)
        let (next_fr, _) = next_base.fr.reconcile(avail)
        { ..next_base, fr: next_fr, }
      }
      ToggleI0 => {
        let next_base = { ..s, i0_on: !s.i0_on, }
        let avail = focus_bfs_avail(next_base)
        let items = focus_bfs_list(next_base)
        let (next_fr, _) = next_base.fr.reconcile_list(items, available=avail)
        { ..next_base, fr: next_fr, }
      }
      ToggleI1 => {
        let next_base = { ..s, i1_on: !s.i1_on, }
        let avail = focus_bfs_avail(next_base)
        let items = focus_bfs_list(next_base)
        let (next_fr, _) = next_base.fr.reconcile_list(items, available=avail)
        { ..next_base, fr: next_fr, }
      }
      ToggleTrig => {
        let next_base = { ..s, trig_on: !s.trig_on, }
        let avail = focus_bfs_avail(next_base)
        let (next_fr, _) = next_base.fr.reconcile(avail)
        { ..next_base, fr: next_fr, }
      }
    }
  }
  let msgs = [
    FocusTrig,
    FocusI0,
    FocusI1,
    OpenFocusDlg,
    CloseFocusDlg,
    UnmountD1,
    ToggleI0,
    ToggleI1,
    ToggleTrig,
  ]
  let res = @state.explore_bfs_pure(
    initial=init,
    messages=fn(_s) { msgs },
    step~,
    invariant=fn(s) {
      let avail = focus_bfs_avail(s)
      match s.fr.invariants_ok(avail) {
        Some(err) => return Some(err)
        None => ()
      }
      // Since "root" is always mounted as root_fallback, active_id must never be None.
      if s.fr.active_id() is None {
        return Some("active_id became None despite live root_fallback")
      }
      None
    },
    max_depth=16,
    max_states=32768,
  )
  match res {
    Passed(explored_states~, closed~) => {
      println(
        "[explore_bfs] FocusRecovery: explored_states=" +
        explored_states.to_string() +
        " closed=" +
        closed.to_string(),
      )
      assert_true(closed)
      assert_eq(explored_states, 8244)
    }
    Failed(reason~, ..) => abort("FocusRecovery BFS failed: " + reason)
  }
}

///|
#derive(Eq, Hash)
priv struct AsyncModel {
  next_req_id : Int32
  active_req_id : Int32?
  loading : Bool
  committed_req_id : Int32
  committed_tag : String?
  stale_applied : Bool
}

///|
#derive(Eq, Hash)
priv enum AsyncCmd {
  Fetch(req_id~ : Int32, tag~ : String)
}

///|
#derive(Eq, Debug)
priv enum AsyncMsg {
  StartFetch(String)
  CancelFetch
  SettleOk(req_id~ : Int32, tag~ : String)
  SettleErr(req_id~ : Int32)
}

///|
fn async_step(
  s : AsyncModel,
  msg : AsyncMsg,
  ignore_stale~ : Bool,
) -> (AsyncModel, Array[AsyncCmd]) {
  match msg {
    StartFetch(tag) => {
      let req_id = s.next_req_id + 1
      (
        {
          ..s,
          next_req_id: req_id,
          active_req_id: Some(req_id),
          loading: true,
        },
        [Fetch(req_id~, tag~)],
      )
    }
    CancelFetch => ({ ..s, active_req_id: None, loading: false, }, [])
    SettleOk(req_id~, tag~) =>
      if ignore_stale && s.active_req_id != Some(req_id) {
        (s, [])
      } else {
        let stale = req_id < s.committed_req_id ||
          s.active_req_id != Some(req_id)
        (
          {
            ..s,
            loading: false,
            committed_req_id: req_id,
            committed_tag: Some(tag),
            stale_applied: s.stale_applied || stale,
          },
          [],
        )
      }
    SettleErr(req_id~) =>
      if !ignore_stale || s.active_req_id == Some(req_id) {
        ({ ..s, loading: false, }, [])
      } else {
        (s, [])
      }
  }
}

///|
test "explore_bfs exhaustively checks async out-of-order command settlements (closed == true)" {
  let init : AsyncModel = {
    next_req_id: 0,
    active_req_id: None,
    loading: false,
    committed_req_id: 0,
    committed_tag: None,
    stale_applied: false,
  }
  let res = @state.explore_bfs(
    initial=init,
    messages=fn(s) {
      let out : Array[AsyncMsg] = []
      if s.next_req_id < 3 {
        out.push(StartFetch("A"))
        out.push(StartFetch("B"))
      }
      if s.active_req_id is Some(_) {
        out.push(CancelFetch)
      }
      out
    },
    step=fn(s, m) { async_step(s, m, ignore_stale=true) },
    settle=fn(_s, cmd) {
      match cmd {
        Fetch(req_id~, tag~) => [SettleOk(req_id~, tag~), SettleErr(req_id~)]
      }
    },
    invariant=fn(s) {
      if s.stale_applied {
        Some("stale async response applied out-of-order")
      } else if s.committed_req_id > s.next_req_id {
        Some("committed_req_id exceeded next_req_id")
      } else {
        None
      }
    },
    max_depth=12,
    max_states=8192,
  )
  match res {
    Passed(explored_states~, closed~) => {
      println(
        "[explore_bfs] AsyncOutOfOrder: explored_states=" +
        explored_states.to_string() +
        " closed=" +
        closed.to_string(),
      )
      assert_true(closed)
      assert_eq(explored_states, 215)
    }
    Failed(reason~, ..) => abort("Async out-of-order BFS failed: " + reason)
  }
}

///|
test "explore_bfs negative bug-injection tests return exact shortest counterexample traces" {
  // 1. Injected bug in OverlayStack: ESC erroneously pops non-dismissible AlertDialog.
  let buggy_overlay_res = @state.explore_bfs_pure(
    initial=@state.OverlayStack::new(),
    messages=fn(_s) { [OpenDlg, OpenAlert, PressEsc] },
    step=fn(s, msg) {
      match msg {
        OpenDlg => s.push(@state.OverlayEntry::new("dlg", role=Dialog))
        OpenAlert => s.push(@state.OverlayEntry::new("alert", role=AlertDialog))
        PressEsc => {
          // BUG: pops top layer unconditionally, ignoring dismiss_on_escape!
          let next = s.layers.copy()
          ignore(next.pop())
          { layers: next, }
        }
        _ => s
      }
    },
    invariant=fn(_s) { None },
    transition=fn(before, msg, after) {
      match (msg, before.top()) {
        (PressEsc, Some(t)) if !t.dismiss_on_escape && after != before =>
          Some("ESC bypassed non-dismissible AlertDialog")
        _ => None
      }
    },
    max_depth=6,
    max_states=256,
  )
  match buggy_overlay_res {
    Failed(reason~, shortest_trace~, failing_state~) => {
      println(
        "[explore_bfs] Negative OverlayStack shortest_trace len=" +
        shortest_trace.length().to_string() +
        " reason=" +
        reason,
      )
      assert_eq(shortest_trace, [OpenAlert, PressEsc])
      assert_true(failing_state.is_empty())
    }
    Passed(..) => abort("expected buggy OverlayStack transition to fail")
  }

  // 2. Injected bug in async out-of-order settlement: stale response commits
  //    after a newer request has already committed (shortest trace = 4 steps).
  let init : AsyncModel = {
    next_req_id: 0,
    active_req_id: None,
    loading: false,
    committed_req_id: 0,
    committed_tag: None,
    stale_applied: false,
  }
  let buggy_async_res = @state.explore_bfs(
    initial=init,
    messages=fn(s) {
      if s.next_req_id < 2 {
        [StartFetch("A"), StartFetch("B")]
      } else {
        []
      }
    },
    step=fn(s, m) { async_step(s, m, ignore_stale=false) },
    settle=fn(_s, cmd) {
      match cmd {
        Fetch(req_id~, tag~) => [SettleOk(req_id~, tag~)]
      }
    },
    invariant=fn(_s) { None },
    transition=fn(before, msg, after) {
      match msg {
        SettleOk(req_id~, ..) =>
          if before.committed_req_id > req_id &&
            after.committed_req_id == req_id {
            Some("stale out-of-order response overwrote newer committed result")
          } else {
            None
          }
        _ => None
      }
    },
    max_depth=8,
    max_states=1024,
  )
  match buggy_async_res {
    Failed(reason~, shortest_trace~, failing_state~) => {
      println(
        "[explore_bfs] Negative AsyncOutOfOrder shortest_trace len=" +
        shortest_trace.length().to_string() +
        " reason=" +
        reason,
      )
      assert_eq(shortest_trace, [
        StartFetch("A"),
        StartFetch("A"),
        SettleOk(req_id=2, tag="A"),
        SettleOk(req_id=1, tag="A"),
      ])
      assert_eq(failing_state.committed_req_id, 1)
    }
    Passed(..) => abort("expected buggy async out-of-order settlement to fail")
  }

  // 3. Initial-state invariant failure returns empty shortest_trace at depth 0,
  //    and tight depth/state budgets return Passed(..., closed=false).
  let init_fail = @state.explore_bfs_pure(
    initial=0,
    messages=fn(_s) { [1] },
    step=fn(s, m) { s + m },
    invariant=fn(s) { if s == 0 { Some("bad initial state") } else { None } },
  )
  assert_eq(
    init_fail,
    Failed(reason="bad initial state", shortest_trace=[], failing_state=0),
  )

  let depth_bounded = @state.explore_bfs_pure(
    initial=0,
    messages=fn(_s) { [1] },
    step=fn(s, m) { if s < 10 { s + m } else { s } },
    invariant=fn(_s) { None },
    max_depth=3,
    max_states=100,
  )
  assert_eq(depth_bounded, Passed(explored_states=4, closed=false))

  let state_bounded = @state.explore_bfs_pure(
    initial=0,
    messages=fn(_s) { [1] },
    step=fn(s, m) { if s < 10 { s + m } else { s } },
    invariant=fn(_s) { None },
    max_depth=20,
    max_states=5,
  )
  assert_eq(state_bounded, Passed(explored_states=5, closed=false))
}
