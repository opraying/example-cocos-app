///|
/// Shared vocabulary for the OS-native "system extended views" emitted by
/// `opraying/ui-kit` `UiKitSystem` as `"ui:custom:<name>"` (`text_area`,
/// `radio`, `stepper`, `date_picker`, `color_well`, `glass_view`), plus the
/// pure wire helpers every backend (native mapping or portable fallback)
/// uses so app code sees one event shape everywhere. See
/// `docs/system-views.md` for the per-backend support matrix.

///|
/// Names of the 6 system extended views, in matrix order.
pub fn system_view_names() -> Array[String] {
  ["text_area", "radio", "stepper", "date_picker", "color_well", "glass_view"]
}

///|
/// Return `true` when `name` is one of `system_view_names()`.
pub fn is_system_view(name : String) -> Bool {
  match name {
    "text_area"
    | "radio"
    | "stepper"
    | "date_picker"
    | "color_well"
    | "glass_view" => true
    _ => false
  }
}

///|
/// Names of the 4 default media/graphics plugin custom views (`ui:custom:<name>`).
pub fn default_plugin_view_names() -> Array[String] {
  ["canvas", "gpu", "webview", "video"]
}

///|
/// Names of the custom native views backing `UiKitAuthoring` `Realization::System`
/// components across host backends (`ui:custom:<name>`).
pub fn authoring_system_view_names() -> Array[String] {
  ["switch"]
}

///|
/// Map the `date_picker` `dateModeCode` wire number to its `dateMode` name
/// (`1` = `"time"`, `2` = `"datetime"`, anything else = `"date"`).
pub fn date_mode_from_code(code : Double) -> String {
  if code == 1.0 {
    "time"
  } else if code == 2.0 {
    "datetime"
  } else {
    "date"
  }
}

///|
const MS_PER_DAY : Double = 86400000.0

///|
fn days_from_civil(y0 : Int64, m : Int64, d : Int64) -> Int64 {
  let y = if m <= 2L { y0 - 1L } else { y0 }
  let era = (if y >= 0L { y } else { y - 399L }) / 400L
  let yoe = y - era * 400L
  let mp = if m > 2L { m - 3L } else { m + 9L }
  let doy = (153L * mp + 2L) / 5L + d - 1L
  let doe = yoe * 365L + yoe / 4L - yoe / 100L + doy
  era * 146097L + doe - 719468L
}

///|
fn civil_from_days(z0 : Int64) -> (Int64, Int64, Int64) {
  let z = z0 + 719468L
  let era = (if z >= 0L { z } else { z - 146096L }) / 146097L
  let doe = z - era * 146097L
  let yoe = (doe - doe / 1460L + doe / 36524L - doe / 146096L) / 365L
  let doy = doe - (365L * yoe + yoe / 4L - yoe / 100L)
  let mp = (5L * doy + 2L) / 153L
  let d = doy - (153L * mp + 2L) / 5L + 1L
  let m = if mp < 10L { mp + 3L } else { mp - 9L }
  let y = yoe + era * 400L + (if m <= 2L { 1L } else { 0L })
  (y, m, d)
}

///|
fn pad_wire_num(v : Int64, width : Int32) -> String {
  let s = v.abs().to_string()
  let sb = StringBuilder()
  if v < 0L {
    sb.write_char('-')
  }
  for _ in s.length()..<width {
    sb.write_char('0')
  }
  sb.write_string(s)
  sb.to_string()
}

///|
/// Format an epoch-milliseconds `date_picker` value as the HTML input wire
/// value for `mode` (UTC): `"YYYY-MM-DD"` (`date`), `"HH:MM"` (`time`), or
/// `"YYYY-MM-DDTHH:MM"` (`datetime`).
pub fn format_date_wire(epoch_ms : Double, mode : String) -> String {
  let day = (epoch_ms / MS_PER_DAY).floor()
  let rem_min = ((epoch_ms - day * MS_PER_DAY) / 60000.0).floor().to_int64()
  let (y, m, d) = civil_from_days(day.to_int64())
  let date = "\{pad_wire_num(y, 4)}-\{pad_wire_num(m, 2)}-\{pad_wire_num(d, 2)}"
  let time = "\{pad_wire_num(rem_min / 60L, 2)}:\{pad_wire_num(rem_min % 60L, 2)}"
  match mode {
    "time" => time
    "datetime" => "\{date}T\{time}"
    _ => date
  }
}

///|
fn parse_wire_digits(cs : ArrayView[Char]) -> Int64? {
  if cs.is_empty() {
    return None
  }
  let mut v = 0L
  for c in cs {
    if c < '0' || c > '9' {
      return None
    }
    v = v * 10L + (c.to_int() - '0'.to_int()).to_int64()
  }
  Some(v)
}

