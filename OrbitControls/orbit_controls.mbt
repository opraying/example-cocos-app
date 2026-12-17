///|
/// `OrbitControls` — platform-neutral orbit camera control on the
/// `UiHost` input mechanism (pan recognizer + pointer/wheel events),
/// so it behaves identically across macOS/iOS/Android/Web hosts and
/// composes with the UI tree instead of owning a DOM/canvas surface.
///
/// This is the reusable component adopted from three.js
/// OrbitControls' semantics, *not* its DOM implementation: the
/// imperative-DOM upstream control cannot run on native hosts, and
/// the `@three` addons/controls DOM-registry twins are a separate
/// world. Here the control state is plain `Double`s — no dependency
/// on `@three.Object3D`, its `Vector3`, or cocos math types — so the
/// component stays engine-free (its only inputs are `Double`s and
/// the portable `@UiHostCore.PanPhase`).
///
/// Spherical convention (three.js `THREE.Spherical`):
/// - `radius` — distance from the target;
/// - `polar` (phi) — angle from the `+Y` axis, clamped to
///   `[min_polar, max_polar]` (defaults `[0.05, PI - 0.05]`);
/// - `azimuth` (theta) — angle around `Y` from the `+Z` axis,
///   normalized to `[-PI, PI)`.
/// `position() = target + (r·sin(polar)·sin(azimuth),
///                         r·cos(polar),
///                         r·sin(polar)·cos(azimuth))`.
/// Orientation is the caller's job: apply `position()` (directly or
/// via `apply_to`) and `look_at(target)` on the real camera.
///
/// Input mapping is threshold-free and uses the host's y-down
/// pointer coordinates (as delivered by `UiHostCore.PanGesture`):
/// - drag right (`dx > 0`) decreases azimuth; drag down (`dy > 0`)
///   decreases polar — the three.js grab-the-world direction;
/// - `on_wheel(delta_y)` dollies `radius *= exp(-delta_y ·
///   zoom_speed)` (scroll up / `delta_y > 0` zooms in), clamped to
///   `[min_radius, max_radius]`;
/// - on release, the last move delta flings as velocity and
///   `update(dt)` decays it exponentially (`damping_rate` /s) —
///   cancel zeroes it instead (an interrupted gesture must not
///   fling). Velocity is per move *event*, so callers are expected
///   to forward host pointer events at display rate; `update(dt)`
///   scales by `dt · 60` nominal frames.
///
/// Integration: `UiPlayground`'s three/GLTF pages own one instance,
/// feed it from their Pan arm (`gesture.move_x/move_y`) and Scroll
/// arm, and the demo's animation step applies `update(dt)`'s
/// returned position to the real camera before `look_at(target)`.
/// With `auto_rotate_speed > 0` the camera slowly orbits on its own
/// whenever the user is not dragging.

///|
/// Minimal camera surface `OrbitControls` needs: a readable/writable
/// `Double` position triple. Any engine camera can adapt in a few
/// lines (e.g. three's `Object3D.position` getter/setter) without
/// this package depending on that engine's types.
pub(open) trait OrbitCamera {
  fn orbit_position(Self) -> (Double, Double, Double)
  fn set_orbit_position(Self, (Double, Double, Double)) -> Unit
}

///|
/// Orbit state + input handling. See the file header for the
/// spherical convention and input mapping.
pub struct OrbitControls {
  priv mut radius : Double
  priv mut azimuth : Double
  priv mut polar : Double
  priv mut target_x : Double
  priv mut target_y : Double
  priv mut target_z : Double
  priv mut dragging : Bool
  priv mut last_x : Double
  priv mut last_y : Double
  // Per-move-event deltas (rad/event); applied as fling velocity by
  // `update` after release.
  priv mut vel_azimuth : Double
  priv mut vel_polar : Double
  priv rotate_speed : Double
  priv zoom_speed : Double
  priv min_radius : Double
  priv max_radius : Double
  priv min_polar : Double
  priv max_polar : Double
  priv enable_damping : Bool
  priv damping_rate : Double
  priv mut auto_rotate_speed : Double
  // Construction spherical state, restored by `reset_to_initial`.
  priv initial_radius : Double
  priv initial_azimuth : Double
  priv initial_polar : Double
}

