///|
/// Headless numeric range, stepping, scale mapping (linear/logarithmic),
/// keyboard digit normalization, and decimal-precision text formatting.

///|
const NUMERIC_PAGE : Double = 0.1

///|
const NUMERIC_FREE_STEP : Double = 0.01

///|
/// Canonical shortest text (`1` not `1.0`, `"0"` never `"-0"`).
pub fn number_text(v : Double) -> String {
  if v == 0.0 {
    return "0"
  }
  if !v.is_nan() && !v.is_inf() && v == v.trunc() && v.abs() < 9.0e15 {
    v.to_int64().to_string()
  } else {
    v.to_string()
  }
}

///|
#derive(Eq, Debug)
pub(all) enum NumericScale {
  Linear
  Logarithmic
}

///|
pub fn NumericScale::of_text(text : String) -> NumericScale {
  if text == "logarithmic" {
    Logarithmic
  } else {
    Linear
  }
}

///|
#derive(Eq, Debug)
pub struct NumericRange {
  min : Double
  max : Double
  step : Double
  scale : NumericScale
}

///|
pub fn NumericRange::new(
  min : Double,
  max : Double,
  step : Double,
  scale : NumericScale,
) -> NumericRange {
  let min = if numeric_finite(min) { min } else { 0.0 }
  let max = if numeric_finite(max) && max >= min { max } else { min }
  let step = if numeric_finite(step) && step > 0.0 { step } else { 0.0 }
  let scale = match scale {
    Logarithmic if min > 0.0 && max > min => Logarithmic
    _ => Linear
  }
  { min, max, step, scale, }
}

///|
pub fn NumericRange::min(self : NumericRange) -> Double {
  self.min
}

///|
pub fn NumericRange::max(self : NumericRange) -> Double {
  self.max
}

///|
pub fn NumericRange::step(self : NumericRange) -> Double {
  self.step
}

///|
pub fn NumericRange::clamp(self : NumericRange, v : Double) -> Double {
  if v.is_nan() || v < self.min {
    self.min
  } else if v > self.max {
    self.max
  } else {
    v
  }
}

///|
pub fn NumericRange::snap(self : NumericRange, v : Double) -> Double {
  let v = self.clamp(v)
  if self.step == 0.0 {
    return v
  }
  let k = ((v - self.min) / self.step).floor()
  let lo = self.min + k * self.step
  let hi = if lo + self.step < self.max { lo + self.step } else { self.max }
  let nearest = if v - lo < hi - v { lo } else { hi }
  self.clamp(self.round(nearest))
}

///|
fn NumericRange::decimals(self : NumericRange) -> Int32 {
  let ds = numeric_decimals(self.step)
  let dm = numeric_decimals(self.min)
  if ds > dm {
    ds
  } else {
    dm
  }
}

///|
fn NumericRange::round(self : NumericRange, v : Double) -> Double {
  let scale = numeric_pow10(self.decimals())
  (v * scale).round() / scale
}

///|
pub fn NumericRange::fraction(self : NumericRange, v : Double) -> Double {
  let v = self.clamp(v)
  if self.max <= self.min {
    return 0.0
  }
  let f = match self.scale {
    Linear => (v - self.min) / (self.max - self.min)
    Logarithmic => numeric_ln(v / self.min) / numeric_ln(self.max / self.min)
  }
  numeric_unit(f)
}

///|
pub fn NumericRange::value_at(self : NumericRange, fraction : Double) -> Double {
  let f = if fraction.is_nan() { 0.0 } else { numeric_unit(fraction) }
  let v = match self.scale {
    Linear => self.min + (self.max - self.min) * f
    Logarithmic => self.min * @math.pow(self.max / self.min, f)
  }
  self.clamp(v)
}

///|
pub fn NumericRange::step_by(
  self : NumericRange,
  v : Double,
  steps : Double,
) -> Double {
  let step = if self.step > 0.0 {
    self.step
  } else {
    (self.max - self.min) * NUMERIC_FREE_STEP
  }
  let from = self.clamp(v)
  let next = from + steps * step
  if self.step > 0.0 {
    let grid = self.snap(from)
    if (grid - from).abs() > step * 1.0e-9 &&
      ((steps > 0.0 && grid > from) || (steps < 0.0 && grid < from)) {
      return grid
    }
    self.snap(next)
  } else {
    self.clamp(next)
  }
}

