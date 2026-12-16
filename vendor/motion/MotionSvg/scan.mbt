///|
/// A cursor over the numbers of path data, point lists and transforms.
priv struct Scanner {
  src : StringView
  len : Int32
  mut pos : Int32
}

///|
fn Scanner::new(s : String) -> Scanner {
  { src: s[:], len: s.length(), pos: 0, }
}

///|
fn Scanner::new_sv(src : StringView) -> Scanner {
  { src, len: src.length(), pos: 0, }
}

///|
#inline
fn Scanner::done(self : Scanner) -> Bool {
  self.pos >= self.len
}

///|
#inline
fn Scanner::peek(self : Scanner) -> Char? {
  if self.done() {
    None
  } else {
    Some(Int32::unsafe_to_char(self.src.unsafe_get(self.pos).to_int()))
  }
}

///|
#inline
fn is_space_u16(cu : Int32) -> Bool {
  cu == 32 || cu == 10 || cu == 9 || cu == 13
}

///|
#inline
fn is_digit_u16(cu : Int32) -> Bool {
  cu >= 48 && cu <= 57
}

///|
/// Skips whitespace and at most one comma.
fn Scanner::skip_sep(self : Scanner) -> Unit {
  let mut comma = false
  while !self.done() {
    let cu = self.src.unsafe_get(self.pos).to_int()
    if is_space_u16(cu) {
      self.pos += 1
    } else if cu == 44 && !comma {
      comma = true
      self.pos += 1
    } else {
      break
    }
  }
}

///|
fn Scanner::digits(self : Scanner) -> Int32 {
  let start = self.pos
  while !self.done() && is_digit_u16(self.src.unsafe_get(self.pos).to_int()) {
    self.pos += 1
  }
  self.pos - start
}

///|
/// A number: sign, digits, fraction, exponent. `1.5.5` is two numbers and
/// `1-2` is two numbers, as in path data.
fn Scanner::number(self : Scanner) -> Double? {
  self.skip_sep()
  let start = self.pos
  if self.done() {
    return None
  }
  let mut num_start = start
  let first = self.src.unsafe_get(self.pos).to_int()
  if first == 45 {
    self.pos += 1
  } else if first == 43 {
    self.pos += 1
    num_start = self.pos
  }
  let mut count = self.digits()
  if !self.done() && self.src.unsafe_get(self.pos).to_int() == 46 {
    self.pos += 1
    count += self.digits()
  }
  if count == 0 {
    self.pos = start
    return None
  }
  if !self.done() {
    let ec = self.src.unsafe_get(self.pos).to_int()
    if ec == 101 || ec == 69 {
      let mark = self.pos
      self.pos += 1
      if !self.done() {
        let sc = self.src.unsafe_get(self.pos).to_int()
        if sc == 45 || sc == 43 {
          self.pos += 1
        }
      }
      if self.digits() == 0 {
        self.pos = mark
      }
    }
  }
  let view = self.src[num_start:self.pos]
  Some(@string.parse_double(view) catch { _ => 0.0 })
}

///|
/// An arc flag: a single `0` or `1`, possibly glued to what follows.
fn Scanner::flag(self : Scanner) -> Bool? {
  self.skip_sep()
  if self.done() {
    return None
  }
  let cu = self.src.unsafe_get(self.pos).to_int()
  if cu == 48 {
    self.pos += 1
    Some(false)
  } else if cu == 49 {
    self.pos += 1
    Some(true)
  } else {
    None
  }
}

///|
/// Every number in `s`, or whatever precedes the first stray character.
fn numbers_sv(s : StringView) -> Array[Double] {
  let sc = Scanner::new_sv(s)
  let out = []
  while sc.number() is Some(x) {
    out.push(x)
  }
  out
}

///|
/// Every number in `s`, or whatever precedes the first stray character.
fn numbers(s : String) -> Array[Double] {
  numbers_sv(s[:])
}

///|
fn sv_eq_lit(v : StringView, lit : String) -> Bool {
  let n = v.length()
  if n != lit.length() {
    return false
  }
  for i in 0..<n {
    if v.unsafe_get(i) != lit.unsafe_get(i) {
      return false
    }
  }
  true
}

///|
fn length_unit_sv(unit : StringView) -> Double? {
  if unit.is_empty() || sv_eq_lit(unit, "px") {
    Some(1.0)
  } else if sv_eq_lit(unit, "pt") {
    Some(4.0 / 3.0)
  } else if sv_eq_lit(unit, "pc") {
    Some(16.0)
  } else if sv_eq_lit(unit, "mm") {
    Some(96.0 / 25.4)
  } else if sv_eq_lit(unit, "cm") {
    Some(96.0 / 2.54)
  } else if sv_eq_lit(unit, "in") {
    Some(96.0)
  } else {
    None
  }
}

///|
/// A length in user units (`12`, `12px`, `3mm`); a percentage resolves
/// against `whole`.
fn parse_length(s : String, whole~ : Double = 1.0) -> Double? {
  let sc = Scanner::new_sv(s.trim())
  guard sc.number() is Some(x) else { return None }
  let rest = sc.src[sc.pos:].trim()
  if sv_eq_lit(rest, "%") {
    return Some(x / 100.0 * whole)
  }
  match length_unit_sv(rest) {
    Some(k) => Some(x * k)
    None => None
  }
}
