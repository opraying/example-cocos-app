///|
/// Headless calendar model (`CalendarModel`) supporting days/months/years views,
/// single and range picking, disabled matchers, and WAI-ARIA keyboard navigation.

///|
pub const CALENDAR_YEARS_PER_PAGE : Int32 = 20

///|
pub const CALENDAR_WEEKS : Int32 = 6

///|
#derive(Eq, Debug)
pub(all) enum CalendarMode {
  Days
  Months
  Years
}

///|
pub(all) struct CalendarModelConfig {
  number_of_months : Int32
  first_day_of_week : Int32
  disabled_matcher : DateMatcher?
  year_range : (Int32, Int32)?
  range : Bool
}

///|
pub fn CalendarModelConfig::default() -> CalendarModelConfig {
  {
    number_of_months: 1,
    first_day_of_week: 0,
    disabled_matcher: None,
    year_range: None,
    range: false,
  }
}

///|
pub struct CalendarModel {
  mut shown : CalendarDate
  mut mode : CalendarMode
  mut page : CalDate
  mut year_page : Int32
  today : CalDate?
  mut cursor : CalDate?
  config : CalendarModelConfig
}

///|
pub fn CalendarModel::new(
  value~ : CalendarDate = Single(None),
  today~ : CalDate? = None,
  config~ : CalendarModelConfig = CalendarModelConfig::default(),
) -> CalendarModel {
  let shown = value.shaped(config.range)
  let anchor = match shown.start() {
    Some(d) => d
    None =>
      match today {
        Some(t) => t
        None => { year: 2026, month: 1, day: 1, }
      }
  }
  let page = anchor.first_of_month()
  {
    shown,
    mode: Days,
    page,
    year_page: page.year - page.year % CALENDAR_YEARS_PER_PAGE,
    today,
    cursor: None,
    config,
  }
}

///|
pub fn CalendarModel::shown(self : CalendarModel) -> CalendarDate {
  self.shown
}

///|
pub fn CalendarModel::mode(self : CalendarModel) -> CalendarMode {
  self.mode
}

///|
pub fn CalendarModel::page(self : CalendarModel) -> CalDate {
  self.page
}

///|
pub fn CalendarModel::year_page(self : CalendarModel) -> Int32 {
  self.year_page
}

///|
fn CalendarModel::sync_cursor_to_page(self : CalendarModel) -> Unit {
  match self.cursor {
    Some(d) if !self.shows(d) => self.cursor = None
    _ => ()
  }
}

///|
pub fn CalendarModel::show(self : CalendarModel, value : CalendarDate) -> Unit {
  self.shown = value.shaped(self.config.range)
  match self.shown.start() {
    Some(start) => {
      self.page = start.first_of_month()
      self.sync_cursor_to_page()
    }
    None => ()
  }
}

///|
pub fn CalendarModel::years_range(self : CalendarModel) -> (Int32, Int32) {
  match self.config.year_range {
    Some(r) => r
    None => {
      let year = match self.today {
        Some(t) => t.year
        None => self.page.year
      }
      (year - 50, year + 50)
    }
  }
}

///|
pub fn CalendarModel::toggle_mode(
  self : CalendarModel,
  opens : CalendarMode,
) -> CalendarMode {
  let next = if self.mode == opens { Days } else { opens }
  if next == Years {
    let (start, end) = self.years_range()
    let hi = if end > start { end - 1 } else { start }
    let year = self.page.year.clamp(min=start, max=hi)
    self.year_page = start +
      (year - start) / CALENDAR_YEARS_PER_PAGE * CALENDAR_YEARS_PER_PAGE
  }
  self.mode = next
  next
}

///|
pub fn CalendarModel::set_mode(
  self : CalendarModel,
  mode : CalendarMode,
) -> Unit {
  if mode == Years {
    let (start, end) = self.years_range()
    let hi = if end > start { end - 1 } else { start }
    let year = self.page.year.clamp(min=start, max=hi)
    self.year_page = start +
      (year - start) / CALENDAR_YEARS_PER_PAGE * CALENDAR_YEARS_PER_PAGE
  }
  self.mode = mode
}

///|
pub fn CalendarModel::select_month(self : CalendarModel, month : Int32) -> Unit {
  let m = month.max(1).min(12)
  self.page = { year: self.page.year, month: m, day: 1, }
  self.sync_cursor_to_page()
  self.mode = Days
}

///|
pub fn CalendarModel::select_year(self : CalendarModel, year : Int32) -> Unit {
  self.page = { year, month: self.page.month, day: 1, }
  self.sync_cursor_to_page()
  self.mode = Days
}