///|
fn parse_wire_ymd(cs : ArrayView[Char]) -> Int64? {
  guard cs.length() == 10 && cs[4] == '-' && cs[7] == '-' else { return None }
  guard parse_wire_digits(cs[0:4]) is Some(y) &&
    parse_wire_digits(cs[5:7]) is Some(m) &&
    parse_wire_digits(cs[8:10]) is Some(d) else {
    return None
  }
  guard m >= 1L && m <= 12L && d >= 1L && d <= 31L else { return None }
  let days = days_from_civil(y, m, d)
  // Reject impossible dates (e.g. 2026-02-30) by round-tripping.
  guard civil_from_days(days) == (y, m, d) else { return None }
  Some(days)
}

///|
fn parse_wire_hm(cs : ArrayView[Char]) -> Int64? {
  // "HH:MM" with an optional ":SS" (seconds are accepted and dropped).
  guard (cs.length() == 5 || cs.length() == 8) && cs[2] == ':' else {
    return None
  }
  guard parse_wire_digits(cs[0:2]) is Some(h) &&
    parse_wire_digits(cs[3:5]) is Some(mi) else {
    return None
  }
  if cs.length() == 8 {
    guard cs[5] == ':' && parse_wire_digits(cs[6:8]) is Some(s) && s < 60L else {
      return None
    }
  }
  guard h < 24L && mi < 60L else { return None }
  Some(h * 60L + mi)
}

///|
/// Parse a `format_date_wire` value for `mode` back to epoch milliseconds
/// (UTC). `date` keeps `base_ms`'s time of day and `time` keeps its day,
/// matching `NSDatePicker` element masks. Returns `None` for invalid input
/// (bad shape, out-of-range fields, impossible dates such as `2026-02-30`).
/// `datetime` accepts a `'T'` or `' '` separator.
pub fn parse_date_wire(
  text : String,
  mode : String,
  base_ms~ : Double = 0.0,
) -> Double? {
  let cs = text.trim().to_owned().to_array()
  let base_day = (base_ms / MS_PER_DAY).floor()
  let base_tod = base_ms - base_day * MS_PER_DAY
  match mode {
    "time" =>
      parse_wire_hm(cs[:]).map(fn(min) {
        base_day * MS_PER_DAY + min.to_double() * 60000.0
      })
    "datetime" => {
      guard cs.length() >= 16 && (cs[10] == 'T' || cs[10] == ' ') else {
        return None
      }
      match (parse_wire_ymd(cs[0:10]), parse_wire_hm(cs[11:])) {
        (Some(days), Some(min)) =>
          Some(days.to_double() * MS_PER_DAY + min.to_double() * 60000.0)
        _ => None
      }
    }
    _ =>
      parse_wire_ymd(cs[:]).map(fn(days) {
        days.to_double() * MS_PER_DAY + base_tod
      })
  }
}

///|
fn is_hex_digit(c : Char) -> Bool {
  (c >= '0' && c <= '9') || (c >= 'a' && c <= 'f') || (c >= 'A' && c <= 'F')
}

///|
/// Normalize a user/wire hex color (`"#rgb"`, `"#rrggbb"`, `"#rrggbbaa"`,
/// with or without `'#'`) to the lowercase `"#rrggbb"` shape every
/// `color_well` emits in `ChangeStr` (AppKit's `NSColorWell` shape; alpha is
/// dropped). Returns `None` for anything else.
pub fn normalize_hex_color(raw : String) -> String? {
  let trimmed = raw.trim().to_owned()
  let body = match trimmed.strip_prefix("#") {
    Some(rest) => rest.to_owned()
    None => trimmed
  }
  let cs = body.to_array()
  guard cs.length() == 3 || cs.length() == 6 || cs.length() == 8 else {
    return None
  }
  for c in cs {
    if !is_hex_digit(c) {
      return None
    }
  }
  let sb = StringBuilder()
  sb.write_char('#')
  if cs.length() == 3 {
    for c in cs {
      sb.write_char(c)
      sb.write_char(c)
    }
  } else {
    for i in 0..<6 {
      sb.write_char(cs[i])
    }
  }
  Some(sb.to_string().to_lower())
}

///|
/// Split an epoch-milliseconds `date_picker` value into UTC wall-clock
/// fields `(year, month 1-12, day, hour, minute)` for native pickers that
/// speak calendar fields (Android picker dialogs, GTK `Calendar`, Win32
/// `SYSTEMTIME`). Seconds are dropped, matching `format_date_wire`.
pub fn date_wire_fields(
  epoch_ms : Double,
) -> (Int32, Int32, Int32, Int32, Int32) {
  let day = (epoch_ms / MS_PER_DAY).floor()
  let rem_min = ((epoch_ms - day * MS_PER_DAY) / 60000.0).floor().to_int64()
  let (y, m, d) = civil_from_days(day.to_int64())
  (
    y.to_int(),
    m.to_int(),
    d.to_int(),
    (rem_min / 60L).to_int(),
    (rem_min % 60L).to_int(),
  )
}

