///|
/// Phase 2 Real Audit: Running `explore_bfs` against 4 EXISTING production
/// state machines in `UiKitBehaviors`:
/// 1. `RovingFocus` (`roving_focus.mbt`)
/// 2. `MenuAimState` (`menu_aim.mbt`)
/// 3. `SliderModel` (`slider.mbt`, single & dual-thumb range)
/// 4. `ComboboxState` + `SelectState` + `PresenceState` (`combobox.mbt`, `select.mbt`, `presence.mbt`)

///|
#derive(Eq, Hash)
priv struct RovingBfsState {
  current : String?
  wrap : Bool
  rtl : Bool
  dis_a : Bool
  dis_b : Bool
  dis_c : Bool
  empty : Bool
}

///|
priv enum RovingBfsMsg {
  KeyLeft
  KeyRight
  KeyUp
  KeyDown
  KeyHome
  KeyEnd
  ToggleWrap
  ToggleRtl
  ToggleDisA
  ToggleDisB
  ToggleDisC
  ToggleEmpty
  SetStaleCurrent
}

///|
fn roving_items(s : RovingBfsState) -> Array[@state.RovingItem] {
  if s.empty {
    []
  } else {
    [
      @state.RovingItem::new("a", disabled=s.dis_a),
      @state.RovingItem::new("b", disabled=s.dis_b),
      @state.RovingItem::new("c", disabled=s.dis_c),
    ]
  }
}

///|
fn roving_has_enabled(items : Array[@state.RovingItem]) -> Bool {
  for it in items {
    if !it.disabled {
      return true
    }
  }
  false
}

///|
fn roving_is_enabled(items : Array[@state.RovingItem], id : String) -> Bool {
  for it in items {
    if it.id == id && !it.disabled {
      return true
    }
  }
  false
}

///|
test "explore_bfs audits existing RovingFocus (roving_focus.mbt)" {
  let init : RovingBfsState = {
    current: None,
    wrap: true,
    rtl: false,
    dis_a: false,
    dis_b: true,
    dis_c: false,
    empty: false,
  }
  let msgs = [
    KeyLeft,
    KeyRight,
    KeyUp,
    KeyDown,
    KeyHome,
    KeyEnd,
    ToggleWrap,
    ToggleRtl,
    ToggleDisA,
    ToggleDisB,
    ToggleDisC,
    ToggleEmpty,
    SetStaleCurrent,
  ]
  let apply_key = fn(s : RovingBfsState, key : String) -> RovingBfsState {
    let rf = @state.RovingFocus::new(
      orientation=Horizontal,
      wrap=s.wrap,
      home_end=true,
    )
    rf.set_current(s.current)
    ignore(rf.handle_key(key, roving_items(s), rtl=s.rtl))
    { ..s, current: rf.current(), }
  }
  let res = @state.explore_bfs_pure(
    initial=init,
    messages=fn(_s) { msgs },
    step=fn(s, m) {
      match m {
        KeyLeft => apply_key(s, "ArrowLeft")
        KeyRight => apply_key(s, "ArrowRight")
        KeyUp => apply_key(s, "ArrowUp")
        KeyDown => apply_key(s, "ArrowDown")
        KeyHome => apply_key(s, "Home")
        KeyEnd => apply_key(s, "End")
        ToggleWrap => { ..s, wrap: !s.wrap, }
        ToggleRtl => { ..s, rtl: !s.rtl, }
        ToggleDisA => { ..s, dis_a: !s.dis_a, }
        ToggleDisB => { ..s, dis_b: !s.dis_b, }
        ToggleDisC => { ..s, dis_c: !s.dis_c, }
        ToggleEmpty => { ..s, empty: !s.empty, }
        SetStaleCurrent => { ..s, current: Some("ghost"), }
      }
    },
    invariant=fn(s) {
      let items = roving_items(s)
      let rf = @state.RovingFocus::new(
        orientation=Horizontal,
        wrap=s.wrap,
        home_end=true,
      )
      rf.set_current(s.current)
      let stop = rf.active_stop(items)
      let has_en = roving_has_enabled(items)
      match stop {
        Some(id) => {
          if !has_en {
            return Some("active_stop returned Some with no enabled items")
          }
          if !roving_is_enabled(items, id) {
            return Some("active_stop returned disabled/missing id: " + id)
          }
        }
        None =>
          if has_en {
            return Some("active_stop returned None despite enabled items")
          }
      }
      let mut tab_stops = 0
      for it in items {
        if rf.is_tab_stop(it.id, items) {
          tab_stops = tab_stops + 1
          if it.disabled {
            return Some("disabled item became tab stop: " + it.id)
          }
        }
      }
      let expected = if has_en { 1 } else { 0 }
      if tab_stops != expected {
        return Some(
          "expected " +
          expected.to_string() +
          " tab stops, got " +
          tab_stops.to_string(),
        )
      }
      None
    },
    transition=fn(before, m, after) {
      let items = roving_items(before)
      match m {
        KeyUp | KeyDown =>
          if after.current != before.current {
            return Some("Horizontal RovingFocus reacted to vertical arrow")
          }
        KeyLeft | KeyRight | KeyHome | KeyEnd =>
          match after.current {
            Some(id) if after.current != before.current &&
              !roving_is_enabled(items, id) =>
              return Some(
                "handle_key moved focus to disabled/missing id: " + id,
              )
            _ => ()
          }
        _ => ()
      }
      None
    },
    max_depth=12,
    max_states=8192,
  )
  match res {
    Passed(explored_states~, closed~) => {
      println(
        "[audit/explore_bfs] RovingFocus: explored_states=" +
        explored_states.to_string() +
        " closed=" +
        closed.to_string(),
      )
      assert_true(closed)
      assert_eq(explored_states, 320)
    }
    Failed(reason~, shortest_trace~, ..) =>
      fail(
        "RovingFocus audit failed (" +
        reason +
        ") trace_len=" +
        shortest_trace.length().to_string(),
      )
  }
}

