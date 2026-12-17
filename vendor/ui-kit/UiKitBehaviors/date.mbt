///|
/// Headless calendar date (`CalDate`) and time (`TimeOfDay`) models with
/// Gregorian leap-year math, weekday calculation, 6x7 month grid, and ISO formatting.

///|
#derive(Eq, Hash, Debug)
pub(all) struct CalDate {
  year : Int32
  month : Int32
  day : Int32
}

///|
pub fn is_leap_year(year : Int32) -> Bool {
  (year % 4 == 0 && year % 100 != 0) || year % 400 == 0
}

///|
pub fn days_in_month(year : Int32, month : Int32) -> Int32 {
  match month {
    1 | 3 | 5 | 7 | 8 | 10 | 12 => 31
    4 | 6 | 9 | 11 => 30
    2 => if is_leap_year(year) { 29 } else { 28 }
    _ => 30
  }
}

///|
pub fn CalDate::new(year : Int32, month : Int32, day : Int32) -> CalDate {
  let m = month.max(1).min(12)
  let max_d = days_in_month(year, m)
  let d = day.max(1).min(max_d)
  { year, month: m, day: d, }
}

///|
/// Day of week: 0 = Sunday, 1 = Monday, ..., 6 = Saturday (Sakamoto's algorithm).
pub fn CalDate::weekday(self : CalDate) -> Int32 {
  let t = [0, 3, 2, 5, 0, 3, 5, 1, 4, 6, 2, 4]
  let mut y = self.year
  if self.month < 3 {
    y -= 1
  }
  let raw = (y + y / 4 - y / 100 + y / 400 + t[self.month - 1] + self.day) % 7
  (raw + 7) % 7
}

///|
pub fn CalDate::add_months(self : CalDate, delta : Int32) -> CalDate {
  let total_m = self.year * 12 + (self.month - 1) + delta
  let mut ny = total_m / 12
  let mut nm = total_m % 12
  if nm < 0 {
    nm += 12
    ny -= 1
  }
  CalDate::new(ny, nm + 1, self.day)
}

///|
pub fn CalDate::add_days(self : CalDate, delta : Int32) -> CalDate {
  let mut y = self.year
  let mut m = self.month
  let mut d = self.day + delta
  while d > days_in_month(y, m) {
    d -= days_in_month(y, m)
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
    d += days_in_month(y, m)
  }
  { year: y, month: m, day: d, }
}

///|
pub fn CalDate::compare(self : CalDate, other : CalDate) -> Int32 {
  if self.year != other.year {
    self.year.compare(other.year)
  } else if self.month != other.month {
    self.month.compare(other.month)
  } else {
    self.day.compare(other.day)
  }
}

///|
pub impl Compare for CalDate with fn compare(self, other) {
  self.compare(other)
}

///|
/// Checked constructor (`None` when month/day is out of bounds).
pub fn CalDate::checked_new(
  year : Int32,
  month : Int32,
  day : Int32,
) -> CalDate? {
  if month < 1 || month > 12 || day < 1 || day > days_in_month(year, month) {
    None
  } else {
    Some({ year, month, day, })
  }
}

///|
/// The date `days` days after `1970-01-01` (Howard Hinnant's `civil_from_days`).
pub fn CalDate::from_days(days : Int32) -> CalDate {
  let z = days + 719468
  let era = (if z >= 0 { z } else { z - 146096 }) / 146097
  let doe = z - era * 146097
  let yoe = (doe - doe / 1460 + doe / 36524 - doe / 146096) / 365
  let doy = doe - (365 * yoe + yoe / 4 - yoe / 100)
  let mp = (5 * doy + 2) / 153
  let day = doy - (153 * mp + 2) / 5 + 1
  let month = if mp < 10 { mp + 3 } else { mp - 9 }
  let year = yoe + era * 400 + (if month <= 2 { 1 } else { 0 })
  { year, month, day, }
}

///|
/// Days from `1970-01-01` to the date (`days_from_civil`).
pub fn CalDate::days(self : CalDate) -> Int32 {
  let y = self.year - (if self.month <= 2 { 1 } else { 0 })
  let era = (if y >= 0 { y } else { y - 399 }) / 400
  let yoe = y - era * 400
  let mp = if self.month > 2 { self.month - 3 } else { self.month + 9 }
  let doy = (153 * mp + 2) / 5 + self.day - 1
  let doe = yoe * 365 + yoe / 4 - yoe / 100 + doy
  era * 146097 + doe - 719468
}

///|
/// The first day of the date's month.
pub fn CalDate::first_of_month(self : CalDate) -> CalDate {
  { ..self, day: 1, }
}

