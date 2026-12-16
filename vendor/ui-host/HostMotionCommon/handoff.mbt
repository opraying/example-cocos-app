///|
/// Closed-form velocity-preserving shared-ground spring handoff (`Handoff` /
/// `HandPart`) across sibling interactive nodes (`native+js`, zero FFI).

///|
/// Snapshot of a sibling interactive node participating in a shared-ground
/// `Handoff`.
#derive(Eq, Debug)
pub(all) struct HandPart {
  key : String
  rect : @Taffy.Rect
  active : Bool
  left_at_ms : Double?
  vx : Double
  vy : Double
  vw : Double
  vh : Double
}

///|
pub impl Show for HandPart with fn output(self, logger) {
  logger.write_string(
    "HandPart(key=\{self.key}, active=\{self.active}, rect=(\{self.rect.x}, \{self.rect.y}, \{self.rect.w}, \{self.rect.h}), v=(\{self.vx}, \{self.vy}, \{self.vw}, \{self.vh}))",
  )
}

///|
/// Return the instantaneous `(vx, vy, vw, vh)` velocity vector in points/sec.
pub fn HandPart::velocity(self : HandPart) -> (Double, Double, Double, Double) {
  (self.vx, self.vy, self.vw, self.vh)
}

///|
/// Shared-ground spring coordinator preserving instantaneous velocity across
/// sibling handoffs that happen within a configurable `within_ms` window.
pub struct Handoff {
  priv mut within_ms_val : Double
  priv mut spring_val : @MotionCore.Spring
  priv mut active_key_val : String?
  priv mut target_rect : @Taffy.Rect?
  priv mut x0 : (Double, Double, Double, Double)
  priv mut v0 : (Double, Double, Double, Double)
  priv mut started_ms : Double
  priv mut last_departed : HandPart?
  priv parts : Map[String, HandPart]
}

///|
/// Create a `Handoff` coordinator with handoff capture window `within_ms`
/// (default `180.0`) and damped harmonic `spring`.
pub fn Handoff::new(
  within_ms~ : Double = 180.0,
  spring~ : @MotionCore.Spring = @MotionCore.Spring::new(
    stiffness=380.0,
    damping=32.0,
    mass=1.0,
  ),
) -> Handoff {
  {
    within_ms_val: if within_ms > 0.0 {
      within_ms
    } else {
      0.0
    },
    spring_val: spring,
    active_key_val: None,
    target_rect: None,
    x0: (0.0, 0.0, 0.0, 0.0),
    v0: (0.0, 0.0, 0.0, 0.0),
    started_ms: 0.0,
    last_departed: None,
    parts: Map([]),
  }
}

///|
/// Return the handoff window duration in milliseconds.
pub fn Handoff::within_ms(self : Handoff) -> Double {
  self.within_ms_val
}

///|
/// Update the handoff window duration in milliseconds.
pub fn Handoff::set_within_ms(self : Handoff, within_ms : Double) -> Unit {
  self.within_ms_val = if within_ms > 0.0 { within_ms } else { 0.0 }
}

///|
/// Return the spring parameters driving this handoff.
pub fn Handoff::spring(self : Handoff) -> @MotionCore.Spring {
  self.spring_val
}

///|
/// Update the spring parameters driving this handoff.
pub fn Handoff::set_spring(self : Handoff, spring : @MotionCore.Spring) -> Unit {
  self.spring_val = spring
}

///|
/// Return the currently active sibling key, if any.
pub fn Handoff::active_key(self : Handoff) -> String? {
  self.active_key_val
}

///|
/// Return the current terminal target rect, if any.
pub fn Handoff::target(self : Handoff) -> @Taffy.Rect? {
  self.target_rect
}

///|
/// Look up the latest `HandPart` snapshot recorded for `key`.
pub fn Handoff::part(self : Handoff, key : String) -> HandPart? {
  self.parts.get(key)
}

///|
/// Reset all active and departed state on `self`.
pub fn Handoff::reset(self : Handoff) -> Unit {
  self.active_key_val = None
  self.target_rect = None
  self.x0 = (0.0, 0.0, 0.0, 0.0)
  self.v0 = (0.0, 0.0, 0.0, 0.0)
  self.started_ms = 0.0
  self.last_departed = None
  self.parts.clear()
}

///|
/// Sample the closed-form `(rect, (vx, vy, vw, vh))` state at `now_ms`.
pub fn Handoff::sample(
  self : Handoff,
  now_ms : Double,
) -> (@Taffy.Rect, (Double, Double, Double, Double))? {
  guard self.target_rect is Some(tgt) else { return None }
  let dt_sec = ((now_ms - self.started_ms) / 1000.0).max(0.0)
  let (dx, vx) = self.spring_val.motion(self.x0.0, self.v0.0, dt_sec)
  let (dy, vy) = self.spring_val.motion(self.x0.1, self.v0.1, dt_sec)
  let (dw, vw) = self.spring_val.motion(self.x0.2, self.v0.2, dt_sec)
  let (dh, vh) = self.spring_val.motion(self.x0.3, self.v0.3, dt_sec)
  let rect = @Taffy.Rect::new(
    x=tgt.x + dx,
    y=tgt.y + dy,
    w=(tgt.w + dw).max(0.0),
    h=(tgt.h + dh).max(0.0),
  )
  Some((rect, (vx, vy, vw, vh)))
}

