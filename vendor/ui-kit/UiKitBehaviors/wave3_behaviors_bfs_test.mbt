///|
/// Phase 5 Wave 3 Audit: Running `explore_bfs` against 6 remaining complex
/// EXISTING production state machines in `UiKitBehaviors`:
/// 1. `SegmentEditor` (`time_field.mbt`)
/// 2. `NumberInputModel` + `StepperModel` (`number_input.mbt` + `stepper.mbt`)
/// 3. `PaginationModel` + `CarouselModel` (`pagination.mbt` + `carousel.mbt`)
/// 4. `VirtualListModel` + `ScrollbarModel` (`virtual_list.mbt` + `scrollbar.mbt`)
/// 5. `CommandPaletteState` + `TypeaheadState` (`command.mbt` + `typeahead.mbt`)
/// 6. `TooltipState`/`TooltipGroup` + `SidebarShellState` (`tooltip.mbt` + `sidebar.mbt`)

///|
#derive(Eq, Hash)
priv struct TimeFieldBfsState {
  hour : Int32
  minute : Int32
  second : Int32
  precision : Int32 // 0=Minute, 1=Second
  cycle : Int32 // 0=H23, 1=H12
  segment : Int32 // 0=Hour, 1=Minute, 2=Second, 3=Period
  pending : Int32?
}

///|
priv enum TimeFieldBfsMsg {
  TfStepUp
  TfStepDown
  SegRight
  SegLeft
  Digit0
  Digit1
  Digit5
  Digit9
  InputAm
  InputPm
  ClearSeg
  TogglePrecision
  ToggleCycle
}

///|
fn seg_to_int(s : @state.TimeSegment) -> Int32 {
  match s {
    Hour => 0
    Minute => 1
    Second => 2
    Period => 3
  }
}

///|
fn tf_msg_name(m : TimeFieldBfsMsg) -> String {
  match m {
    TfStepUp => "TfStepUp"
    TfStepDown => "TfStepDown"
    SegRight => "SegRight"
    SegLeft => "SegLeft"
    Digit0 => "Digit0"
    Digit1 => "Digit1"
    Digit5 => "Digit5"
    Digit9 => "Digit9"
    InputAm => "InputAm"
    InputPm => "InputPm"
    ClearSeg => "ClearSeg"
    TogglePrecision => "TogglePrecision"
    ToggleCycle => "ToggleCycle"
  }
}

///|
test "explore_bfs audits existing SegmentEditor (time_field.mbt)" {
  let apply_tf = fn(ed : @state.SegmentEditor, msg : TimeFieldBfsMsg) {
    match msg {
      TfStepUp => ignore(ed.handle_key("ArrowUp"))
      TfStepDown => ignore(ed.handle_key("ArrowDown"))
      SegRight => ignore(ed.handle_key("ArrowRight"))
      SegLeft => ignore(ed.handle_key("ArrowLeft"))
      Digit0 => ignore(ed.handle_key("0"))
      Digit1 => ignore(ed.handle_key("1"))
      Digit5 => ignore(ed.handle_key("5"))
      Digit9 => ignore(ed.handle_key("9"))
      InputAm => ignore(ed.handle_key("a"))
      InputPm => ignore(ed.handle_key("p"))
      ClearSeg => ignore(ed.handle_key("Backspace"))
      TogglePrecision =>
        ed.set_format(
          match ed.precision() {
            Minute => Second
            Second => Minute
          },
          ed.hour_cycle(),
        )
      ToggleCycle =>
        ed.set_format(
          ed.precision(),
          match ed.hour_cycle() {
            H23 => H12
            H12 => H23
          },
        )
    }
  }
  let pack_ed = fn(ed : @state.SegmentEditor) -> TimeFieldBfsState {
    let t = ed.time()
    {
      hour: t.hour,
      minute: t.minute,
      second: t.second,
      precision: match ed.precision() {
        Second => 1
        Minute => 0
      },
      cycle: match ed.hour_cycle() {
        H12 => 1
        H23 => 0
      },
      segment: seg_to_int(ed.segment()),
      pending: ed.pending,
    }
  }
  let run_tf_audit = fn(
    label : String,
    expected_states : Int32,
    start_prec : @state.TimePrecision,
    start_seg : @state.TimeSegment,
    msg_filter : (TimeFieldBfsState) -> Array[TimeFieldBfsMsg],
  ) -> Unit raise Error {
    let init : TimeFieldBfsState = {
      hour: 9,
      minute: 30,
      second: 0,
      precision: match start_prec {
        Second => 1
        Minute => 0
      },
      cycle: 0,
      segment: seg_to_int(start_seg),
      pending: None,
    }
    let traces : Map[TimeFieldBfsState, Array[TimeFieldBfsMsg]] = Map([])
    traces[init] = []
    let replay_ed = fn(hist : Array[TimeFieldBfsMsg]) -> @state.SegmentEditor {
      let ed = @state.SegmentEditor::new(
        @state.TimeOfDay::new(9, 30, second=0),
        start_prec,
        H23,
      )
      ignore(ed.select_segment(start_seg))
      for m in hist {
        apply_tf(ed, m)
      }
      ed
    }
    let res = @state.explore_bfs_pure(
      initial=init,
      messages=msg_filter,
      step=fn(s, msg) {
        let hist = traces.get(s).unwrap_or([])
        let next_hist = hist.copy()
        next_hist.push(msg)
        let ed = replay_ed(next_hist)
        let next_s = pack_ed(ed)
        if !traces.contains(next_s) {
          traces[next_s] = next_hist
        }
        next_s
      },
      invariant=fn(s) {
        if s.hour < 0 || s.hour > 23 {
          return Some("hour out of [0, 23]: " + s.hour.to_string())
        }
        if s.minute < 0 || s.minute > 59 {
          return Some("minute out of [0, 59]: " + s.minute.to_string())
        }
        if s.second < 0 || s.second > 59 {
          return Some("second out of [0, 59]: " + s.second.to_string())
        }
        if s.precision == 0 && s.second != 0 {
          return Some("Minute precision left non-zero second")
        }
        let ed = replay_ed(traces.get(s).unwrap_or([]))
        let segs = ed.segments()
        if !segs.contains(ed.segment()) {
          return Some("active segment missing from segments()")
        }
        if s.cycle == 1 {
          let h12 = ed.value(Hour)
          if h12 < 1 || h12 > 12 {
            return Some("H12 value(Hour) out of [1, 12]: " + h12.to_string())
          }
        }
        None
      },
      max_depth=32,
      max_states=16384,
    )
    match res {
      Passed(explored_states~, closed~) => {
        println(
          "[wave3/explore_bfs] SegmentEditor(" +
          label +
          "): explored_states=" +
          explored_states.to_string() +
          " closed=" +
          closed.to_string(),
        )
        assert_true(closed)
        assert_eq(explored_states, expected_states)
      }
      Failed(reason~, shortest_trace~, ..) =>
        fail(
          "SegmentEditor(" +
          label +
          ") audit failed (" +
          reason +
          ") trace=" +
          shortest_trace.map(tf_msg_name).join(" -> "),
        )
    }
  }
  run_tf_audit("hours_cycle_period", 126, Minute, Hour, fn(s) {
    let out : Array[TimeFieldBfsMsg] = [
      SegRight,
      SegLeft,
      ToggleCycle,
      InputAm,
      InputPm,
    ]
    if s.segment != 1 {
      out.push(TfStepUp)
      out.push(TfStepDown)
      out.push(Digit0)
      out.push(Digit1)
      out.push(Digit5)
      out.push(Digit9)
      out.push(ClearSeg)
    }
    out
  })
  run_tf_audit("minute_second_precision", 3950, Second, Second, fn(s) {
    let out : Array[TimeFieldBfsMsg] = [
      SegRight,
      SegLeft,
      TogglePrecision,
      ToggleCycle,
      ClearSeg,
    ]
    if s.segment == 1 && s.precision == 0 {
      out.push(TfStepUp)
      out.push(TfStepDown)
      out.push(Digit0)
      out.push(Digit5)
      out.push(Digit9)
    } else if s.segment == 2 &&
      s.precision == 1 &&
      (s.minute == 0 || s.minute == 30 || s.minute == 59) {
      out.push(TfStepUp)
      out.push(TfStepDown)
      out.push(Digit0)
      out.push(Digit5)
      out.push(Digit9)
    }
    out
  })
}

