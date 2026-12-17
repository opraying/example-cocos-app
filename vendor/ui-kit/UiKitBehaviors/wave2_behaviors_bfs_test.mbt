///|
/// Phase 3 Wave 2 Audit: Running `explore_bfs` against 5 more complex EXISTING
/// production state machines in `UiKitBehaviors`:
/// 1. `DatePickerModel` + `CalendarModel` (`date_picker.mbt` + `calendar.mbt`)
/// 2. `TableSelectionState` + `TableColumns` (`table_selection.mbt` + `table_columns.mbt`)
/// 3. `TreeFlat` + expanded/selection state (`tree.mbt`)
/// 4. `SplitNode` / `ResizableModel` / `DockAreaState` (`split.mbt` + `resizable.mbt` + `dock.mbt`)
/// 5. `ToastQueue` + `OtpState` (`toast.mbt` + `otp.mbt`)

///|
#derive(Eq, Hash)
priv struct DatePickerBfsState {
  open : Bool
  range : Bool
  disabled : Bool
  mode : Int32 // 0=Days, 1=Months, 2=Years
  page_year : Int32
  page_month : Int32
  year_page : Int32
  start_day : Int32 // -1 = None, else day in Jan/Feb 2026 (1..31 -> Jan, 32..59 -> Feb)
  end_day : Int32
  cursor_day : Int32
  hour : Int32
}

///|
priv enum DatePickerBfsMsg {
  TriggerEnter
  TriggerDelete
  CalRight
  CalLeft
  CalPageDown
  CalPageUp
  CalEnter
  ToggleMonths
  ToggleYears
  SelectFeb
  SelectYear2027
  PickJan15
  PickJan05Disabled
  ApplyPreset0
  ApplyTime1430
  ClearPicker
}

///|
fn encode_2026_day(d : @state.CalDate?) -> Int32 {
  match d {
    None => -1
    Some(dt) =>
      if dt.year == 2026 && dt.month == 1 {
        dt.day
      } else if dt.year == 2026 && dt.month == 2 {
        31 + dt.day
      } else {
        1000 + dt.year * 100 + dt.month
      }
  }
}

///|
fn dp_mode_to_int(m : @state.CalendarMode) -> Int32 {
  match m {
    Days => 0
    Months => 1
    Years => 2
  }
}