///|
/// Inverse of `date_wire_fields`: UTC calendar fields to epoch milliseconds.
/// Returns `None` for out-of-range or impossible fields (e.g. February 30).
pub fn date_from_wire_fields(
  year : Int32,
  month : Int32,
  day : Int32,
  hour : Int32,
  minute : Int32,
) -> Double? {
  guard month >= 1 &&
    month <= 12 &&
    day >= 1 &&
    day <= 31 &&
    hour >= 0 &&
    hour < 24 &&
    minute >= 0 &&
    minute < 60 else {
    return None
  }
  let (y, m, d) = (year.to_int64(), month.to_int64(), day.to_int64())
  let days = days_from_civil(y, m, d)
  guard civil_from_days(days) == (y, m, d) else { return None }
  Some(
    days.to_double() * MS_PER_DAY + (hour * 60 + minute).to_double() * 60000.0,
  )
}

///|
/// Highest integer position of a `stepper` over `[min, max]` at `step`,
/// for integer-only native steppers (Android `NumberPicker`, Win32 up-down):
/// position `i` is the value `min + i * step`. A non-positive `step` or an
/// empty range yields `0`; the count is capped at `1_000_000`.
pub fn stepper_max_index(min : Double, max : Double, step : Double) -> Int32 {
  if !(step > 0.0) || !(max > min) {
    return 0
  }
  let n = ((max - min) / step + 1.0e-9).floor()
  if n > 1000000.0 {
    1000000
  } else {
    n.to_int()
  }
}

///|
/// The `stepper` value at integer position `index` (see
/// `stepper_max_index`), clamped to `[min, max]` and rounded to 1e-9 so
/// fractional steps do not leak float noise (`0.1 * 3` is `0.3`).
pub fn stepper_value_at(
  index : Int32,
  min : Double,
  max : Double,
  step : Double,
) -> Double {
  let s = if step > 0.0 { step } else { 1.0 }
  let raw = ((min + index.to_double() * s) * 1.0e9).round() / 1.0e9
  if raw < min {
    min
  } else if max >= min && raw > max {
    max
  } else {
    raw
  }
}

///|
/// The integer position nearest to `value` (clamped to
/// `[0, stepper_max_index(min, max, step)]`).
pub fn stepper_index_of(
  value : Double,
  min : Double,
  max : Double,
  step : Double,
) -> Int32 {
  let hi = stepper_max_index(min, max, step)
  let s = if step > 0.0 { step } else { 1.0 }
  let raw = ((value - min) / s).round()
  if !(raw > 0.0) {
    0
  } else if raw >= hi.to_double() {
    hi
  } else {
    raw.to_int()
  }
}

///|
/// Display text for a `stepper` value: integral values without a decimal
/// point (`3`), others with MoonBit's shortest round-trip form (`0.25`).
pub fn format_stepper_wire(v : Double) -> String {
  if v == v.floor() && v.abs() < 1.0e15 {
    v.to_int64().to_string()
  } else {
    v.to_string()
  }
}

///|
fn hex_nibble(c : Char) -> Int32 {
  if c >= '0' && c <= '9' {
    c.to_int() - '0'.to_int()
  } else if c >= 'a' && c <= 'f' {
    c.to_int() - 'a'.to_int() + 10
  } else {
    c.to_int() - 'A'.to_int() + 10
  }
}

///|
/// Parse a `color_well` hex value (any `normalize_hex_color` shape) into
/// 8-bit `(r, g, b)` channels.
pub fn hex_color_channels(raw : String) -> (Int32, Int32, Int32)? {
  guard normalize_hex_color(raw) is Some(hex) else { return None }
  let cs = hex.to_array()
  Some(
    (
      hex_nibble(cs[1]) * 16 + hex_nibble(cs[2]),
      hex_nibble(cs[3]) * 16 + hex_nibble(cs[4]),
      hex_nibble(cs[5]) * 16 + hex_nibble(cs[6]),
    ),
  )
}

///|
/// Format 8-bit channels (each clamped to `0..=255`) as the `"#rrggbb"`
/// `color_well` wire value.
pub fn hex_color_from_channels(r : Int32, g : Int32, b : Int32) -> String {
  let digits = "0123456789abcdef".to_array()
  let sb = StringBuilder()
  sb.write_char('#')
  for c0 in [r, g, b] {
    let c = c0.max(0).min(255)
    sb.write_char(digits[c >> 4])
    sb.write_char(digits[c & 0xF])
  }
  sb.to_string()
}