///|
#derive(Eq, Hash)
priv struct NumberStepperBfsState {
  ni_text : String
  ni_held : Double?
  ni_pending : (Double, String)?
  stepper_val : Double
  disabled : Bool
}

///|
priv enum NumberStepperBfsMsg {
  EditEmpty
  EditMinus
  EditPartialDot
  EditHalf
  EditBig
  EditInvalid
  NiStepUp
  NiStepDown
  PageUp
  PageDown
  Commit
  StepperInc
  StepperDec
  StepperHome
  StepperEnd
}

///|
fn ns_msg_name(m : NumberStepperBfsMsg) -> String {
  match m {
    EditEmpty => "EditEmpty"
    EditMinus => "EditMinus"
    EditPartialDot => "EditPartialDot"
    EditHalf => "EditHalf"
    EditBig => "EditBig"
    EditInvalid => "EditInvalid"
    NiStepUp => "NiStepUp"
    NiStepDown => "NiStepDown"
    PageUp => "PageUp"
    PageDown => "PageDown"
    Commit => "Commit"
    StepperInc => "StepperInc"
    StepperDec => "StepperDec"
    StepperHome => "StepperHome"
    StepperEnd => "StepperEnd"
  }
}

///|
test "explore_bfs audits existing NumberInputModel + StepperModel (number_input.mbt + stepper.mbt)" {
  let init : NumberStepperBfsState = {
    ni_text: "10",
    ni_held: Some(10.0),
    ni_pending: None,
    stepper_val: 10.0,
    disabled: false,
  }
  let traces : Map[NumberStepperBfsState, Array[NumberStepperBfsMsg]] = Map([])
  traces[init] = []
  let replay_pair = fn(
    hist : Array[NumberStepperBfsMsg],
  ) -> (@state.NumberInputModel, @state.StepperModel) {
    let ni = @state.NumberInputModel::new(
      default_value=Some(10.0),
      min=Some(0.0),
      max=Some(20.0),
      step=2.5,
      disabled=false,
    )
    let st = @state.StepperModel::new(
      value=10.0,
      min=0.0,
      max=20.0,
      step=2.5,
      disabled=false,
    )
    for msg in hist {
      match msg {
        EditEmpty => ignore(ni.edit(""))
        EditMinus => ignore(ni.edit("-"))
        EditPartialDot => ignore(ni.edit("5."))
        EditHalf => ignore(ni.edit("2.5"))
        EditBig => ignore(ni.edit("999"))
        EditInvalid => ignore(ni.edit("abc"))
        NiStepUp => ignore(ni.handle_key("ArrowUp"))
        NiStepDown => ignore(ni.handle_key("ArrowDown"))
        PageUp => ignore(ni.handle_key("PageUp"))
        PageDown => ignore(ni.handle_key("PageDown"))
        Commit => ignore(ni.commit())
        StepperInc => ignore(st.increment())
        StepperDec => ignore(st.decrement())
        StepperHome => ignore(st.handle_key("Home"))
        StepperEnd => ignore(st.handle_key("End"))
      }
    }
    (ni, st)
  }
  let msgs = [
    EditEmpty,
    EditMinus,
    EditPartialDot,
    EditHalf,
    EditBig,
    EditInvalid,
    NiStepUp,
    NiStepDown,
    PageUp,
    PageDown,
    Commit,
    StepperInc,
    StepperDec,
    StepperHome,
    StepperEnd,
  ]
  let res = @state.explore_bfs_pure(
    initial=init,
    messages=fn(_s) { msgs },
    step=fn(s, msg) {
      let hist = traces.get(s).unwrap_or([])
      let next_hist = hist.copy()
      next_hist.push(msg)
      let (ni, st) = replay_pair(next_hist)
      let next_s : NumberStepperBfsState = {
        ni_text: ni.text(),
        ni_held: ni.held,
        ni_pending: ni.pending,
        stepper_val: st.value,
        disabled: s.disabled,
      }
      if !traces.contains(next_s) {
        traces[next_s] = next_hist
      }
      next_s
    },
    invariant=fn(s) {
      if s.stepper_val < 0.0 || s.stepper_val > 20.0 {
        return Some(
          "StepperModel value out of [0, 20]: " + s.stepper_val.to_string(),
        )
      }
      let (ni, _) = replay_pair(traces.get(s).unwrap_or([]))
      if ni.held != ni.value() {
        return Some("NumberInputModel held != value()")
      }
      match ni.held {
        Some(v) if v.is_nan() || v.is_inf() =>
          return Some("NumberInputModel held became NaN/Inf")
        _ => ()
      }
      None
    },
    transition=fn(before, msg, after) {
      match msg {
        Commit =>
          match after.ni_held {
            Some(v) if v < 0.0 || v > 20.0 =>
              return Some("commit() left value outside [0, 20]")
            _ => ()
          }
        EditInvalid =>
          if after.ni_text != before.ni_text || after.ni_held != before.ni_held {
            return Some("invalid edit mutated NumberInputModel")
          }
        _ => ()
      }
      None
    },
    max_depth=10,
    max_states=8192,
  )
  match res {
    Passed(explored_states~, closed~) => {
      println(
        "[wave3/explore_bfs] NumberInput+Stepper: explored_states=" +
        explored_states.to_string() +
        " closed=" +
        closed.to_string(),
      )
      assert_true(closed)
      assert_eq(explored_states, 144)
    }
    Failed(reason~, shortest_trace~, ..) =>
      fail(
        "NumberInput+Stepper audit failed (" +
        reason +
        ") trace=" +
        shortest_trace.map(ns_msg_name).join(" -> "),
      )
  }
}