///|
test "explore_bfs audits existing DatePickerModel + CalendarModel (date_picker.mbt + calendar.mbt)" {
  let min_d = @state.CalDate::new(2026, 1, 10)
  let max_d = @state.CalDate::new(2026, 2, 20)
  let cfg : @state.CalendarModelConfig = {
    number_of_months: 1,
    first_day_of_week: 0,
    disabled_matcher: Some(
      @state.Interval(before=Some(min_d), after=Some(max_d)),
    ),
    year_range: Some((2020, 2040)),
    range: false,
  }
  let presets : Array[@state.DatePreset] = [
    {
      label: "Jan 15",
      value: @state.DateTime::Single(
        Some({
          date: @state.CalDate::new(2026, 1, 15),
          time: @state.TimeOfDay::midnight(),
        }),
      ),
    },
  ]

  let pack_dp = fn(dp : @state.DatePickerModel) -> DatePickerBfsState {
    let sh = dp.calendar.shown()
    {
      open: dp.open,
      range: dp.range,
      disabled: dp.disabled,
      mode: dp_mode_to_int(dp.calendar.mode()),
      page_year: dp.calendar.page().year,
      page_month: dp.calendar.page().month,
      year_page: dp.calendar.year_page(),
      start_day: encode_2026_day(sh.start()),
      end_day: encode_2026_day(sh.end()),
      cursor_day: encode_2026_day(dp.calendar.cursor),
      hour: dp.start_time.hour,
    }
  }
  let run_dp_audit = fn(
    range_mode : Bool,
    disabled_mode : Bool,
  ) -> (Int32, Bool, String?) {
    let make_dp = fn() -> @state.DatePickerModel {
      @state.DatePickerModel::new(
        today=Some(@state.CalDate::new(2026, 1, 15)),
        range=range_mode,
        disabled=disabled_mode,
        cleanable=true,
        time_precision=Some(Minute),
        presets~,
        calendar_config=cfg,
      )
    }

    let init_dp = make_dp()
    let init = pack_dp(init_dp)
    let traces : Map[DatePickerBfsState, Array[DatePickerBfsMsg]] = Map([])
    traces[init] = []

    let apply_dp = fn(
      dp : @state.DatePickerModel,
      msg : DatePickerBfsMsg,
    ) -> Unit {
      match msg {
        TriggerEnter => ignore(dp.handle_trigger_key("Enter"))
        TriggerDelete => ignore(dp.handle_trigger_key("Delete"))
        CalRight => ignore(dp.calendar.handle_key("ArrowRight"))
        CalLeft => ignore(dp.calendar.handle_key("ArrowLeft"))
        CalPageDown => ignore(dp.calendar.handle_key("PageDown"))
        CalPageUp => ignore(dp.calendar.handle_key("PageUp"))
        CalEnter => ignore(dp.calendar.handle_key("Enter"))
        ToggleMonths => ignore(dp.calendar.toggle_mode(Months))
        ToggleYears => ignore(dp.calendar.toggle_mode(Years))
        SelectFeb => dp.calendar.select_month(2)
        SelectYear2027 => dp.calendar.select_year(2027)
        PickJan15 => ignore(dp.pick_date(@state.CalDate::new(2026, 1, 15)))
        PickJan05Disabled =>
          ignore(dp.pick_date(@state.CalDate::new(2026, 1, 5)))
        ApplyPreset0 => ignore(dp.apply_preset(0))
        ApplyTime1430 => ignore(dp.apply_time(@state.TimeOfDay::new(14, 30)))
        ClearPicker => ignore(dp.clear())
      }
    }

    let replay_dp = fn(
      hist : Array[DatePickerBfsMsg],
    ) -> @state.DatePickerModel {
      let dp = make_dp()
      for m in hist {
        apply_dp(dp, m)
      }
      dp
    }

    let res = @state.explore_bfs_pure(
      initial=init,
      messages=fn(s) {
        let out : Array[DatePickerBfsMsg] = [
          TriggerEnter,
          TriggerDelete,
          CalEnter,
          ToggleMonths,
          ToggleYears,
          SelectFeb,
          PickJan15,
          PickJan05Disabled,
          ApplyPreset0,
          ApplyTime1430,
          ClearPicker,
        ]
        if s.open && s.mode == 0 && s.page_year == 2026 && s.page_month == 1 {
          if s.cursor_day == 15 {
            out.push(CalRight)
          }
          if s.cursor_day == 16 {
            out.push(CalLeft)
          }
        }
        if s.page_year == 2026 && s.page_month == 1 {
          out.push(CalPageDown)
        }
        if s.page_year == 2026 && s.page_month == 2 {
          out.push(CalPageUp)
        }
        if s.mode == 2 {
          out.push(SelectYear2027)
        }
        out
      },
      step=fn(s, msg) {
        let hist = traces.get(s).unwrap_or([])
        let dp = replay_dp(hist)
        apply_dp(dp, msg)
        let next_s = pack_dp(dp)
        if !traces.contains(next_s) {
          let next_hist = hist.copy()
          next_hist.push(msg)
          traces[next_s] = next_hist
        }
        next_s
      },
      invariant=fn(s) {
        if s.page_month < 1 || s.page_month > 12 {
          return Some("invalid calendar month: " + s.page_month.to_string())
        }
        if s.disabled && s.open {
          return Some("disabled DatePicker opened")
        }
        let dp = replay_dp(traces.get(s).unwrap_or([]))
        let sh = dp.calendar.shown()
        if dp.range {
          match sh {
            Single(_) =>
              return Some("range DatePicker produced Single CalendarDate")
            Range(Some(a), Some(b)) =>
              if a > b {
                return Some("range CalendarDate inverted: start > end")
              }
            _ => ()
          }
        }
        match sh.start() {
          Some(d) =>
            if dp.calendar.disabled(d) {
              return Some(
                "disabled start date stored in calendar.shown(): " +
                d.format_iso(),
              )
            }
          None => ()
        }
        match sh.end() {
          Some(d) =>
            if dp.calendar.disabled(d) {
              return Some(
                "disabled end date stored in calendar.shown(): " +
                d.format_iso(),
              )
            }
          None => ()
        }
        for y in dp.calendar.year_page_years() {
          if y < 2020 || y >= 2040 {
            return Some(
              "year_page_years out of configured year_range: " + y.to_string(),
            )
          }
        }
        match dp.calendar.cursor {
          Some(c) =>
            if !dp.calendar.shows(c) {
              return Some(
                "off-page stale cursor " +
                c.format_iso() +
                " while page=" +
                dp.calendar.page().format_iso(),
              )
            }
          None => ()
        }
        None
      },
      max_depth=40,
      max_states=32768,
    )
    match res {
      Passed(explored_states~, closed~) => (explored_states, closed, None)
      Failed(reason~, shortest_trace~, ..) => {
        let names = shortest_trace.map(fn(m) {
          match m {
            TriggerEnter => "TriggerEnter"
            TriggerDelete => "TriggerDelete"
            CalRight => "CalRight"
            CalLeft => "CalLeft"
            CalPageDown => "CalPageDown"
            CalPageUp => "CalPageUp"
            CalEnter => "CalEnter"
            ToggleMonths => "ToggleMonths"
            ToggleYears => "ToggleYears"
            SelectFeb => "SelectFeb"
            SelectYear2027 => "SelectYear2027"
            PickJan15 => "PickJan15"
            PickJan05Disabled => "PickJan05Disabled"
            ApplyPreset0 => "ApplyPreset0"
            ApplyTime1430 => "ApplyTime1430"
            ClearPicker => "ClearPicker"
          }
        })
        (
          0,
          false,
          Some(
            "DatePicker+Calendar audit failed (" +
            reason +
            ") trace=" +
            names.join(" -> "),
          ),
        )
      }
    }
  }
  let (s_cnt, s_closed, s_err) = run_dp_audit(false, false)
  let (r_cnt, r_closed, r_err) = run_dp_audit(true, false)
  let (d_cnt, d_closed, d_err) = run_dp_audit(false, true)
  match (s_err, r_err, d_err) {
    (Some(e), _, _) | (_, Some(e), _) | (_, _, Some(e)) => fail(e)
    _ => ()
  }
  println(
    "[wave2/explore_bfs] DatePicker+Calendar: single=" +
    s_cnt.to_string() +
    " (closed=" +
    s_closed.to_string() +
    ") range=" +
    r_cnt.to_string() +
    " (closed=" +
    r_closed.to_string() +
    ") disabled=" +
    d_cnt.to_string() +
    " (closed=" +
    d_closed.to_string() +
    ") total=" +
    (s_cnt + r_cnt + d_cnt).to_string(),
  )
  assert_true(s_closed && r_closed && d_closed)
  assert_eq(s_cnt, 594)
  assert_eq(r_cnt, 1986)
  assert_eq(d_cnt, 156)
}