///|
pub fn NumericRange::page(
  self : NumericRange,
  v : Double,
  direction : Double,
) -> Double {
  let from = self.clamp(v)
  let next = self.snap(
    self.value_at(self.fraction(from) + direction * NUMERIC_PAGE),
  )
  if next == self.snap(from) {
    self.step_by(from, direction)
  } else {
    next
  }
}

///|
pub fn NumericRange::format(self : NumericRange, v : Double) -> String {
  let text = numeric_fixed(v, self.decimals())
  if !text.contains(".") {
    return text
  }
  let chars = text.to_array()
  let mut end = chars.length()
  while end > 0 && chars[end - 1] == '0' {
    end = end - 1
  }
  if end > 0 && chars[end - 1] == '.' {
    end = end - 1
  }
  let out = String::from_array(chars[:end])
  if out == "-0" {
    "0"
  } else {
    out
  }
}

///|
pub fn normalize_number_text(text : String) -> String {
  let sb = StringBuilder()
  let mut points = 0
  let mut commas = 0
  for c in text {
    let code = c.to_int()
    let d = if code >= 0xFF10 && code <= 0xFF19 {
      (code - 0xFF10 + '0'.to_int()).to_char().unwrap_or(c)
    } else if code == 0xFF0B {
      '+'
    } else if code == 0xFF0D || code == 0x2212 {
      '-'
    } else if code == 0xFF0E || code == 0x3002 {
      '.'
    } else if code == 0xFF0C {
      ','
    } else {
      c
    }
    if d == '.' {
      points = points + 1
    } else if d == ',' {
      commas = commas + 1
    }
    sb.write_char(d)
  }
  let ascii = sb.to_string()
  if points == 0 && commas == 1 {
    ascii.replace(old=",", new=".")
  } else {
    ascii
  }
}

///|
pub fn is_number_text(text : String) -> Bool {
  let mut first = true
  let mut point = false
  for c in text {
    if c == '+' || c == '-' {
      if !first {
        return false
      }
    } else if c == '.' {
      if point {
        return false
      }
      point = true
    } else if c < '0' || c > '9' {
      return false
    }
    first = false
  }
  true
}

///|
pub fn parse_number(text : String) -> Double? {
  let text = numeric_trim(text)
  if !is_number_text(text) {
    return None
  }
  let mut negative = false
  let mut mantissa = 0.0
  let mut fraction_digits = 0
  let mut digits = 0
  let mut point = false
  for c in text {
    if c == '-' {
      negative = true
    } else if c == '.' {
      point = true
    } else if c >= '0' && c <= '9' {
      digits = digits + 1
      mantissa = mantissa * 10.0 + (c.to_int() - '0'.to_int()).to_double()
      if point {
        fraction_digits = fraction_digits + 1
      }
    }
  }
  if digits == 0 {
    return None
  }
  let v = mantissa / numeric_pow10(fraction_digits)
  if !numeric_finite(v) {
    None
  } else if negative {
    Some(-v)
  } else {
    Some(v)
  }
}

///|
pub fn numeric_steps(step : Double, n : Double) -> Double {
  let scale = numeric_pow10(numeric_decimals(step))
  (step * scale * n).round() / scale
}

///|
pub fn numeric_offset(v : Double, delta : Double) -> Double {
  let dv = numeric_decimals(v)
  let dd = numeric_decimals(delta)
  let scale = numeric_pow10(if dv > dd { dv } else { dd })
  let r = ((v + delta) * scale).round() / scale
  if numeric_finite(r) {
    r
  } else {
    v + delta
  }
}

///|
pub fn numeric_clamp_to(v : Double, min : Double?, max : Double?) -> Double {
  let v = match min {
    Some(lo) if v < lo || v.is_nan() => lo
    _ => v
  }
  match max {
    Some(hi) if v > hi => hi
    _ => v
  }
}

///|
fn numeric_text_fraction_digits(text : String) -> Int32 {
  let mut seen = false
  let mut n = 0
  for c in text {
    if seen {
      n = n + 1
    } else if c == '.' {
      seen = true
    }
  }
  n
}

