///|
/// Headless OTP / PIN code input controller supporting fixed-length slots,
/// auto-advance, backspace navigation, and paste distribution.

///|
pub struct OtpState {
  length : Int32
  digits : Array[String]
  mut focused_idx : Int32
  alphanumeric : Bool
}

///|
pub fn OtpState::new(
  length~ : Int32 = 6,
  alphanumeric~ : Bool = false,
) -> OtpState {
  let n = length.max(1)
  { length: n, digits: Array::make(n, ""), focused_idx: 0, alphanumeric, }
}

///|
fn is_valid_otp_char(c : Char, alphanumeric : Bool) -> Bool {
  if c >= '0' && c <= '9' {
    return true
  }
  if alphanumeric && ((c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z')) {
    return true
  }
  false
}

///|
pub fn OtpState::value(self : OtpState) -> String {
  self.digits.join("")
}

///|
pub fn OtpState::is_complete(self : OtpState) -> Bool {
  for d in self.digits {
    if d == "" {
      return false
    }
  }
  true
}

///|
pub fn OtpState::input_at(self : OtpState, idx : Int32, raw : String) -> Int32 {
  if idx < 0 || idx >= self.length {
    return self.focused_idx
  }
  let valid : Array[String] = []
  for c in raw {
    if is_valid_otp_char(c, self.alphanumeric) {
      valid.push(c.to_string())
    }
  }
  if valid.length() == 0 {
    return self.focused_idx
  }
  if valid.length() > 1 {
    return self.paste_at(idx, raw)
  }
  self.digits[idx] = valid[0]
  self.focused_idx = (idx + 1).min(self.length - 1)
  self.focused_idx
}

///|
pub fn OtpState::paste_at(
  self : OtpState,
  start_idx : Int32,
  raw : String,
) -> Int32 {
  let mut cursor = start_idx.max(0).min(self.length - 1)
  for c in raw {
    if cursor >= self.length {
      break
    }
    if is_valid_otp_char(c, self.alphanumeric) {
      self.digits[cursor] = c.to_string()
      cursor += 1
    }
  }
  self.focused_idx = cursor.min(self.length - 1)
  self.focused_idx
}

///|
pub fn OtpState::backspace_at(self : OtpState, idx : Int32) -> Int32 {
  if idx < 0 || idx >= self.length {
    return self.focused_idx
  }
  if self.digits[idx] != "" {
    self.digits[idx] = ""
    self.focused_idx = idx
  } else if idx > 0 {
    self.digits[idx - 1] = ""
    self.focused_idx = idx - 1
  }
  self.focused_idx
}

///|
pub fn OtpState::clear(self : OtpState) -> Unit {
  for i in 0..<self.length {
    self.digits[i] = ""
  }
  self.focused_idx = 0
}
