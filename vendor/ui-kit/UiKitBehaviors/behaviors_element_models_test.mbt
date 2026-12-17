///|
/// Acceptance tests ported from `archive/element-models/*_test.mbt` covering
/// all 15 headless models: date, numeric, timer, time_field, calendar,
/// date_picker, number_input, slider, stepper, carousel, pagination,
/// scroll_watch, scrollbar, resizable, and toast.

///|
fn em_near(a : Double, b : Double) -> Bool {
  (a - b).abs() < 1.0e-9
}

///|
test "element-models/numeric: snap, linear/log scale, step, page, text normalization" {
  let r = @state.NumericRange::new(0.0, 100.0, 1.0, Linear)
  assert_eq(r.snap(49.4), 49.0)
  assert_eq(r.snap(49.5), 50.0)
  let odd = @state.NumericRange::new(1.0, 9.0, 2.0, Linear)
  assert_eq(odd.snap(2.2), 3.0)
  assert_eq(odd.snap(1.9), 1.0)
  assert_eq(odd.snap(8.9), 9.0)
  let tenths = @state.NumericRange::new(0.0, 1.0, 0.1, Linear)
  assert_eq(tenths.snap(0.1 + 0.2), 0.3)

  let coarse = @state.NumericRange::new(0.0, 10.0, 3.0, Linear)
  assert_eq(coarse.snap(8.0), 9.0)
  assert_eq(coarse.snap(9.4), 9.0)
  assert_eq(coarse.snap(9.6), 10.0)
  assert_eq(coarse.snap(12.0), 10.0)

  let log_r = @state.NumericRange::new(1.0, 1000.0, 0.0, Logarithmic)
  assert_true(em_near(log_r.fraction(10.0), 1.0 / 3.0))
  assert_true(em_near(log_r.value_at(2.0 / 3.0), 100.0))
  assert_eq(log_r.value_at(0.0), 1.0)
  assert_eq(
    @state.NumericRange::new(1.0, 1000.0, 1.0, Logarithmic).page(10.0, 1.0),
    20.0,
  )

  let fives = @state.NumericRange::new(0.0, 100.0, 5.0, Linear)
  assert_eq(fives.step_by(42.0, 1.0), 45.0)
  assert_eq(fives.step_by(42.0, -1.0), 40.0)

  assert_eq(@state.numeric_step_text("0.1", true, 0.2, None, None), Some("0.3"))
  assert_eq(
    @state.numeric_step_text("99.5", true, 1.0, None, Some(100.0)),
    Some("100.0"),
  )
  assert_eq(@state.numeric_step_text("100", true, 1.0, None, Some(100.0)), None)
  assert_eq(
    @state.numeric_can_step_text("100", true, 1.0, None, Some(100.0)),
    false,
  )

  assert_eq(@state.normalize_number_text("０１２３．５"), "0123.5")
  assert_eq(@state.normalize_number_text("−1，5"), "-1.5")
  assert_eq(@state.parse_number("1."), Some(1.0))
  assert_eq(@state.parse_number(".5"), Some(0.5))
  assert_eq(@state.parse_number("-"), None)
  assert_eq(@state.number_text(12.0), "12")
  assert_eq(@state.number_text(-0.0), "0")
  assert_eq(@state.numeric_offset(0.1, 0.2), 0.3)
}

///|
test "element-models/number_input & stepper: bounded steps, live partial edits, key nav" {
  let ni = @state.NumberInputModel::new()
  assert_eq(ni.text(), "")
  assert_eq(ni.step_by(true), (true, Some(1.0)))
  assert_eq(ni.text(), "1")
  assert_eq(ni.edit("-"), (true, None))
  assert_eq(ni.text(), "-")
  assert_eq(ni.edit("abc"), (false, None))
  assert_eq(ni.text(), "-")
  assert_eq(ni.edit("２，５"), (true, Some(2.5)))
  assert_eq(ni.text(), "2.5")

  ni.set_bounds(Some(10.0), Some(20.0))
  assert_eq(ni.commit(), Some(10.0))
  assert_eq(ni.text(), "10")
  assert_eq(ni.handle_key("PageUp"), (true, Some(20.0), false))
  assert_eq(ni.can_step(true), false)

  let st = @state.StepperModel::new(value=99.0, min=0.0, max=100.0, step=5.0)
  assert_eq(st.increment(), Some(100.0))
  assert_eq(st.handle_key("Home"), (true, Some(0.0)))
  assert_eq(st.handle_key("End"), (true, Some(100.0)))
  assert_eq(@state.stepper_press_next(0.1, 0.0, 1.0, 0.2), 0.3)
}

