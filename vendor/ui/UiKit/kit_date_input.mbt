/// - **Overlay**: builder-values — Headless calendar, range calendar, date field, number field, OTP field, avatar, meter, and separator parts (`native + js`).

// ---------------------------------------------------------------------------
// CalendarDate & Calendar / RangeCalendar
// ---------------------------------------------------------------------------

///|
/// Pure calendar date value (`year`, `month` 1..12, `day` 1..31).
#derive(Eq, Debug)
pub(all) struct CalendarDate {
  year : Int32
  month : Int32
  day : Int32
}

///|
/// Return whether `year` is a Gregorian leap year.
pub fn CalendarDate::is_leap_year(year : Int32) -> Bool {
  (year % 4 == 0 && year % 100 != 0) || year % 400 == 0
}

///|
/// Return the number of days in `(year, month)` (`month` 1..12).
pub fn CalendarDate::days_in_month(year : Int32, month : Int32) -> Int32 {
  match month {
    1 | 3 | 5 | 7 | 8 | 10 | 12 => 31
    4 | 6 | 9 | 11 => 30
    2 => if CalendarDate::is_leap_year(year) { 29 } else { 28 }
    _ => 30
  }
}

///|
/// Construct a clamped `CalendarDate(year, month, day)`.
pub fn CalendarDate::make(
  year : Int32,
  month : Int32,
  day : Int32,
) -> CalendarDate {
  let m = if month < 1 { 1 } else if month > 12 { 12 } else { month }
  let max_d = CalendarDate::days_in_month(year, m)
  let d = if day < 1 { 1 } else if day > max_d { max_d } else { day }
  { year, month: m, day: d, }
}

///|
/// Compare two `CalendarDate` values (`-1`, `0`, or `1`).
pub fn CalendarDate::compare(
  self : CalendarDate,
  other : CalendarDate,
) -> Int32 {
  if self.year != other.year {
    if self.year < other.year {
      -1
    } else {
      1
    }
  } else if self.month != other.month {
    if self.month < other.month {
      -1
    } else {
      1
    }
  } else if self.day != other.day {
    if self.day < other.day {
      -1
    } else {
      1
    }
  } else {
    0
  }
}

///|
/// Return day of week (`0` = Sunday .. `6` = Saturday) using Sakamoto's algorithm.
pub fn CalendarDate::day_of_week(self : CalendarDate) -> Int32 {
  let t : Array[Int32] = [0, 3, 2, 5, 0, 3, 5, 1, 4, 6, 2, 4]
  let y = if self.month < 3 { self.year - 1 } else { self.year }
  let raw = (y + y / 4 - y / 100 + y / 400 + t[self.month - 1] + self.day) % 7
  if raw < 0 {
    raw + 7
  } else {
    raw
  }
}

///|
/// Return a new `CalendarDate` shifted by `delta` days (positive or negative).
pub fn CalendarDate::add_days(
  self : CalendarDate,
  delta : Int32,
) -> CalendarDate {
  let mut y = self.year
  let mut m = self.month
  let mut d = self.day + delta
  while d > CalendarDate::days_in_month(y, m) {
    d -= CalendarDate::days_in_month(y, m)
    m += 1
    if m > 12 {
      m = 1
      y += 1
    }
  }
  while d < 1 {
    m -= 1
    if m < 1 {
      m = 12
      y -= 1
    }
    d += CalendarDate::days_in_month(y, m)
  }
  { year: y, month: m, day: d, }
}

///|
/// Return a new `CalendarDate` shifted by `delta` months, clamping `day` to the target month's length.
pub fn CalendarDate::add_months(
  self : CalendarDate,
  delta : Int32,
) -> CalendarDate {
  let total = self.year * 12 + (self.month - 1) + delta
  let mut y = total / 12
  let mut m0 = total % 12
  if m0 < 0 {
    m0 += 12
    y -= 1
  }
  CalendarDate::make(y, m0 + 1, self.day)
}

///|
fn pad2_i32(v : Int32) -> String {
  if v < 10 && v >= 0 {
    "0" + v.to_string()
  } else {
    v.to_string()
  }
}

///|
fn pad4_i32(v : Int32) -> String {
  let s = v.to_string()
  if s.length() >= 4 {
    s
  } else {
    let mut out = s
    while out.length() < 4 {
      out = "0" + out
    }
    out
  }
}

///|
/// Format `self` as ISO-8601 `"YYYY-MM-DD"`.
pub fn CalendarDate::format_iso(self : CalendarDate) -> String {
  pad4_i32(self.year) + "-" + pad2_i32(self.month) + "-" + pad2_i32(self.day)
}

///|
fn parse_int_digits(s : String) -> Int32? {
  if s.is_empty() {
    return None
  }
  let mut acc = 0
  for ch in s {
    let code = ch.to_int()
    if code < 48 || code > 57 {
      return None
    }
    acc = acc * 10 + (code - 48)
  }
  Some(acc)
}

///|
/// Parse an ISO-8601 `"YYYY-MM-DD"` string into a `CalendarDate`, returning `None` if invalid.
pub fn CalendarDate::parse_iso(raw : String) -> CalendarDate? {
  let parts : Array[String] = []
  for seg in raw.split("-") {
    parts.push(seg.to_owned())
  }
  if parts.length() != 3 {
    return None
  }
  match
    (
      parse_int_digits(parts[0]),
      parse_int_digits(parts[1]),
      parse_int_digits(parts[2]),
    ) {
    (Some(y), Some(m), Some(d)) =>
      if m >= 1 && m <= 12 && d >= 1 && d <= CalendarDate::days_in_month(y, m) {
        Some({ year: y, month: m, day: d, })
      } else {
        None
      }
    _ => None
  }
}

