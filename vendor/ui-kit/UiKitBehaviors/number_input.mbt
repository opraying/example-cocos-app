///|
/// Headless numeric input state (`NumberInputModel`): live partial-text validation
/// (`-`, `.`, `1.`, full-width digits, decimal comma normalization), step/page
/// arithmetic preserving typed decimals, and blur/submit range clamping.

///|
pub const NUMBER_INPUT_PAGE_STEPS : Double = 10.0

///|
pub fn number_input_bounds(min : Double?, max : Double?) -> (Double?, Double?) {
  let finite = (v : Double?) => {
    match v {
      Some(x) if !x.is_nan() && !x.is_inf() => Some(x)
      _ => None
    }
  }
  let min = finite(min)
  let max = match (min, finite(max)) {
    (Some(lo), Some(hi)) if hi < lo => Some(lo)
    (_, hi) => hi
  }
  (min, max)
}

///|
pub fn number_input_effective_step(step : Double) -> Double {
  if step > 0.0 && !step.is_inf() {
    step
  } else {
    1.0
  }
}

///|
pub struct NumberInputModel {
  mut text : String
  mut held : Double?
  mut min : Double?
  mut max : Double?
  step : Double
  disabled : Bool
  read_only : Bool
  mut controlled : Bool
  mut touched : Bool
  mut pending : (Double, String)?
}

///|
pub fn NumberInputModel::new(
  value~ : Double? = None,
  default_value~ : Double? = None,
  min~ : Double? = None,
  max~ : Double? = None,
  step~ : Double = 1.0,
  disabled~ : Bool = false,
  read_only~ : Bool = false,
) -> NumberInputModel {
  let finite = (v : Double?) => {
    match v {
      Some(x) if !x.is_nan() && !x.is_inf() => Some(x)
      _ => None
    }
  }
  let initial = finite(value)
  let controlled = initial is Some(_)
  let start = if controlled { initial } else { finite(default_value) }
  let (lo, hi) = number_input_bounds(min, max)
  {
    text: match start {
      Some(v) => number_text(v)
      None => ""
    },
    held: start,
    min: lo,
    max: hi,
    step: number_input_effective_step(step),
    disabled,
    read_only,
    controlled,
    touched: false,
    pending: None,
  }
}

///|
pub fn NumberInputModel::text(self : NumberInputModel) -> String {
  self.text
}

///|
pub fn NumberInputModel::value(self : NumberInputModel) -> Double? {
  parse_number(self.text)
}

///|
pub fn NumberInputModel::set_bounds(
  self : NumberInputModel,
  min : Double?,
  max : Double?,
) -> Unit {
  let (lo, hi) = number_input_bounds(min, max)
  self.min = lo
  self.max = hi
}

///|
pub fn NumberInputModel::can_step(
  self : NumberInputModel,
  up : Bool,
  steps~ : Double = 1.0,
) -> Bool {
  if self.disabled || self.read_only {
    return false
  }
  let (min, max) = number_input_bounds(self.min, self.max)
  let size = numeric_steps(number_input_effective_step(self.step), steps)
  numeric_can_step_text(self.text, up, size, min, max)
}

///|
/// Apply typed text (`(accepted, changed_number)`).
pub fn NumberInputModel::edit(
  self : NumberInputModel,
  typed : String,
) -> (Bool, Double?) {
  if self.read_only || self.disabled {
    return (false, self.held)
  }
  let normalized = normalize_number_text(typed)
  if !is_number_text(normalized) {
    return (false, self.held)
  }
  self.touched = true
  self.pending = None
  self.text = normalized
  let parsed = parse_number(normalized)
  if self.held != parsed {
    self.held = parsed
    (true, parsed)
  } else {
    (true, parsed)
  }
}

///|
/// Step up/down by `steps` multiples of `step`. Returns the new parsed value if moved.
pub fn NumberInputModel::step_by(
  self : NumberInputModel,
  up : Bool,
  steps~ : Double = 1.0,
) -> (Bool, Double?) {
  if self.disabled || self.read_only {
    return (false, None)
  }
  let (min, max) = number_input_bounds(self.min, self.max)
  let size = numeric_steps(number_input_effective_step(self.step), steps)
  guard numeric_step_text(self.text, up, size, min, max) is Some(next) else {
    return (false, None)
  }
  self.touched = true
  let n = parse_number(next)
  if self.controlled {
    if n is Some(v) {
      self.pending = Some((v, next))
    }
    (self.held != n, n)
  } else {
    self.text = next
    let changed = self.held != n
    self.held = n
    (changed, n)
  }
}

///|
/// Commit/blur/submit: clamps out-of-range numeric input to `[min, max]`.
pub fn NumberInputModel::commit(self : NumberInputModel) -> Double? {
  let typed = parse_number(self.text)
  let (min, max) = number_input_bounds(self.min, self.max)
  let held = typed.map(v => numeric_clamp_to(v, min, max))
  if held is Some(_) && self.held != held {
    self.held = held
  }
  self.pending = None
  if self.controlled {
    self.text = match self.held {
      Some(v) => number_text(v)
      None => ""
    }
  } else {
    match (typed, held) {
      (Some(t), Some(h)) if t != h => self.text = number_text(h)
      _ => ()
    }
  }
  held
}

///|
/// Sync controlled prop value while preserving user's typing text (`1.`, `0.50`)
/// when numeric value matches `held`.
pub fn NumberInputModel::follow(
  self : NumberInputModel,
  value : Double?,
) -> Unit {
  if value is Some(_) {
    self.controlled = true
  }
  if !self.controlled || self.held == value {
    return
  }
  self.held = value
  let shown = match (self.pending, value) {
    (Some((n, text)), Some(v)) if n == v => text
    _ =>
      match value {
        Some(v) => number_text(v)
        None => ""
      }
  }
  self.pending = None
  self.text = shown
}

///|
/// Handle spin-button keyboard keys (`ArrowUp`, `ArrowDown`, `PageUp`, `PageDown`, `Enter`).
/// Returns `(handled, emitted_number, submitted)`.
pub fn NumberInputModel::handle_key(
  self : NumberInputModel,
  key : String,
) -> (Bool, Double?, Bool) {
  match key {
    "ArrowUp" => {
      let (moved, v) = self.step_by(true, steps=1.0)
      (true, if moved { v } else { None }, false)
    }
    "ArrowDown" => {
      let (moved, v) = self.step_by(false, steps=1.0)
      (true, if moved { v } else { None }, false)
    }
    "PageUp" => {
      let (moved, v) = self.step_by(true, steps=NUMBER_INPUT_PAGE_STEPS)
      (true, if moved { v } else { None }, false)
    }
    "PageDown" => {
      let (moved, v) = self.step_by(false, steps=NUMBER_INPUT_PAGE_STEPS)
      (true, if moved { v } else { None }, false)
    }
    "Enter" => {
      let v = self.commit()
      (true, v, true)
    }
    _ => (false, None, false)
  }
}