///|
test "element-models/slider: single & range non-crossing thumbs, drag & keyboard" {
  let single = @state.SliderModel::new(
    value=Single(40.0),
    min=0.0,
    max=100.0,
    step=5.0,
  )
  assert_eq(single.handle_key("ArrowRight"), (true, Some(Single(45.0))))
  assert_eq(single.handle_key("PageUp"), (true, Some(Single(55.0))))
  assert_eq(single.handle_key("Home"), (true, Some(Single(0.0))))
  assert_eq(single.handle_key("End"), (true, Some(Single(100.0))))
  assert_eq(single.press_at_fraction(0.24), Some(Single(25.0)))

  let range = @state.SliderModel::new(
    value=Range(30.0, 70.0),
    min=0.0,
    max=100.0,
    step=1.0,
  )
  // Start thumb cannot pass end thumb (70).
  assert_eq(range.drag_to_fraction(0.9, thumb=Start), Some(Range(70.0, 70.0)))
  assert_eq(range.end_drag(), Some(Range(70.0, 70.0)))
  assert_eq(range.ax_range(Start), (0.0, 70.0))
  assert_eq(range.ax_range(End), (70.0, 100.0))
  assert_eq(
    @state.SliderValue::from_json([Json::number(10.0), Json::number(80.0)]),
    Ok(Range(10.0, 80.0)),
  )
}

///|
test "element-models/date, calendar, time_field & date_picker" {
  let d = @state.CalDate::parse("2025-08-01").unwrap()
  assert_eq(@state.CalDate::from_days(d.days()), d)
  assert_eq(d.weekday(), 5)
  assert_eq(@state.CalDate::parse("1970-01-01").unwrap().days(), 0)
  assert_eq(@state.CalDate::from_days(-1).iso(), "1969-12-31")
  assert_eq(@state.calendar_weeks(d, 0).length(), 6)
  assert_eq(@state.calendar_weeks(d, 1).length(), 5)

  let matcher = @state.DateMatcher::from_json([
    Json::number(0.0),
    Json::number(6.0),
  ]).unwrap()
  let cal = @state.CalendarModel::new(
    value=Range(None, None),
    today=Some(@state.CalDate::new(2026, 3, 1)),
    config={
      ..@state.CalendarModelConfig::default(),
      range: true,
      disabled_matcher: Some(matcher),
    },
  )
  // 2026-03-01 is Sunday -> disabled
  assert_true(cal.disabled(@state.CalDate::new(2026, 3, 1)))
  assert_eq(cal.pick(@state.CalDate::new(2026, 3, 2)), None) // half range
  assert_eq(
    cal.pick(@state.CalDate::new(2026, 3, 5)),
    Some(
      @state.CalendarDate::Range(
        Some(@state.CalDate::new(2026, 3, 2)),
        Some(@state.CalDate::new(2026, 3, 5)),
      ),
    ),
  )
  let marks = cal.shown().marks(@state.CalDate::new(2026, 3, 3))
  assert_true(marks.selected && marks.middle && !marks.start && !marks.end)

  // Keyboard navigation + views
  assert_eq(cal.toggle_mode(Years), Years)
  assert_true(cal.year_page_years().length() > 0)
  cal.select_year(2028)
  cal.select_month(5)
  assert_eq(cal.page(), @state.CalDate::new(2028, 5, 1))
  let (_, _) = cal.handle_key("ArrowDown")
  assert_true(cal.cursor is Some(_))

  // SegmentEditor (TimeField)
  let ed = @state.SegmentEditor::new(@state.TimeOfDay::new(9, 30), Minute, H23)
  assert_true(ed.input_digit(1))
  assert_eq(ed.segment(), Hour)
  assert_true(ed.input_digit(4))
  assert_eq((ed.time(), ed.segment()), (@state.TimeOfDay::new(14, 30), Minute))
  ed.set_format(Second, H12)
  assert_eq(ed.label(Period), "PM")
  assert_eq(ed.time().shown(Second, H12), "02:30:00 PM")

  // DatePickerModel
  let dp = @state.DatePickerModel::new(
    today=Some(@state.CalDate::new(2026, 2, 10)),
    time_precision=Some(Minute),
    cleanable=true,
    presets=[
      {
        label: "Noon",
        value: Single(@state.DateAt::parse("2026-02-15T12:00")),
      },
    ],
  )
  assert_true(dp.set_open(true))
  assert_true(dp.pick_date(@state.CalDate::new(2026, 2, 20)) is Some(_))
  // Still open because edits_time=true
  assert_true(dp.open)
  let updated = dp.apply_time(@state.TimeOfDay::new(15, 45))
  assert_eq(
    updated.unwrap().to_json(Some(Minute)),
    Json::string("2026-02-20T15:45"),
  )
  assert_eq(dp.display_text(), Some("2026/02/20 15:45"))
  assert_true(dp.apply_preset(0) is Some(_))
  assert_false(dp.open)
}

