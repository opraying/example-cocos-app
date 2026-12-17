///|
/// Headless date-and-time values (`DateAt`, `DateTime`, `DatePreset`) and
/// `DatePickerModel` combining calendar navigation, optional `SegmentEditor`,
/// presets, clearing, and open/close transitions.

///|
#derive(Eq, Hash, Debug)
pub(all) struct DateAt {
  date : CalDate
  time : TimeOfDay
}

///|
pub impl Compare for DateAt with fn compare(self, other) {
  let c = self.date.compare(other.date)
  if c != 0 {
    c
  } else {
    Compare::compare(self.time, other.time)
  }
}

///|
#derive(Eq, Debug)
pub(all) enum DateTime {
  Single(DateAt?)
  Range(DateAt?, DateAt?)
}

///|
pub let date_picker_value_ts : String = "string | [string | null, string | null] | null"

///|
pub let date_presets_ts : String = "{ label: string; value: string | [string | null, string | null] | null }[]"

///|
pub fn DateTime::start(self : DateTime) -> DateAt? {
  match self {
    Single(v) | Range(v, _) => v
  }
}

///|
pub fn DateTime::end(self : DateTime) -> DateAt? {
  match self {
    Range(_, v) => v
    Single(_) => None
  }
}

///|
pub fn DateTime::date(self : DateTime) -> CalendarDate {
  let day = (v : DateAt?) => v.map(v => v.date)
  match self {
    Single(v) => Single(day(v))
    Range(a, b) => Range(day(a), day(b))
  }
}

///|
pub fn DateTime::of(
  date : CalendarDate,
  start : TimeOfDay,
  end : TimeOfDay,
) -> DateTime {
  let at = (d : CalDate?, t : TimeOfDay) => d.map(d => { date: d, time: t, })
  match date {
    Single(d) => Single(at(d, start))
    Range(a, b) => Range(at(a, start), at(b, end))
  }
}

///|
fn dp_pad2(n : Int32) -> String {
  if n < 10 {
    "0\{n}"
  } else {
    "\{n}"
  }
}

///|
pub fn DateAt::format(self : DateAt, fmt : String) -> String {
  let out = StringBuilder()
  let mut escape = false
  for c in fmt {
    if !escape {
      if c == '%' {
        escape = true
      } else {
        out.write_char(c)
      }
      continue
    }
    escape = false
    let d = self.date
    let t = self.time
    match c {
      'Y' => out.write_string(d.year.to_string())
      'm' => out.write_string(dp_pad2(d.month))
      'd' => out.write_string(dp_pad2(d.day))
      'H' => out.write_string(dp_pad2(t.hour))
      'I' => out.write_string(dp_pad2((t.hour + 11) % 12 + 1))
      'M' => out.write_string(dp_pad2(t.minute))
      'S' => out.write_string(dp_pad2(t.second))
      'p' => out.write_string(if t.hour < 12 { "AM" } else { "PM" })
      '%' => out.write_char('%')
      _ => {
        out.write_char('%')
        out.write_char(c)
      }
    }
  }
  out.to_string()
}

///|
pub fn DateTime::format(self : DateTime, fmt : String) -> String? {
  match self {
    Single(Some(v)) => Some(v.format(fmt))
    Range(Some(a), Some(b)) => Some("\{a.format(fmt)} - \{b.format(fmt)}")
    _ => None
  }
}

///|
pub fn DateAt::parse(text : String) -> DateAt? {
  let text = text.trim(chars=" ").to_owned()
  let mut split = -1
  for i, c in text {
    if c == 'T' || c == ' ' {
      split = i
      break
    }
  }
  if split < 0 {
    return CalDate::parse_iso(text).map(d => {
      date: d,
      time: TimeOfDay::midnight(),
    })
  }
  let date = CalDate::parse_iso(text[:split].to_owned())
  let time = TimeOfDay::parse(text[split + 1:].to_owned())
  match (date, time) {
    (Some(date), Some(time)) => Some({ date, time, })
    _ => None
  }
}