///|
/// Build the 6-week (or 4-6 week) month grid of `CalendarDate` rows starting on `week_starts_on` (`0` = Sunday, `1` = Monday).
pub fn calendar_month_grid(
  year~ : Int32,
  month~ : Int32,
  week_starts_on~ : Int32 = 0,
) -> Array[Array[CalendarDate]] {
  let first = CalendarDate::make(year, month, 1)
  let dow = first.day_of_week()
  let start_mod = (week_starts_on % 7 + 7) % 7
  let lead = (dow - start_mod + 7) % 7
  let grid_start = first.add_days(-lead)
  let days = CalendarDate::days_in_month(year, month)
  let total_cells = lead + days
  let weeks = (total_cells + 6) / 7
  let rows : Array[Array[CalendarDate]] = Array(capacity=weeks)
  for w in 0..<weeks {
    let row : Array[CalendarDate] = Array(capacity=7)
    for c in 0..<7 {
      row.push(grid_start.add_days(w * 7 + c))
    }
    rows.push(row)
  }
  rows
}

///|
/// Compute the next focused `CalendarDate` for keyboard navigation (`ArrowLeft`/`ArrowRight`/`ArrowUp`/`ArrowDown`/`Home`/`End`/`PageUp`/`PageDown`).
pub fn calendar_next_day(
  focused : CalendarDate,
  key : String,
  week_starts_on~ : Int32 = 0,
) -> CalendarDate? {
  match key {
    "ArrowLeft" => Some(focused.add_days(-1))
    "ArrowRight" => Some(focused.add_days(1))
    "ArrowUp" => Some(focused.add_days(-7))
    "ArrowDown" => Some(focused.add_days(7))
    "Home" => {
      let start_mod = (week_starts_on % 7 + 7) % 7
      let offset = (focused.day_of_week() - start_mod + 7) % 7
      Some(focused.add_days(-offset))
    }
    "End" => {
      let start_mod = (week_starts_on % 7 + 7) % 7
      let offset = (focused.day_of_week() - start_mod + 7) % 7
      Some(focused.add_days(6 - offset))
    }
    "PageUp" => Some(focused.add_months(-1))
    "PageDown" => Some(focused.add_months(1))
    _ => None
  }
}

///|
fn calendar_is_disabled(
  date : CalendarDate,
  min : CalendarDate?,
  max : CalendarDate?,
) -> Bool {
  match min {
    Some(lo) if date.compare(lo) < 0 => return true
    _ => ()
  }
  match max {
    Some(hi) if date.compare(hi) > 0 => return true
    _ => ()
  }
  false
}

///|
/// Headless parts handle for single-date `calendar`.
pub struct CalendarParts[Msg, R] {
  priv year : Int32
  priv month : Int32
  priv week_starts_on : Int32
  priv selected : CalendarDate?
  priv focused : CalendarDate
  priv min : CalendarDate?
  priv max : CalendarDate?
  priv on_select : (CalendarDate) -> Msg
  priv on_focus_change : (CalendarDate) -> Msg
  priv phantom : R?
}

///|
/// Return the computed month grid rows for this calendar view.
pub fn[Msg, R] CalendarParts::weeks(
  self : CalendarParts[Msg, R],
) -> Array[Array[CalendarDate]] {
  let _ = self.phantom
  calendar_month_grid(
    year=self.year,
    month=self.month,
    week_starts_on=self.week_starts_on,
  )
}

///|
/// Decorate the calendar root container with `role="application"` and month metadata.
pub fn[Msg, R] CalendarParts::root(
  self : CalendarParts[Msg, R],
  el : @Ui.ViewBuilder[Msg, R],
) -> @Ui.ViewBuilder[Msg, R] {
  el
  .attr("role", "application")
  .attr("data-year", self.year.to_string())
  .attr("data-month", self.month.to_string())
}

///|
/// Decorate the previous-month navigation button.
pub fn[Msg, R] CalendarParts::prev_month(
  self : CalendarParts[Msg, R],
  el : @Ui.ViewBuilder[Msg, R],
) -> @Ui.ViewBuilder[Msg, R] {
  el
  .attr("type", "button")
  .attr("aria-label", "Previous month")
  .on_click((self.on_focus_change)(self.focused.add_months(-1)))
}

///|
/// Decorate the next-month navigation button.
pub fn[Msg, R] CalendarParts::next_month(
  self : CalendarParts[Msg, R],
  el : @Ui.ViewBuilder[Msg, R],
) -> @Ui.ViewBuilder[Msg, R] {
  el
  .attr("type", "button")
  .attr("aria-label", "Next month")
  .on_click((self.on_focus_change)(self.focused.add_months(1)))
}

///|
/// Decorate the calendar grid container (`role="grid"`).
pub fn[Msg, R] CalendarParts::grid(
  self : CalendarParts[Msg, R],
  el : @Ui.ViewBuilder[Msg, R],
) -> @Ui.ViewBuilder[Msg, R] {
  ignore(self)
  el.attr("role", "grid")
}

