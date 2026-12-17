///|
/// Pure-MoonBit CLDR-aligned fallback `IntlDriver` closing the
/// `HERMES_ENABLE_INTL=OFF` gap on every target without `libicucore` or C ICU.

///|
pub(all) struct FallbackIntlDriver {
  _pad : Int32
}

///|
pub fn FallbackIntlDriver::new() -> FallbackIntlDriver {
  { _pad: 0, }
}

///|
fn round_scaled(val : Double, frac : Int32) -> (Bool, Int64, Int64) {
  let neg = val < 0.0
  let abs_val = if neg { -val } else { val }
  let mut scale = 1.0
  for _ in 0..<frac {
    scale = scale * 10.0
  }
  let scaled = (abs_val * scale + 0.5).to_int64()
  let mut int_scale = 1L
  for _ in 0..<frac {
    int_scale = int_scale * 10L
  }
  let whole = scaled / int_scale
  let frac_part = scaled % int_scale
  (neg, whole, frac_part)
}

///|
fn insert_grouping(digits : String, sep : Char) -> String {
  let n = digits.length()
  if n <= 3 {
    return digits
  }
  let sb = StringBuilder()
  let first = n % 3
  let mut i = 0
  if first > 0 {
    for _ in 0..<first {
      sb.write_char(Int32::unsafe_to_char(digits[i].to_int()))
      i = i + 1
    }
    if i < n {
      sb.write_char(sep)
    }
  }
  let mut count = 0
  while i < n {
    if count > 0 && count % 3 == 0 {
      sb.write_char(sep)
    }
    sb.write_char(Int32::unsafe_to_char(digits[i].to_int()))
    count = count + 1
    i = i + 1
  }
  sb.to_string()
}

///|
fn format_fraction_digits(frac : Int64, min_f : Int32, max_f : Int32) -> String {
  if max_f <= 0 {
    return ""
  }
  let raw = frac.to_string()
  let padded = StringBuilder()
  let mut pad = max_f - raw.length()
  while pad > 0 {
    padded.write_char('0')
    pad = pad - 1
  }
  padded.write_string(raw)
  let full = padded.to_string()
  let mut keep = full.length()
  while keep > min_f && full[keep - 1].to_int() == '0'.to_int() {
    keep = keep - 1
  }
  if keep == 0 {
    ""
  } else {
    let out = StringBuilder()
    for i in 0..<keep {
      out.write_char(Int32::unsafe_to_char(full[i].to_int()))
    }
    out.to_string()
  }
}

///|
fn locale_separators(locale : LocaleId) -> (Char, Char) {
  if locale.language == "de" ||
    locale.language == "es" ||
    locale.language == "it" ||
    locale.language == "pt" {
    ('.', ',')
  } else if locale.language == "fr" || locale.language == "ru" {
    (' ', ',')
  } else {
    (',', '.')
  }
}

///|
fn currency_prefix(code : String) -> String {
  let upper = ascii_upper(code)
  if upper == "USD" {
    "$"
  } else if upper == "EUR" {
    "€"
  } else if upper == "GBP" {
    "£"
  } else if upper == "JPY" || upper == "CNY" {
    "¥"
  } else {
    upper + " "
  }
}

///|
/// Howard Hinnant civil-from-days algorithm (UTC Gregorian calendar).
fn epoch_ms_to_utc_parts(
  epoch_ms : Int64,
) -> (Int32, Int32, Int32, Int32, Int32, Int32) {
  let mut total_sec = epoch_ms / 1000L
  let mut rem_ms = epoch_ms % 1000L
  if rem_ms < 0L {
    rem_ms = rem_ms + 1000L
    total_sec = total_sec - 1L
  }
  let mut days = total_sec / 86400L
  let mut sec_of_day = total_sec % 86400L
  if sec_of_day < 0L {
    sec_of_day = sec_of_day + 86400L
    days = days - 1L
  }
  let hour = (sec_of_day / 3600L).to_int()
  let min = (sec_of_day % 3600L / 60L).to_int()
  let sec = (sec_of_day % 60L).to_int()

  let z = days + 719468L
  let era = (if z >= 0L { z } else { z - 146096L }) / 146097L
  let doe = z - era * 146097L
  let yoe = (doe - doe / 1460L + doe / 36524L - doe / 146096L) / 365L
  let mut y = yoe + era * 400L
  let doy = doe - (365L * yoe + yoe / 4L - yoe / 100L)
  let mp = (5L * doy + 2L) / 153L
  let d = (doy - (153L * mp + 2L) / 5L + 1L).to_int()
  let m = (mp + (if mp < 10L { 3L } else { -9L })).to_int()
  if m <= 2 {
    y = y + 1L
  }
  (y.to_int(), m, d, hour, min, sec)
}