///|
pub fn DateAt::text(self : DateAt, precision : TimePrecision?) -> String {
  match precision {
    None => self.date.format_iso()
    Some(p) => "\{self.date.format_iso()}T\{self.time.text(p)}"
  }
}

///|
fn date_at_of_json(j : Json) -> Result[DateAt?, String] {
  match j {
    Null => Ok(None)
    String(s) =>
      match DateAt::parse(s) {
        Some(v) => Ok(Some(v))
        None =>
          Err(
            "expected an ISO date (`2026-10-28`), a date and time (`2026-10-28T09:30`) or null",
          )
      }
    _ =>
      Err(
        "expected an ISO date (`2026-10-28`), a date and time (`2026-10-28T09:30`) or null",
      )
  }
}

///|
pub fn DateTime::from_json(j : Json) -> Result[DateTime, String] {
  match j {
    [a, b] =>
      match (date_at_of_json(a), date_at_of_json(b)) {
        (Ok(a), Ok(b)) => Ok(Range(a, b))
        (Err(e), _) | (_, Err(e)) => Err(e)
      }
    Array(_) => Err("expected `[start, end]`")
    j => date_at_of_json(j).map(v => Single(v))
  }
}

///|
pub fn DateTime::to_json(self : DateTime, precision : TimePrecision?) -> Json {
  let one = (v : DateAt?) => {
    match v {
      Some(v) => Json::string(v.text(precision))
      None => Json::null()
    }
  }
  match self {
    Single(v) => one(v)
    Range(a, b) => [one(a), one(b)]
  }
}

///|
pub fn DateTime::to_json_as_given(self : DateTime) -> Json {
  let timed = (v : DateAt?) => v is Some(v) && v.time != TimeOfDay::midnight()
  self.to_json(
    if timed(self.start()) || timed(self.end()) {
      Some(Second)
    } else {
      None
    },
  )
}

///|
#derive(Eq, Debug)
pub(all) struct DatePreset {
  label : String
  value : DateTime
}

///|
pub fn date_presets_from_json(j : Json) -> Result[Array[DatePreset], String] {
  guard j is Array(items) else { return Err("expected presets") }
  let out : Array[DatePreset] = []
  for item in items {
    match item {
      { "label": String(label), "value": value, .. } =>
        match DateTime::from_json(value) {
          Ok(value) => out.push(DatePreset::{ label, value, })
          Err(e) => return Err(e)
        }
      _ => return Err("expected `{ label, value }`")
    }
  }
  Ok(out)
}

///|
pub fn date_picker_display_format(
  precision : TimePrecision?,
  cycle : HourCycle,
) -> String {
  match (precision, cycle) {
    (None, _) => "%Y/%m/%d"
    (Some(Minute), H23) => "%Y/%m/%d %H:%M"
    (Some(Second), H23) => "%Y/%m/%d %H:%M:%S"
    (Some(Minute), H12) => "%Y/%m/%d %I:%M %p"
    (Some(Second), H12) => "%Y/%m/%d %I:%M:%S %p"
  }
}

///|
pub struct DatePickerModel {
  calendar : CalendarModel
  mut open : Bool
  disabled : Bool
  range : Bool
  cleanable : Bool
  time_precision : TimePrecision?
  hour_cycle : HourCycle
  date_format : String?
  default_time : TimeOfDay
  mut value : DateTime
  mut start_time : TimeOfDay
  mut end_time : TimeOfDay
  presets : Array[DatePreset]
  time_editor : SegmentEditor
}