///|
#derive(Eq, Hash)
priv struct TableBfsState {
  mode : Int32 // 0=Row, 1=Rows, 2=RectRange
  rows : Int32
  cols : Int32
  selected_rows : Array[Int32]
  anchor_row : Int32
  anchor_col : Int32
  order : Array[Int32]
  sort_key : String?
  sort_dir : Int32 // 0=None, 1=Asc, 2=Desc
  total_w : Double
}

///|
#derive(Eq)
priv enum TableBfsMsg {
  SelectRow0
  SelectRow2
  SelectRow2Add
  SelectRow2Range
  SelectCell12
  MoveDown
  MoveUp
  MoveRight
  ClearSel
  ShrinkRows1
  ShrinkRows0
  GrowRows3
  CycleMode
  SortName
  SortRole
  ReorderCenter
  DragCol1Wide
  SetRoom600
}

///|
fn table_audit_specs() -> Array[@state.ColumnSpec] {
  [
    @state.ColumnSpec::new(
      "id",
      "ID",
      width=60.0,
      pin=@state.Left,
      resizable=false,
    ),
    @state.ColumnSpec::new(
      "name",
      "Name",
      width=160.0,
      pin=@state.Center,
      grow=1.0,
    ),
    @state.ColumnSpec::new("role", "Role", width=120.0, pin=@state.Center),
    @state.ColumnSpec::new("act", "Actions", width=80.0, pin=@state.Right),
  ]
}

///|
fn sel_mode_of(i : Int32) -> @state.SelectionMode {
  match i {
    1 => Rows
    2 => RectRange
    _ => Row
  }
}

