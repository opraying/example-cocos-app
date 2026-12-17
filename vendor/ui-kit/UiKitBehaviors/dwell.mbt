///|
/// Pointer dwell tracker (`DwellTracker`) that holds a single countdown as long
/// as pointer jitter remains within `slop` radius, and restarts if the pointer
/// moves beyond `slop`.

///|
pub struct DwellTracker {
  delay_ms : Double
  slop : Double
  mut anchor_x : Double
  mut anchor_y : Double
  mut started_ms : Double?
  mut triggered_val : Bool
}

///|
pub fn DwellTracker::new(ms : Double, slop : Double) -> DwellTracker {
  {
    delay_ms: ms.max(0.0),
    slop: slop.max(0.0),
    anchor_x: 0.0,
    anchor_y: 0.0,
    started_ms: None,
    triggered_val: false,
  }
}

///|
/// Update pointer position `(x, y)` at `now_ms`. Keeps the active countdown if
/// within `slop` radius of the anchor; restarts the countdown if outside `slop`.
/// Returns `true` once `delay_ms` has elapsed.
pub fn DwellTracker::at(
  self : DwellTracker,
  x : Double,
  y : Double,
  now_ms : Double,
) -> Bool {
  match self.started_ms {
    None => {
      self.anchor_x = x
      self.anchor_y = y
      self.started_ms = Some(now_ms)
      self.triggered_val = self.delay_ms <= 0.0
      self.triggered_val
    }
    Some(t0) => {
      let dx = x - self.anchor_x
      let dy = y - self.anchor_y
      if dx * dx + dy * dy > self.slop * self.slop {
        self.anchor_x = x
        self.anchor_y = y
        self.started_ms = Some(now_ms)
        self.triggered_val = self.delay_ms <= 0.0
        self.triggered_val
      } else {
        if now_ms - t0 >= self.delay_ms {
          self.triggered_val = true
        }
        self.triggered_val
      }
    }
  }
}

///|
/// Cancel tracking when the pointer leaves the target region.
pub fn DwellTracker::off(self : DwellTracker) -> Unit {
  self.started_ms = None
  self.triggered_val = false
}

///|
/// Returns `true` while a dwell timer is armed and has not yet triggered.
pub fn DwellTracker::waiting(self : DwellTracker) -> Bool {
  self.started_ms is Some(_) && !self.triggered_val
}

///|
/// Returns `true` once the dwell delay has fired and before `off()` is called.
pub fn DwellTracker::triggered(self : DwellTracker) -> Bool {
  self.triggered_val
}