///|
fn clamp_double(value : Double, lo : Double, hi : Double) -> Double {
  value.min(hi).max(lo)
}

///|
fn wrap_azimuth(angle : Double) -> Double {
  let two_pi = @libm.PI * 2.0
  angle - two_pi * @libm.floor(angle / two_pi + 0.5)
}

///|
/// Create orbit controls. All parameters are optional; defaults:
/// target `(0, 0, 0)`, radius `10`, azimuth `0`, polar `PI / 2`,
/// `rotate_speed` `0.005` rad/px, `zoom_speed` `0.001`,
/// radius range `[1, 1000]`, polar range `[0.05, PI - 0.05]`,
/// damping on with rate `5.0` /s, `auto_rotate_speed` `0.0`
/// (rad/s; when positive, `update(dt)` advances the azimuth by
/// `speed · dt` whenever not dragging). Radius and polar are
/// clamped into their ranges; azimuth is normalized to
/// `[-PI, PI)`; inverted limit pairs are swapped.
pub fn OrbitControls::new(
  target~ : (Double, Double, Double) = (0.0, 0.0, 0.0),
  radius~ : Double = 10.0,
  azimuth~ : Double = 0.0,
  polar~ : Double = @libm.PI / 2.0,
  rotate_speed~ : Double = 0.005,
  zoom_speed~ : Double = 0.001,
  min_radius~ : Double = 1.0,
  max_radius~ : Double = 1000.0,
  min_polar~ : Double = 0.05,
  max_polar~ : Double = @libm.PI - 0.05,
  enable_damping~ : Bool = true,
  damping_rate~ : Double = 5.0,
  auto_rotate_speed~ : Double = 0.0,
) -> OrbitControls {
  let (tx, ty, tz) = target
  let (min_r, max_r) = if min_radius <= max_radius {
    (min_radius, max_radius)
  } else {
    (max_radius, min_radius)
  }
  let (min_p, max_p) = if min_polar <= max_polar {
    (min_polar, max_polar)
  } else {
    (max_polar, min_polar)
  }
  let init_radius = clamp_double(radius, min_r, max_r)
  let init_azimuth = wrap_azimuth(azimuth)
  let init_polar = clamp_double(polar, min_p, max_p)
  {
    radius: init_radius,
    azimuth: init_azimuth,
    polar: init_polar,
    target_x: tx,
    target_y: ty,
    target_z: tz,
    dragging: false,
    last_x: 0.0,
    last_y: 0.0,
    vel_azimuth: 0.0,
    vel_polar: 0.0,
    rotate_speed,
    zoom_speed,
    min_radius: min_r,
    max_radius: max_r,
    min_polar: min_p,
    max_polar: max_p,
    enable_damping,
    damping_rate,
    auto_rotate_speed,
    initial_radius: init_radius,
    initial_azimuth: init_azimuth,
    initial_polar: init_polar,
  }
}

///|
/// Build controls from an existing camera position and target
/// (e.g. adopting a camera the scene already placed). The derived
/// radius is clamped into the default `[1, 1000]` range — pass the
/// result through `OrbitControls::new` instead when custom limits
/// are required. A position coincident with the target falls back
/// to radius `10`, azimuth `0`, polar `PI / 2`.
pub fn OrbitControls::spherical_from_position(
  pos : (Double, Double, Double),
  target : (Double, Double, Double),
  min_polar? : Double,
  max_polar? : Double,
  auto_rotate_speed~ : Double = 0.0,
) -> OrbitControls {
  let (px, py, pz) = pos
  let (tx, ty, tz) = target
  let dx = px - tx
  let dy = py - ty
  let dz = pz - tz
  let radius = (dx * dx + dy * dy + dz * dz).sqrt()
  if radius == 0.0 {
    return OrbitControls::new(
      target~,
      min_polar?,
      max_polar?,
      auto_rotate_speed~,
    )
  }
  let polar = @libm.acos(clamp_double(dy / radius, -1.0, 1.0))
  let azimuth = @libm.atan2(dx, dz)
  OrbitControls::new(
    target~,
    radius~,
    azimuth~,
    polar~,
    min_polar?,
    max_polar?,
    auto_rotate_speed~,
  )
}