///|
#derive(Eq, Hash)
priv struct PageCarouselBfsState {
  page : Int32
  total_pages : Int32
  car_count : Int32
  car_index : Int32
  looping : Bool
}

///|
priv enum PageCarouselBfsMsg {
  PageNext
  PagePrev
  PageSet5
  ShrinkTotal3
  GrowTotal10
  CarNext
  CarPrev
  CarHome
  CarEnd
  CarGoTo99
  CarReleaseFling
  ToggleLooping
  ShrinkCar0
  RestoreCar5
}

///|
test "explore_bfs audits existing PaginationModel + CarouselModel (pagination.mbt + carousel.mbt)" {
  let init : PageCarouselBfsState = {
    page: 1,
    total_pages: 10,
    car_count: 5,
    car_index: 0,
    looping: false,
  }
  let make_pair = fn(
    s : PageCarouselBfsState,
  ) -> (@state.PaginationModel, @state.CarouselModel) {
    let pg = @state.PaginationModel::new(
      page=s.page,
      total_pages=s.total_pages,
      visible_pages=5,
    )
    let tr = @state.CarouselTrack::new(
      s.car_count,
      100.0,
      0.0,
      200.0,
      looping=s.looping,
    )
    let car = @state.CarouselModel::new(
      count=s.car_count,
      index=s.car_index,
      looping=s.looping,
      track=tr,
    )
    (pg, car)
  }
  let msgs = [
    PageNext,
    PagePrev,
    PageSet5,
    ShrinkTotal3,
    GrowTotal10,
    CarNext,
    CarPrev,
    CarHome,
    CarEnd,
    CarGoTo99,
    CarReleaseFling,
    ToggleLooping,
    ShrinkCar0,
    RestoreCar5,
  ]
  let res = @state.explore_bfs_pure(
    initial=init,
    messages=fn(_s) { msgs },
    step=fn(s, msg) {
      let (pg, car) = make_pair(s)
      let mut next_loop = s.looping
      let mut next_count = s.car_count
      match msg {
        PageNext => ignore(pg.next())
        PagePrev => ignore(pg.prev())
        PageSet5 => ignore(pg.set_page(5))
        ShrinkTotal3 => pg.set_total(3)
        GrowTotal10 => pg.set_total(10)
        CarNext => ignore(car.next())
        CarPrev => ignore(car.prev())
        CarHome => ignore(car.handle_key("Home"))
        CarEnd => ignore(car.handle_key("End"))
        CarGoTo99 => ignore(car.go_to(99))
        CarReleaseFling => ignore(car.release_drag(0.0, 600.0))
        ToggleLooping => next_loop = !next_loop
        ShrinkCar0 => next_count = 0
        RestoreCar5 => next_count = 5
      }
      let next_idx = if next_count == 0 {
        0
      } else {
        car.index.clamp(min=0, max=next_count - 1)
      }
      {
        page: pg.page,
        total_pages: pg.total_pages,
        car_count: next_count,
        car_index: next_idx,
        looping: next_loop,
      }
    },
    invariant=fn(s) {
      if s.total_pages < 1 || s.page < 1 || s.page > s.total_pages {
        return Some("pagination page out of [1, total_pages]")
      }
      let (pg, car) = make_pair(s)
      let items = pg.items()
      if s.total_pages > 1 {
        let mut prev_p = 0
        for it in items {
          match it {
            Page(p) => {
              if p < 1 || p > s.total_pages || p <= prev_p {
                return Some("non-monotonic or out-of-range Page item")
              }
              prev_p = p
            }
            Ellipsis(a, b) =>
              if a <= prev_p || b <= a || b > s.total_pages {
                return Some("invalid Ellipsis range")
              }
          }
        }
      } else if items.length() != 0 {
        return Some("total_pages == 1 produced pagination items")
      }
      if s.car_count == 0 {
        if car.index != 0 || car.can_next() || car.can_prev() {
          return Some("empty carousel allowed navigation or non-zero index")
        }
      } else if car.index < 0 || car.index >= s.car_count {
        return Some("carousel index out of [0, count)")
      }
      None
    },
    max_depth=10,
    max_states=8192,
  )
  match res {
    Passed(explored_states~, closed~) => {
      println(
        "[wave3/explore_bfs] Pagination+Carousel: explored_states=" +
        explored_states.to_string() +
        " closed=" +
        closed.to_string(),
      )
      assert_true(closed)
      assert_eq(explored_states, 156)
    }
    Failed(reason~, shortest_trace~, ..) =>
      fail(
        "Pagination+Carousel audit failed (" +
        reason +
        ") trace_len=" +
        shortest_trace.length().to_string(),
      )
  }
}