///|
fn pad2(v : Int32) -> String {
  if v < 10 {
    "0\{v}"
  } else {
    "\{v}"
  }
}

///|
fn month_short_en(m : Int32) -> String {
  let names = [
    "Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov",
    "Dec",
  ]
  if m >= 1 && m <= 12 {
    names[m - 1]
  } else {
    "???"
  }
}

///|
fn unit_word(unit : RelativeTimeUnit, plural : Bool, short : Bool) -> String {
  match (unit, short, plural) {
    (Year, true, _) => "yr"
    (Year, false, false) => "year"
    (Year, false, true) => "years"
    (Quarter, true, _) => "qtr"
    (Quarter, false, false) => "quarter"
    (Quarter, false, true) => "quarters"
    (Month, true, _) => "mo"
    (Month, false, false) => "month"
    (Month, false, true) => "months"
    (Week, true, _) => "wk"
    (Week, false, false) => "week"
    (Week, false, true) => "weeks"
    (Day, true, _) => "day"
    (Day, false, false) => "day"
    (Day, false, true) => "days"
    (Hour, true, _) => "hr"
    (Hour, false, false) => "hour"
    (Hour, false, true) => "hours"
    (Minute, true, _) => "min"
    (Minute, false, false) => "minute"
    (Minute, false, true) => "minutes"
    (Second, true, _) => "sec"
    (Second, false, false) => "second"
    (Second, false, true) => "seconds"
  }
}

///|
fn fold_latin_case_and_diacritic(
  c : Char,
  fold_case : Bool,
  fold_accent : Bool,
) -> Int32 {
  let cp = c.to_int()
  if fold_accent {
    // Minimal Latin-1 diacritic folding for base collation tests.
    if cp == 0x00E9 || cp == 0x00E8 || cp == 0x00EA || cp == 0x00EB {
      return 'e'.to_int()
    }
    if cp == 0x00C9 || cp == 0x00C8 || cp == 0x00CA || cp == 0x00CB {
      return if fold_case { 'e'.to_int() } else { 'E'.to_int() }
    }
    if cp == 0x00E1 || cp == 0x00E0 || cp == 0x00E2 || cp == 0x00E4 {
      return 'a'.to_int()
    }
    if cp == 0x00C1 || cp == 0x00C0 || cp == 0x00C2 || cp == 0x00C4 {
      return if fold_case { 'a'.to_int() } else { 'A'.to_int() }
    }
  }
  if fold_case && cp >= 'A'.to_int() && cp <= 'Z'.to_int() {
    cp + 32
  } else {
    cp
  }
}

///|
fn is_digit_char(cp : Int32) -> Bool {
  cp >= '0'.to_int() && cp <= '9'.to_int()
}

///|
pub impl IntlDriver for FallbackIntlDriver with fn format_number(
  _,
  locale,
  options,
  value,
) {
  let mut min_f = options.minimum_fraction_digits
  let mut max_f = options.maximum_fraction_digits
  let scaled_val = match options.style {
    Percent => value * 100.0
    Currency(_) => {
      if min_f == 0 && max_f == 3 {
        min_f = 2
        max_f = 2
      }
      value
    }
    Decimal => value
  }
  if max_f < min_f {
    raise IntlError::UnsupportedOption(
      "maximumFractionDigits < minimumFractionDigits",
    )
  }
  let (neg, whole, frac) = round_scaled(scaled_val, max_f)
  let (grp_sep, dec_sep) = locale_separators(locale)
  let whole_str = if options.use_grouping {
    insert_grouping(whole.to_string(), grp_sep)
  } else {
    whole.to_string()
  }
  let frac_str = format_fraction_digits(frac, min_f, max_f)
  let num_sb = StringBuilder()
  if neg {
    num_sb.write_char('-')
  }
  match options.style {
    Currency(code) => num_sb.write_string(currency_prefix(code))
    _ => ()
  }
  num_sb.write_string(whole_str)
  if frac_str != "" {
    num_sb.write_char(dec_sep)
    num_sb.write_string(frac_str)
  }
  match options.style {
    Percent => num_sb.write_char('%')
    _ => ()
  }
  num_sb.to_string()
}