///|
test "explore_bfs audits existing TableSelectionState + TableColumns (table_selection.mbt + table_columns.mbt)" {
  let make_pair = fn(
    mode : Int32,
  ) -> (@state.TableSelectionState, @state.TableColumns) {
    (
      @state.TableSelectionState::new(
        mode=sel_mode_of(mode),
        rows=3,
        cols=4,
        page_size=2,
      ),
      @state.TableColumns::new(table_audit_specs()),
    )
  }
  let pack_table = fn(
    mode : Int32,
    ts : @state.TableSelectionState,
    tc : @state.TableColumns,
  ) -> TableBfsState {
    let (ar, ac) = match ts.anchor {
      Some(a) => (a.row, a.col)
      None => (-1, -1)
    }
    let sd = match tc.sort_dir {
      None => 0
      Some(Asc) => 1
      Some(Desc) => 2
    }
    {
      mode,
      rows: ts.rows,
      cols: ts.cols,
      selected_rows: ts.selected_rows(),
      anchor_row: ar,
      anchor_col: ac,
      order: tc.display_order(),
      sort_key: tc.sort_key,
      sort_dir: sd,
      total_w: tc.total_width(),
    }
  }

  let (init_ts, init_tc) = make_pair(0)
  let init = pack_table(0, init_ts, init_tc)
  let traces : Map[TableBfsState, Array[TableBfsMsg]] = Map([])
  traces[init] = []

  let apply_table = fn(
    ts : @state.TableSelectionState,
    tc : @state.TableColumns,
    msg : TableBfsMsg,
  ) -> Unit {
    match msg {
      SelectRow0 => ignore(ts.select_row(0))
      SelectRow2 => ignore(ts.select_row(2))
      SelectRow2Add => ignore(ts.select_row(2, additive=true))
      SelectRow2Range => ignore(ts.select_row(2, range=true))
      SelectCell12 => ignore(ts.select_cell(1, 2))
      MoveDown => ignore(ts.move_selection(Down))
      MoveUp => ignore(ts.move_selection(Up))
      MoveRight => ignore(ts.move_selection(Right))
      ClearSel => ts.clear()
      ShrinkRows1 => ts.set_dimensions(1, 4)
      ShrinkRows0 => ts.set_dimensions(0, 4)
      GrowRows3 => ts.set_dimensions(3, 4)
      CycleMode => ()
      SortName => ignore(tc.toggle_sort("name"))
      SortRole => ignore(tc.toggle_sort("role"))
      ReorderCenter => ignore(tc.reorder_in_zone(1, 2))
      DragCol1Wide => ignore(tc.drag_width(1, 240.0))
      SetRoom600 => tc.set_room(600.0)
    }
  }

  let replay_table = fn(
    hist : Array[TableBfsMsg],
  ) -> (Int32, @state.TableSelectionState, @state.TableColumns) {
    let mut mode = 0
    for m in hist {
      if m == CycleMode {
        mode = (mode + 1) % 3
      }
    }
    let (ts, tc) = make_pair(mode)
    for m in hist {
      if m != CycleMode {
        apply_table(ts, tc, m)
      }
    }
    (mode, ts, tc)
  }

  let msgs = [
    SelectRow0,
    SelectRow2,
    SelectRow2Add,
    SelectRow2Range,
    SelectCell12,
    MoveDown,
    MoveUp,
    MoveRight,
    ClearSel,
    ShrinkRows1,
    ShrinkRows0,
    GrowRows3,
    CycleMode,
    SortName,
    SortRole,
    ReorderCenter,
    DragCol1Wide,
    SetRoom600,
  ]

  let res = @state.explore_bfs_pure(
    initial=init,
    messages=fn(_s) { msgs },
    step=fn(s, msg) {
      let hist = traces.get(s).unwrap_or([])
      let next_hist = hist.copy()
      next_hist.push(msg)
      let (mode, ts, tc) = replay_table(next_hist)
      let next_s = pack_table(mode, ts, tc)
      if !traces.contains(next_s) {
        traces[next_s] = next_hist
      }
      next_s
    },
    invariant=fn(s) {
      for r in s.selected_rows {
        if r < 0 || r >= s.rows {
          return Some(
            "selected row " +
            r.to_string() +
            " out of bounds [0, " +
            s.rows.to_string() +
            ")",
          )
        }
      }
      if s.rows == 0 && s.selected_rows.length() > 0 {
        return Some("non-empty selection when rows == 0")
      }
      let (_, ts, tc) = replay_table(traces.get(s).unwrap_or([]))
      match ts.anchor {
        Some(a) =>
          if s.rows > 0 &&
            (a.row < 0 || a.row >= s.rows || a.col < 0 || a.col >= s.cols) {
            return Some("anchor out of bounds")
          }
        None => ()
      }
      if tc.fixed_left_len() != 1 || tc.fixed_right_len() != 1 {
        return Some("pin zone count corrupted")
      }
      if tc.def_at(0) != 0 || tc.def_at(3) != 3 {
        return Some("pinned left/right column escaped zone")
      }
      let specs = table_audit_specs()
      for def in 0..<specs.length() {
        let w = tc.width_of(def)
        if w < specs[def].min_width || w > specs[def].max_width {
          return Some("column width out of [min, max]")
        }
      }
      None
    },
    max_depth=10,
    max_states=16384,
  )
  match res {
    Passed(explored_states~, closed~) => {
      println(
        "[wave2/explore_bfs] TableSelection+Columns: explored_states=" +
        explored_states.to_string() +
        " closed=" +
        closed.to_string(),
      )
      assert_true(closed)
      assert_eq(explored_states, 1320)
    }
    Failed(reason~, shortest_trace~, ..) => {
      let names = shortest_trace.map(fn(m) {
        match m {
          SelectRow0 => "SelectRow0"
          SelectRow2 => "SelectRow2"
          SelectRow2Add => "SelectRow2Add"
          SelectRow2Range => "SelectRow2Range"
          SelectCell12 => "SelectCell12"
          MoveDown => "MoveDown"
          MoveUp => "MoveUp"
          MoveRight => "MoveRight"
          ClearSel => "ClearSel"
          ShrinkRows1 => "ShrinkRows1"
          ShrinkRows0 => "ShrinkRows0"
          GrowRows3 => "GrowRows3"
          CycleMode => "CycleMode"
          SortName => "SortName"
          SortRole => "SortRole"
          ReorderCenter => "ReorderCenter"
          DragCol1Wide => "DragCol1Wide"
          SetRoom600 => "SetRoom600"
        }
      })
      fail(
        "TableSelection+Columns audit failed (" +
        reason +
        ") trace=" +
        names.join(" -> "),
      )
    }
  }
}

///|
#derive(Eq, Hash)
priv struct TreeBfsState {
  exp_root : Bool
  exp_sub : Bool
  filtered : Bool
  selected_idx : Int32
  selected_id : String?
}