///|
#derive(Eq, Hash)
priv struct VListScrollBfsState {
  count : Int32
  tall_idx0 : Bool
  scroll_y : Double
  view_h : Double
  dragging : Bool
  drag_start : Double?
  active : Bool
  over_track : Bool
}

///|
priv enum VListScrollBfsMsg {
  Scroll0
  ScrollMid
  ScrollEnd
  ShrinkCount0
  SetCount3
  SetCount6
  ToggleTall0
  BeginDrag
  DragPlus50
  DragMinus50
  EndDrag
  PressTrackMid
  HoverOn
  HoverOff
  TickIdle
}

///|
test "explore_bfs audits existing VirtualListModel + ScrollbarModel (virtual_list.mbt + scrollbar.mbt)" {
  let init : VListScrollBfsState = {
    count: 4,
    tall_idx0: false,
    scroll_y: 0.0,
    view_h: 100.0,
    dragging: false,
    drag_start: None,
    active: false,
    over_track: false,
  }
  let traces : Map[VListScrollBfsState, Array[VListScrollBfsMsg]] = Map([])
  traces[init] = []

  let apply_vs = fn(
    vl : @state.VirtualListModel,
    sb : @state.ScrollbarModel,
    now_ms : Double,
    msg : VListScrollBfsMsg,
  ) -> Double {
    let mut t = now_ms
    let content_h = fn() { vl.total_height() }
    let cur_scroll = fn(sy : Double) {
      @state.ScrollState::new(
        offset_y=sy,
        content_height=content_h(),
        viewport_height=100.0,
      )
    }
    match msg {
      Scroll0 => sb.on_scroll(cur_scroll(0.0), t)
      ScrollMid => {
        let max_s = (content_h() - 100.0).max(0.0)
        sb.on_scroll(cur_scroll(max_s / 2.0), t)
      }
      ScrollEnd => {
        let max_s = (content_h() - 100.0).max(0.0)
        sb.on_scroll(cur_scroll(max_s), t)
      }
      ShrinkCount0 => {
        vl.set_count(0)
        sb.on_scroll(cur_scroll(0.0), t)
      }
      SetCount3 => {
        vl.set_count(1)
        let max_s = (content_h() - 100.0).max(0.0)
        sb.on_scroll(cur_scroll(sb.offset().min(max_s)), t)
      }
      SetCount6 => {
        vl.set_count(4)
        sb.on_scroll(cur_scroll(sb.offset()), t)
      }
      ToggleTall0 => {
        if vl.count() > 0 {
          let next_h = if (vl.height_of(0) - 200.0).abs() < 1.0 {
            100.0
          } else {
            200.0
          }
          vl.set_height(0, next_h)
        }
        let max_s = (content_h() - 100.0).max(0.0)
        sb.on_scroll(cur_scroll(sb.offset().min(max_s)), t)
      }
      BeginDrag => sb.begin_drag()
      DragPlus50 => ignore(sb.drag_by(50.0))
      DragMinus50 => ignore(sb.drag_by(-50.0))
      EndDrag => sb.end_drag(t)
      PressTrackMid => ignore(sb.press_track(50.0))
      HoverOn => sb.on_hover(true, t)
      HoverOff => sb.on_hover(false, t)
      TickIdle => {
        t = t + 1000.0
        ignore(sb.tick(t))
      }
    }
    t
  }

  let replay_vs = fn(
    hist : Array[VListScrollBfsMsg],
  ) -> (@state.VirtualListModel, @state.ScrollbarModel) {
    let vl = @state.VirtualListModel::new(4, default_height=100.0)
    let sb = @state.ScrollbarModel::new(
      horizontal=false,
      mode=Scrolling,
      idle_ms=1000.0,
      min_thumb_length=20.0,
      rail_length=100.0,
    )
    sb.on_scroll(
      @state.ScrollState::new(
        offset_y=0.0,
        content_height=vl.total_height(),
        viewport_height=100.0,
      ),
      0.0,
    )
    let mut now = 0.0
    for m in hist {
      now = apply_vs(vl, sb, now, m)
    }
    (vl, sb)
  }

  let pack_vs = fn(
    vl : @state.VirtualListModel,
    sb : @state.ScrollbarModel,
  ) -> VListScrollBfsState {
    {
      count: vl.count(),
      tall_idx0: vl.count() > 0 && (vl.height_of(0) - 200.0).abs() < 1.0,
      scroll_y: sb.offset(),
      view_h: 100.0,
      dragging: sb.drag_start_offset is Some(_),
      drag_start: sb.drag_start_offset,
      active: sb.active,
      over_track: sb.over_track,
    }
  }

  let msgs = [
    Scroll0,
    ScrollMid,
    ScrollEnd,
    ShrinkCount0,
    SetCount3,
    SetCount6,
    ToggleTall0,
    BeginDrag,
    DragPlus50,
    DragMinus50,
    EndDrag,
    PressTrackMid,
    HoverOn,
    HoverOff,
    TickIdle,
  ]

  let res = @state.explore_bfs_pure(
    initial=init,
    messages=fn(_s) { msgs },
    step=fn(s, msg) {
      let hist = traces.get(s).unwrap_or([])
      let next_hist = hist.copy()
      next_hist.push(msg)
      let (vl, sb) = replay_vs(next_hist)
      let next_s = pack_vs(vl, sb)
      if !traces.contains(next_s) {
        traces[next_s] = next_hist
      }
      next_s
    },
    invariant=fn(s) {
      let (vl, sb) = replay_vs(traces.get(s).unwrap_or([]))
      let max_scroll = sb.range()
      if sb.offset() < 0.0 || sb.offset() > max_scroll + 1.0e-9 {
        return Some(
          "scrollbar offset=" +
          sb.offset().to_string() +
          " out of [0, " +
          max_scroll.to_string() +
          "]",
        )
      }
      let th = sb.thumb()
      if th < 20.0 - 1.0e-9 || th > 100.0 + 1.0e-9 {
        return Some(
          "scrollbar thumb out of [min_thumb, rail]: " + th.to_string(),
        )
      }
      let pos = sb.position()
      if pos < 0.0 || pos + th > 100.0 + 1.0e-9 {
        return Some("scrollbar thumb position out of rail")
      }
      let (vs, ve) = vl.visible_range(sb.offset(), 100.0, overscan=1)
      if vs < 0 || vs > ve || ve > vl.count() {
        return Some("visible_range out of [0, count]")
      }
      if vl.count() == 0 && (vs != 0 || ve != 0 || vl.total_height() != 0.0) {
        return Some("empty VirtualListModel has non-zero range/height")
      }
      None
    },
    max_depth=24,
    max_states=16384,
  )
  match res {
    Passed(explored_states~, closed~) => {
      println(
        "[wave3/explore_bfs] VirtualList+Scrollbar: explored_states=" +
        explored_states.to_string() +
        " closed=" +
        closed.to_string(),
      )
      assert_true(closed)
      assert_eq(explored_states, 380)
    }
    Failed(reason~, shortest_trace~, ..) => {
      let names = shortest_trace.map(fn(m) {
        match m {
          Scroll0 => "Scroll0"
          ScrollMid => "ScrollMid"
          ScrollEnd => "ScrollEnd"
          ShrinkCount0 => "ShrinkCount0"
          SetCount3 => "SetCount3"
          SetCount6 => "SetCount6"
          ToggleTall0 => "ToggleTall0"
          BeginDrag => "BeginDrag"
          DragPlus50 => "DragPlus50"
          DragMinus50 => "DragMinus50"
          EndDrag => "EndDrag"
          PressTrackMid => "PressTrackMid"
          HoverOn => "HoverOn"
          HoverOff => "HoverOff"
          TickIdle => "TickIdle"
        }
      })
      fail(
        "VirtualList+Scrollbar audit failed (" +
        reason +
        ") trace=" +
        names.join(" -> "),
      )
    }
  }
}

