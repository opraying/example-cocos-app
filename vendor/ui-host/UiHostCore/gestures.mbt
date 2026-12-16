/// - **Overlay**: builder-values — Native gestures (`Pan`, `PanRecognizer`, `on_hover`), enhanced `pressable`, `drawer`, `refresh_control`, `keyboard_avoiding_view`, and `custom_view` registration builders.

///|
/// Phase of a `Pan` gesture lifecycle.
#derive(Eq, Debug)
pub(all) enum PanPhase {
  Start
  Move
  End
  Cancel
}

///|
pub impl Show for PanPhase with fn output(self, logger) {
  logger.write_string(
    match self {
      Start => "Start"
      Move => "Move"
      End => "End"
      Cancel => "Cancel"
    },
  )
}

///|
/// Payload carried by `Pan` gesture callbacks (`@effect/ui-native/kit/Pan.Gesture`).
#derive(Eq, Debug)
pub(all) struct PanGesture {
  x0 : Double
  y0 : Double
  move_x : Double
  move_y : Double
  dx : Double
  dy : Double
  vx : Double
  vy : Double
  active_touches : Int32
}

///|
pub impl Show for PanGesture with fn output(self, logger) {
  logger.write_string(
    "PanGesture(x0=\{self.x0}, y0=\{self.y0}, dx=\{self.dx}, dy=\{self.dy}, vx=\{self.vx}, vy=\{self.vy})",
  )
}

///|
/// Encode `PanGesture` into a compact comma-separated wire string (`x0,y0,mx,my,dx,dy,vx,vy,touches`).
pub fn PanGesture::encode(self : PanGesture) -> String {
  "\{self.x0},\{self.y0},\{self.move_x},\{self.move_y},\{self.dx},\{self.dy},\{self.vx},\{self.vy},\{self.active_touches}"
}

///|
/// Decode `PanGesture` from its compact wire string.
pub fn PanGesture::decode(raw : String) -> PanGesture? {
  let parts : Array[StringView] = []
  for part in raw.split(",") {
    parts.push(part)
  }
  if parts.length() < 8 {
    return Option::None
  }
  match
    (
      parse_double_wire(parts[0]),
      parse_double_wire(parts[1]),
      parse_double_wire(parts[2]),
      parse_double_wire(parts[3]),
      parse_double_wire(parts[4]),
      parse_double_wire(parts[5]),
      parse_double_wire(parts[6]),
      parse_double_wire(parts[7]),
    ) {
    (
      Some(x0),
      Some(y0),
      Some(move_x),
      Some(move_y),
      Some(dx),
      Some(dy),
      Some(vx),
      Some(vy),
    ) => {
      let active_touches : Int32 = if parts.length() >= 9 {
        match parse_double_wire(parts[8]) {
          Some(n) => n.to_int()
          Option::None => 1
        }
      } else {
        1
      }
      Some({ x0, y0, move_x, move_y, dx, dy, vx, vy, active_touches, })
    }
    _ => Option::None
  }
}

///|
/// Recognition configuration for `PanRecognizer` and `pan`.
#derive(Eq, Debug)
pub(all) struct PanConfig {
  threshold : Double
  axis : PanAxis
  capture : Bool
  cancelable : Bool
  rest_ms : Double
}

///|
/// Construct a `PanConfig` with default `threshold=10.0`, `axis=Any`, `capture=false`, `cancelable=true`, `rest_ms=100.0`.
pub fn PanConfig::make(
  threshold~ : Double = 10.0,
  axis~ : PanAxis = Any,
  capture~ : Bool = false,
  cancelable~ : Bool = true,
  rest_ms~ : Double = 100.0,
) -> PanConfig {
  { threshold, axis, capture, cancelable, rest_ms, }
}

///|
/// Stateful pan recognizer implementing movement threshold, axis disambiguation,
/// velocity tracking with rest-timeout reset (`rest_ms`, 100 ms default), and cancellation.
pub struct PanRecognizer {
  priv config : PanConfig
  priv mut tracking : Bool
  priv mut claimed : Bool
  priv mut x0 : Double
  priv mut y0 : Double
  priv mut last_x : Double
  priv mut last_y : Double
  priv mut last_t : Double
  priv mut measured_t : Double
  priv mut vx : Double
  priv mut vy : Double
  priv mut active_touches : Int32
}

///|
/// Create a new `PanRecognizer` with `config`.
pub fn PanRecognizer::new(
  config~ : PanConfig = PanConfig::make(),
) -> PanRecognizer {
  {
    config,
    tracking: false,
    claimed: false,
    x0: 0.0,
    y0: 0.0,
    last_x: 0.0,
    last_y: 0.0,
    last_t: 0.0,
    measured_t: 0.0,
    vx: 0.0,
    vy: 0.0,
    active_touches: 0,
  }
}