///|
priv enum TreeBfsMsg {
  TreeUp
  TreeDown
  TreeLeft
  TreeRight
  TreeHome
  TreeEnd
  ToggleFilter
  CollapseAll
  ExpandRoot
}

///|
test "explore_bfs audits existing TreeFlat (tree.mbt)" {
  let tree = [
    @state.TreeItem::new("root", "Root", "dir", children=[
      @state.TreeItem::new("sub", "Sub", "dir", children=[
        @state.TreeItem::new("leaf", "Leaf", "file"),
      ]),
      @state.TreeItem::new("dis", "Disabled", "file", disabled=true),
    ]),
  ]
  let flatten_of = fn(
    exp_root : Bool,
    exp_sub : Bool,
    filtered : Bool,
  ) -> @state.TreeFlat[String] {
    let exp : Map[String, Bool] = Map([])
    if exp_root {
      exp.set("root", true)
    }
    if exp_sub {
      exp.set("sub", true)
    }
    @state.TreeFlat::flatten(
      tree,
      exp,
      filter_pred=if filtered { Some(fn(it) { it.id == "leaf" }) } else { None },
    )
  }
  let init : TreeBfsState = {
    exp_root: true,
    exp_sub: false,
    filtered: false,
    selected_idx: 0,
    selected_id: Some("root"),
  }
  let msgs = [
    TreeUp,
    TreeDown,
    TreeLeft,
    TreeRight,
    TreeHome,
    TreeEnd,
    ToggleFilter,
    CollapseAll,
    ExpandRoot,
  ]
  let res = @state.explore_bfs_pure(
    initial=init,
    messages=fn(_s) { msgs },
    step=fn(s, msg) {
      let mut er = s.exp_root
      let mut es = s.exp_sub
      let mut flt = s.filtered
      let flat = flatten_of(er, es, flt)
      let mut next_idx = s.selected_idx
      match msg {
        TreeUp => next_idx = flat.key_move(next_idx, ArrowUp).select_index
        TreeDown => next_idx = flat.key_move(next_idx, ArrowDown).select_index
        TreeHome => next_idx = flat.key_move(next_idx, Home).select_index
        TreeEnd => next_idx = flat.key_move(next_idx, End).select_index
        TreeLeft => {
          let mv = flat.key_move(next_idx, ArrowLeft)
          next_idx = mv.select_index
          match mv.toggle_id {
            Some("root") => er = false
            Some("sub") => es = false
            _ => ()
          }
        }
        TreeRight => {
          let mv = flat.key_move(next_idx, ArrowRight)
          next_idx = mv.select_index
          match mv.toggle_id {
            Some("root") => er = true
            Some("sub") => es = true
            _ => ()
          }
        }
        ToggleFilter => flt = !flt
        CollapseAll => {
          er = false
          es = false
        }
        ExpandRoot => er = true
      }
      let next_flat = flatten_of(er, es, flt)
      let clamped_idx = if next_flat.len() == 0 {
        -1
      } else {
        next_idx.max(0).min(next_flat.len() - 1)
      }
      let sel_id = if clamped_idx >= 0 {
        Some(next_flat.rows[clamped_idx].id)
      } else {
        None
      }
      {
        exp_root: er,
        exp_sub: es,
        filtered: flt,
        selected_idx: clamped_idx,
        selected_id: sel_id,
      }
    },
    invariant=fn(s) {
      let flat = flatten_of(s.exp_root, s.exp_sub, s.filtered)
      if flat.len() == 0 {
        return Some("non-empty tree flattened to 0 rows")
      }
      if s.selected_idx < 0 || s.selected_idx >= flat.len() {
        return Some("selected_idx out of bounds")
      }
      for i in 0..<flat.len() {
        let r = flat.rows[i]
        if r.parent_idx >= 0 {
          if r.parent_idx >= i {
            return Some("tree parent_idx >= child index")
          }
          if flat.rows[r.parent_idx].depth + 1 != r.depth {
            return Some("tree depth mismatch with parent")
          }
          if !flat.rows[r.parent_idx].expanded {
            return Some("hidden descendant visible under collapsed parent")
          }
        }
      }
      if s.filtered {
        // Filtered to "leaf" -> must keep root->sub->leaf and hide "dis"
        if flat.row_of("dis") is Some(_) {
          return Some("unmatched sibling visible in filtered tree")
        }
        if flat.row_of("root") is None ||
          flat.row_of("sub") is None ||
          flat.row_of("leaf") is None {
          return Some("filtered ancestor chain broken")
        }
      }
      None
    },
    max_depth=10,
    max_states=4096,
  )
  match res {
    Passed(explored_states~, closed~) => {
      println(
        "[wave2/explore_bfs] TreeFlat: explored_states=" +
        explored_states.to_string() +
        " closed=" +
        closed.to_string(),
      )
      assert_true(closed)
      assert_eq(explored_states, 21)
    }
    Failed(reason~, shortest_trace~, ..) =>
      fail(
        "TreeFlat audit failed (" +
        reason +
        ") trace_len=" +
        shortest_trace.length().to_string(),
      )
  }
}