///|
/// Current distance from the target.
pub fn OrbitControls::radius(self : OrbitControls) -> Double {
  self.radius
}

///|
/// Current azimuth (theta), normalized to `[-PI, PI)`.
pub fn OrbitControls::azimuth(self : OrbitControls) -> Double {
  self.azimuth
}

///|
/// Current polar angle (phi) from the `+Y` axis, within
/// `[min_polar, max_polar]`.
pub fn OrbitControls::polar(self : OrbitControls) -> Double {
  self.polar
}

///|
/// Auto-rotate speed in rad/s (`0.0` = off; see `OrbitControls::new`).
pub fn OrbitControls::auto_rotate_speed(self : OrbitControls) -> Double {
  self.auto_rotate_speed
}

///|
/// Set the auto-rotate speed in rad/s (`0.0` = off; negative values
/// orbit the other way). Applied by `update(dt)` while not dragging.
pub fn OrbitControls::set_auto_rotate_speed(
  self : OrbitControls,
  speed : Double,
) -> Unit {
  self.auto_rotate_speed = speed
}

///|
/// Restore the spherical state captured at construction (radius,
/// azimuth, polar), clearing drag/fling state. The target is left
/// untouched (see `set_target`).
pub fn OrbitControls::reset_to_initial(self : OrbitControls) -> Unit {
  self.radius = self.initial_radius
  self.azimuth = self.initial_azimuth
  self.polar = self.initial_polar
  self.dragging = false
  self.vel_azimuth = 0.0
  self.vel_polar = 0.0
}

///|
/// Current orbit target.
pub fn OrbitControls::target(self : OrbitControls) -> (Double, Double, Double) {
  (self.target_x, self.target_y, self.target_z)
}

///|
/// Move the orbit target; `position()` shifts by the same offset.
pub fn OrbitControls::set_target(
  self : OrbitControls,
  target : (Double, Double, Double),
) -> Unit {
  let (tx, ty, tz) = target
  self.target_x = tx
  self.target_y = ty
  self.target_z = tz
}

///|
/// Desired camera position for the current spherical state.
pub fn OrbitControls::position(
  self : OrbitControls,
) -> (Double, Double, Double) {
  let sin_polar = @libm.sin(self.polar)
  (
    self.target_x + self.radius * sin_polar * @libm.sin(self.azimuth),
    self.target_y + self.radius * @libm.cos(self.polar),
    self.target_z + self.radius * sin_polar * @libm.cos(self.azimuth),
  )
}

///|
/// Write `position()` into any `OrbitCamera` (see the trait docs).
pub fn[C : OrbitCamera] OrbitControls::apply_to(
  self : OrbitControls,
  camera : C,
) -> Unit {
  camera.set_orbit_position(self.position())
}

///|
/// Begin a pan drag at `(x, y)` in host (y-down) pointer
/// coordinates. Kills any residual fling velocity — a fresh grab
/// stops the camera where it is.
pub fn OrbitControls::on_pan_begin(
  self : OrbitControls,
  x : Double,
  y : Double,
) -> Unit {
  self.dragging = true
  self.last_x = x
  self.last_y = y
  self.vel_azimuth = 0.0
  self.vel_polar = 0.0
}

///|
/// Move an active pan drag to `(x, y)`. Without a preceding
/// `on_pan_begin` the move only anchors the drag origin and rotates
/// nothing (robustness against hosts that drop the down event).
pub fn OrbitControls::on_pan_move(
  self : OrbitControls,
  x : Double,
  y : Double,
) -> Unit {
  if !self.dragging {
    self.on_pan_begin(x, y)
    return
  }
  let dx = x - self.last_x
  let dy = y - self.last_y
  self.last_x = x
  self.last_y = y
  let d_azimuth = -dx * self.rotate_speed
  let d_polar = -dy * self.rotate_speed
  self.azimuth = wrap_azimuth(self.azimuth + d_azimuth)
  self.polar = clamp_double(
    self.polar + d_polar,
    self.min_polar,
    self.max_polar,
  )
  self.vel_azimuth = d_azimuth
  self.vel_polar = d_polar
}