///|
/// Decorate an individual calendar day cell button with selection, focus, disabled state, and keyboard day navigation.
pub fn[Msg, R] CalendarParts::day(
  self : CalendarParts[Msg, R],
  el : @Ui.ViewBuilder[Msg, R],
  date : CalendarDate,
) -> @Ui.ViewBuilder[Msg, R] {
  let is_selected = self.selected == Some(date)
  let is_focused = self.focused == date
  let is_outside = date.year != self.year || date.month != self.month
  let disabled = calendar_is_disabled(date, self.min, self.max)
  let base = el
    .attr("type", "button")
    .attr("role", "gridcell")
    .attr("data-date", date.format_iso())
    .attr("aria-selected", if is_selected { "true" } else { "false" })
    .attr("tabindex", if is_focused { "0" } else { "-1" })
    .attr("data-outside-month", if is_outside { "true" } else { "false" })
    .bool_attr("disabled", disabled)
  if disabled {
    base
  } else {
    let on_select = self.on_select
    let on_focus = self.on_focus_change
    let wso = self.week_starts_on
    let min_d = self.min
    let max_d = self.max
    base
    .on_click(on_select(date))
    .on_key_down(
      fn(key) {
        if key == "Enter" || key == " " {
          Some(on_select(date))
        } else {
          match calendar_next_day(date, key, week_starts_on=wso) {
            Some(next) =>
              if !calendar_is_disabled(next, min_d, max_d) {
                Some(on_focus(next))
              } else {
                None
              }
            None => None
          }
        }
      },
      prevent_default=true,
    )
  }
}

///|
/// Render a headless accessible single-date `calendar`.
pub fn[Props, Msg, R] calendar(
  h : @Ui.ViewCtx[Props],
  year~ : Int32,
  month~ : Int32,
  selected? : CalendarDate,
  focused? : CalendarDate,
  min? : CalendarDate,
  max? : CalendarDate,
  week_starts_on~ : Int32 = 0,
  on_select~ : (CalendarDate) -> Msg,
  on_focus_change~ : (CalendarDate) -> Msg,
  view~ : (CalendarParts[Msg, R]) -> @Ui.ViewNode[Msg, R],
) -> @Ui.ViewNode[Msg, R] {
  ignore(h)
  let focus_date = match focused {
    Some(d) => d
    None =>
      match selected {
        Some(s) => s
        None => CalendarDate::make(year, month, 1)
      }
  }
  view({
    year,
    month,
    week_starts_on,
    selected,
    focused: focus_date,
    min,
    max,
    on_select,
    on_focus_change,
    phantom: None,
  })
}

///|
/// Selected start/end date range used by `range_calendar`.
#derive(Eq, Debug)
pub(all) struct DateRange {
  start : CalendarDate?
  end : CalendarDate?
}

///|
/// Advance a `DateRange` selection when the user picks `clicked` (swapping start/end if reversed).
pub fn range_calendar_select(
  current : DateRange,
  clicked : CalendarDate,
) -> DateRange {
  match (current.start, current.end) {
    (None, _) | (Some(_), Some(_)) => { start: Some(clicked), end: None, }
    (Some(s), None) =>
      if clicked.compare(s) < 0 {
        { start: Some(clicked), end: Some(s), }
      } else {
        { start: Some(s), end: Some(clicked), }
      }
  }
}

///|
/// Headless parts handle for `range_calendar`.
pub struct RangeCalendarParts[Msg, R] {
  priv year : Int32
  priv month : Int32
  priv week_starts_on : Int32
  priv range : DateRange
  priv focused : CalendarDate
  priv min : CalendarDate?
  priv max : CalendarDate?
  priv on_range_change : (DateRange) -> Msg
  priv on_focus_change : (CalendarDate) -> Msg
  priv phantom : R?
}

///|
/// Return the computed month grid rows for this range calendar.
pub fn[Msg, R] RangeCalendarParts::weeks(
  self : RangeCalendarParts[Msg, R],
) -> Array[Array[CalendarDate]] {
  let _ = self.phantom
  calendar_month_grid(
    year=self.year,
    month=self.month,
    week_starts_on=self.week_starts_on,
  )
}

///|
/// Decorate the range calendar root container.
pub fn[Msg, R] RangeCalendarParts::root(
  self : RangeCalendarParts[Msg, R],
  el : @Ui.ViewBuilder[Msg, R],
) -> @Ui.ViewBuilder[Msg, R] {
  el
  .attr("role", "application")
  .attr("data-year", self.year.to_string())
  .attr("data-month", self.month.to_string())
}

///|
/// Decorate the range calendar grid container (`role="grid"`, `aria-multiselectable="true"`).
pub fn[Msg, R] RangeCalendarParts::grid(
  self : RangeCalendarParts[Msg, R],
  el : @Ui.ViewBuilder[Msg, R],
) -> @Ui.ViewBuilder[Msg, R] {
  ignore(self)
  el.attr("role", "grid").attr("aria-multiselectable", "true")
}

///|
/// Decorate a range calendar day cell with range-start, range-end, and in-range data attributes.
pub fn[Msg, R] RangeCalendarParts::day(
  self : RangeCalendarParts[Msg, R],
  el : @Ui.ViewBuilder[Msg, R],
  date : CalendarDate,
) -> @Ui.ViewBuilder[Msg, R] {
  let is_start = self.range.start == Some(date)
  let is_end = self.range.end == Some(date)
  let in_range = match (self.range.start, self.range.end) {
    (Some(s), Some(e)) => date.compare(s) >= 0 && date.compare(e) <= 0
    _ => is_start
  }
  let disabled = calendar_is_disabled(date, self.min, self.max)
  let base = el
    .attr("type", "button")
    .attr("role", "gridcell")
    .attr("data-date", date.format_iso())
    .attr("aria-selected", if in_range { "true" } else { "false" })
    .attr("data-range-start", if is_start { "true" } else { "false" })
    .attr("data-range-end", if is_end { "true" } else { "false" })
    .attr("data-in-range", if in_range { "true" } else { "false" })
    .attr("tabindex", if self.focused == date { "0" } else { "-1" })
    .bool_attr("disabled", disabled)
  if disabled {
    base
  } else {
    let next_range = range_calendar_select(self.range, date)
    let on_range = self.on_range_change
    let on_focus = self.on_focus_change
    let wso = self.week_starts_on
    let min_d = self.min
    let max_d = self.max
    base
    .on_click(on_range(next_range))
    .on_key_down(
      fn(key) {
        if key == "Enter" || key == " " {
          Some(on_range(next_range))
        } else {
          match calendar_next_day(date, key, week_starts_on=wso) {
            Some(next) =>
              if !calendar_is_disabled(next, min_d, max_d) {
                Some(on_focus(next))
              } else {
                None
              }
            None => None
          }
        }
      },
      prevent_default=true,
    )
  }
}