///|
pub impl IntlDriver for FallbackIntlDriver with fn format_date_time(
  _,
  locale,
  options,
  epoch_ms,
) {
  let (y, m, d, hh, mm, ss) = epoch_ms_to_utc_parts(epoch_ms)
  let date_part = match options.date_style {
    Iso8601 => "\{y}-\{pad2(m)}-\{pad2(d)}"
    Short =>
      if locale.language == "en" && locale.region == Some("US") {
        "\{m}/\{d}/\{y}"
      } else if locale.language == "ja" || locale.language == "zh" {
        "\{y}/\{m}/\{d}"
      } else {
        "\{pad2(d)}.\{pad2(m)}.\{y}"
      }
    Medium | Long =>
      if locale.language == "ja" || locale.language == "zh" {
        "\{y}年\{m}月\{d}日"
      } else {
        "\{month_short_en(m)} \{d}, \{y}"
      }
  }
  if options.include_time {
    "\{date_part} \{pad2(hh)}:\{pad2(mm)}:\{pad2(ss)}"
  } else {
    date_part
  }
}

///|
pub impl IntlDriver for FallbackIntlDriver with fn select_plural(
  _,
  locale,
  plural_type,
  value,
) {
  let abs_v = if value < 0.0 { -value } else { value }
  let is_int = abs_v.to_int64().to_double() == abs_v
  let n = abs_v.to_int64()
  match plural_type {
    Ordinal =>
      if locale.language == "en" && is_int {
        let mod10 = n % 10L
        let mod100 = n % 100L
        if mod10 == 1L && mod100 != 11L {
          One
        } else if mod10 == 2L && mod100 != 12L {
          Two
        } else if mod10 == 3L && mod100 != 13L {
          Few
        } else {
          Other
        }
      } else {
        Other
      }
    Cardinal =>
      if locale.language == "zh" || locale.language == "ja" {
        Other
      } else if locale.language == "fr" {
        if n == 0L || n == 1L {
          One
        } else {
          Other
        }
      } else if locale.language == "ru" {
        if !is_int {
          Other
        } else {
          let mod10 = n % 10L
          let mod100 = n % 100L
          if mod10 == 1L && mod100 != 11L {
            One
          } else if mod10 >= 2L && mod10 <= 4L && (mod100 < 12L || mod100 > 14L) {
            Few
          } else {
            Many
          }
        }
      } else if locale.language == "ar" {
        if !is_int {
          Other
        } else if n == 0L {
          Zero
        } else if n == 1L {
          One
        } else if n == 2L {
          Two
        } else {
          let mod100 = n % 100L
          if mod100 >= 3L && mod100 <= 10L {
            Few
          } else if mod100 >= 11L {
            Many
          } else {
            Other
          }
        }
      } else if is_int && n == 1L {
        One
      } else {
        Other
      }
  }
}

///|
pub impl IntlDriver for FallbackIntlDriver with fn select_plural_range(
  self,
  locale,
  plural_type,
  start,
  end,
) {
  let _ = start
  // CLDR range rule for most locales (including en/de/ru) falls back to end category.
  let c_end = self.select_plural(locale, plural_type, end)
  if locale.language == "fr" && c_end == One {
    One
  } else {
    c_end
  }
}

///|
pub impl IntlDriver for FallbackIntlDriver with fn plural_categories(
  _,
  locale,
  plural_type,
) {
  match plural_type {
    Ordinal =>
      if locale.language == "en" {
        [One, Two, Few, Other]
      } else {
        [Other]
      }
    Cardinal =>
      if locale.language == "zh" || locale.language == "ja" {
        [Other]
      } else if locale.language == "ru" {
        [One, Few, Many, Other]
      } else if locale.language == "ar" {
        [Zero, One, Two, Few, Many, Other]
      } else {
        [One, Other]
      }
  }
}

///|
pub impl IntlDriver for FallbackIntlDriver with fn compare_strings(
  _,
  locale,
  options,
  a,
  b,
) {
  let numeric = options.numeric || locale.extensions.get("kn") == Some("true")
  let fold_case = options.sensitivity == Base || options.sensitivity == Accent
  let fold_accent = options.sensitivity == Base || options.sensitivity == Case
  let ca : Array[Int32] = []
  let cb : Array[Int32] = []
  for ch in a {
    ca.push(fold_latin_case_and_diacritic(ch, fold_case, fold_accent))
  }
  for ch in b {
    cb.push(fold_latin_case_and_diacritic(ch, fold_case, fold_accent))
  }
  let mut ia = 0
  let mut ib = 0
  while ia < ca.length() && ib < cb.length() {
    if numeric && is_digit_char(ca[ia]) && is_digit_char(cb[ib]) {
      let mut na = 0L
      while ia < ca.length() && is_digit_char(ca[ia]) {
        na = na * 10L + (ca[ia] - '0'.to_int()).to_int64()
        ia = ia + 1
      }
      let mut nb = 0L
      while ib < cb.length() && is_digit_char(cb[ib]) {
        nb = nb * 10L + (cb[ib] - '0'.to_int()).to_int64()
        ib = ib + 1
      }
      if na < nb {
        return -1
      } else if na > nb {
        return 1
      }
    } else {
      if ca[ia] < cb[ib] {
        return -1
      } else if ca[ia] > cb[ib] {
        return 1
      }
      ia = ia + 1
      ib = ib + 1
    }
  }
  if ia < ca.length() {
    1
  } else if ib < cb.length() {
    -1
  } else {
    0
  }
}