///|
#derive(Eq, Hash)
priv struct MenuAimBfsState {
  last_pt : Int32
  aim_panel : Int32
  aim_until_ms : Int32
  panel_id : Int32 // 0 = closed, 1 = panel1 (right), 2 = panel2 (lower-right)
  now_ms : Int32
  last_held : Bool
}

///|
priv enum MenuAimBfsMsg {
  OpenPanel1
  OpenPanel2
  ClosePanel
  MoveOrigin
  MoveTowardP1
  MoveVerticalAway
  AdvanceTime50
  AdvanceTime350
  ResetAim
}

///|
fn aim_point_of(idx : Int32) -> @state.AimPoint {
  match idx {
    0 => { x: 80.0, y: 140.0, }
    1 => { x: 96.0, y: 145.0, }
    2 => { x: 80.0, y: 210.0, }
    _ => { x: 80.0, y: 140.0, }
  }
}

///|
fn aim_panel_of(id : Int32) -> @state.AimRect? {
  match id {
    1 => Some({ x: 100.0, y: 100.0, w: 120.0, h: 160.0, })
    2 => Some({ x: 100.0, y: 300.0, w: 120.0, h: 120.0, })
    _ => None
  }
}

///|
test "explore_bfs audits existing MenuAimState (menu_aim.mbt)" {
  let init : MenuAimBfsState = {
    last_pt: -1,
    aim_panel: 0,
    aim_until_ms: 0,
    panel_id: 0,
    now_ms: 100,
    last_held: false,
  }
  let traces : Map[MenuAimBfsState, Array[MenuAimBfsMsg]] = Map([])
  traces[init] = []

  let apply_aim_msg = fn(
    aim : @state.MenuAimState,
    panel_id : Int32,
    aim_panel : Int32,
    now_ms : Int32,
    msg : MenuAimBfsMsg,
  ) -> (Int32, Int32, Int32, Int32, Bool) {
    match msg {
      OpenPanel1 => (1, aim_panel, now_ms, -2, false)
      OpenPanel2 => (2, aim_panel, now_ms, -2, false)
      ClosePanel => {
        if aim.last_point is Some(lp) {
          ignore(aim.should_hold(None, lp, now_ms.to_double()))
        }
        (0, 0, now_ms, -2, false)
      }
      MoveOrigin =>
        (
          panel_id,
          panel_id,
          now_ms,
          0,
          aim.should_hold(
            aim_panel_of(panel_id),
            aim_point_of(0),
            now_ms.to_double(),
          ),
        )
      MoveTowardP1 =>
        (
          panel_id,
          panel_id,
          now_ms,
          1,
          aim.should_hold(
            aim_panel_of(panel_id),
            aim_point_of(1),
            now_ms.to_double(),
          ),
        )
      MoveVerticalAway =>
        (
          panel_id,
          panel_id,
          now_ms,
          2,
          aim.should_hold(
            aim_panel_of(panel_id),
            aim_point_of(2),
            now_ms.to_double(),
          ),
        )
      AdvanceTime50 => (panel_id, aim_panel, now_ms + 50, -2, false)
      AdvanceTime350 => (panel_id, aim_panel, now_ms + 350, -2, false)
      ResetAim => {
        aim.reset()
        (panel_id, 0, now_ms, -1, false)
      }
    }
  }

  let replay_aim = fn(
    hist : Array[MenuAimBfsMsg],
  ) -> (@state.MenuAimState, Int32, Int32, Int32, Int32, Bool) {
    let aim = @state.MenuAimState::new(grace_ms=300.0)
    let mut panel_id = 0
    let mut aim_panel = 0
    let mut now_ms = 100
    let mut last_pt = -1
    let mut last_held = false
    for m in hist {
      let (p2, ap2, t2, pt2, h2) = apply_aim_msg(
        aim, panel_id, aim_panel, now_ms, m,
      )
      panel_id = p2
      aim_panel = ap2
      now_ms = t2
      if pt2 != -2 {
        last_pt = pt2
      }
      last_held = h2
    }
    (aim, panel_id, aim_panel, now_ms, last_pt, last_held)
  }

  let res = @state.explore_bfs_pure(
    initial=init,
    messages=fn(s) {
      let out : Array[MenuAimBfsMsg] = [
        OpenPanel1,
        OpenPanel2,
        ClosePanel,
        MoveOrigin,
        MoveTowardP1,
        MoveVerticalAway,
        ResetAim,
      ]
      if s.now_ms <= 450 {
        out.push(AdvanceTime50)
        out.push(AdvanceTime350)
      }
      out
    },
    step=fn(s, m) {
      let hist = traces.get(s).unwrap_or([])
      let (aim, p1, ap1, t1, pt1, _) = replay_aim(hist)
      let (p2, ap2, t2, pt2, h2) = apply_aim_msg(aim, p1, ap1, t1, m)
      let next_pt = if pt2 == -2 { pt1 } else { pt2 }
      let next_s : MenuAimBfsState = {
        last_pt: next_pt,
        aim_panel: ap2,
        aim_until_ms: aim.aim_until_ms.to_int(),
        panel_id: p2,
        now_ms: t2,
        last_held: h2,
      }
      if !traces.contains(next_s) {
        let next_hist = hist.copy()
        next_hist.push(m)
        traces[next_s] = next_hist
      }
      next_s
    },
    invariant=fn(s) {
      if s.panel_id == 0 && s.last_held {
        return Some("should_hold returned true when submenu_panel is None")
      }
      if s.panel_id == 0 && s.aim_until_ms > s.now_ms {
        return Some(
          "stale aim_until_ms=" +
          s.aim_until_ms.to_string() +
          " retained after submenu closed at now=" +
          s.now_ms.to_string(),
        )
      }
      None
    },
    transition=fn(before, msg, after) {
      match msg {
        MoveVerticalAway if before.panel_id == 2 &&
          before.last_pt >= 0 &&
          after.last_held =>
          Some("new unrelated panel2 falsely held on vertical away move")
        _ => None
      }
    },
    max_depth=14,
    max_states=8192,
  )
  match res {
    Passed(explored_states~, closed~) => {
      println(
        "[audit/explore_bfs] MenuAimState: explored_states=" +
        explored_states.to_string() +
        " closed=" +
        closed.to_string(),
      )
      assert_true(closed)
      assert_eq(explored_states, 999)
    }
    Failed(reason~, shortest_trace~, ..) => {
      let names = shortest_trace.map(fn(m) {
        match m {
          OpenPanel1 => "OpenPanel1"
          OpenPanel2 => "OpenPanel2"
          ClosePanel => "ClosePanel"
          MoveOrigin => "MoveOrigin"
          MoveTowardP1 => "MoveTowardP1"
          MoveVerticalAway => "MoveVerticalAway"
          AdvanceTime50 => "AdvanceTime50"
          AdvanceTime350 => "AdvanceTime350"
          ResetAim => "ResetAim"
        }
      })
      fail(
        "MenuAimState audit failed (" + reason + ") trace=" + names.join(" -> "),
      )
    }
  }
}