///|
#derive(Eq, Hash)
priv struct LayoutDockBfsState {
  pane_w : Double
  res_sizes : String
  res_disabled : Bool
  left_open : Bool
  left_size : Double
  right_open : Bool
  right_size : Double
}

///|
priv enum LayoutDockBfsMsg {
  DragSplitRight
  DragSplitLeft
  DragSplitHuge
  DragResPlus
  DragResMinus
  ToggleResDis
  ToggleLeftDock
  ToggleRightDock
  ResizeLeftTiny
  ResizeLeft320
  ResizeRight300
}

///|
test "explore_bfs audits existing SplitNode + ResizableModel + DockAreaState (split.mbt + resizable.mbt + dock.mbt)" {
  let init : LayoutDockBfsState = {
    pane_w: 200.0,
    res_sizes: "1,1",
    res_disabled: false,
    left_open: true,
    left_size: 260.0,
    right_open: false,
    right_size: 260.0,
  }
  let msgs = [
    DragSplitRight,
    DragSplitLeft,
    DragSplitHuge,
    DragResPlus,
    DragResMinus,
    ToggleResDis,
    ToggleLeftDock,
    ToggleRightDock,
    ResizeLeftTiny,
    ResizeLeft320,
    ResizeRight300,
  ]
  let make_dock = fn(s : LayoutDockBfsState) -> @state.DockAreaState {
    @state.DockAreaState::new(
      @state.DockPanelState::tabs(["ed", "pre"], active_index=0),
      left_dock=Some({
        panel: @state.DockPanelState::leaf("nav"),
        placement: Left,
        size: s.left_size,
        open: s.left_open,
      }),
      right_dock=Some({
        panel: @state.DockPanelState::leaf("insp"),
        placement: Right,
        size: s.right_size,
        open: s.right_open,
      }),
    )
  }
  let res = @state.explore_bfs_pure(
    initial=init,
    messages=fn(_s) { msgs },
    step=fn(s, msg) {
      let rm = @state.ResizableModel::new(
        default_sizes=s.res_sizes,
        min=0.25,
        disabled=s.res_disabled,
      )
      let dock = make_dock(s)
      match msg {
        DragSplitRight =>
          {
            ..s,
            pane_w: @state.clamp_split_px(s.pane_w + 100.0, 100.0, 400.0, 600.0),
          }
        DragSplitLeft =>
          {
            ..s,
            pane_w: @state.clamp_split_px(s.pane_w - 100.0, 100.0, 400.0, 600.0),
          }
        DragSplitHuge =>
          { ..s, pane_w: @state.clamp_split_px(999.0, 100.0, 400.0, 600.0), }
        DragResPlus => {
          ignore(rm.drag(50.0, 200.0))
          { ..s, res_sizes: rm.sizes, }
        }
        DragResMinus => {
          ignore(rm.drag(-50.0, 200.0))
          { ..s, res_sizes: rm.sizes, }
        }
        ToggleResDis => { ..s, res_disabled: !s.res_disabled, }
        ToggleLeftDock => {
          let d2 = dock.toggle_dock(Left)
          { ..s, left_open: d2.left_dock.unwrap().open, }
        }
        ToggleRightDock => {
          let d2 = dock.toggle_dock(Right)
          { ..s, right_open: d2.right_dock.unwrap().open, }
        }
        ResizeLeftTiny => {
          let d2 = dock.resize_dock(Left, 20.0)
          { ..s, left_size: d2.left_dock.unwrap().size, }
        }
        ResizeLeft320 => {
          let d2 = dock.resize_dock(Left, 320.0)
          { ..s, left_size: d2.left_dock.unwrap().size, }
        }
        ResizeRight300 => {
          let d2 = dock.resize_dock(Right, 300.0)
          { ..s, right_size: d2.right_dock.unwrap().size, }
        }
      }
    },
    invariant=fn(s) {
      if s.pane_w < 100.0 || s.pane_w > 400.0 {
        return Some("clamp_split_px out of bounds")
      }
      let root = @state.SplitNode::group(
        Horizontal,
        [@state.Px(s.pane_w), @state.Flex(1.0)],
        [
          @state.SplitNode::leaf(
            "nav",
            min_size=100.0,
            max_size=400.0,
            collapsible=true,
          ),
          @state.SplitNode::leaf("main", min_size=120.0, max_size=1000.0),
        ],
      )
      let sol = @state.solve_split_tree(root, x=0.0, y=0.0, w=600.0, h=400.0)
      if sol.panes.length() != 2 || sol.dividers.length() != 1 {
        return Some("unexpected split solution shape")
      }
      let total_panes_w = sol.panes[0].w + sol.panes[1].w + sol.dividers[0].w
      if (total_panes_w - 600.0).abs() > 1.0e-6 {
        return Some("split tree panes+divider do not sum to parent width")
      }
      let parsed = @state.resizable_parse_sizes(s.res_sizes)
      if parsed.length() != 2 {
        return Some("resizable sizes length changed")
      }
      if parsed[0] < 0.25 - 1.0e-9 || parsed[1] < 0.25 - 1.0e-9 {
        return Some("resizable weight dropped below min=0.25")
      }
      if s.left_size < @state.DOCK_MIN_SIZE ||
        s.right_size < @state.DOCK_MIN_SIZE {
        return Some("dock size below DOCK_MIN_SIZE")
      }
      let dock = make_dock(s)
      match @state.DockAreaState::from_json_string(dock.to_json_string()) {
        Ok(rt) => if rt != dock { return Some("dock JSON roundtrip mismatch") }
        Err(e) => return Some("dock JSON roundtrip error: " + e)
      }
      None
    },
    max_depth=24,
    max_states=16384,
  )
  match res {
    Passed(explored_states~, closed~) => {
      println(
        "[wave2/explore_bfs] Split+Resizable+Dock: explored_states=" +
        explored_states.to_string() +
        " closed=" +
        closed.to_string(),
      )
      assert_true(closed)
      assert_eq(explored_states, 1344)
    }
    Failed(reason~, shortest_trace~, ..) =>
      fail(
        "Split+Resizable+Dock audit failed (" +
        reason +
        ") trace_len=" +
        shortest_trace.length().to_string(),
      )
  }
}