///|
#derive(Eq, Hash)
priv struct CmdTypeaheadBfsState {
  query : String
  open : Bool
  highlighted : Int32
  recent_ids : Array[String]
  ta_buf : String
  ta_current : String?
  now_ms : Int32
}

///|
priv enum CmdTypeaheadBfsMsg {
  QueryEmpty
  QueryDis
  QueryOpen
  QueryZzz
  MoveDown
  MoveUp
  Execute
  TypeA
  TypeP
  Advance600
}

///|
test "explore_bfs audits existing CommandPaletteState + TypeaheadState (command.mbt + typeahead.mbt)" {
  let cmd_items = [
    @state.CommandItem::new("dis", "Disabled Cmd", disabled=true),
    @state.CommandItem::new("open", "Open File"),
    @state.CommandItem::new("save", "Save File"),
  ]
  let ta_items = [
    @state.TypeaheadItem::new("dis", "Disabled", disabled=true),
    @state.TypeaheadItem::new("a1", "Apple"),
    @state.TypeaheadItem::new("a2", "Apricot"),
  ]
  let init_cmd = @state.CommandPaletteState::new(cmd_items, open=true)
  let init : CmdTypeaheadBfsState = {
    query: init_cmd.query,
    open: init_cmd.open,
    highlighted: init_cmd.highlighted,
    recent_ids: init_cmd.recent_ids.copy(),
    ta_buf: "",
    ta_current: None,
    now_ms: 1000,
  }
  let traces : Map[CmdTypeaheadBfsState, Array[CmdTypeaheadBfsMsg]] = Map([])
  traces[init] = []

  let apply_ct = fn(
    cmd : @state.CommandPaletteState,
    ta : @state.TypeaheadState,
    ta_cur : String?,
    now_ms : Int32,
    msg : CmdTypeaheadBfsMsg,
  ) -> (String?, Int32) {
    let mut next_cur = ta_cur
    let mut t = now_ms
    match msg {
      QueryEmpty => cmd.set_query("")
      QueryDis => cmd.set_query("dis")
      QueryOpen => cmd.set_query("open")
      QueryZzz => cmd.set_query("zzz")
      MoveDown => ignore(cmd.move_highlight(1))
      MoveUp => ignore(cmd.move_highlight(-1))
      Execute => ignore(cmd.execute_highlighted())
      TypeA =>
        match ta.push("a", t.to_double(), ta_items, current_id?=next_cur) {
          Some(id) => next_cur = Some(id)
          None => ()
        }
      TypeP =>
        match ta.push("p", t.to_double(), ta_items, current_id?=next_cur) {
          Some(id) => next_cur = Some(id)
          None => ()
        }
      Advance600 => t = t + 600
    }
    (next_cur, t)
  }

  let replay_ct = fn(
    hist : Array[CmdTypeaheadBfsMsg],
  ) -> (@state.CommandPaletteState, @state.TypeaheadState, String?, Int32) {
    let cmd = @state.CommandPaletteState::new(cmd_items, open=true)
    let ta = @state.TypeaheadState::new(timeout_ms=500.0)
    let mut cur : String? = None
    let mut now = 1000
    for m in hist {
      let (c2, t2) = apply_ct(cmd, ta, cur, now, m)
      cur = c2
      now = t2
    }
    (cmd, ta, cur, now)
  }

  let res = @state.explore_bfs_pure(
    initial=init,
    messages=fn(s) {
      let out : Array[CmdTypeaheadBfsMsg] = [
        QueryEmpty,
        QueryDis,
        QueryOpen,
        QueryZzz,
        MoveDown,
        MoveUp,
        Execute,
      ]
      if s.ta_buf.length() < 2 {
        out.push(TypeA)
        out.push(TypeP)
      }
      if s.now_ms < 1600 {
        out.push(Advance600)
      }
      out
    },
    step=fn(s, msg) {
      let hist = traces.get(s).unwrap_or([])
      let next_hist = hist.copy()
      next_hist.push(msg)
      let (cmd, ta, cur, now) = replay_ct(next_hist)
      let next_s : CmdTypeaheadBfsState = {
        query: cmd.query,
        open: cmd.open,
        highlighted: cmd.highlighted,
        recent_ids: cmd.recent_ids.copy(),
        ta_buf: ta.buffer(),
        ta_current: cur,
        now_ms: now,
      }
      if !traces.contains(next_s) {
        traces[next_s] = next_hist
      }
      next_s
    },
    invariant=fn(s) {
      let (cmd, _, cur, _) = replay_ct(traces.get(s).unwrap_or([]))
      let list = cmd.filter_commands()
      let mut has_enabled = false
      for sc in list {
        if !sc.item.disabled {
          has_enabled = true
          break
        }
      }
      if has_enabled {
        if cmd.highlighted < 0 || cmd.highlighted >= list.length() {
          return Some(
            "CommandPalette highlighted out of bounds: " +
            cmd.highlighted.to_string(),
          )
        }
        if list[cmd.highlighted].item.disabled {
          return Some(
            "CommandPalette highlighted disabled command: " +
            list[cmd.highlighted].item.id,
          )
        }
      } else if cmd.highlighted != -1 {
        return Some(
          "CommandPalette with no enabled commands has highlighted=" +
          cmd.highlighted.to_string(),
        )
      }
      if cur == Some("dis") {
        return Some("TypeaheadState matched disabled item")
      }
      None
    },
    max_depth=24,
    max_states=16384,
  )
  match res {
    Passed(explored_states~, closed~) => {
      println(
        "[wave3/explore_bfs] Command+Typeahead: explored_states=" +
        explored_states.to_string() +
        " closed=" +
        closed.to_string(),
      )
      assert_true(closed)
      assert_eq(explored_states, 400)
    }
    Failed(reason~, shortest_trace~, ..) => {
      let names = shortest_trace.map(fn(m) {
        match m {
          QueryEmpty => "QueryEmpty"
          QueryDis => "QueryDis"
          QueryOpen => "QueryOpen"
          QueryZzz => "QueryZzz"
          MoveDown => "MoveDown"
          MoveUp => "MoveUp"
          Execute => "Execute"
          TypeA => "TypeA"
          TypeP => "TypeP"
          Advance600 => "Advance600"
        }
      })
      fail(
        "Command+Typeahead audit failed (" +
        reason +
        ") trace=" +
        names.join(" -> "),
      )
    }
  }
}