///|
#derive(Eq, Hash)
priv struct SliderBfsState {
  low : Double
  high : Double
  dragging : Int32 // -1 = None, 0 = Start, 1 = End
  drag_moved : Bool
  disabled : Bool
}

///|
priv enum SliderBfsMsg {
  KeyRightStart
  KeyLeftStart
  KeyPageUpStart
  KeyPageDownStart
  KeyHomeStart
  KeyEndStart
  KeyRightEnd
  KeyLeftEnd
  KeyPageUpEnd
  KeyPageDownEnd
  KeyHomeEnd
  KeyEndEnd
  Press0
  Press025
  Press050
  Press075
  Press100
  PressUnder
  PressOver
  Drag025
  Drag075
  EndDrag
}

///|
test "explore_bfs audits existing Range SliderModel (slider.mbt)" {
  let init : SliderBfsState = {
    low: 25.0,
    high: 70.0,
    dragging: -1,
    drag_moved: false,
    disabled: false,
  }
  let traces : Map[SliderBfsState, Array[SliderBfsMsg]] = Map([])
  traces[init] = []

  let apply_slider_msg = fn(
    m : @state.SliderModel,
    msg : SliderBfsMsg,
  ) -> Unit {
    match msg {
      KeyRightStart => ignore(m.handle_key("ArrowRight", thumb=Start))
      KeyLeftStart => ignore(m.handle_key("ArrowLeft", thumb=Start))
      KeyPageUpStart => ignore(m.handle_key("PageUp", thumb=Start))
      KeyPageDownStart => ignore(m.handle_key("PageDown", thumb=Start))
      KeyHomeStart => ignore(m.handle_key("Home", thumb=Start))
      KeyEndStart => ignore(m.handle_key("End", thumb=Start))
      KeyRightEnd => ignore(m.handle_key("ArrowRight", thumb=End))
      KeyLeftEnd => ignore(m.handle_key("ArrowLeft", thumb=End))
      KeyPageUpEnd => ignore(m.handle_key("PageUp", thumb=End))
      KeyPageDownEnd => ignore(m.handle_key("PageDown", thumb=End))
      KeyHomeEnd => ignore(m.handle_key("Home", thumb=End))
      KeyEndEnd => ignore(m.handle_key("End", thumb=End))
      Press0 => ignore(m.press_at_fraction(0.0))
      Press025 => ignore(m.press_at_fraction(0.25))
      Press050 => ignore(m.press_at_fraction(0.5))
      Press075 => ignore(m.press_at_fraction(0.75))
      Press100 => ignore(m.press_at_fraction(1.0))
      PressUnder => ignore(m.press_at_fraction(-0.2))
      PressOver => ignore(m.press_at_fraction(1.3))
      Drag025 => ignore(m.drag_to_fraction(0.25))
      Drag075 => ignore(m.drag_to_fraction(0.75))
      EndDrag => ignore(m.end_drag())
    }
  }

  let replay_slider = fn(hist : Array[SliderBfsMsg]) -> @state.SliderModel {
    let m = @state.SliderModel::new(
      value=Range(25.0, 70.0),
      min=10.0,
      max=100.0,
      step=15.0,
      scale=Linear,
      axis=Horizontal,
      disabled=false,
    )
    for msg in hist {
      apply_slider_msg(m, msg)
    }
    m
  }

  let pack_slider = fn(m : @state.SliderModel) -> SliderBfsState {
    let shown = m.shown()
    {
      low: shown.start(),
      high: shown.end(),
      dragging: match m.dragging {
        Some(Start) => 0
        Some(End) => 1
        None => -1
      },
      drag_moved: m.drag_moved,
      disabled: m.disabled,
    }
  }

  let msgs = [
    KeyRightStart,
    KeyLeftStart,
    KeyPageUpStart,
    KeyPageDownStart,
    KeyHomeStart,
    KeyEndStart,
    KeyRightEnd,
    KeyLeftEnd,
    KeyPageUpEnd,
    KeyPageDownEnd,
    KeyHomeEnd,
    KeyEndEnd,
    Press0,
    Press025,
    Press050,
    Press075,
    Press100,
    PressUnder,
    PressOver,
    Drag025,
    Drag075,
    EndDrag,
  ]
  let res = @state.explore_bfs_pure(
    initial=init,
    messages=fn(_s) { msgs },
    step=fn(s, msg) {
      let hist = traces.get(s).unwrap_or([])
      let m = replay_slider(hist)
      apply_slider_msg(m, msg)
      let next_s = pack_slider(m)
      if !traces.contains(next_s) {
        let next_hist = hist.copy()
        next_hist.push(msg)
        traces[next_s] = next_hist
      }
      next_s
    },
    invariant=fn(s) {
      if s.low.is_nan() || s.high.is_nan() {
        return Some("slider value became NaN")
      }
      if s.low < 10.0 || s.high > 100.0 {
        return Some(
          "slider out of [10, 100]: (" +
          s.low.to_string() +
          ", " +
          s.high.to_string() +
          ")",
        )
      }
      if s.low > s.high {
        return Some(
          "slider thumbs crossed: low=" +
          s.low.to_string() +
          " > high=" +
          s.high.to_string(),
        )
      }
      let m = @state.SliderModel::new(
        value=Range(s.low, s.high),
        min=10.0,
        max=100.0,
        step=15.0,
      )
      if m.ax_range(Start) != (10.0, s.high) {
        return Some("ax_range(Start) mismatch")
      }
      if m.ax_range(End) != (s.low, 100.0) {
        return Some("ax_range(End) mismatch")
      }
      None
    },
    max_depth=12,
    max_states=8192,
  )
  match res {
    Passed(explored_states~, closed~) => {
      println(
        "[audit/explore_bfs] SliderModel: explored_states=" +
        explored_states.to_string() +
        " closed=" +
        closed.to_string(),
      )
      assert_true(closed)
      assert_eq(explored_states, 140)
    }
    Failed(reason~, shortest_trace~, ..) =>
      fail(
        "SliderModel audit failed (" +
        reason +
        ") trace_len=" +
        shortest_trace.length().to_string(),
      )
  }
}