///|
#derive(Eq, Hash)
priv struct ToastOtpBfsState {
  toast_ids : Array[String]
  paused_a : Bool
  expanded : Bool
  dismissed_count : Int32
  otp_digits : Array[String]
  otp_focus : Int32
}

///|
#derive(Eq)
priv enum ToastOtpBfsMsg {
  PushA
  PushB
  PushC
  DismissA
  TogglePauseA
  ToggleExpanded
  Tick500
  Tick1000
  OtpInput5
  OtpInputBad
  OtpPaste1234
  OtpBackspace
  OtpClear
}

///|
test "explore_bfs audits existing ToastQueue + OtpState (toast.mbt + otp.mbt)" {
  let init : ToastOtpBfsState = {
    toast_ids: [],
    paused_a: false,
    expanded: false,
    dismissed_count: 0,
    otp_digits: ["", "", "", ""],
    otp_focus: 0,
  }
  let traces : Map[ToastOtpBfsState, Array[ToastOtpBfsMsg]] = Map([])
  traces[init] = []

  let apply_to = fn(
    tq : @state.ToastQueue,
    otp : @state.OtpState,
    now_ms : Double,
    paused_a : Bool,
    msg : ToastOtpBfsMsg,
  ) -> (Double, Bool, Int32) {
    let mut t = now_ms
    let mut pa = paused_a
    let mut dismissed_tick = 0
    match msg {
      PushA => tq.push("a", timeout_ms=1000.0)
      PushB => tq.push("b", timeout_ms=1000.0)
      PushC => tq.push("c", timeout_ms=1000.0)
      DismissA => ignore(tq.dismiss("a"))
      TogglePauseA => {
        pa = !pa
        tq.set_paused("a", pa)
      }
      ToggleExpanded => tq.set_expanded(!tq.expanded)
      Tick500 => {
        t = t + 500.0
        dismissed_tick = tq.tick(t).length()
      }
      Tick1000 => {
        t = t + 1000.0
        dismissed_tick = tq.tick(t).length()
      }
      OtpInput5 => ignore(otp.input_at(otp.focused_idx, "5"))
      OtpInputBad => ignore(otp.input_at(otp.focused_idx, "z"))
      OtpPaste1234 => ignore(otp.paste_at(0, "1234"))
      OtpBackspace => ignore(otp.backspace_at(otp.focused_idx))
      OtpClear => otp.clear()
    }
    (t, pa, dismissed_tick)
  }

  let replay_to = fn(
    hist : Array[ToastOtpBfsMsg],
  ) -> (@state.ToastQueue, @state.OtpState, Double, Bool, Int32) {
    let book = @state.TimerBook::new()
    let tq = @state.ToastQueue::new(book~, collapsed_visible=2)
    let otp = @state.OtpState::new(length=4)
    let mut now_ms = 0.0
    let mut pa = false
    let mut last_dismissed = 0
    for m in hist {
      let (t2, pa2, d) = apply_to(tq, otp, now_ms, pa, m)
      now_ms = t2
      pa = pa2
      last_dismissed = d
    }
    (tq, otp, now_ms, pa, last_dismissed)
  }

  let pack_to = fn(
    tq : @state.ToastQueue,
    otp : @state.OtpState,
    pa : Bool,
    d : Int32,
  ) -> ToastOtpBfsState {
    {
      toast_ids: tq.items.map(fn(it) { it.id }),
      paused_a: pa,
      expanded: tq.expanded,
      dismissed_count: d,
      otp_digits: otp.digits.copy(),
      otp_focus: otp.focused_idx,
    }
  }

  let res = @state.explore_bfs_pure(
    initial=init,
    messages=fn(s) {
      let out : Array[ToastOtpBfsMsg] = [
        DismissA,
        TogglePauseA,
        ToggleExpanded,
        Tick500,
        Tick1000,
        OtpInput5,
        OtpInputBad,
        OtpPaste1234,
        OtpBackspace,
        OtpClear,
      ]
      if !s.toast_ids.contains("a") {
        out.push(PushA)
      }
      if !s.toast_ids.contains("b") {
        out.push(PushB)
      }
      if !s.toast_ids.contains("c") {
        out.push(PushC)
      }
      out
    },
    step=fn(s, msg) {
      let hist = traces.get(s).unwrap_or([])
      let next_hist = hist.copy()
      next_hist.push(msg)
      let (tq, otp, _, pa, d) = replay_to(next_hist)
      let next_s = pack_to(tq, otp, pa, d)
      if !traces.contains(next_s) {
        traces[next_s] = next_hist
      }
      next_s
    },
    invariant=fn(s) {
      let (tq, otp, _, _, _) = replay_to(traces.get(s).unwrap_or([]))
      let vis = tq.visible_ids()
      if !tq.expanded && vis.length() > 2 {
        return Some("collapsed ToastQueue exceeded collapsed_visible=2")
      }
      if otp.focused_idx < 0 || otp.focused_idx >= otp.length {
        return Some("OtpState focused_idx out of bounds")
      }
      for d in otp.digits {
        if d.length() > 1 {
          return Some("OtpState slot holds >1 char: " + d)
        }
      }
      let full = otp.value().length() == 4
      if otp.is_complete() != full {
        return Some("OtpState is_complete disagrees with value().length()")
      }
      None
    },
    transition=fn(before, msg, after) {
      if before.expanded && (msg == Tick500 || msg == Tick1000) {
        if after.dismissed_count > 0 {
          return Some("toast expired while queue was expanded (paused)")
        }
      }
      None
    },
    max_depth=12,
    max_states=8192,
  )
  match res {
    Passed(explored_states~, closed~) => {
      println(
        "[wave2/explore_bfs] ToastQueue+OtpState: explored_states=" +
        explored_states.to_string() +
        " closed=" +
        closed.to_string(),
      )
      assert_true(closed)
      assert_eq(explored_states, 1050)
    }
    Failed(reason~, shortest_trace~, ..) => {
      let names = shortest_trace.map(fn(m) {
        match m {
          PushA => "PushA"
          PushB => "PushB"
          PushC => "PushC"
          DismissA => "DismissA"
          TogglePauseA => "TogglePauseA"
          ToggleExpanded => "ToggleExpanded"
          Tick500 => "Tick500"
          Tick1000 => "Tick1000"
          OtpInput5 => "OtpInput5"
          OtpInputBad => "OtpInputBad"
          OtpPaste1234 => "OtpPaste1234"
          OtpBackspace => "OtpBackspace"
          OtpClear => "OtpClear"
        }
      })
      fail(
        "ToastQueue+OtpState audit failed (" +
        reason +
        ") trace=" +
        names.join(" -> "),
      )
    }
  }
}