///|
/// End a pan drag. The last move delta survives as fling velocity
/// for `update` (unless damping is disabled).
pub fn OrbitControls::on_pan_end(self : OrbitControls) -> Unit {
  self.dragging = false
  if !self.enable_damping {
    self.vel_azimuth = 0.0
    self.vel_polar = 0.0
  }
}

///|
/// Cancel a pan drag (host interrupted the gesture): stops without
/// fling velocity, unlike `on_pan_end`.
pub fn OrbitControls::on_pan_cancel(self : OrbitControls) -> Unit {
  self.dragging = false
  self.vel_azimuth = 0.0
  self.vel_polar = 0.0
}

///|
/// Forward a `UiHostCore.Pan` callback: `phase` plus the gesture's
/// current position (`gesture.move_x/move_y` in the Pan arm) —
/// exactly what the playground's Pan arm will call next round.
/// `Start` anchors, `Move` rotates, `End` releases with fling,
/// `Cancel` releases without.
pub fn OrbitControls::on_pan_gesture(
  self : OrbitControls,
  phase : @UiHostCore.PanPhase,
  x : Double,
  y : Double,
) -> Unit {
  match phase {
    @UiHostCore.PanPhase::Start => self.on_pan_begin(x, y)
    @UiHostCore.PanPhase::Move => self.on_pan_move(x, y)
    @UiHostCore.PanPhase::End => self.on_pan_end()
    @UiHostCore.PanPhase::Cancel => self.on_pan_cancel()
  }
}

///|
/// Dolly by a wheel delta: `radius *= exp(-delta_y · zoom_speed)`,
/// clamped to `[min_radius, max_radius]`. Positive `delta_y`
/// (scroll up) zooms in. Applied immediately (no damping), like
/// three.js's non-damped dolly step sharing the same scale factor.
pub fn OrbitControls::on_wheel(self : OrbitControls, delta_y : Double) -> Unit {
  let scale = @libm.exp(-delta_y * self.zoom_speed)
  self.radius = clamp_double(
    self.radius * scale,
    self.min_radius,
    self.max_radius,
  )
}

///|
/// Advance damping by `dt` seconds and return the desired camera
/// position. While dragging this is a pure read of `position()`
/// (moves apply directly, and auto-rotate pauses); after release
/// the fling velocity is applied at nominal `dt · 60` frames and
/// decayed by `exp(-damping_rate · dt)` per call until it snaps to
/// zero. With `auto_rotate_speed > 0` the azimuth also advances by
/// `speed · dt` whenever not dragging. Callers should clamp `dt`
/// (the playground tick already caps at 0.25s) so a long stall
/// cannot teleport the camera.
pub fn OrbitControls::update(
  self : OrbitControls,
  dt : Double,
) -> (Double, Double, Double) {
  if !self.dragging && dt > 0.0 {
    let frames = dt * 60.0
    self.azimuth = wrap_azimuth(
      self.azimuth + self.auto_rotate_speed * dt + self.vel_azimuth * frames,
    )
    self.polar = clamp_double(
      self.polar + self.vel_polar * frames,
      self.min_polar,
      self.max_polar,
    )
    let decay = if self.enable_damping {
      @libm.exp(-self.damping_rate * dt)
    } else {
      0.0
    }
    self.vel_azimuth = self.vel_azimuth * decay
    self.vel_polar = self.vel_polar * decay
    if self.vel_azimuth.abs() < 0.000000000001 {
      self.vel_azimuth = 0.0
    }
    if self.vel_polar.abs() < 0.000000000001 {
      self.vel_polar = 0.0
    }
  }
  self.position()
}