///|
#derive(Eq, Hash)
priv struct ComboPresBfsState {
  query : String
  committed_query : String
  composing : Bool
  selected : Array[String]
  open : Bool
  highlighted : Int32
  phase : Int32 // 0=Closed, 1=Starting, 2=Open, 3=Ending
}

///|
priv enum ComboPresBfsMsg {
  CompStart
  CompEndEmpty
  CompEndAp
  SetQueryEmpty
  SetQueryD
  SetQueryAp
  SetQueryZzz
  MoveDown
  MoveUp
  Commit
  ToggleA
  ToggleD
  RemoveToken
  SetOpenTrue
  SetOpenFalse
  EnterFrame
  ExitComplete
}

///|
fn combo_audit_options() -> Array[@state.SelectOption] {
  [
    @state.SelectOption::new("d", "DisabledFirst", disabled=true),
    @state.SelectOption::new("a", "Apple"),
    @state.SelectOption::new("b", "Apricot"),
    @state.SelectOption::new("x", "Xray", disabled=true),
  ]
}

///|
fn phase_to_int(p : @state.PresencePhase) -> Int32 {
  match p {
    Closed => 0
    Starting => 1
    Open => 2
    Ending => 3
  }
}

///|
test "explore_bfs audits existing ComboboxState + PresenceState (combobox.mbt + presence.mbt)" {
  let opts = combo_audit_options()
  let init : ComboPresBfsState = {
    query: "",
    committed_query: "",
    composing: false,
    selected: [],
    open: false,
    highlighted: 0,
    phase: 0,
  }
  let traces : Map[ComboPresBfsState, Array[ComboPresBfsMsg]] = Map([])
  traces[init] = []

  let apply_combo_msg = fn(
    cb : @state.ComboboxState,
    pr : @state.PresenceState,
    msg : ComboPresBfsMsg,
  ) -> Unit {
    match msg {
      CompStart => cb.composition_start()
      CompEndEmpty => cb.composition_end("")
      CompEndAp => cb.composition_end("ap")
      SetQueryEmpty => cb.set_query("")
      SetQueryD => cb.set_query("d")
      SetQueryAp => cb.set_query("ap")
      SetQueryZzz => cb.set_query("zzz")
      MoveDown => ignore(cb.move_highlight(1))
      MoveUp => ignore(cb.move_highlight(-1))
      Commit => ignore(cb.commit_highlighted())
      ToggleA => ignore(cb.toggle_value("a"))
      ToggleD => ignore(cb.toggle_value("d"))
      RemoveToken => ignore(cb.remove_last_token())
      SetOpenTrue => cb.set_open(true)
      SetOpenFalse => cb.set_open(false)
      EnterFrame => ignore(pr.on_enter_frame())
      ExitComplete => ignore(pr.on_exit_complete())
    }
    match msg {
      EnterFrame | ExitComplete => ()
      _ => ignore(pr.sync(open=cb.open))
    }
  }

  let replay_combo = fn(
    hist : Array[ComboPresBfsMsg],
  ) -> (@state.ComboboxState, @state.PresenceState) {
    let cb = @state.ComboboxState::new(opts, multiple=true)
    let pr = @state.PresenceState::new(initial_open=false)
    for msg in hist {
      apply_combo_msg(cb, pr, msg)
    }
    (cb, pr)
  }

  let pack_combo = fn(
    cb : @state.ComboboxState,
    pr : @state.PresenceState,
  ) -> ComboPresBfsState {
    {
      query: cb.query,
      committed_query: cb.committed_query,
      composing: cb.composing,
      selected: cb.selected.copy(),
      open: cb.open,
      highlighted: cb.highlighted,
      phase: phase_to_int(pr.phase()),
    }
  }

  let msgs = [
    CompStart,
    CompEndEmpty,
    CompEndAp,
    SetQueryEmpty,
    SetQueryD,
    SetQueryAp,
    SetQueryZzz,
    MoveDown,
    MoveUp,
    Commit,
    ToggleA,
    ToggleD,
    RemoveToken,
    SetOpenTrue,
    SetOpenFalse,
    EnterFrame,
    ExitComplete,
  ]
  let res = @state.explore_bfs_pure(
    initial=init,
    messages=fn(_s) { msgs },
    step=fn(s, msg) {
      let hist = traces.get(s).unwrap_or([])
      let (cb, pr) = replay_combo(hist)
      apply_combo_msg(cb, pr, msg)
      let next_s = pack_combo(cb, pr)
      if !traces.contains(next_s) {
        let next_hist = hist.copy()
        next_hist.push(msg)
        traces[next_s] = next_hist
      }
      next_s
    },
    invariant=fn(s) {
      let hist = traces.get(s).unwrap_or([])
      let (cb, pr) = replay_combo(hist)
      for v in cb.selected {
        if v == "d" || v == "x" {
          return Some("disabled option entered selected: " + v)
        }
      }
      let filtered = cb.filtered_options()
      let mut has_enabled = false
      for pair in filtered {
        if !pair.0.disabled {
          has_enabled = true
          break
        }
      }
      if cb.open {
        if has_enabled {
          if cb.highlighted < 0 || cb.highlighted >= filtered.length() {
            return Some(
              "open combobox highlighted out of bounds: " +
              cb.highlighted.to_string(),
            )
          }
          if filtered[cb.highlighted].0.disabled {
            return Some(
              "open combobox highlighted disabled option: " +
              filtered[cb.highlighted].0.value,
            )
          }
        } else if cb.highlighted != -1 {
          return Some(
            "open combobox with no enabled filtered options has highlighted=" +
            cb.highlighted.to_string(),
          )
        }
      }
      if cb.open && !pr.is_mounted() {
        return Some("cb.open=true but PresenceState unmounted")
      }
      None
    },
    max_depth=10,
    max_states=8192,
  )
  match res {
    Passed(explored_states~, closed~) => {
      println(
        "[audit/explore_bfs] Combobox+Presence: explored_states=" +
        explored_states.to_string() +
        " closed=" +
        closed.to_string(),
      )
      assert_true(closed)
      assert_eq(explored_states, 601)
    }
    Failed(reason~, shortest_trace~, ..) => {
      let names = shortest_trace.map(fn(m) {
        match m {
          CompStart => "CompStart"
          CompEndEmpty => "CompEndEmpty"
          CompEndAp => "CompEndAp"
          SetQueryEmpty => "SetQueryEmpty"
          SetQueryD => "SetQueryD"
          SetQueryAp => "SetQueryAp"
          SetQueryZzz => "SetQueryZzz"
          MoveDown => "MoveDown"
          MoveUp => "MoveUp"
          Commit => "Commit"
          ToggleA => "ToggleA"
          ToggleD => "ToggleD"
          RemoveToken => "RemoveToken"
          SetOpenTrue => "SetOpenTrue"
          SetOpenFalse => "SetOpenFalse"
          EnterFrame => "EnterFrame"
          ExitComplete => "ExitComplete"
        }
      })
      fail(
        "Combobox+Presence audit failed (" +
        reason +
        ") trace=" +
        names.join(" -> "),
      )
    }
  }
}