///|
/// Render a headless accessible `range_calendar`.
pub fn[Props, Msg, R] range_calendar(
  h : @Ui.ViewCtx[Props],
  year~ : Int32,
  month~ : Int32,
  range~ : DateRange,
  focused? : CalendarDate,
  min? : CalendarDate,
  max? : CalendarDate,
  week_starts_on~ : Int32 = 0,
  on_range_change~ : (DateRange) -> Msg,
  on_focus_change~ : (CalendarDate) -> Msg,
  view~ : (RangeCalendarParts[Msg, R]) -> @Ui.ViewNode[Msg, R],
) -> @Ui.ViewNode[Msg, R] {
  ignore(h)
  let focus_date = match focused {
    Some(d) => d
    None =>
      match range.start {
        Some(s) => s
        None => CalendarDate::make(year, month, 1)
      }
  }
  view({
    year,
    month,
    week_starts_on,
    range,
    focused: focus_date,
    min,
    max,
    on_range_change,
    on_focus_change,
    phantom: None,
  })
}

// ---------------------------------------------------------------------------
// DateField
// ---------------------------------------------------------------------------

///|
fn clamp_calendar_date(
  date : CalendarDate,
  min : CalendarDate?,
  max : CalendarDate?,
) -> CalendarDate {
  let d1 = match min {
    Some(lo) if date.compare(lo) < 0 => lo
    _ => date
  }
  match max {
    Some(hi) if d1.compare(hi) > 0 => hi
    _ => d1
  }
}

///|
/// Headless parts handle for segmented `date_field`.
pub struct DateFieldParts[Msg, R] {
  priv value : CalendarDate
  priv min : CalendarDate?
  priv max : CalendarDate?
  priv disabled : Bool
  priv on_change : (CalendarDate) -> Msg
  priv phantom : R?
}

///|
/// Decorate the date field root group (`role="group"`).
pub fn[Msg, R] DateFieldParts::root(
  self : DateFieldParts[Msg, R],
  el : @Ui.ViewBuilder[Msg, R],
) -> @Ui.ViewBuilder[Msg, R] {
  let _ = self.phantom
  el
  .attr("role", "group")
  .attr("data-value", self.value.format_iso())
  .attr("aria-disabled", if self.disabled { "true" } else { "false" })
}

///|
/// Decorate the year spinbutton segment with `ArrowUp`/`ArrowDown` stepping.
pub fn[Msg, R] DateFieldParts::year(
  self : DateFieldParts[Msg, R],
  el : @Ui.ViewBuilder[Msg, R],
) -> @Ui.ViewBuilder[Msg, R] {
  let b = el
    .attr("role", "spinbutton")
    .attr("aria-label", "Year")
    .attr("aria-valuenow", self.value.year.to_string())
    .attr("tabindex", if self.disabled { "-1" } else { "0" })
  if self.disabled {
    b
  } else {
    let cur = self.value
    let lo = self.min
    let hi = self.max
    let cb = self.on_change
    b.on_key_down(
      fn(key) {
        if key == "ArrowUp" {
          Some(
            cb(
              clamp_calendar_date(
                CalendarDate::make(cur.year + 1, cur.month, cur.day),
                lo,
                hi,
              ),
            ),
          )
        } else if key == "ArrowDown" {
          Some(
            cb(
              clamp_calendar_date(
                CalendarDate::make(cur.year - 1, cur.month, cur.day),
                lo,
                hi,
              ),
            ),
          )
        } else {
          None
        }
      },
      prevent_default=true,
    )
  }
}

///|
/// Decorate the month spinbutton segment (`1..12`) with wrapping `ArrowUp`/`ArrowDown` stepping.
pub fn[Msg, R] DateFieldParts::month(
  self : DateFieldParts[Msg, R],
  el : @Ui.ViewBuilder[Msg, R],
) -> @Ui.ViewBuilder[Msg, R] {
  let b = el
    .attr("role", "spinbutton")
    .attr("aria-label", "Month")
    .attr("aria-valuemin", "1")
    .attr("aria-valuemax", "12")
    .attr("aria-valuenow", self.value.month.to_string())
    .attr("tabindex", if self.disabled { "-1" } else { "0" })
  if self.disabled {
    b
  } else {
    let cur = self.value
    let lo = self.min
    let hi = self.max
    let cb = self.on_change
    b.on_key_down(
      fn(key) {
        if key == "ArrowUp" {
          let next_m = if cur.month >= 12 { 1 } else { cur.month + 1 }
          Some(
            cb(
              clamp_calendar_date(
                CalendarDate::make(cur.year, next_m, cur.day),
                lo,
                hi,
              ),
            ),
          )
        } else if key == "ArrowDown" {
          let next_m = if cur.month <= 1 { 12 } else { cur.month - 1 }
          Some(
            cb(
              clamp_calendar_date(
                CalendarDate::make(cur.year, next_m, cur.day),
                lo,
                hi,
              ),
            ),
          )
        } else {
          None
        }
      },
      prevent_default=true,
    )
  }
}

