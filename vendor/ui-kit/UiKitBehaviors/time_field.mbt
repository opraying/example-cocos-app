///|
/// Headless segmented time editor (`SegmentEditor`) supporting 12/24h cycles,
/// minute/second precision, two-digit typing buffer, wrapping, and key handling.

///|
#derive(Eq, Debug)
pub(all) enum TimePrecision {
  Minute
  Second
}

///|
pub fn TimePrecision::of_text(text : String) -> TimePrecision {
  if text == "second" {
    Second
  } else {
    Minute
  }
}

///|
#derive(Eq, Debug)
pub(all) enum HourCycle {
  H23
  H12
}

///|
pub fn HourCycle::of_text(text : String) -> HourCycle {
  if text == "h12" {
    H12
  } else {
    H23
  }
}

///|
#derive(Eq, Debug)
pub(all) enum TimeSegment {
  Hour
  Minute
  Second
  Period
}

///|
pub fn TimeSegment::name(self : TimeSegment) -> String {
  match self {
    Hour => "hour"
    Minute => "minute"
    Second => "second"
    Period => "period"
  }
}

///|
#derive(Eq, Debug)
pub struct SegmentEditor {
  mut time : TimeOfDay
  mut precision : TimePrecision
  mut hour_cycle : HourCycle
  mut segment : TimeSegment
  mut pending : Int32?
}

///|
pub fn SegmentEditor::new(
  time : TimeOfDay,
  precision : TimePrecision,
  hour_cycle : HourCycle,
) -> SegmentEditor {
  {
    time: time.truncate(precision),
    precision,
    hour_cycle,
    segment: Hour,
    pending: None,
  }
}

///|
pub fn SegmentEditor::time(self : SegmentEditor) -> TimeOfDay {
  self.time
}

///|
pub fn SegmentEditor::segment(self : SegmentEditor) -> TimeSegment {
  self.segment
}

///|
pub fn SegmentEditor::precision(self : SegmentEditor) -> TimePrecision {
  self.precision
}

///|
pub fn SegmentEditor::hour_cycle(self : SegmentEditor) -> HourCycle {
  self.hour_cycle
}

///|
pub fn SegmentEditor::copy(self : SegmentEditor) -> SegmentEditor {
  { ..self, }
}

///|
pub fn SegmentEditor::segments(self : SegmentEditor) -> Array[TimeSegment] {
  match (self.precision, self.hour_cycle) {
    (Minute, H23) => [Hour, Minute]
    (Second, H23) => [Hour, Minute, Second]
    (Minute, H12) => [Hour, Minute, Period]
    (Second, H12) => [Hour, Minute, Second, Period]
  }
}

///|
fn SegmentEditor::bounds(
  self : SegmentEditor,
  segment : TimeSegment,
) -> (Int32, Int32) {
  match (segment, self.hour_cycle) {
    (Hour, H23) => (0, 23)
    (Hour, H12) => (1, 12)
    (Minute, _) | (Second, _) => (0, 59)
    (Period, _) => (0, 1)
  }
}

///|
pub fn SegmentEditor::value(
  self : SegmentEditor,
  segment : TimeSegment,
) -> Int32 {
  let hour = self.time.hour
  match (segment, self.hour_cycle) {
    (Hour, H23) => hour
    (Hour, H12) => (hour + 11) % 12 + 1
    (Minute, _) => self.time.minute
    (Second, _) => self.time.second
    (Period, _) => hour / 12
  }
}

///|
pub fn SegmentEditor::label(
  self : SegmentEditor,
  segment : TimeSegment,
) -> String {
  match segment {
    Period => if self.value(segment) == 0 { "AM" } else { "PM" }
    _ => pad2(self.value(segment))
  }
}

///|
fn SegmentEditor::with_value(
  self : SegmentEditor,
  segment : TimeSegment,
  value : Int32,
) -> TimeOfDay {
  let time = self.time
  let pm_offset = time.hour / 12 * 12
  match (segment, self.hour_cycle) {
    (Hour, H23) => { ..time, hour: value, }
    (Hour, H12) => { ..time, hour: value % 12 + pm_offset, }
    (Minute, _) => { ..time, minute: value, }
    (Second, _) => { ..time, second: value, }
    (Period, _) => { ..time, hour: time.hour % 12 + value * 12, }
  }
}