///|
pub fn CalendarModel::prev_page(self : CalendarModel) -> Unit {
  match self.mode {
    Days => {
      self.page = self.page.add_months(-1)
      self.sync_cursor_to_page()
    }
    Months => ()
    Years => {
      let (start, _) = self.years_range()
      if self.year_page > start {
        self.year_page -= CALENDAR_YEARS_PER_PAGE
      }
    }
  }
}

///|
pub fn CalendarModel::next_page(self : CalendarModel) -> Unit {
  match self.mode {
    Days => {
      self.page = self.page.add_months(1)
      self.sync_cursor_to_page()
    }
    Months => ()
    Years => {
      let (_, end) = self.years_range()
      if self.year_page + CALENDAR_YEARS_PER_PAGE < end {
        self.year_page += CALENDAR_YEARS_PER_PAGE
      }
    }
  }
}

///|
pub fn CalendarModel::year_page_years(self : CalendarModel) -> Array[Int32] {
  let (_, end) = self.years_range()
  let out : Array[Int32] = []
  for i in 0..<CALENDAR_YEARS_PER_PAGE {
    let y = self.year_page + i
    if y < end {
      out.push(y)
    }
  }
  out
}

///|
pub fn CalendarModel::months_count(self : CalendarModel) -> Int32 {
  self.config.number_of_months.max(1)
}

///|
pub fn CalendarModel::first_day_of_week(self : CalendarModel) -> Int32 {
  (self.config.first_day_of_week % 7 + 7) % 7
}

///|
pub fn CalendarModel::disabled(self : CalendarModel, day : CalDate) -> Bool {
  match self.config.disabled_matcher {
    None => false
    Some(m) => m.matched(day)
  }
}

///|
pub fn CalendarModel::shows(self : CalendarModel, day : CalDate) -> Bool {
  let first = self.page
  let last = first.add_months(self.months_count())
  day >= first && day < last
}

///|
pub fn CalendarModel::stop(self : CalendarModel) -> CalDate {
  match self.cursor {
    Some(d) if self.shows(d) => return d
    _ => ()
  }
  let page = self.page
  let last = page.add_months(self.months_count())
  let shown = (d : CalDate) => d >= page && d < last
  match self.shown.start() {
    Some(d) if shown(d) => return d
    _ => ()
  }
  match self.today {
    Some(t) if shown(t) => t
    _ => page
  }
}

///|
pub fn CalendarModel::focus_days(self : CalendarModel) -> CalDate {
  let d = self.stop()
  self.cursor = Some(d)
  d
}

///|
pub fn CalendarModel::move_to(self : CalendarModel, day : CalDate) -> Unit {
  if !self.shows(day) {
    let first = self.page
    let month = day.first_of_month()
    let months = self.months_count()
    self.page = if day < first {
      month
    } else {
      month.add_months(-(months - 1))
    }
  }
  self.cursor = Some(day)
}

///|
/// Pick `day`. Returns `Some(complete_value)` when a complete selection was made.
pub fn CalendarModel::pick(
  self : CalendarModel,
  day : CalDate,
) -> CalendarDate? {
  if self.disabled(day) {
    return None
  }
  let next = self.shown.picked(day)
  self.show(next)
  if next.is_complete() {
    Some(next)
  } else {
    None
  }
}

///|
/// Handle keyboard navigation on the day grid. Returns `(handled, complete_picked)`.
pub fn CalendarModel::handle_key(
  self : CalendarModel,
  key : String,
  shift~ : Bool = false,
  rtl~ : Bool = false,
) -> (Bool, CalendarDate?) {
  let first_day = self.first_day_of_week()
  let from = self.stop()
  let back = (from.weekday() + 7 - first_day) % 7
  let eff_key = if rtl {
    match key {
      "ArrowLeft" => "ArrowRight"
      "ArrowRight" => "ArrowLeft"
      _ => key
    }
  } else {
    key
  }
  let target = match eff_key {
    "ArrowLeft" => from.add_days(-1)
    "ArrowRight" => from.add_days(1)
    "ArrowUp" => from.add_days(-7)
    "ArrowDown" => from.add_days(7)
    "Home" => from.add_days(-back)
    "End" => from.add_days(6 - back)
    "PageUp" => from.add_months(if shift { -12 } else { -1 })
    "PageDown" => from.add_months(if shift { 12 } else { 1 })
    "Shift+PageUp" => from.add_months(-12)
    "Shift+PageDown" => from.add_months(12)
    "Enter" | " " | "Space" => return (true, self.pick(from))
    _ => return (false, None)
  }
  self.move_to(target)
  (true, None)
}

///|
pub fn CalendarModel::month_weeks(
  self : CalendarModel,
  offset~ : Int32 = 0,
) -> Array[Array[CalDate]] {
  calendar_weeks(self.page.add_months(offset), self.first_day_of_week())
}
