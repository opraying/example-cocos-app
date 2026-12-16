///|
/// Scroll physics math, spring/rubber-band curves, zoom helpers, and `ScrollViewState`.

///|
/// Milliseconds after the last wheel tick before emitting `ScrollEnd`.
pub const SCROLL_WHEEL_IDLE_MS : Double = 150.0

///|
/// Default duration in milliseconds for programmatic/bounce scroll animations.
pub const SCROLL_ANIMATION_MS : Double = 300.0

///|
/// Milliseconds scroll indicators remain opaque after scroll movement.
pub const SCROLL_INDICATOR_HOLD_MS : Double = 700.0

///|
/// Milliseconds scroll indicators take to fade from 1.0 to 0.0.
pub const SCROLL_INDICATOR_FADE_MS : Double = 300.0

///|
/// Velocity threshold (pt/ms) below which momentum fling settles.
pub const SCROLL_FLING_STOP_VEL : Double = 0.02

///|
/// Fraction of viewport size used as virtual list overscan on each side.
pub const LIST_OVERSCAN_FACTOR : Double = 0.5

///|
/// Cubic ease-out curve clamped to `[0.0, 1.0]`.
pub fn scroll_ease_out(t : Double) -> Double {
  if t <= 0.0 {
    0.0
  } else if t >= 1.0 {
    1.0
  } else {
    let u = 1.0 - t
    1.0 - u * u * u
  }
}

///|
/// iOS-style rubber-band overscroll resistance curve.
pub fn scroll_rubber(over : Double, dim : Double) -> Double {
  let d = dim.max(1.0)
  (1.0 - 1.0 / (over * 0.55 / d + 1.0)) * d
}

///|
/// Map a raw drag position into `[min, max]` with optional rubber-band bounce.
pub fn scroll_dragged(
  raw : Double,
  min : Double,
  max : Double,
  dim : Double,
  bounces : Bool,
) -> Double {
  if raw < min {
    if bounces {
      min - scroll_rubber(min - raw, dim)
    } else {
      min
    }
  } else if raw > max {
    if bounces {
      max + scroll_rubber(raw - max, dim)
    } else {
      max
    }
  } else {
    raw
  }
}

///|
/// Resolve exponential deceleration rate per ms (`0.99` for paging, `0.998` default).
pub fn scroll_deceleration_rate(deceleration : Double, paging : Bool) -> Double {
  if deceleration > 0.0 && deceleration < 1.0 {
    deceleration
  } else if paging {
    0.99
  } else {
    0.998
  }
}

///|
/// Integrate exponential deceleration over `dt_ms`, returning `(distance, next_velocity)`.
pub fn scroll_glide_step(
  v : Double,
  rate : Double,
  dt_ms : Double,
) -> (Double, Double) {
  let k = @math.pow(rate, dt_ms)
  let dist = v * (k - 1.0) / @math.ln(rate)
  (dist, v * k)
}

///|
/// Compute scrollbar indicator opacity given `since_ms` elapsed since last activity.
pub fn scroll_indicator_alpha(since_ms : Double) -> Double {
  if since_ms < SCROLL_INDICATOR_HOLD_MS {
    1.0
  } else {
    let t = (since_ms - SCROLL_INDICATOR_HOLD_MS) / SCROLL_INDICATOR_FADE_MS
    if t >= 1.0 {
      0.0
    } else {
      1.0 - t
    }
  }
}

///|
/// Clamp zoom scale into `[min_zoom, max(min_zoom, max_zoom)]`.
pub fn scroll_zoom_clamp(
  scale : Double,
  min_zoom : Double,
  max_zoom : Double,
) -> Double {
  scale.clamp(min=min_zoom, max=max_zoom.max(min_zoom))
}

///|
/// Recompute scroll offset keeping anchor `(ax, ay)` stationary across zoom change.
pub fn scroll_zoom_anchor_offset(
  ox : Double,
  oy : Double,
  from_zoom : Double,
  to_zoom : Double,
  ax : Double,
  ay : Double,
) -> (Double, Double) {
  let f = if from_zoom > 0.0 { from_zoom } else { 1.0 }
  let cx = (ox + ax) / f
  let cy = (oy + ay) / f
  (cx * to_zoom - ax, cy * to_zoom - ay)
}

///|
/// Clamp `(x, y)` scroll offset into valid bounds for content `(cw, ch)` at `zoom`.
pub fn scroll_zoom_clamp_offset(
  x : Double,
  y : Double,
  cw : Double,
  ch : Double,
  vw : Double,
  vh : Double,
  zoom : Double,
) -> (Double, Double) {
  let mx = (cw * zoom - vw).max(0.0)
  let my = (ch * zoom - vh).max(0.0)
  (x.clamp(min=0.0, max=mx), y.clamp(min=0.0, max=my))
}

///|
/// Active kinematic phase of a `ScrollViewState`.
#derive(Eq, @debug.Debug)
pub(all) enum ScrollLivePhase {
  Idle
  Drag(raw~ : Double, last_ms~ : Double, vx~ : Double, vy~ : Double)
  Wheel(last_ms~ : Double)
  Fling(vx~ : Double, vy~ : Double, last_ms~ : Double, rate~ : Double)
  AnimateTo(
    from_x~ : Double,
    from_y~ : Double,
    from_zoom~ : Double,
    to_x~ : Double,
    to_y~ : Double,
    to_zoom~ : Double,
    start_ms~ : Double,
    duration_ms~ : Double,
    from_momentum~ : Bool,
    emit_end~ : Bool,
  )
}