///|
#derive(Eq, Hash)
priv struct SelectPresBfsState {
  selected : Array[String]
  open : Bool
  highlighted : Int32
  typeahead : String
  now_ms : Int32
  phase : Int32
}

///|
priv enum SelectPresBfsMsg {
  ToggleOpen
  OpenMenu
  CloseMenu
  MoveDown
  MoveUp
  SelectHighlighted
  SelectD
  SelectA
  TypeA
  TypeB
  TypeX
  Advance800
  EnterFrame
  ExitComplete
}

///|
test "explore_bfs audits existing SelectState + PresenceState (select.mbt + presence.mbt)" {
  let opts = [
    @state.SelectOption::new("d", "DisabledFirst", disabled=true),
    @state.SelectOption::new("a", "Apple"),
    @state.SelectOption::new("b", "Banana"),
    @state.SelectOption::new("x", "Xray", disabled=true),
  ]
  let init : SelectPresBfsState = {
    selected: [],
    open: false,
    highlighted: 1,
    typeahead: "",
    now_ms: 1000,
    phase: 0,
  }
  let traces : Map[SelectPresBfsState, Array[SelectPresBfsMsg]] = Map([])
  traces[init] = []

  let apply_sel = fn(
    sel : @state.SelectState,
    pr : @state.PresenceState,
    now_ms : Int32,
    msg : SelectPresBfsMsg,
  ) -> Int32 {
    let next_now = match msg {
      Advance800 => now_ms + 800
      _ => now_ms
    }
    match msg {
      ToggleOpen => ignore(sel.toggle_open())
      OpenMenu => sel.open_menu()
      CloseMenu => sel.close_menu()
      MoveDown => ignore(sel.move_highlight(1))
      MoveUp => ignore(sel.move_highlight(-1))
      SelectHighlighted => ignore(sel.select_highlighted())
      SelectD => ignore(sel.select_value("d"))
      SelectA => ignore(sel.select_value("a"))
      TypeA => ignore(sel.handle_typeahead("a", next_now.to_double()))
      TypeB => ignore(sel.handle_typeahead("b", next_now.to_double()))
      TypeX => ignore(sel.handle_typeahead("x", next_now.to_double()))
      Advance800 => ()
      EnterFrame => ignore(pr.on_enter_frame())
      ExitComplete => ignore(pr.on_exit_complete())
    }
    match msg {
      EnterFrame | ExitComplete | Advance800 => ()
      _ => ignore(pr.sync(open=sel.open))
    }
    next_now
  }

  let replay_sel = fn(
    hist : Array[SelectPresBfsMsg],
  ) -> (@state.SelectState, @state.PresenceState, Int32) {
    let sel = @state.SelectState::new(opts, multiple=false)
    let pr = @state.PresenceState::new(initial_open=false)
    let mut now_ms = 1000
    for msg in hist {
      now_ms = apply_sel(sel, pr, now_ms, msg)
    }
    (sel, pr, now_ms)
  }

  let pack_sel = fn(
    sel : @state.SelectState,
    pr : @state.PresenceState,
    now_ms : Int32,
  ) -> SelectPresBfsState {
    {
      selected: sel.selected.copy(),
      open: sel.open,
      highlighted: sel.highlighted,
      typeahead: sel.typeahead,
      now_ms,
      phase: phase_to_int(pr.phase()),
    }
  }

  let res = @state.explore_bfs_pure(
    initial=init,
    messages=fn(s) {
      let out : Array[SelectPresBfsMsg] = [
        ToggleOpen,
        OpenMenu,
        CloseMenu,
        MoveDown,
        MoveUp,
        SelectHighlighted,
        SelectD,
        SelectA,
        EnterFrame,
        ExitComplete,
      ]
      if s.typeahead.length() < 2 {
        out.push(TypeA)
        out.push(TypeB)
        out.push(TypeX)
      }
      if s.now_ms < 1800 {
        out.push(Advance800)
      }
      out
    },
    step=fn(s, msg) {
      let hist = traces.get(s).unwrap_or([])
      let (sel, pr, now_ms) = replay_sel(hist)
      let next_now = apply_sel(sel, pr, now_ms, msg)
      let next_s = pack_sel(sel, pr, next_now)
      if !traces.contains(next_s) {
        let next_hist = hist.copy()
        next_hist.push(msg)
        traces[next_s] = next_hist
      }
      next_s
    },
    invariant=fn(s) {
      for v in s.selected {
        if v == "d" || v == "x" {
          return Some("disabled option selected in SelectState: " + v)
        }
      }
      if s.highlighted < 0 || s.highlighted >= opts.length() {
        return Some("SelectState highlighted out of bounds")
      }
      if opts[s.highlighted].disabled {
        return Some(
          "SelectState highlighted disabled option: " +
          opts[s.highlighted].value,
        )
      }
      if s.open && s.phase == 0 {
        return Some("SelectState.open=true but PresenceState unmounted")
      }
      None
    },
    max_depth=10,
    max_states=8192,
  )
  match res {
    Passed(explored_states~, closed~) => {
      println(
        "[audit/explore_bfs] Select+Presence: explored_states=" +
        explored_states.to_string() +
        " closed=" +
        closed.to_string(),
      )
      assert_true(closed)
      assert_eq(explored_states, 624)
    }
    Failed(reason~, shortest_trace~, ..) =>
      fail(
        "Select+Presence audit failed (" +
        reason +
        ") trace_len=" +
        shortest_trace.length().to_string(),
      )
  }
}