///|
pub fn numeric_step_text(
  text : String,
  up : Bool,
  step : Double,
  min : Double?,
  max : Double?,
) -> String? {
  let current = parse_number(text)
  let from = current.unwrap_or(0.0)
  let mut next = if up { from + step } else { from - step }
  let td = numeric_text_fraction_digits(numeric_trim(text))
  let sd = numeric_decimals(step)
  let mut digits = if td > sd { td } else { sd }
  match min {
    Some(lo) if next < lo => {
      next = lo
      let d = numeric_decimals(lo)
      if d > digits {
        digits = d
      }
    }
    _ => ()
  }
  match max {
    Some(hi) if next > hi => {
      next = hi
      let d = numeric_decimals(hi)
      if d > digits {
        digits = d
      }
    }
    _ => ()
  }
  match current {
    Some(c) => {
      let moved = if up { next > c } else { next < c }
      if !moved {
        return None
      }
    }
    None => ()
  }
  Some(numeric_fixed(next, digits))
}

///|
pub fn numeric_can_step_text(
  text : String,
  up : Bool,
  step : Double,
  min : Double?,
  max : Double?,
) -> Bool {
  match parse_number(text) {
    None => true
    Some(current) => {
      let next = numeric_clamp_to(
        if up {
          current + step
        } else {
          current - step
        },
        min,
        max,
      )
      if up {
        next > current
      } else {
        next < current
      }
    }
  }
}

///|
pub fn numeric_decimals(x : Double) -> Int32 {
  if !numeric_finite(x) {
    return 0
  }
  let mut v = x.abs()
  let mut d = 0
  while d < 10 &&
        (v - v.round()).abs() > 1.0e-9 * (if v > 1.0 { v } else { 1.0 }) {
    v = v * 10.0
    d = d + 1
  }
  d
}

///|
fn numeric_fixed(v : Double, digits : Int32) -> String {
  if !numeric_finite(v) {
    return v.to_string()
  }
  let n = (v * numeric_pow10(digits)).round()
  if !(n.abs() < 9.0e15) {
    return number_text(v)
  }
  let negative = n < 0.0
  let mut body = n.abs().to_int64().to_string()
  if digits > 0 {
    while body.length() <= digits {
      body = "0" + body
    }
    let chars = body.to_array()
    let cut = chars.length() - digits
    let sb = StringBuilder()
    for i, c in chars {
      if i == cut {
        sb.write_char('.')
      }
      sb.write_char(c)
    }
    body = sb.to_string()
  }
  if negative {
    "-" + body
  } else {
    body
  }
}

///|
fn numeric_trim(text : String) -> String {
  let chars = text.to_array()
  let mut start = 0
  let mut end = chars.length()
  let space = (c : Char) => {
    c == ' ' || c == '\t' || c == '\n' || c == '\r' || c == '\u{3000}'
  }
  while start < end && space(chars[start]) {
    start = start + 1
  }
  while end > start && space(chars[end - 1]) {
    end = end - 1
  }
  if start == 0 && end == chars.length() {
    text
  } else {
    String::from_array(chars[start:end])
  }
}

///|
fn numeric_finite(x : Double) -> Bool {
  !x.is_nan() && !x.is_inf()
}

///|
fn numeric_unit(f : Double) -> Double {
  if f < 0.0 {
    0.0
  } else if f > 1.0 {
    1.0
  } else {
    f
  }
}

///|
fn numeric_pow10(d : Int32) -> Double {
  let mut scale = 1.0
  for _ in 0..<d {
    scale = scale * 10.0
  }
  scale
}

///|
fn numeric_ln(x : Double) -> Double {
  if !(x > 0.0) || x.is_inf() {
    return 0.0
  }
  let mut m = x
  let mut k = 0.0
  while m >= 2.0 {
    m = m / 2.0
    k = k + 1.0
  }
  while m < 1.0 {
    m = m * 2.0
    k = k - 1.0
  }
  let z = (m - 1.0) / (m + 1.0)
  let z2 = z * z
  let mut term = z
  let mut sum = 0.0
  for i = 0; i < 40; i = i + 1 {
    sum = sum + term / (2 * i + 1).to_double()
    term = term * z2
  }
  2.0 * sum + k * 0.6931471805599453
}