///|
#derive(Eq, Hash)
priv struct TooltipSidebarBfsState {
  t1_open : Bool
  t1_hover : Bool
  t1_focus : Bool
  t1_pending : Bool
  t2_open : Bool
  t2_hover : Bool
  t2_pending : Bool
  grp_active : String?
  now_ms : Int32
  sb_mode : Int32 // 0=Auto, 1=Split, 2=Drawer
  sb_collapsed : Bool
  sb_drawer_open : Bool
  sb_sec1_open : Bool
  sb_selected : String
}

///|
priv enum TooltipSidebarBfsMsg {
  T1HoverEnter
  T1HoverLeave
  T1Focus
  T1Blur
  T1Escape
  T2HoverEnter
  T2HoverLeave
  T2Escape
  Tick300
  Tick500
  SbToggleSection1
  SbMoveDown
  SbMoveUp
  SbSelectDis
  SbToggleDrawer
  SbToggleCollapsed
}

///|
test "explore_bfs audits existing TooltipState/Group + SidebarShellState (tooltip.mbt + sidebar.mbt)" {
  let make_sb_sections = fn() {
    [
      @state.SidebarSection::new("s1", "Main", [
        @state.SidebarItem::new("home", "Home"),
        @state.SidebarItem::new("dis", "Disabled", disabled=true),
      ]),
      @state.SidebarSection::new("s2", "Extra", [
        @state.SidebarItem::new("settings", "Settings"),
      ]),
    ]
  }
  let init : TooltipSidebarBfsState = {
    t1_open: false,
    t1_hover: false,
    t1_focus: false,
    t1_pending: false,
    t2_open: false,
    t2_hover: false,
    t2_pending: false,
    grp_active: None,
    now_ms: 0,
    sb_mode: 0,
    sb_collapsed: false,
    sb_drawer_open: false,
    sb_sec1_open: true,
    sb_selected: "home",
  }
  let traces : Map[TooltipSidebarBfsState, Array[TooltipSidebarBfsMsg]] = Map([])
  traces[init] = []

  let apply_ts = fn(
    grp : @state.TooltipGroup,
    t1 : @state.TooltipState,
    t2 : @state.TooltipState,
    sb : @state.SidebarShellState,
    now_ms : Int32,
    msg : TooltipSidebarBfsMsg,
  ) -> Int32 {
    let mut now = now_ms
    match msg {
      T1HoverEnter => ignore(t1.on_hover_enter(grp, now.to_double()))
      T1HoverLeave => ignore(t1.on_hover_leave(grp, now.to_double()))
      T1Focus => ignore(t1.on_focus(grp))
      T1Blur => ignore(t1.on_blur(grp, now.to_double()))
      T1Escape => t1.on_escape(grp, now.to_double())
      T2HoverEnter => ignore(t2.on_hover_enter(grp, now.to_double()))
      T2HoverLeave => ignore(t2.on_hover_leave(grp, now.to_double()))
      T2Escape => t2.on_escape(grp, now.to_double())
      Tick300 => {
        now = now + 300
        ignore(t1.tick(grp, now.to_double()))
        ignore(t2.tick(grp, now.to_double()))
      }
      Tick500 => {
        now = now + 500
        ignore(t1.tick(grp, now.to_double()))
        ignore(t2.tick(grp, now.to_double()))
      }
      SbToggleSection1 => ignore(sb.toggle_section("s1"))
      SbMoveDown => ignore(sb.move_selection(1))
      SbMoveUp => ignore(sb.move_selection(-1))
      SbSelectDis => ignore(sb.select("dis"))
      SbToggleDrawer => ignore(sb.toggle_drawer())
      SbToggleCollapsed => ignore(sb.toggle_collapsed())
    }
    now
  }

  let replay_ts = fn(
    hist : Array[TooltipSidebarBfsMsg],
  ) -> (
    @state.TooltipGroup,
    @state.TooltipState,
    @state.TooltipState,
    @state.SidebarShellState,
    Int32,
  ) {
    let grp = @state.TooltipGroup::new(warmup_ms=500.0, cooldown_ms=300.0)
    let t1 = @state.TooltipState::new("t1")
    let t2 = @state.TooltipState::new("t2", disabled=true)
    let sb = @state.SidebarShellState::new(
      make_sb_sections(),
      selected_id="home",
      mode=Auto,
    )
    let mut now = 0
    for m in hist {
      now = apply_ts(grp, t1, t2, sb, now, m)
    }
    (grp, t1, t2, sb, now)
  }

  let res = @state.explore_bfs_pure(
    initial=init,
    messages=fn(s) {
      let out : Array[TooltipSidebarBfsMsg] = [
        T1HoverEnter,
        T1HoverLeave,
        T1Focus,
        T1Blur,
        T1Escape,
        T2HoverEnter,
        T2HoverLeave,
        T2Escape,
        SbToggleSection1,
        SbMoveDown,
        SbMoveUp,
        SbSelectDis,
        SbToggleDrawer,
        SbToggleCollapsed,
      ]
      if s.now_ms < 800 {
        out.push(Tick300)
        out.push(Tick500)
      }
      out
    },
    step=fn(s, msg) {
      let hist = traces.get(s).unwrap_or([])
      let next_hist = hist.copy()
      next_hist.push(msg)
      let (grp, t1, t2, sb, now) = replay_ts(next_hist)
      let next_s : TooltipSidebarBfsState = {
        t1_open: t1.open,
        t1_hover: t1.hovering,
        t1_focus: t1.focused,
        t1_pending: t1.pending_open_at_ms is Some(_),
        t2_open: t2.open,
        t2_hover: t2.hovering,
        t2_pending: t2.pending_open_at_ms is Some(_),
        grp_active: grp.active_id,
        now_ms: now,
        sb_mode: match sb.mode {
          Auto => 0
          Split => 1
          _ => 2
        },
        sb_collapsed: sb.collapsed,
        sb_drawer_open: sb.drawer_open,
        sb_sec1_open: sb.sections[0].open,
        sb_selected: sb.selected_id,
      }
      if !traces.contains(next_s) {
        traces[next_s] = next_hist
      }
      next_s
    },
    invariant=fn(s) {
      if s.t2_open || s.t2_pending {
        return Some("disabled tooltip t2 opened or armed timer")
      }
      if s.t1_open && !s.t1_hover && !s.t1_focus {
        return Some("t1 stayed open with neither hover nor focus")
      }
      if s.t1_open && s.t1_pending {
        return Some("t1 open while pending_open_at_ms still armed")
      }
      if s.sb_selected == "dis" {
        return Some("SidebarShellState selected disabled item")
      }
      None
    },
    max_depth=16,
    max_states=16384,
  )
  match res {
    Passed(explored_states~, closed~) => {
      println(
        "[wave3/explore_bfs] Tooltip+Sidebar: explored_states=" +
        explored_states.to_string() +
        " closed=" +
        closed.to_string(),
      )
      assert_true(closed)
      assert_eq(explored_states, 1536)
    }
    Failed(reason~, shortest_trace~, ..) => {
      let names = shortest_trace.map(fn(m) {
        match m {
          T1HoverEnter => "T1HoverEnter"
          T1HoverLeave => "T1HoverLeave"
          T1Focus => "T1Focus"
          T1Blur => "T1Blur"
          T1Escape => "T1Escape"
          T2HoverEnter => "T2HoverEnter"
          T2HoverLeave => "T2HoverLeave"
          T2Escape => "T2Escape"
          Tick300 => "Tick300"
          Tick500 => "Tick500"
          SbToggleSection1 => "SbToggleSection1"
          SbMoveDown => "SbMoveDown"
          SbMoveUp => "SbMoveUp"
          SbSelectDis => "SbSelectDis"
          SbToggleDrawer => "SbToggleDrawer"
          SbToggleCollapsed => "SbToggleCollapsed"
        }
      })
      fail(
        "Tooltip+Sidebar audit failed (" +
        reason +
        ") trace=" +
        names.join(" -> "),
      )
    }
  }
}