///|
pub impl IntlDriver for FallbackIntlDriver with fn display_name(
  _,
  locale,
  options,
  code,
) {
  let upper = ascii_upper(code)
  let lower = ascii_lower(code)
  let hit : String? = match options.kind {
    Language =>
      if locale.language == "zh" {
        if lower == "en" {
          Some("英语")
        } else if lower == "zh" {
          Some("中文")
        } else if lower == "ja" {
          Some("日语")
        } else if lower == "fr" {
          Some("法语")
        } else if lower == "de" {
          Some("德语")
        } else {
          None
        }
      } else if lower == "en" {
        Some("English")
      } else if lower == "zh" {
        Some("Chinese")
      } else if lower == "ja" {
        Some("Japanese")
      } else if lower == "fr" {
        Some("French")
      } else if lower == "de" {
        Some("German")
      } else {
        None
      }
    Region =>
      if upper == "US" {
        Some(if options.style == Short { "US" } else { "United States" })
      } else if upper == "CN" {
        Some("China")
      } else if upper == "JP" {
        Some("Japan")
      } else if upper == "GB" {
        Some(if options.style == Short { "UK" } else { "United Kingdom" })
      } else {
        None
      }
    Script =>
      if ascii_title(code) == "Hans" {
        Some("Simplified Han")
      } else if ascii_title(code) == "Hant" {
        Some("Traditional Han")
      } else if ascii_title(code) == "Latn" {
        Some("Latin")
      } else {
        None
      }
    Currency =>
      if upper == "USD" {
        Some("US Dollar")
      } else if upper == "EUR" {
        Some("Euro")
      } else if upper == "JPY" {
        Some("Japanese Yen")
      } else if upper == "CNY" {
        Some("Chinese Yuan")
      } else {
        None
      }
    Calendar =>
      if lower == "gregory" || lower == "gregorian" {
        Some("Gregorian Calendar")
      } else if lower == "iso8601" {
        Some("ISO-8601 Calendar")
      } else {
        None
      }
    DateTimeField =>
      if lower == "year" {
        Some("year")
      } else if lower == "month" {
        Some("month")
      } else if lower == "day" {
        Some("day")
      } else if lower == "weekday" {
        Some("day of the week")
      } else {
        None
      }
  }
  match hit {
    Some(s) => Some(s)
    None => if options.fallback_none { None } else { Some(code) }
  }
}

///|
pub impl IntlDriver for FallbackIntlDriver with fn format_relative_time(
  _,
  locale,
  options,
  value,
  unit,
) {
  let _ = locale
  let n = value.to_int64()
  let abs_n = if n < 0L { -n } else { n }
  if !options.numeric_always {
    match (unit, n) {
      (Day, -1L) => return "yesterday"
      (Day, 0L) => return "today"
      (Day, 1L) => return "tomorrow"
      _ => ()
    }
  }
  let w = unit_word(unit, abs_n != 1L, options.style == Short)
  if n < 0L {
    "\{abs_n} \{w} ago"
  } else {
    "in \{abs_n} \{w}"
  }
}

///|
pub impl IntlDriver for FallbackIntlDriver with fn format_list(
  _,
  locale,
  options,
  items,
) {
  let n = items.length()
  if n == 0 {
    return ""
  }
  if n == 1 {
    return items[0]
  }
  let conj = match options.list_type {
    Conjunction =>
      if options.style == Narrow {
        ", "
      } else if locale.language == "de" {
        "und"
      } else {
        "and"
      }
    Disjunction => "or"
    Unit => if options.style == Long { "and" } else { "" }
  }
  if n == 2 {
    if conj == "" || conj == ", " {
      return "\{items[0]}, \{items[1]}"
    } else {
      return "\{items[0]} \{conj} \{items[1]}"
    }
  }
  let sb = StringBuilder()
  for i in 0..<(n - 1) {
    if i > 0 {
      sb.write_string(", ")
    }
    sb.write_string(items[i])
  }
  if conj == "" || conj == ", " {
    sb.write_string(", ")
  } else if locale.language == "de" {
    sb.write_string(" \{conj} ")
  } else {
    sb.write_string(", \{conj} ")
  }
  sb.write_string(items[n - 1])
  sb.to_string()
}

///|
pub extend FallbackIntlDriver with IntlDriver::{
  format_number,
  format_date_time,
  select_plural,
  select_plural_range,
  plural_categories,
  compare_strings,
  display_name,
  format_relative_time,
  format_list,
}