///|
pub fn DatePickerModel::new(
  value~ : DateTime = Single(None),
  today~ : CalDate? = None,
  range~ : Bool = false,
  open~ : Bool = false,
  disabled~ : Bool = false,
  cleanable~ : Bool = false,
  time_precision~ : TimePrecision? = None,
  hour_cycle~ : HourCycle = H23,
  date_format~ : String? = None,
  default_time~ : TimeOfDay = TimeOfDay::midnight(),
  presets~ : Array[DatePreset] = [],
  calendar_config~ : CalendarModelConfig = CalendarModelConfig::default(),
) -> DatePickerModel {
  let start_time = match value.start() {
    Some(v) => v.time
    None => default_time
  }
  let end_time = match value.end() {
    Some(v) => v.time
    None => start_time
  }
  let cfg = { ..calendar_config, range, }
  let calendar = CalendarModel::new(value=value.date(), today~, config=cfg)
  let eff_prec = time_precision.unwrap_or(Minute)
  {
    calendar,
    open,
    disabled,
    range,
    cleanable,
    time_precision,
    hour_cycle,
    date_format,
    default_time,
    value,
    start_time,
    end_time,
    presets,
    time_editor: SegmentEditor::new(start_time, eff_prec, hour_cycle),
  }
}

///|
pub fn DatePickerModel::edits_time(self : DatePickerModel) -> Bool {
  self.time_precision is Some(_) && !self.range
}

///|
pub fn DatePickerModel::display_text(self : DatePickerModel) -> String? {
  let fmt = match self.date_format {
    Some(f) => f
    None => date_picker_display_format(self.time_precision, self.hour_cycle)
  }
  DateTime::of(self.calendar.shown(), self.start_time, self.end_time).format(
    fmt,
  )
}

///|
pub fn DatePickerModel::set_open(self : DatePickerModel, next : Bool) -> Bool {
  if next && self.disabled {
    return false
  }
  if self.open == next {
    return false
  }
  self.open = next
  if next {
    self.calendar.show(self.value.date().shaped(self.range))
    ignore(self.calendar.focus_days())
  }
  true
}

///|
pub fn DatePickerModel::pick_date(
  self : DatePickerModel,
  day : CalDate,
) -> DateTime? {
  let edits_time = self.edits_time()
  if edits_time && self.calendar.shown() == CalendarDate::Single(Some(day)) {
    ignore(self.set_open(false))
    return None
  }
  match self.calendar.pick(day) {
    Some(d) => {
      let next = DateTime::of(d, self.start_time, self.end_time)
      self.value = next
      if !edits_time {
        ignore(self.set_open(false))
      }
      Some(next)
    }
    None => None
  }
}

///|
pub fn DatePickerModel::apply_time(
  self : DatePickerModel,
  t : TimeOfDay,
) -> DateTime? {
  self.start_time = t
  ignore(self.time_editor.set_time(t))
  let d = self.calendar.shown()
  if d.is_complete() {
    let next = DateTime::of(d, self.start_time, self.end_time)
    self.value = next
    Some(next)
  } else {
    None
  }
}

///|
pub fn DatePickerModel::apply_preset(
  self : DatePickerModel,
  index : Int32,
) -> DateTime? {
  guard index >= 0 && index < self.presets.length() else { return None }
  let v = self.presets[index].value
  self.start_time = v.start().map(x => x.time).unwrap_or(self.default_time)
  self.end_time = v.end().map(x => x.time).unwrap_or(self.default_time)
  ignore(self.time_editor.set_time(self.start_time))
  self.value = v
  self.calendar.show(v.date().shaped(self.range))
  ignore(self.set_open(false))
  Some(v)
}

///|
pub fn DatePickerModel::clear(self : DatePickerModel) -> DateTime {
  self.start_time = self.default_time
  self.end_time = self.default_time
  ignore(self.time_editor.set_time(self.default_time))
  let none = CalendarDate::Single(None).shaped(self.range)
  self.calendar.show(none)
  let next = DateTime::of(none, self.default_time, self.default_time)
  self.value = next
  ignore(self.set_open(false))
  next
}

///|
/// Handle `Enter`/`Space`/`Delete`/`Backspace` on trigger (`(handled, cleared)`).
pub fn DatePickerModel::handle_trigger_key(
  self : DatePickerModel,
  key : String,
) -> (Bool, DateTime?) {
  if self.disabled {
    return (false, None)
  }
  match key {
    "Enter" | " " | "Space" => (self.set_open(!self.open), None)
    "Delete" | "Backspace" if !self.open => (true, Some(self.clear()))
    _ => (false, None)
  }
}