///|
/// ISO date alias (`YYYY-MM-DD`).
pub fn CalDate::iso(self : CalDate) -> String {
  self.format_iso()
}

///|
/// Parse an ISO date (`2026-10-28`); `None` if invalid.
pub fn CalDate::parse(text : String) -> CalDate? {
  CalDate::parse_iso(text)
}

///|
/// Local date at wall time `ms` since the Unix epoch in a zone `offset_s` seconds east of UTC.
pub fn CalDate::at_wall(ms : Double, offset_s : Double) -> CalDate {
  let local_s = ms / 1000.0 + offset_s
  CalDate::from_days((local_s / 86400.0).floor().to_int())
}

///|
/// First day displayed for the weeks of `month` when weeks start on `first_day` (`0` Sunday).
pub fn calendar_first_shown(month : CalDate, first_day : Int32) -> CalDate {
  let first = month.first_of_month()
  let fd = (first_day % 7 + 7) % 7
  let offset = (first.weekday() + 7 - fd) % 7
  first.add_days(-offset)
}

///|
/// Number of week rows (4 to 6) required to show `month` starting on `first_day`.
pub fn calendar_week_count(month : CalDate, first_day : Int32) -> Int32 {
  let next = month.first_of_month().add_months(1)
  (next.days() - calendar_first_shown(month, first_day).days() + 6) / 7
}

///|
/// Full weeks showing `month` starting on `first_day` (with leading/trailing days).
pub fn calendar_weeks(
  month : CalDate,
  first_day : Int32,
) -> Array[Array[CalDate]] {
  let start = calendar_first_shown(month, first_day)
  Array::makei(calendar_week_count(month, first_day), w => {
    Array::makei(7, d => start.add_days(w * 7 + d))
  })
}

///|
/// A calendar's value: one date or an inclusive `[start, end]` range.
#derive(Eq, Debug)
pub(all) enum CalendarDate {
  Single(CalDate?)
  Range(CalDate?, CalDate?)
}

///|
pub let calendar_value_ts : String = "string | [string | null, string | null] | null"

///|
fn cal_date_of_json(j : Json) -> Result[CalDate?, String] {
  match j {
    Null => Ok(None)
    String(s) =>
      match CalDate::parse_iso(s) {
        Some(d) => Ok(Some(d))
        None => Err("expected an ISO date (`2026-10-28`) or null")
      }
    _ => Err("expected an ISO date (`2026-10-28`) or null")
  }
}

///|
fn cal_date_json(d : CalDate?) -> Json {
  match d {
    Some(d) => Json::string(d.format_iso())
    None => Json::null()
  }
}

///|
pub fn CalendarDate::from_json(j : Json) -> Result[CalendarDate, String] {
  match j {
    Array(items) =>
      if items.length() != 2 {
        Err("expected `[start, end]`")
      } else {
        match (cal_date_of_json(items[0]), cal_date_of_json(items[1])) {
          (Ok(a), Ok(b)) => Ok(Range(a, b))
          (Err(e), _) | (_, Err(e)) => Err(e)
        }
      }
    _ =>
      match cal_date_of_json(j) {
        Ok(d) => Ok(Single(d))
        Err(e) => Err(e)
      }
  }
}

///|
pub fn CalendarDate::to_json(self : CalendarDate) -> Json {
  match self {
    Single(d) => cal_date_json(d)
    Range(a, b) => Json::array([cal_date_json(a), cal_date_json(b)])
  }
}

///|
pub fn CalendarDate::start(self : CalendarDate) -> CalDate? {
  match self {
    Single(d) | Range(d, _) => d
  }
}

///|
pub fn CalendarDate::end(self : CalendarDate) -> CalDate? {
  match self {
    Range(_, d) => d
    Single(_) => None
  }
}

///|
pub fn CalendarDate::is_complete(self : CalendarDate) -> Bool {
  match self {
    Single(Some(_)) | Range(Some(_), Some(_)) => true
    _ => false
  }
}

///|
pub fn CalendarDate::shaped(self : CalendarDate, range : Bool) -> CalendarDate {
  match (self, range) {
    (Single(d), true) => Range(d, None)
    (Range(d, _), false) => Single(d)
    (v, _) => v
  }
}

///|
pub fn CalendarDate::picked(self : CalendarDate, day : CalDate) -> CalendarDate {
  match self {
    Single(_) => Single(Some(day))
    Range(Some(start), None) if day >= start => Range(Some(start), Some(day))
    Range(_, _) => Range(Some(day), None)
  }
}