///|
/// Decorate the day spinbutton segment (`1..days_in_month`) with wrapping `ArrowUp`/`ArrowDown` stepping.
pub fn[Msg, R] DateFieldParts::day(
  self : DateFieldParts[Msg, R],
  el : @Ui.ViewBuilder[Msg, R],
) -> @Ui.ViewBuilder[Msg, R] {
  let max_d = CalendarDate::days_in_month(self.value.year, self.value.month)
  let b = el
    .attr("role", "spinbutton")
    .attr("aria-label", "Day")
    .attr("aria-valuemin", "1")
    .attr("aria-valuemax", max_d.to_string())
    .attr("aria-valuenow", self.value.day.to_string())
    .attr("tabindex", if self.disabled { "-1" } else { "0" })
  if self.disabled {
    b
  } else {
    let cur = self.value
    let lo = self.min
    let hi = self.max
    let cb = self.on_change
    b.on_key_down(
      fn(key) {
        if key == "ArrowUp" {
          let next_d = if cur.day >= max_d { 1 } else { cur.day + 1 }
          Some(
            cb(
              clamp_calendar_date(
                CalendarDate::make(cur.year, cur.month, next_d),
                lo,
                hi,
              ),
            ),
          )
        } else if key == "ArrowDown" {
          let next_d = if cur.day <= 1 { max_d } else { cur.day - 1 }
          Some(
            cb(
              clamp_calendar_date(
                CalendarDate::make(cur.year, cur.month, next_d),
                lo,
                hi,
              ),
            ),
          )
        } else {
          None
        }
      },
      prevent_default=true,
    )
  }
}

///|
/// Render a headless segmented `date_field`.
pub fn[Props, Msg, R] date_field(
  h : @Ui.ViewCtx[Props],
  value~ : CalendarDate,
  on_change~ : (CalendarDate) -> Msg,
  min? : CalendarDate,
  max? : CalendarDate,
  disabled~ : Bool = false,
  view~ : (DateFieldParts[Msg, R]) -> @Ui.ViewNode[Msg, R],
) -> @Ui.ViewNode[Msg, R] {
  ignore(h)
  view({ value, min, max, disabled, on_change, phantom: None, })
}

// ---------------------------------------------------------------------------
// NumberField (step / clamp / hold)
// ---------------------------------------------------------------------------

///|
/// Step and clamp a numeric value by `delta * step` within optional `[min, max]` bounds.
pub fn number_field_step(
  value : Double,
  delta : Double,
  step~ : Double = 1.0,
  min? : Double,
  max? : Double,
) -> Double {
  let raw = value + delta * step
  let lo_clamped = match min {
    Some(lo) if raw < lo => lo
    _ => raw
  }
  match max {
    Some(hi) if lo_clamped > hi => hi
    _ => lo_clamped
  }
}

///|
/// Pure state machine for `number_field` supporting clamping, stepping, and press-and-hold repeating.
#derive(Eq, Debug)
pub struct NumberFieldState {
  priv value_val : Double
  priv step_val : Double
  priv min_val : Double?
  priv max_val : Double?
  priv holding_delta : Double?
}

///|
/// Initialize a clamped `NumberFieldState`.
pub fn NumberFieldState::make(
  value : Double,
  step~ : Double = 1.0,
  min? : Double,
  max? : Double,
) -> NumberFieldState {
  let clamped = number_field_step(value, 0.0, step~, min?, max?)
  {
    value_val: clamped,
    step_val: step,
    min_val: min,
    max_val: max,
    holding_delta: None,
  }
}

///|
/// Read the current numeric value.
pub fn NumberFieldState::value(self : NumberFieldState) -> Double {
  self.value_val
}

///|
/// Return whether a stepper button is currently held down.
pub fn NumberFieldState::is_holding(self : NumberFieldState) -> Bool {
  self.holding_delta is Some(_)
}

///|
/// Increment the value by `multiplier * step`, clamped to `[min, max]`.
pub fn NumberFieldState::step_up(
  self : NumberFieldState,
  multiplier~ : Double = 1.0,
) -> NumberFieldState {
  {
    ..self,
    value_val: number_field_step(
      self.value_val,
      multiplier,
      step=self.step_val,
      min?=self.min_val,
      max?=self.max_val,
    ),
  }
}

///|
/// Decrement the value by `multiplier * step`, clamped to `[min, max]`.
pub fn NumberFieldState::step_down(
  self : NumberFieldState,
  multiplier~ : Double = 1.0,
) -> NumberFieldState {
  self.step_up(multiplier=-multiplier)
}

///|
/// Begin a press-and-hold repeat in direction `delta` (`+1.0` or `-1.0`), applying one immediate step.
pub fn NumberFieldState::start_hold(
  self : NumberFieldState,
  delta : Double,
) -> NumberFieldState {
  let stepped = self.step_up(multiplier=delta)
  { ..stepped, holding_delta: Some(delta), }
}

///|
/// Advance one repeat tick while a stepper button is held down.
pub fn NumberFieldState::tick_hold(self : NumberFieldState) -> NumberFieldState {
  match self.holding_delta {
    Some(d) => self.step_up(multiplier=d)
    None => self
  }
}

///|
/// Stop an active press-and-hold repeat.
pub fn NumberFieldState::stop_hold(self : NumberFieldState) -> NumberFieldState {
  { ..self, holding_delta: None, }
}