///|
/// Sample only the interpolated `@Taffy.Rect` at `now_ms`.
pub fn Handoff::sample_rect(self : Handoff, now_ms : Double) -> @Taffy.Rect? {
  self.sample(now_ms).map(fn(pair) { pair.0 })
}

///|
/// Return `true` when all 4 channels are within `epsilon` of target and rest velocity.
pub fn Handoff::is_settled(
  self : Handoff,
  now_ms : Double,
  epsilon~ : Double = 1.0e-3,
) -> Bool {
  guard self.target_rect is Some(tgt) else { return true }
  guard self.sample(now_ms) is Some((cur, vel)) else { return true }
  let v_eps = epsilon * 10.0
  (cur.x - tgt.x).abs() < epsilon &&
  (cur.y - tgt.y).abs() < epsilon &&
  (cur.w - tgt.w).abs() < epsilon &&
  (cur.h - tgt.h).abs() < epsilon &&
  vel.0.abs() < v_eps &&
  vel.1.abs() < v_eps &&
  vel.2.abs() < v_eps &&
  vel.3.abs() < v_eps
}

///|
/// Activate sibling `key` with target `rect` at `now_ms`.
///
/// If another sibling is currently active OR left within `within_ms`, the
/// ground rect hands off smoothly from the sampled closed-form position and
/// preserves instantaneous velocity `(vx, vy, vw, vh)` across the transition.
/// If the previous sibling left longer than `within_ms` ago (or none existed),
/// the ground snaps directly to `rect` with zero initial displacement/velocity.
pub fn Handoff::enter(
  self : Handoff,
  key : String,
  rect : @Taffy.Rect,
  now_ms : Double,
) -> HandPart {
  let can_handoff = match self.active_key_val {
    Some(_) => true
    None =>
      match self.last_departed {
        Some(dep) =>
          match dep.left_at_ms {
            Some(left_ms) =>
              now_ms >= left_ms && now_ms - left_ms <= self.within_ms_val
            None => false
          }
        None => false
      }
  }
  match self.active_key_val {
    Some(prev_k) if prev_k != key =>
      match self.parts.get(prev_k) {
        Some(prev_part) =>
          self.parts[prev_k] = {
            ..prev_part,
            active: false,
            left_at_ms: Some(now_ms),
          }
        None => ()
      }
    _ => ()
  }
  let (cur_rect, cur_vel) = if can_handoff {
    match self.sample(now_ms) {
      Some((r, v)) => (r, v)
      None =>
        match self.last_departed {
          Some(dep) => (dep.rect, dep.velocity())
          None => (rect, (0.0, 0.0, 0.0, 0.0))
        }
    }
  } else {
    (rect, (0.0, 0.0, 0.0, 0.0))
  }
  self.active_key_val = Some(key)
  self.target_rect = Some(rect)
  self.started_ms = now_ms
  self.x0 = (
    cur_rect.x - rect.x,
    cur_rect.y - rect.y,
    cur_rect.w - rect.w,
    cur_rect.h - rect.h,
  )
  self.v0 = cur_vel
  self.last_departed = None
  let part : HandPart = {
    key,
    rect,
    active: true,
    left_at_ms: None,
    vx: cur_vel.0,
    vy: cur_vel.1,
    vw: cur_vel.2,
    vh: cur_vel.3,
  }
  self.parts[key] = part
  part
}

///|
/// Deactivate sibling `key` at `now_ms`, starting the `within_ms` handoff window.
pub fn Handoff::leave(self : Handoff, key : String, now_ms : Double) -> Unit {
  if self.active_key_val != Some(key) {
    return
  }
  let (cur_rect, cur_vel) = match self.sample(now_ms) {
    Some(pair) => pair
    None =>
      match self.target_rect {
        Some(tgt) => (tgt, (0.0, 0.0, 0.0, 0.0))
        None =>
          (@Taffy.Rect::new(x=0.0, y=0.0, w=0.0, h=0.0), (0.0, 0.0, 0.0, 0.0))
      }
  }
  let departed : HandPart = {
    key,
    rect: cur_rect,
    active: false,
    left_at_ms: Some(now_ms),
    vx: cur_vel.0,
    vy: cur_vel.1,
    vw: cur_vel.2,
    vh: cur_vel.3,
  }
  self.parts[key] = departed
  self.last_departed = Some(departed)
  self.active_key_val = None
}

///|
/// Lower the active handoff transition at `now_ms` into compositor
/// `@MotionUi.Change` entries (`Position`, `Bounds`) using the spring curve.
pub fn Handoff::to_motion_changes(
  self : Handoff,
  now_ms : Double,
  centered_anchor~ : Bool = false,
  bounds_mode~ : @MotionUi.Mode = Residual,
  epsilon~ : Double = 0.0,
) -> Array[@MotionUi.Change] {
  guard self.target_rect is Some(tgt) else { return [] }
  guard self.sample(now_ms) is Some((cur, _)) else { return [] }
  let curve = @MotionCurve.Curve::spring(self.spring_val)
  build_frame_changes(cur, tgt, curve, centered_anchor~, bounds_mode~, epsilon~)
}