///|
/// Whether the recognizer currently owns the active pointer gesture.
pub fn PanRecognizer::is_claimed(self : PanRecognizer) -> Bool {
  self.claimed
}

///|
/// Return the recognizer's `PanConfig`.
pub fn PanRecognizer::config(self : PanRecognizer) -> PanConfig {
  self.config
}

///|
fn PanRecognizer::snapshot(self : PanRecognizer) -> PanGesture {
  {
    x0: self.x0,
    y0: self.y0,
    move_x: self.last_x,
    move_y: self.last_y,
    dx: self.last_x - self.x0,
    dy: self.last_y - self.y0,
    vx: self.vx,
    vy: self.vy,
    active_touches: self.active_touches,
  }
}

///|
/// Handle a pointer-down sample at `(x, y)` and timestamp `time_ms`.
/// Immediately claims and returns `Some((Start, gesture))` when `threshold <= 0.0` and `axis == Any`.
pub fn PanRecognizer::on_down(
  self : PanRecognizer,
  x : Double,
  y : Double,
  time_ms : Double,
) -> (PanPhase, PanGesture)? {
  self.tracking = true
  self.claimed = false
  self.x0 = x
  self.y0 = y
  self.last_x = x
  self.last_y = y
  self.last_t = time_ms
  self.measured_t = time_ms
  self.vx = 0.0
  self.vy = 0.0
  self.active_touches = 1
  if self.config.threshold <= 0.0 && self.config.axis == Any {
    self.claimed = true
    Some((Start, self.snapshot()))
  } else {
    Option::None
  }
}

///|
/// Handle a pointer-move sample at `(x, y)` and timestamp `time_ms`.
/// Returns `Some((Start, g))` when crossing threshold, `Some((Move, g))` while owned, or `None` before threshold.
pub fn PanRecognizer::on_move(
  self : PanRecognizer,
  x : Double,
  y : Double,
  time_ms : Double,
) -> (PanPhase, PanGesture)? {
  if !self.tracking {
    return Option::None
  }
  let dt = time_ms - self.last_t
  if dt > 0.0 {
    self.vx = (x - self.last_x) / dt
    self.vy = (y - self.last_y) / dt
    self.measured_t = time_ms
  } else if time_ms - self.measured_t > self.config.rest_ms {
    self.vx = 0.0
    self.vy = 0.0
  }
  self.last_x = x
  self.last_y = y
  self.last_t = time_ms
  if !self.claimed {
    let adx = (x - self.x0).abs()
    let ady = (y - self.y0).abs()
    let thr = self.config.threshold.max(0.0)
    let passed = match self.config.axis {
      Any => (adx * adx + ady * ady).sqrt() >= thr
      Horizontal => adx >= thr && adx > ady
      Vertical => ady >= thr && ady > adx
    }
    if passed {
      self.claimed = true
      return Some((Start, self.snapshot()))
    }
    return Option::None
  }
  Some((Move, self.snapshot()))
}

///|
/// Handle a pointer-up sample at `(x, y)` and timestamp `time_ms`.
/// Resets `(vx, vy)` to `(0.0, 0.0)` if the pointer rested longer than `rest_ms` (100 ms default).
pub fn PanRecognizer::on_up(
  self : PanRecognizer,
  x : Double,
  y : Double,
  time_ms : Double,
) -> (PanPhase, PanGesture)? {
  if !self.tracking {
    return Option::None
  }
  let was_claimed = self.claimed
  self.last_x = x
  self.last_y = y
  if time_ms - self.measured_t > self.config.rest_ms {
    self.vx = 0.0
    self.vy = 0.0
  }
  self.active_touches = 0
  self.tracking = false
  self.claimed = false
  if was_claimed {
    Some((End, self.snapshot()))
  } else {
    Option::None
  }
}

///|
/// Cancel an active or pending pan gesture (e.g. when a parent scroll view or capture pan takes over).
/// Zeroes `(vx, vy)` before snapshotting so cancelled gestures never commit a momentum fling.
pub fn PanRecognizer::cancel(self : PanRecognizer) -> (PanPhase, PanGesture)? {
  if !self.tracking {
    return Option::None
  }
  let was_claimed = self.claimed
  self.vx = 0.0
  self.vy = 0.0
  self.active_touches = 0
  self.tracking = false
  self.claimed = false
  if was_claimed {
    Some((Cancel, self.snapshot()))
  } else {
    Option::None
  }
}