///|
test "regression tests for real MenuAimState and ComboboxState bugs caught by explore_bfs" {
  // 1. MenuAimState: switching panels or closing submenu clears stale aim_until_ms.
  let aim = @state.MenuAimState::new(grace_ms=300.0)
  let p1 : @state.AimRect = { x: 100.0, y: 100.0, w: 120.0, h: 160.0, }
  let p2 : @state.AimRect = { x: 100.0, y: 300.0, w: 120.0, h: 120.0, }
  assert_false(aim.should_hold(Some(p1), { x: 80.0, y: 140.0, }, 100.0))
  assert_true(aim.should_hold(Some(p1), { x: 96.0, y: 145.0, }, 100.0))
  assert_false(aim.should_hold(None, { x: 96.0, y: 145.0, }, 120.0))
  assert_eq(aim.aim_until_ms, 0.0)
  // Also direct switch from p1 to unrelated p2 clears stale grace immediately.
  ignore(aim.should_hold(Some(p1), { x: 80.0, y: 140.0, }, 200.0))
  assert_true(aim.should_hold(Some(p1), { x: 96.0, y: 145.0, }, 200.0))
  assert_false(aim.should_hold(Some(p2), { x: 80.0, y: 210.0, }, 220.0))

  // 2. ComboboxState: skips disabled options on init, query, composition_end, set_open, and move_highlight.
  let cb = @state.ComboboxState::new([
    @state.SelectOption::new("d", "DisabledFirst", disabled=true),
    @state.SelectOption::new("a", "Apple"),
  ])
  assert_eq(cb.highlighted, 1)
  cb.set_query("d")
  assert_eq(cb.highlighted, -1)
  assert_eq(cb.move_highlight(1), -1)
  assert_eq(cb.commit_highlighted(), None)
  cb.composition_end("")
  assert_eq(cb.highlighted, 1)
  assert_eq(cb.commit_highlighted(), Some("a"))
}