///|
pub fn SegmentEditor::set_format(
  self : SegmentEditor,
  precision : TimePrecision,
  hour_cycle : HourCycle,
) -> Unit {
  self.precision = precision
  self.hour_cycle = hour_cycle
  self.time = self.time.truncate(precision)
  if !self.segments().contains(self.segment) {
    self.segment = Hour
  }
  self.pending = None
}

///|
pub fn SegmentEditor::set_time(self : SegmentEditor, time : TimeOfDay) -> Bool {
  let time = time.truncate(self.precision)
  if self.time == time {
    return false
  }
  self.time = time
  self.pending = None
  true
}

///|
pub fn SegmentEditor::select_segment(
  self : SegmentEditor,
  segment : TimeSegment,
) -> Bool {
  if !self.segments().contains(segment) {
    return false
  }
  self.segment = segment
  self.pending = None
  true
}

///|
pub fn SegmentEditor::move_segment(
  self : SegmentEditor,
  offset : Int32,
) -> Bool {
  let segments = self.segments()
  let at = match segments.search(self.segment) {
    Some(i) => i
    None => 0
  }
  let next = at + offset
  if next < 0 || next >= segments.length() {
    return false
  }
  self.select_segment(segments[next])
}

///|
fn SegmentEditor::replace_segment(self : SegmentEditor, value : Int32) -> Bool {
  let time = self.with_value(self.segment, value)
  let changed = time != self.time
  self.time = time
  changed
}

///|
pub fn SegmentEditor::step(self : SegmentEditor, delta : Int32) -> Bool {
  self.pending = None
  let (lo, hi) = self.bounds(self.segment)
  let span = hi - lo + 1
  let v = ((self.value(self.segment) - lo + delta) % span + span) % span
  self.replace_segment(v + lo)
}

///|
pub fn SegmentEditor::input_digit(self : SegmentEditor, digit : Int32) -> Bool {
  if self.segment == Period || digit < 0 || digit > 9 {
    return false
  }
  let (lo, hi) = self.bounds(self.segment)
  let first = self.pending
  self.pending = None
  let (value, complete) = match first {
    Some(first) if first * 10 + digit >= lo && first * 10 + digit <= hi =>
      (first * 10 + digit, true)
    _ => (digit, digit * 10 > hi)
  }
  if !complete {
    self.pending = Some(digit)
  }
  let changed = self.replace_segment(value)
  if complete {
    ignore(self.move_segment(1))
  }
  changed
}

///|
pub fn SegmentEditor::input_period(self : SegmentEditor, pm : Bool) -> Bool {
  if self.segment != Period {
    return false
  }
  self.replace_segment(if pm { 1 } else { 0 })
}

///|
pub fn SegmentEditor::clear_segment(self : SegmentEditor) -> Bool {
  self.pending = None
  self.replace_segment(0)
}

///|
/// Dispatch a keyboard key (`ArrowUp`, `ArrowDown`, `ArrowLeft`, `ArrowRight`,
/// `0`-`9`, `a`/`p`, `Backspace`/`Delete`). Returns `(handled, changed)`.
pub fn SegmentEditor::handle_key(
  self : SegmentEditor,
  key : String,
) -> (Bool, Bool) {
  match key {
    "ArrowUp" => (true, self.step(1))
    "ArrowDown" => (true, self.step(-1))
    "ArrowLeft" => (self.move_segment(-1), false)
    "ArrowRight" => (self.move_segment(1), false)
    "Backspace" | "Delete" => (true, self.clear_segment())
    "a" | "A" => (self.segment == Period, self.input_period(false))
    "p" | "P" => (self.segment == Period, self.input_period(true))
    _ =>
      if key.length() == 1 {
        let code = key.code_unit_at(0).to_int()
        if code >= 48 && code <= 57 {
          (self.segment != Period, self.input_digit(code - 48))
        } else {
          (false, false)
        }
      } else {
        (false, false)
      }
  }
}