///|
/// Set a new numeric value clamped to `[min, max]`.
pub fn NumberFieldState::set_clamped(
  self : NumberFieldState,
  next : Double,
) -> NumberFieldState {
  {
    ..self,
    value_val: number_field_step(
      next,
      0.0,
      step=self.step_val,
      min?=self.min_val,
      max?=self.max_val,
    ),
  }
}

///|
/// Headless parts handle for `number_field`.
pub struct NumberFieldParts[Msg, R] {
  priv value : Double
  priv step : Double
  priv min : Double?
  priv max : Double?
  priv disabled : Bool
  priv on_change : (Double) -> Msg
  priv phantom : R?
}

///|
/// Decorate the number field root wrapper (`role="group"`).
pub fn[Msg, R] NumberFieldParts::root(
  self : NumberFieldParts[Msg, R],
  el : @Ui.ViewBuilder[Msg, R],
) -> @Ui.ViewBuilder[Msg, R] {
  let _ = self.phantom
  el
  .attr("role", "group")
  .attr("aria-disabled", if self.disabled { "true" } else { "false" })
}

///|
/// Decorate the spinbutton input element with ARIA bounds and keyboard stepping (`ArrowUp`/`ArrowDown`/`PageUp`/`PageDown`/`Home`/`End`).
pub fn[Msg, R] NumberFieldParts::input(
  self : NumberFieldParts[Msg, R],
  el : @Ui.ViewBuilder[Msg, R],
) -> @Ui.ViewBuilder[Msg, R] {
  let mut b = el
    .attr("role", "spinbutton")
    .attr("aria-valuenow", self.value.to_string())
    .prop_str("value", self.value.to_string())
    .bool_attr("disabled", self.disabled)
  match self.min {
    Some(lo) => b = b.attr("aria-valuemin", lo.to_string())
    None => ()
  }
  match self.max {
    Some(hi) => b = b.attr("aria-valuemax", hi.to_string())
    None => ()
  }
  if self.disabled {
    b
  } else {
    let val = self.value
    let step = self.step
    let lo = self.min
    let hi = self.max
    let cb = self.on_change
    b.on_key_down(
      fn(key) {
        match key {
          "ArrowUp" =>
            Some(cb(number_field_step(val, 1.0, step~, min?=lo, max?=hi)))
          "ArrowDown" =>
            Some(cb(number_field_step(val, -1.0, step~, min?=lo, max?=hi)))
          "PageUp" =>
            Some(cb(number_field_step(val, 10.0, step~, min?=lo, max?=hi)))
          "PageDown" =>
            Some(cb(number_field_step(val, -10.0, step~, min?=lo, max?=hi)))
          "Home" => lo.map(cb)
          "End" => hi.map(cb)
          _ => None
        }
      },
      prevent_default=true,
    )
  }
}

///|
/// Decorate the increment stepper button.
pub fn[Msg, R] NumberFieldParts::increment(
  self : NumberFieldParts[Msg, R],
  el : @Ui.ViewBuilder[Msg, R],
) -> @Ui.ViewBuilder[Msg, R] {
  let at_max = match self.max {
    Some(hi) => self.value >= hi
    None => false
  }
  let inactive = self.disabled || at_max
  let b = el
    .attr("type", "button")
    .attr("aria-label", "Increment")
    .bool_attr("disabled", inactive)
  if inactive {
    b
  } else {
    b.on_click(
      (self.on_change)(
        number_field_step(
          self.value,
          1.0,
          step=self.step,
          min?=self.min,
          max?=self.max,
        ),
      ),
    )
  }
}

///|
/// Decorate the decrement stepper button.
pub fn[Msg, R] NumberFieldParts::decrement(
  self : NumberFieldParts[Msg, R],
  el : @Ui.ViewBuilder[Msg, R],
) -> @Ui.ViewBuilder[Msg, R] {
  let at_min = match self.min {
    Some(lo) => self.value <= lo
    None => false
  }
  let inactive = self.disabled || at_min
  let b = el
    .attr("type", "button")
    .attr("aria-label", "Decrement")
    .bool_attr("disabled", inactive)
  if inactive {
    b
  } else {
    b.on_click(
      (self.on_change)(
        number_field_step(
          self.value,
          -1.0,
          step=self.step,
          min?=self.min,
          max?=self.max,
        ),
      ),
    )
  }
}

///|
/// Render a headless accessible `number_field`.
pub fn[Props, Msg, R] number_field(
  h : @Ui.ViewCtx[Props],
  value~ : Double,
  on_change~ : (Double) -> Msg,
  step~ : Double = 1.0,
  min? : Double,
  max? : Double,
  disabled~ : Bool = false,
  view~ : (NumberFieldParts[Msg, R]) -> @Ui.ViewNode[Msg, R],
) -> @Ui.ViewNode[Msg, R] {
  ignore(h)
  view({ value, step, min, max, disabled, on_change, phantom: None, })
}

// ---------------------------------------------------------------------------
// OTPField
// ---------------------------------------------------------------------------

///|
fn otp_filter_chars(text : String, numeric_only : Bool) -> Array[Char] {
  let out : Array[Char] = []
  for ch in text {
    if numeric_only {
      let c = ch.to_int()
      if c >= 48 && c <= 57 {
        out.push(ch)
      }
    } else if ch != ' ' && ch != '\n' && ch != '\r' && ch != '\t' {
      out.push(ch)
    }
  }
  out
}