///|
test "regression tests for real ScrollbarModel and CommandPaletteState bugs caught by Wave 3 explore_bfs" {
  // Bug 1: VirtualList+Scrollbar counterexample `PressTrackMid -> ShrinkCount0`
  // Left ScrollbarModel offset=100+ out of [0, 0] because on_scroll preserved
  // previous offset during active drag/press without clamping to new range.
  let vl = @state.VirtualListModel::new(4, default_height=100.0)
  let sb = @state.ScrollbarModel::new(
    horizontal=false,
    mode=Scrolling,
    idle_ms=1000.0,
    min_thumb_length=20.0,
    rail_length=100.0,
  )
  sb.on_scroll(
    @state.ScrollState::new(
      offset_y=0.0,
      content_height=vl.total_height(),
      viewport_height=100.0,
    ),
    0.0,
  )
  ignore(sb.press_track(50.0))
  assert_true(sb.offset() > 0.0)
  vl.set_count(0)
  sb.on_scroll(
    @state.ScrollState::new(
      offset_y=0.0,
      content_height=vl.total_height(),
      viewport_height=100.0,
    ),
    0.0,
  )
  assert_eq(sb.range(), 0.0)
  assert_eq(sb.offset(), 0.0)
  sb.end_drag(5.0)

  // Also verify drag_start_offset clamps cleanly if content shrinks mid-drag.
  vl.set_count(4)
  sb.on_scroll(
    @state.ScrollState::new(
      offset_y=300.0,
      content_height=vl.total_height(),
      viewport_height=100.0,
    ),
    10.0,
  )
  sb.begin_drag()
  vl.set_count(2)
  sb.on_scroll(
    @state.ScrollState::new(
      offset_y=100.0,
      content_height=vl.total_height(),
      viewport_height=100.0,
    ),
    20.0,
  )
  assert_eq(sb.range(), 100.0)
  assert_eq(sb.offset(), 100.0)
  assert_eq(sb.drag_by(0.0), Some(100.0))

  // Bug 2: CommandPaletteState counterexamples (empty trace & all-disabled)
  let items = [
    @state.CommandItem::new("dis", "Disabled Cmd", disabled=true),
    @state.CommandItem::new("open", "Open File"),
    @state.CommandItem::new("save", "Save File"),
  ]
  let cmd = @state.CommandPaletteState::new(items, open=true)
  assert_eq(cmd.highlighted, 1)
  cmd.set_query("dis")
  assert_eq(cmd.highlighted, -1)
  assert_eq(cmd.move_highlight(1), -1)
  assert_eq(cmd.highlighted, -1)
  assert_eq(cmd.execute_highlighted(), None)
  cmd.set_query("zzz")
  assert_eq(cmd.highlighted, -1)
  cmd.set_query("")
  assert_eq(cmd.highlighted, 1)
  assert_eq(cmd.execute_highlighted().map(fn(it) { it.id }), Some("open"))
  let all_dis = @state.CommandPaletteState::new([
    @state.CommandItem::new("dis", "Disabled Only", disabled=true),
  ])
  assert_eq(all_dis.highlighted, -1)
}