///|
/// Retained scroll container state managed by `ScrollAndVirtualList`.
pub(all) struct ScrollViewState {
  id : Int32
  mut x : Double
  mut y : Double
  mut zoom : Double
  mut min_zoom : Double
  mut max_zoom : Double
  mut content_w : Double
  mut content_h : Double
  mut viewport_w : Double
  mut viewport_h : Double
  mut horizontal : Bool
  mut bounces : Bool
  mut default_bounces : Bool
  mut scroll_style : ScrollStyleSpec
  mut paging : Bool
  mut indicator : Bool
  mut indicator_alpha : Double
  mut last_shown_ms : Double
  mut phase : ScrollLivePhase
  mut dirty : Bool
  mut last_reported_x : Double
  mut last_reported_y : Double
}

///|
/// Construct a `ScrollViewState` for scroll container `id`.
pub fn ScrollViewState::new(
  id : Int32,
  viewport_w~ : Double = 0.0,
  viewport_h~ : Double = 0.0,
  content_w~ : Double = 0.0,
  content_h~ : Double = 0.0,
  horizontal~ : Bool = false,
  bounces~ : Bool = true,
  paging~ : Bool = false,
  indicator~ : Bool = true,
  min_zoom~ : Double = 1.0,
  max_zoom~ : Double = 1.0,
) -> ScrollViewState {
  {
    id,
    x: 0.0,
    y: 0.0,
    zoom: 1.0,
    min_zoom,
    max_zoom,
    content_w,
    content_h,
    viewport_w,
    viewport_h,
    horizontal,
    bounces,
    default_bounces: bounces,
    scroll_style: @FabricStyle.ScrollStyleSpec::default(),
    paging,
    indicator,
    indicator_alpha: 0.0,
    last_shown_ms: 0.0,
    phase: Idle,
    dirty: true,
    last_reported_x: 0.0,
    last_reported_y: 0.0,
  }
}

///|
/// Return `true` when zooming is enabled (`max_zoom > min_zoom`).
pub fn ScrollViewState::zooms(self : ScrollViewState) -> Bool {
  self.max_zoom > self.min_zoom
}

///|
/// Synchronize `ScrollStyleSpec` onto `self`, updating bounce behavior from effective axis overscroll.
pub fn ScrollViewState::apply_scroll_style(
  self : ScrollViewState,
  style : ScrollStyleSpec,
) -> Unit {
  self.scroll_style = style
  self.bounces = match style.effective_overscroll(vertical=!self.horizontal) {
    None_ => false
    Auto | Contain => true
    Default => self.default_bounces
  }
}

///|
/// Return `true` when `scroll-smooth` is active on this scroll container.
pub fn ScrollViewState::prefers_smooth_scroll(self : ScrollViewState) -> Bool {
  self.scroll_style.behavior == @FabricStyle.ScrollBehaviorMode::Smooth
}

///|
/// Return maximum valid horizontal scroll offset.
pub fn ScrollViewState::max_x(self : ScrollViewState) -> Double {
  (self.content_w * self.zoom - self.viewport_w).max(0.0)
}

///|
/// Return maximum valid vertical scroll offset.
pub fn ScrollViewState::max_y(self : ScrollViewState) -> Double {
  (self.content_h * self.zoom - self.viewport_h).max(0.0)
}

///|
/// Return current offset along the primary scroll axis.
pub fn ScrollViewState::main_offset(self : ScrollViewState) -> Double {
  if self.horizontal {
    self.x
  } else {
    self.y
  }
}

///|
/// Return maximum offset along the primary scroll axis.
pub fn ScrollViewState::main_max(self : ScrollViewState) -> Double {
  if self.horizontal {
    self.max_x()
  } else {
    self.max_y()
  }
}

///|
/// Return viewport extent along the primary scroll axis.
pub fn ScrollViewState::main_viewport(self : ScrollViewState) -> Double {
  if self.horizontal {
    self.viewport_w
  } else {
    self.viewport_h
  }
}

///|
/// Return `true` when this scroll view requires display-link frames.
pub fn ScrollViewState::wants_frames(self : ScrollViewState) -> Bool {
  let moving = match self.phase {
    Fling(..) | AnimateTo(..) | Wheel(..) => true
    _ => false
  }
  moving || self.indicator_alpha > 0.0 || self.dirty
}

///|
fn ScrollViewState::reveal_indicator(
  self : ScrollViewState,
  now_ms : Double,
) -> Unit {
  if !self.indicator {
    return
  }
  self.last_shown_ms = now_ms
  if self.indicator_alpha != 1.0 {
    self.indicator_alpha = 1.0
    self.dirty = true
  }
}

///|
fn ScrollViewState::move_to(
  self : ScrollViewState,
  x : Double,
  y : Double,
  zoom : Double,
  now_ms : Double,
) -> Unit {
  if x == self.x && y == self.y && zoom == self.zoom {
    return
  }
  self.x = x
  self.y = y
  self.zoom = zoom
  self.dirty = true
  self.reveal_indicator(now_ms)
}