///|
#derive(Eq, Debug)
pub(all) struct CalendarMarks {
  selected : Bool
  start : Bool
  end : Bool
  middle : Bool
}

///|
pub fn CalendarDate::marks(self : CalendarDate, day : CalDate) -> CalendarMarks {
  match self {
    Single(v) =>
      { selected: v == Some(day), start: false, end: false, middle: false, }
    Range(Some(a), Some(b)) => {
      let inside = day >= a && day <= b
      let start = day == a
      let end = day == b
      { selected: inside, start, end, middle: inside && !start && !end, }
    }
    Range(a, _) =>
      { selected: a == Some(day), start: false, end: false, middle: false, }
  }
}

///|
/// Dates a calendar prevents the user from picking.
pub(all) enum DateMatcher {
  DayOfWeek(Array[Int32])
  Interval(before~ : CalDate?, after~ : CalDate?)
  Within(from~ : CalDate?, to~ : CalDate?)
  Custom((CalDate) -> Bool)
}

///|
pub let date_matcher_ts : String = "number[] | { before?: string | null; after?: string | null } | { from?: string | null; to?: string | null }"

///|
pub fn DateMatcher::matched(self : DateMatcher, date : CalDate) -> Bool {
  match self {
    DayOfWeek(days) => days.contains(date.weekday())
    Interval(before~, after~) =>
      (before is Some(x) && date < x) || (after is Some(x) && date > x)
    Within(from~, to~) =>
      !(from is Some(x) && date < x) && !(to is Some(x) && date > x)
    Custom(f) => f(date)
  }
}

///|
pub fn DateMatcher::from_json(j : Json) -> Result[DateMatcher, String] {
  match j {
    Array(items) => {
      let days : Array[Int32] = []
      for item in items {
        match item {
          Number(n, ..) if n >= 0.0 && n < 7.0 && n == n.floor() =>
            days.push(n.to_int())
          _ => return Err("expected days of the week, 0 (Sunday) to 6")
        }
      }
      Ok(DayOfWeek(days))
    }
    Object(fields) => {
      let date = (key : String) => {
        match fields.get(key) {
          None => Ok(None)
          Some(v) => cal_date_of_json(v)
        }
      }
      match (date("from"), date("to")) {
        (Ok(None), Ok(None)) =>
          match (date("before"), date("after")) {
            (Ok(before), Ok(after)) => Ok(Interval(before~, after~))
            (Err(e), _) | (_, Err(e)) => Err(e)
          }
        (Ok(from), Ok(to)) => Ok(Within(from~, to~))
        (Err(e), _) | (_, Err(e)) => Err(e)
      }
    }
    _ => Err("expected a `DateMatcher`")
  }
}

///|
fn pad2(n : Int32) -> String {
  if n < 10 {
    "0\{n}"
  } else {
    "\{n}"
  }
}

///|
fn pad4(n : Int32) -> String {
  if n < 10 {
    "000\{n}"
  } else if n < 100 {
    "00\{n}"
  } else if n < 1000 {
    "0\{n}"
  } else {
    "\{n}"
  }
}

///|
pub fn CalDate::format_iso(self : CalDate) -> String {
  "\{pad4(self.year)}-\{pad2(self.month)}-\{pad2(self.day)}"
}

///|
fn parse_uint_digits(s : String) -> Int32? {
  if s == "" {
    return None
  }
  let mut acc = 0
  for c in s {
    if c >= '0' && c <= '9' {
      acc = acc * 10 + (c.to_int() - '0'.to_int())
    } else {
      return None
    }
  }
  Some(acc)
}

///|
pub fn CalDate::parse_iso(raw : String) -> CalDate? {
  let parts : Array[String] = []
  for p in raw.trim().to_owned().split("-") {
    parts.push(p.to_owned())
  }
  if parts.length() != 3 {
    return None
  }
  match
    (
      parse_uint_digits(parts[0]),
      parse_uint_digits(parts[1]),
      parse_uint_digits(parts[2]),
    ) {
    (Some(y), Some(m), Some(d)) if m >= 1 &&
      m <= 12 &&
      d >= 1 &&
      d <= days_in_month(y, m) => Some({ year: y, month: m, day: d, })
    _ => None
  }
}

///|
/// Build a 42-slot (6x7) calendar month grid (`week_starts_on` = 0 Sun .. 6 Sat).
pub fn month_grid(
  year : Int32,
  month : Int32,
  week_starts_on~ : Int32 = 0,
) -> Array[CalDate?] {
  let m = month.max(1).min(12)
  let first = CalDate::new(year, m, 1)
  let lead = ((first.weekday() - week_starts_on) % 7 + 7) % 7
  let total = days_in_month(year, m)
  let out : Array[CalDate?] = Array::make(42, None)
  for d in 1..<=total {
    let idx = lead + d - 1
    if idx >= 0 && idx < 42 {
      out[idx] = Some({ year, month: m, day: d, })
    }
  }
  out
}