///|
test "regression tests for real TableSelectionState and CalendarModel bugs caught by Wave 2 explore_bfs" {
  // 1. TableSelectionState::set_dimensions prunes/clamps stale selection & anchor.
  let ts = @state.TableSelectionState::new(mode=Rows, rows=4, cols=3)
  ignore(ts.select_row(0))
  ignore(ts.select_row(3, additive=true))
  assert_eq(ts.selected_rows(), [0, 3])
  ts.set_dimensions(2, 3)
  assert_eq(ts.selected_rows(), [0])
  ts.set_dimensions(0, 3)
  assert_eq(ts.selected_rows(), [])
  assert_eq(ts.selection, @state.Empty)

  let cs = @state.TableSelectionState::new(mode=RectRange, rows=4, cols=4)
  ignore(cs.select_cell(1, 1))
  ignore(cs.select_cell(3, 3, additive=true))
  cs.set_dimensions(2, 2)
  assert_eq(
    cs.selection,
    @state.Range({ row: 1, col: 1, }, { row: 1, col: 1, }),
  )

  // 2. CalendarModel clears off-page cursor across select_month/select_year/next_page/show.
  let cal = @state.CalendarModel::new(
    today=Some(@state.CalDate::new(2026, 1, 15)),
  )
  ignore(cal.focus_days())
  assert_eq(cal.cursor, Some(@state.CalDate::new(2026, 1, 15)))
  cal.select_month(2)
  assert_eq(cal.cursor, None)
  assert_eq(cal.stop(), @state.CalDate::new(2026, 2, 1))
  ignore(cal.focus_days())
  cal.select_year(2027)
  assert_eq(cal.cursor, None)
  assert_eq(cal.stop(), @state.CalDate::new(2027, 2, 1))
}