///|
/// Apply typed or pasted `text` into slot `index` of a `length`-slot OTP code.
/// Returns `(next_code, next_focus_index)`.
pub fn otp_apply_input(
  current : String,
  index : Int32,
  text : String,
  length : Int32,
  numeric_only~ : Bool = true,
) -> (String, Int32) {
  if length <= 0 {
    return ("", 0)
  }
  let slots : Array[Char?] = Array::make(length, None)
  let mut i = 0
  for ch in current {
    if i < length {
      slots[i] = Some(ch)
      i += 1
    }
  }
  let filtered = otp_filter_chars(text, numeric_only)
  let mut cursor = if index < 0 {
    0
  } else if index >= length {
    length - 1
  } else {
    index
  }
  for ch in filtered {
    if cursor < length {
      slots[cursor] = Some(ch)
      cursor += 1
    }
  }
  let buf = StringBuilder()
  for slot in slots {
    match slot {
      Some(ch) => buf.write_char(ch)
      None => ()
    }
  }
  let next_focus = if cursor >= length { length - 1 } else { cursor }
  (buf.to_string(), next_focus)
}

///|
/// Handle `Backspace` at `index` in an OTP code, returning `(next_code, next_focus_index)`.
pub fn otp_backspace(current : String, index : Int32) -> (String, Int32) {
  let chars : Array[Char] = []
  for ch in current {
    chars.push(ch)
  }
  if chars.is_empty() {
    return ("", 0)
  }
  let target = if index < chars.length() && index >= 0 {
    index
  } else if index > 0 && index - 1 < chars.length() {
    index - 1
  } else {
    chars.length() - 1
  }
  ignore(chars.remove(target))
  let buf = StringBuilder()
  for ch in chars {
    buf.write_char(ch)
  }
  let next_focus = if target > 0 { target - 1 } else { 0 }
  (buf.to_string(), next_focus)
}

///|
/// Headless parts handle for `otp_field`.
pub struct OtpFieldParts[Msg, R] {
  priv value : String
  priv length : Int32
  priv disabled : Bool
  priv numeric_only : Bool
  priv on_change : (String) -> Msg
  priv phantom : R?
}

///|
/// Decorate the OTP field container (`role="group"`).
pub fn[Msg, R] OtpFieldParts::root(
  self : OtpFieldParts[Msg, R],
  el : @Ui.ViewBuilder[Msg, R],
) -> @Ui.ViewBuilder[Msg, R] {
  let _ = self.phantom
  el
  .attr("role", "group")
  .attr("data-otp-length", self.length.to_string())
  .attr(
    "data-complete",
    if self.value.length() >= self.length {
      "true"
    } else {
      "false"
    },
  )
}

///|
/// Decorate OTP character slot `index` (`0 ..< length`) with paste/input and backspace handling.
pub fn[Msg, R] OtpFieldParts::slot(
  self : OtpFieldParts[Msg, R],
  el : @Ui.ViewBuilder[Msg, R],
  index : Int32,
) -> @Ui.ViewBuilder[Msg, R] {
  let chars : Array[Char] = []
  for ch in self.value {
    chars.push(ch)
  }
  let slot_val = if index >= 0 && index < chars.length() {
    chars[index].to_string()
  } else {
    ""
  }
  let b = el
    .attr("inputmode", if self.numeric_only { "numeric" } else { "text" })
    .attr("maxlength", "1")
    .attr("data-slot-index", index.to_string())
    .prop_str("value", slot_val)
    .bool_attr("disabled", self.disabled)
  if self.disabled {
    b
  } else {
    let cur = self.value
    let len = self.length
    let num_only = self.numeric_only
    let cb = self.on_change
    b
    .on_input(fn(txt) {
      let (next, _) = otp_apply_input(
        cur,
        index,
        txt,
        len,
        numeric_only=num_only,
      )
      cb(next)
    })
    .on_key_down(
      fn(key) {
        if key == "Backspace" {
          let (next, _) = otp_backspace(cur, index)
          Some(cb(next))
        } else {
          None
        }
      },
      prevent_default=false,
    )
  }
}

///|
/// Render a headless accessible `otp_field`.
pub fn[Props, Msg, R] otp_field(
  h : @Ui.ViewCtx[Props],
  value~ : String,
  length~ : Int32 = 6,
  on_change~ : (String) -> Msg,
  disabled~ : Bool = false,
  numeric_only~ : Bool = true,
  view~ : (OtpFieldParts[Msg, R]) -> @Ui.ViewNode[Msg, R],
) -> @Ui.ViewNode[Msg, R] {
  ignore(h)
  view({ value, length, disabled, numeric_only, on_change, phantom: None, })
}

// ---------------------------------------------------------------------------
// Avatar, Meter, Separator
// ---------------------------------------------------------------------------

///|
/// Image loading lifecycle status for `avatar`.
#derive(Eq, Debug)
pub(all) enum AvatarStatus {
  Idle
  Loading
  Loaded
  Error
}

///|
/// Headless parts handle for `avatar`.
pub struct AvatarParts[Msg, R] {
  priv status : AvatarStatus
  priv src : String
  priv alt : String
  priv on_status_change : ((AvatarStatus) -> Msg)?
  priv phantom : R?
}

///|
/// Decorate the avatar root container.
pub fn[Msg, R] AvatarParts::root(
  self : AvatarParts[Msg, R],
  el : @Ui.ViewBuilder[Msg, R],
) -> @Ui.ViewBuilder[Msg, R] {
  let _ = self.phantom
  let state_str = match self.status {
    Idle => "idle"
    Loading => "loading"
    Loaded => "loaded"
    Error => "error"
  }
  el.attr("data-status", state_str)
}