///|
#derive(Eq, Hash, Debug)
pub(all) struct TimeOfDay {
  hour : Int32
  minute : Int32
  second : Int32
}

///|
pub impl Compare for TimeOfDay with fn compare(self, other) {
  if self.hour != other.hour {
    self.hour.compare(other.hour)
  } else if self.minute != other.minute {
    self.minute.compare(other.minute)
  } else {
    self.second.compare(other.second)
  }
}

///|
pub fn TimeOfDay::midnight() -> TimeOfDay {
  { hour: 0, minute: 0, second: 0, }
}

///|
pub fn TimeOfDay::checked_new(
  hour : Int32,
  minute : Int32,
  second : Int32,
) -> TimeOfDay? {
  if hour < 0 ||
    hour > 23 ||
    minute < 0 ||
    minute > 59 ||
    second < 0 ||
    second > 59 {
    None
  } else {
    Some({ hour, minute, second, })
  }
}

///|
pub fn TimeOfDay::parse(text : String) -> TimeOfDay? {
  let s = text.trim(chars=" ").to_owned()
  let len = s.length()
  if len != 5 && len != 8 {
    return None
  }
  if s.code_unit_at(2) != ':' || (len == 8 && s.code_unit_at(5) != ':') {
    return None
  }
  let h = parse_uint_digits(s[:2].to_owned())
  let m = parse_uint_digits(s[3:5].to_owned())
  let sec = if len == 8 { parse_uint_digits(s[6:].to_owned()) } else { Some(0) }
  match (h, m, sec) {
    (Some(h), Some(m), Some(sec)) => TimeOfDay::checked_new(h, m, sec)
    _ => None
  }
}

///|
pub fn TimeOfDay::new(
  hour : Int32,
  minute : Int32,
  second~ : Int32 = 0,
) -> TimeOfDay {
  {
    hour: hour.max(0).min(23),
    minute: minute.max(0).min(59),
    second: second.max(0).min(59),
  }
}

///|
pub fn TimeOfDay::step_hour(self : TimeOfDay, delta : Int32) -> TimeOfDay {
  let h = ((self.hour + delta) % 24 + 24) % 24
  { ..self, hour: h, }
}

///|
pub fn TimeOfDay::step_minute(self : TimeOfDay, delta : Int32) -> TimeOfDay {
  let total = self.hour * 60 + self.minute + delta
  let wrapped = (total % 1440 + 1440) % 1440
  { ..self, hour: wrapped / 60, minute: wrapped % 60, }
}

///|
pub fn TimeOfDay::format_24h(
  self : TimeOfDay,
  with_seconds~ : Bool = false,
) -> String {
  if with_seconds {
    "\{pad2(self.hour)}:\{pad2(self.minute)}:\{pad2(self.second)}"
  } else {
    "\{pad2(self.hour)}:\{pad2(self.minute)}"
  }
}

///|
pub fn TimeOfDay::format_12h(self : TimeOfDay) -> String {
  let am = self.hour < 12
  let h12 = if self.hour % 12 == 0 { 12 } else { self.hour % 12 }
  let suf = if am { "AM" } else { "PM" }
  "\{pad2(h12)}:\{pad2(self.minute)} \{suf}"
}

///|
pub fn TimeOfDay::truncate(
  self : TimeOfDay,
  precision : TimePrecision,
) -> TimeOfDay {
  match precision {
    Minute => { ..self, second: 0, }
    Second => self
  }
}

///|
pub fn TimeOfDay::text(self : TimeOfDay, precision : TimePrecision) -> String {
  match precision {
    Minute => "\{pad2(self.hour)}:\{pad2(self.minute)}"
    Second => "\{pad2(self.hour)}:\{pad2(self.minute)}:\{pad2(self.second)}"
  }
}

///|
pub fn TimeOfDay::shown(
  self : TimeOfDay,
  precision : TimePrecision,
  cycle : HourCycle,
) -> String {
  match cycle {
    H23 => self.text(precision)
    H12 => {
      let clock = { ..self, hour: (self.hour + 11) % 12 + 1, }
      let period = if self.hour < 12 { "AM" } else { "PM" }
      "\{clock.text(precision)} \{period}"
    }
  }
}

///|
pub fn TimeOfDay::to_iso(self : TimeOfDay) -> String {
  self.text(if self.second == 0 { Minute } else { Second })
}