///|
test "element-models/carousel, pagination, resizable, scroll_watch, scrollbar, timer, toast" {
  // Carousel
  let tr = @state.CarouselTrack::new(5, 100.0, 0.0, 300.0)
  assert_eq(tr.snaps, [0.0, 100.0, 200.0, 200.0, 200.0])
  assert_eq(tr.first_at(4), 2)
  assert_eq(tr.release(5, 0, 40.0, 600.0), Some(1))
  assert_eq(tr.rubber(-100.0), -35.0)
  let car = @state.CarouselModel::new(count=5, looping=true, track=tr)
  assert_eq(car.next(), Some(1))
  assert_eq(car.handle_key("End"), (true, Some(2)))

  // Pagination
  assert_eq(@state.pagination_items(1, 1, 7), [])
  assert_eq(@state.pagination_items(5, 10, 7), [
    @state.Page(1),
    @state.Ellipsis(2, 3),
    @state.Page(3),
    @state.Page(4),
    @state.Page(5),
    @state.Page(6),
    @state.Page(7),
    @state.Ellipsis(8, 10),
    @state.Page(10),
  ])
  let pg = @state.PaginationModel::new(page=1, total_pages=4)
  assert_false(pg.can_prev())
  assert_eq(pg.next(), Some(2))

  // Resizable
  let rm = @state.ResizableModel::new(default_sizes="1,1", min=0.5)
  assert_eq(rm.drag(-300.0, 300.0), Some("0.5,1.5"))

  // ScrollState & Scrollbar
  let sb = @state.ScrollbarModel::new(rail_length=100.0, min_thumb_length=10.0)
  let s0 = @state.ScrollState::new(
    offset_y=0.0,
    content_height=400.0,
    viewport_height=100.0,
  )
  sb.on_scroll(s0, 0.0)
  assert_eq(sb.thumb(), 25.0)
  sb.on_scroll({ ..s0, offset_y: 150.0, }, 100.0)
  assert_eq(sb.position(), 37.5)
  assert_true(sb.shown())
  assert_false(sb.tick(1000.0))
  assert_true(sb.tick(2100.0))
  assert_false(sb.shown())

  // TimerBook, Countdown, ToastQueue
  let book = @state.TimerBook::new()
  let now = Ref(0.0)
  book.set_clock(() => now.val)
  let tq = @state.ToastQueue::new(book~)
  tq.push("a", timeout_ms=1000.0)
  now.val = 400.0
  tq.set_paused("a", true)
  assert_eq(book.wait_ms(400.0), None)
  now.val = 5000.0
  assert_eq(tq.tick(5000.0), [])
  tq.set_paused("a", false)
  assert_eq(book.wait_ms(5000.0), Some(600.0))
  now.val = 5600.0
  assert_eq(tq.tick(5600.0), ["a"])
  assert_eq(@state.toast_stack_heights([40.0, 50.0], 10.0, 12.0), (62.0, 100.0))
  assert_eq(@state.toast_swipe_direction("bottom", "end"), "right")
}