///|
/// Decorate the avatar `<img>` element; returns `None` when in `Error` state or `src` is empty.
pub fn[Msg, R] AvatarParts::image(
  self : AvatarParts[Msg, R],
  el : @Ui.ViewBuilder[Msg, R],
) -> @Ui.ViewBuilder[Msg, R]? {
  if self.src.is_empty() || self.status == Error {
    return None
  }
  let base = el.attr("src", self.src).attr("alt", self.alt)
  match self.on_status_change {
    Some(cb) => Some(base.on("load", cb(Loaded)).on("error", cb(Error)))
    None => Some(base)
  }
}

///|
/// Decorate the avatar fallback element; returns `None` once the image is `Loaded`.
pub fn[Msg, R] AvatarParts::fallback(
  self : AvatarParts[Msg, R],
  el : @Ui.ViewBuilder[Msg, R],
) -> @Ui.ViewBuilder[Msg, R]? {
  if self.status == Loaded {
    None
  } else {
    Some(el.attr("role", "img").attr("aria-label", self.alt))
  }
}

///|
/// Render a headless accessible `avatar` with automatic fallback toggling.
pub fn[Props, Msg, R] avatar(
  h : @Ui.ViewCtx[Props],
  status~ : AvatarStatus,
  src~ : String,
  alt~ : String,
  on_status_change? : (AvatarStatus) -> Msg,
  view~ : (AvatarParts[Msg, R]) -> @Ui.ViewNode[Msg, R],
) -> @Ui.ViewNode[Msg, R] {
  ignore(h)
  view({ status, src, alt, on_status_change, phantom: None, })
}

///|
/// Headless parts handle for `meter`.
pub struct MeterParts[Msg, R] {
  priv value : Double
  priv min : Double
  priv max : Double
  priv low : Double?
  priv high : Double?
  priv optimum : Double?
  priv phantom_msg : Msg?
  priv phantom : R?
}

///|
/// Compute the normalized percentage (`0.0 .. 100.0`) of `meter`.
pub fn[Msg, R] MeterParts::percent(self : MeterParts[Msg, R]) -> Double {
  let _ = self.phantom_msg
  let _ = self.phantom
  let span = self.max - self.min
  if span <= 0.0 {
    return 0.0
  }
  let clamped = if self.value < self.min {
    self.min
  } else if self.value > self.max {
    self.max
  } else {
    self.value
  }
  (clamped - self.min) / span * 100.0
}

///|
/// Decorate the meter root element with `role="meter"` and ARIA min/max/now/optimum attributes.
pub fn[Msg, R] MeterParts::root(
  self : MeterParts[Msg, R],
  el : @Ui.ViewBuilder[Msg, R],
) -> @Ui.ViewBuilder[Msg, R] {
  let zone = match (self.low, self.high, self.optimum) {
    (Some(lo), Some(hi), Some(opt)) =>
      if opt < lo {
        if self.value < lo {
          "optimal"
        } else if self.value <= hi {
          "suboptimal"
        } else {
          "even-less-optimal"
        }
      } else if opt > hi {
        if self.value > hi {
          "optimal"
        } else if self.value >= lo {
          "suboptimal"
        } else {
          "even-less-optimal"
        }
      } else if self.value >= lo && self.value <= hi {
        "optimal"
      } else {
        "suboptimal"
      }
    _ => "optimal"
  }
  el
  .attr("role", "meter")
  .attr("aria-valuemin", self.min.to_string())
  .attr("aria-valuemax", self.max.to_string())
  .attr("aria-valuenow", self.value.to_string())
  .attr("data-optimum", zone)
}

///|
/// Decorate the meter visual fill indicator with width percentage.
pub fn[Msg, R] MeterParts::indicator(
  self : MeterParts[Msg, R],
  el : @Ui.ViewBuilder[Msg, R],
) -> @Ui.ViewBuilder[Msg, R] {
  el.attr("data-percent", self.percent().to_string())
}

///|
/// Render a headless accessible `meter`.
pub fn[Props, Msg, R] meter(
  h : @Ui.ViewCtx[Props],
  value~ : Double,
  min~ : Double = 0.0,
  max~ : Double = 100.0,
  low? : Double,
  high? : Double,
  optimum? : Double,
  view~ : (MeterParts[Msg, R]) -> @Ui.ViewNode[Msg, R],
) -> @Ui.ViewNode[Msg, R] {
  ignore(h)
  view({
    value,
    min,
    max,
    low,
    high,
    optimum,
    phantom_msg: None,
    phantom: None,
  })
}

///|
/// Headless parts handle for `separator`.
pub struct SeparatorParts[Msg, R] {
  priv orientation : String
  priv decorative : Bool
  priv phantom_msg : Msg?
  priv phantom : R?
}

///|
/// Decorate the separator element (`role="separator"` or `role="none"` when decorative).
pub fn[Msg, R] SeparatorParts::root(
  self : SeparatorParts[Msg, R],
  el : @Ui.ViewBuilder[Msg, R],
) -> @Ui.ViewBuilder[Msg, R] {
  let _ = self.phantom_msg
  let _ = self.phantom
  if self.decorative {
    el.attr("role", "none").attr("data-orientation", self.orientation)
  } else {
    el
    .attr("role", "separator")
    .attr("aria-orientation", self.orientation)
    .attr("data-orientation", self.orientation)
  }
}

///|
/// Render a headless accessible `separator` (`orientation = "horizontal" | "vertical"`).
pub fn[Props, Msg, R] separator(
  h : @Ui.ViewCtx[Props],
  orientation~ : String = "horizontal",
  decorative~ : Bool = false,
  view~ : (SeparatorParts[Msg, R]) -> @Ui.ViewNode[Msg, R],
) -> @Ui.ViewNode[Msg, R] {
  ignore(h)
  view({ orientation, decorative, phantom_msg: None, phantom: None, })
}
