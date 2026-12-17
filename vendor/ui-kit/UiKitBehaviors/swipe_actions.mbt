///|
/// List-row left/right swipe action drawer state machine (`SwipeActions`,
/// `SwipeSide`) with strict horizontal axis lock (`|dx| > slop && |dx| > 2 * |dy|`),
/// slop deduction on claim for zero-jump continuity, and nonlinear rubber-band
/// overscroll damping.

///|
#derive(Eq, Hash, Debug)
pub(all) enum SwipeSide {
  Left
  Right
}

///|
/// Asymptotic rubber-band damping for overscroll `over > 0`.
pub fn swipe_rubber_band(over : Double) -> Double {
  if over <= 0.0 {
    0.0
  } else {
    over * 0.35 / (1.0 + over / 120.0)
  }
}

///|
pub struct SwipeActions {
  left_width : Double
  right_width : Double
  threshold : Double
  velocity_threshold : Double
  slop : Double
  mut offset_val : Double
  mut start_offset : Double
  mut locked_axis : Int32 // 0 = undecided, 1 = horizontal, -1 = vertical (yielded)
  mut claim_sign : Int32 // -1, 0, +1 sign of initial claim
  mut dragging_val : Bool
  mut open_side_val : SwipeSide?
}

///|
pub fn SwipeActions::new(
  left_width~ : Double = 0.0,
  right_width~ : Double = 80.0,
  threshold~ : Double = 0.45,
  velocity_threshold~ : Double = 450.0,
  slop~ : Double = 6.0,
) -> SwipeActions {
  {
    left_width: left_width.max(0.0),
    right_width: right_width.max(0.0),
    threshold: threshold.clamp(min=0.05, max=1.0),
    velocity_threshold: velocity_threshold.max(0.0),
    slop: slop.max(0.0),
    offset_val: 0.0,
    start_offset: 0.0,
    locked_axis: 0,
    claim_sign: 0,
    dragging_val: false,
    open_side_val: None,
  }
}

///|
pub fn SwipeActions::offset(self : SwipeActions) -> Double {
  self.offset_val
}

///|
pub fn SwipeActions::open_side(self : SwipeActions) -> SwipeSide? {
  self.open_side_val
}

///|
pub fn SwipeActions::dragging(self : SwipeActions) -> Bool {
  self.dragging_val
}

///|
/// Programmatically open `side` if its configured width is positive; otherwise close.
pub fn SwipeActions::open(self : SwipeActions, side : SwipeSide) -> Unit {
  self.dragging_val = false
  self.locked_axis = 0
  self.claim_sign = 0
  match side {
    Left =>
      if self.left_width > 0.0 {
        self.offset_val = self.left_width
        self.start_offset = self.left_width
        self.open_side_val = Some(Left)
      } else {
        self.offset_val = 0.0
        self.start_offset = 0.0
        self.open_side_val = None
      }
    Right =>
      if self.right_width > 0.0 {
        self.offset_val = -self.right_width
        self.start_offset = -self.right_width
        self.open_side_val = Some(Right)
      } else {
        self.offset_val = 0.0
        self.start_offset = 0.0
        self.open_side_val = None
      }
  }
}

///|
/// Programmatically close any open drawer and reset drag lock state.
pub fn SwipeActions::close(self : SwipeActions) -> Unit {
  self.offset_val = 0.0
  self.start_offset = 0.0
  self.locked_axis = 0
  self.claim_sign = 0
  self.dragging_val = false
  self.open_side_val = None
}

///|
/// Advance an active pointer gesture with cumulative displacement `(dx, dy)` from
/// pointer down. Returns `true` once horizontal axis lock is claimed.
pub fn SwipeActions::drag_step(
  self : SwipeActions,
  dx : Double,
  dy : Double,
) -> Bool {
  if self.locked_axis == -1 {
    return false
  }
  let adx = dx.abs()
  let ady = dy.abs()
  if self.locked_axis == 0 {
    if adx > self.slop && adx > 2.0 * ady {
      self.locked_axis = 1
      self.claim_sign = if dx >= 0.0 { 1 } else { -1 }
      self.start_offset = self.offset_val
      self.dragging_val = true
    } else if ady > self.slop {
      self.locked_axis = -1
      self.dragging_val = false
      return false
    } else {
      return false
    }
  }
  let eff_dx = if self.claim_sign > 0 {
    dx - self.slop
  } else if self.claim_sign < 0 {
    dx + self.slop
  } else {
    dx
  }
  let raw = self.start_offset + eff_dx
  let damped = if raw > 0.0 {
    if self.left_width <= 0.0 {
      0.0
    } else if raw <= self.left_width {
      raw
    } else {
      self.left_width + swipe_rubber_band(raw - self.left_width)
    }
  } else if raw < 0.0 {
    if self.right_width <= 0.0 {
      0.0
    } else if -raw <= self.right_width {
      raw
    } else {
      -(self.right_width + swipe_rubber_band(-raw - self.right_width))
    }
  } else {
    0.0
  }
  self.offset_val = damped
  true
}

///|
/// Settle pointer release using horizontal velocity `vx` (pt/s) and threshold.
pub fn SwipeActions::end_drag(
  self : SwipeActions,
  vx~ : Double = 0.0,
) -> SwipeSide? {
  if !self.dragging_val || self.locked_axis != 1 {
    self.locked_axis = 0
    self.claim_sign = 0
    self.dragging_val = false
    return self.open_side_val
  }
  if self.offset_val > 0.0 && self.left_width > 0.0 {
    if vx <= -self.velocity_threshold {
      self.close()
    } else if vx >= self.velocity_threshold ||
      self.offset_val >= self.left_width * self.threshold {
      self.open(Left)
    } else {
      self.close()
    }
  } else if self.offset_val < 0.0 && self.right_width > 0.0 {
    if vx >= self.velocity_threshold {
      self.close()
    } else if vx <= -self.velocity_threshold ||
      -self.offset_val >= self.right_width * self.threshold {
      self.open(Right)
    } else {
      self.close()
    }
  } else {
    self.close()
  }
  self.open_side_val
}
