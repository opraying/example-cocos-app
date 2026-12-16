///|
/// Name under which the motion scene view is registered with `define_view`.
pub let view_name : String = "motion"

///|
/// Controllers by id for `MotionHost` lookup.
let registry : Map[String, @MotionWidget.Controller] = Map([])

///|
/// Register a `@MotionWidget.Controller` so `ui:custom:motion` views can bind to it by id.
pub fn register_motion_controller(ctl : @MotionWidget.Controller) -> Unit {
  registry[ctl.id] = ctl
}

///|
/// One native motion view: the NSView `HostAppKit` created, the layer tree of its
/// scene, its Core Animation native lowering plan, and the last props delivered.
priv struct Live {
  view : @AppKit.NSView
  props : Map[String, @UiHostCore.HostPropValue]
  mut dirty : Bool
  mut ctl : @MotionWidget.Controller?
  mut eff_scene : @MotionCore.Scene?
  mut native : @MotionLower.Native?
  mut stage : @MotionCa.Stage?
  mut last_events : Int32
  mut bounds : (Double, Double)
  /// CA clock must be re-anchored (after remount or an external controller seek).
  mut clock_dirty : Bool
  /// Last mode pushed to the stage container (`play` vs `seek`).
  mut clock_running : Bool
  /// Last container `speed` applied while playing.
  mut clock_rate : Double
  /// Controller time at the end of the previous `step` for this view; used to
  /// detect seeks/restarts that happen between ticks.
  mut last_ctl_t : Double
  /// Last prop values delivered via `bool:*`, `number:*`, `choice:*` so a host
  /// re-render or pointer click inside the scene does not overwrite an
  /// interactive input with an unchanged stale prop.
  bound_bools : Map[String, Bool]
  bound_numbers : Map[String, Double]
  bound_choices : Map[String, String]
}

///|
/// Hosts `motion_view` scenes on one `AppKitSurface`: registers the custom view,
/// lowers native channels onto Core Animation (`@MotionLower.Native` + `@MotionCa.Stage`),
/// and drives display ticks via `NSView::on_display_frame` (60–120 Hz ProMotion
/// display link, zero `NSTimer` polling, automatic idle suspension).
pub struct MotionHost {
  surface : @HostAppKit.AppKitSurface
  priv views : Map[Int32, Live]
  priv mut display_sub : @Objc2Runtime.Subscription?
  priv mut last_tick_ms : Double
  priv mut auto_link : Bool
  priv mut reduce_override : Bool?
  priv mut visible_override : Bool?
  /// Stages removed from the layer tree, kept alive until the next frame
  /// begins (or `stop`) so their last reference is not dropped inside a
  /// `CATransaction` commit.
  priv retired_stages : Array[@MotionCa.Stage]
  /// Window key notifications so InactivePause can resume forever loops.
  priv key_subs : Array[@Objc2Runtime.Subscription]
}

///|
/// Registers the `"motion"` custom view with `surface`. Must run on the
/// `@HostAppKit.AppKitSurface` before mounting the session.
pub fn MotionHost::attach(surface : @HostAppKit.AppKitSurface) -> MotionHost {
  let host = {
    surface,
    views: Map([]),
    display_sub: None,
    last_tick_ms: -1.0,
    auto_link: false,
    reduce_override: None,
    visible_override: None,
    retired_stages: [],
    key_subs: [],
  }
  surface.define_view(
    view_name,
    @UiHostCore.HostCustomViewSpec::make(
      create=fn() { host.create() },
      set_prop=fn(id, prop) { host.set_prop(id, prop) },
      measure_leaf=fn(id, _w, _h) { host.measure(id) },
      set_frame=fn(id, _x, _y, w, h) { host.on_frame(id, w, h) },
      on_event=fn(id, ev) { host.on_event(id, ev) },
      destroy=fn(id) { host.destroy(id) },
    ),
  )
  host
}

///|
/// Overrides system Reduce Motion (`Some(true)` = on, `None` = follow macOS Settings).
pub fn MotionHost::override_reduce_motion(
  self : MotionHost,
  reduce : Bool?,
) -> Unit {
  self.reduce_override = reduce
  self.wake_if_needed()
}

///|
/// Overrides visibility detection (`Some(true)` treats offscreen headless views as visible).
pub fn MotionHost::override_visibility(
  self : MotionHost,
  visible : Bool?,
) -> Unit {
  self.visible_override = visible
  self.wake_if_needed()
}

///|
fn MotionHost::create(self : MotionHost) -> Int32 {
  let (id, view) = self.surface.create_custom_view(name=view_name)
  view.set_wants_layer(true)
  self.views[id] = {
    view,
    props: Map([]),
    dirty: false,
    ctl: None,
    eff_scene: None,
    native: None,
    stage: None,
    last_events: -1,
    bounds: (-1.0, -1.0),
    clock_dirty: true,
    clock_running: false,
    clock_rate: 1.0,
    last_ctl_t: -1.0,
    bound_bools: Map([]),
    bound_numbers: Map([]),
    bound_choices: Map([]),
  }
  id
}

///|
fn MotionHost::on_frame(
  self : MotionHost,
  id : Int32,
  w : Double,
  h : Double,
) -> Unit {
  guard self.views.get(id) is Some(live) else { return }
  if live.bounds != (w, h) {
    live.bounds = (w, h)
    live.dirty = true
    self.wake_if_needed()
  }
}

///|
/// Outside-scene sentinel used when the pointer leaves the placed content
/// (same idea as Preview/Verify sending Move/Release far off-stage for Leave).
let pointer_outside : (Double, Double) = (-1.0e6, -1.0e6)

///|
/// Map a point in the flipped `motion_view` (top-left origin, y down — same
/// space as `NativeEvent` from `create_custom_view`) into scene coordinates
/// via `MotionWidget.placement` / `Placement::to_scene`. `None` when the point
/// misses the placed content box (letterboxed / empty / zero scale).
fn Live::view_to_scene(
  self : Live,
  ctl : @MotionWidget.Controller,
  vx : Double,
  vy : Double,
) -> (Double, Double)? {
  let b = self.view.bounds()
  let bounds = (b.size.width, b.size.height)
  let props = self.view_props()
  let place = @MotionWidget.placement(
    props.fit,
    props.alignment,
    content=ctl.scene.size,
    bounds~,
  )
  guard place.to_scene(vx, vy) is Some((sx, sy)) else { return None }
  let (sw, sh) = ctl.scene.size
  if sx < 0.0 || sy < 0.0 || sx > sw || sy > sh {
    None
  } else {
    Some((sx, sy))
  }
}

///|
/// Forward AppKit pointer events into the scene (Press/Move/Release), matching
/// Preview/Verify semantics. The custom view is flipped (top-left), and stage
/// placement uses the same top-origin box, so no extra Y flip is applied.
fn MotionHost::on_event(
  self : MotionHost,
  id : Int32,
  ev : @UiHostCore.HostEvent,
) -> Unit {
  guard self.views.get(id) is Some(live) else { return }
  // Ensure props/controller are bound before the first pointer on a fresh view.
  if live.ctl is None && live.dirty {
    self.apply(live)
  }
  guard live.ctl is Some(ctl) else {
    match ev {
      PointerDown(_, _, _)
      | PointerMove(_, _, _)
      | PointerUp(_, _, _)
      | PointerCancel
      | Hover(_) => {
        live.dirty = true
        self.wake_if_needed()
      }
      _ => ()
    }
    return
  }
  let mapped : (@MotionCore.PointerKind, Double, Double)? = match ev {
    PointerDown(x, y, _) => {
      let (sx, sy) = live.view_to_scene(ctl, x, y).unwrap_or(pointer_outside)
      Some((Press, sx, sy))
    }
    PointerMove(x, y, _) => {
      let (sx, sy) = live.view_to_scene(ctl, x, y).unwrap_or(pointer_outside)
      Some((Move, sx, sy))
    }
    PointerUp(x, y, _) => {
      let (sx, sy) = live.view_to_scene(ctl, x, y).unwrap_or(pointer_outside)
      Some((Release, sx, sy))
    }
    PointerCancel => {
      let (ox, oy) = pointer_outside
      Some((Release, ox, oy))
    }
    Hover(false) => {
      let (ox, oy) = pointer_outside
      Some((Move, ox, oy))
    }
    Hover(true) => None
    _ => None
  }
  guard mapped is Some((kind, sx, sy)) else { return }
  ctl.pointer(kind, sx, sy)
  self.wake_if_needed()
}

///|
fn MotionHost::set_prop(
  self : MotionHost,
  id : Int32,
  prop : @UiHostCore.HostProp,
) -> Unit {
  guard prop is CustomProp(key, value) else { return }
  guard self.views.get(id) is Some(live) else { return }
  live.props[key] = value
  live.dirty = true
  self.wake_if_needed()
}

///|
fn MotionHost::measure(self : MotionHost, id : Int32) -> (Double, Double) {
  match self.views.get(id) {
    Some({ props, .. }) =>
      match props.get("controller") {
        Some(Str(cid)) =>
          match registry.get(cid) {
            Some(ctl) => ctl.scene.size
            None => (0.0, 0.0)
          }
        _ => (0.0, 0.0)
      }
    None => (0.0, 0.0)
  }
}

///|
fn MotionHost::destroy(self : MotionHost, id : Int32) -> Unit {
  if self.views.get(id) is Some(live) {
    self.release(live)
    self.views.remove(id)
  }
  if self.views.is_empty() {
    self.suspend_link()
  }
}

///|
fn MotionHost::retire_stage(self : MotionHost, stage : @MotionCa.Stage) -> Unit {
  stage.container.remove_from_superlayer()
  self.retired_stages.push(stage)
}

///|
fn MotionHost::drop_retired(self : MotionHost) -> Unit {
  self.retired_stages.clear()
  for _, live in self.views {
    if live.stage is Some(stage) {
      stage.drop_retired_contents()
    }
  }
}

///|
fn MotionHost::release(self : MotionHost, live : Live) -> Unit {
  if live.stage is Some(stage) {
    self.retire_stage(stage)
  }
  live.stage = None
  live.native = None
  live.eff_scene = None
  live.ctl = None
  live.last_events = -1
  live.clock_dirty = true
  live.clock_running = false
  live.clock_rate = 1.0
  live.last_ctl_t = -1.0
}

///|
fn Live::str(self : Live, key : String) -> String? {
  match self.props.get(key) {
    Some(Str(s)) => Some(s)
    _ => None
  }
}

///|
fn Live::flag(self : Live, key : String, default : Bool) -> Bool {
  match self.props.get(key) {
    Some(Bool(b)) => b
    _ => default
  }
}

///|
fn Live::num(self : Live, key : String, default : Double) -> Double {
  match self.props.get(key) {
    Some(Num(n)) => n
    _ => default
  }
}

///|
fn Live::view_props(self : Live) -> @MotionWidget.Props {
  let rest = self.num("rest_at", -1.0)
  @MotionWidget.Props::new(
    fit=self.str("fit").bind(@MotionWidget.Fit::parse).unwrap_or(Contain),
    alignment=self
      .str("align")
      .bind(@MotionWidget.Alignment::parse)
      .unwrap_or(Center),
    autoplay=self.flag("autoplay", true),
    loop_=self
      .str("loop")
      .bind(@MotionWidget.LoopMode::parse)
      .unwrap_or(Authored),
    paused=self.flag("paused", false),
    rate=self.num("rate", 1.0),
    essential=self.flag("essential", false),
    rest_at?=if rest >= 0.0 { Some(rest) } else { None },
  )
}

///|
fn MotionHost::mount_stage(
  self : MotionHost,
  live : Live,
  ctl : @MotionWidget.Controller,
  reduce : Bool,
) -> Unit {
  if live.stage is Some(old_stage) {
    self.retire_stage(old_stage)
  }
  let eff = ctl.effective_scene()
  let scale = self.surface.window().backing_scale_factor()
  let sc = if scale > 0.0 { scale } else { 2.0 }
  let (native, stage) = if reduce {
    (None, @MotionCa.Stage::new(eff, scale=sc))
  } else {
    let nat = @MotionLower.Native::new(eff)
    (Some(nat), @MotionCa.Stage::new(eff, native=nat, scale=sc))
  }
  match live.view.ensure_layer() {
    Some(layer) => {
      if live.view.is_flipped() || layer.is_geometry_flipped() {
        stage.container.set_geometry_flipped(false)
      }
      layer.add_sublayer(stage.container)
    }
    None => ()
  }
  if native is Some(_) {
    stage.start(ctl.player())
  }
  live.eff_scene = Some(eff)
  live.native = native
  live.stage = Some(stage)
  live.last_events = ctl.event_count()
  live.bounds = (-1.0, -1.0)
  live.clock_dirty = true
  live.clock_running = false
}

///|
fn MotionHost::apply(self : MotionHost, live : Live) -> Unit {
  live.dirty = false
  guard live.str("controller") is Some(cid) else { return }
  guard registry.get(cid) is Some(ctl) else { return }
  let reduce = self.reduce_motion()
  let ctl_changed = match live.ctl {
    Some(old) => old.id != ctl.id
    None => true
  }
  if ctl_changed {
    self.release(live)
    live.ctl = Some(ctl)
    live.bound_bools.clear()
    live.bound_numbers.clear()
    live.bound_choices.clear()
  }
  let props = live.view_props()
  ctl.configure(props)
  ctl.set_motion(if reduce { Reduced } else { Full })
  for key, value in live.props {
    if key.has_prefix("bool:") {
      if value is Bool(b) {
        let name = key[5:].to_owned()
        if live.bound_bools.get(name) != Some(b) {
          live.bound_bools[name] = b
          ctl.bind_bool(name, b)
        }
      }
    } else if key.has_prefix("number:") {
      if value is Num(n) {
        let name = key[7:].to_owned()
        if live.bound_numbers.get(name) != Some(n) {
          live.bound_numbers[name] = n
          ctl.bind_number(name, n)
        }
      }
    } else if key.has_prefix("choice:") {
      if value is Str(s) {
        let name = key[7:].to_owned()
        if live.bound_choices.get(name) != Some(s) {
          live.bound_choices[name] = s
          ctl.bind_choice(name, s)
        }
      }
    } else if key.has_prefix("fire:") {
      if value is Num(n) {
        ctl.bind_fire(key[5:].to_owned(), n)
      }
    } else if key == "restart" {
      if value is Num(n) {
        ctl.bind_restart(n)
      }
    }
  }
  let eff = ctl.effective_scene()
  let scene_rebuilt = match live.eff_scene {
    Some(prev) => !physical_equal(prev, eff)
    None => true
  }
  let mode_changed = (reduce && live.native is Some(_)) ||
    (!reduce && live.native is None)
  if ctl_changed || scene_rebuilt || mode_changed || live.stage is None {
    self.mount_stage(live, ctl, reduce)
  }
  if live.view.layer() is Some(layer) {
    let radius = live.num("radius", 0.0)
    layer.set_corner_radius(radius)
    layer.set_masks_to_bounds(true)
  }
}

///|
fn MotionHost::reduce_motion(self : MotionHost) -> Bool {
  match self.reduce_override {
    Some(r) => r
    None =>
      @AppKit.NSWorkspace::shared_workspace().accessibility_display_should_reduce_motion()
  }
}

///|
/// Whether the view is on-screen (size, hidden, window visible / not
/// miniaturised / not occluded). Does **not** require the window to be key —
/// forever loops still need a display link while shown-but-inactive so
/// InactivePause can resume.
fn MotionHost::is_shown(self : MotionHost, live : Live) -> Bool {
  if self.visible_override is Some(v) {
    return v
  }
  let b = live.view.bounds()
  if b.size.width <= 0.0 || b.size.height <= 0.0 {
    return false
  }
  if live.view.is_hidden_or_has_hidden_ancestor() {
    return false
  }
  match live.view.window() {
    Some(w) =>
      w.is_visible() &&
      !w.is_miniaturized() &&
      w.occlusion_state().contains(@AppKit.NSWindowOcclusionState::visible())
    None => false
  }
}

///|
/// Loom InactivePause: motion runs only while shown **and** the window is key
/// (or `override_visibility` forces activity for headless tests).
fn MotionHost::is_motion_active(self : MotionHost, live : Live) -> Bool {
  if self.visible_override is Some(v) {
    return v
  }
  if !self.is_shown(live) {
    return false
  }
  match live.view.window() {
    Some(w) => w.is_key_window()
    None => false
  }
}

///|
/// Return `true` when at least one hosted `motion_view` still needs display ticks.
pub fn MotionHost::has_active_views(self : MotionHost) -> Bool {
  for _, live in self.views {
    if live.dirty {
      return true
    }
    guard live.ctl is Some(ctl) else { continue }
    if ctl.needs_frame() {
      return true
    }
    // Keep the link while a forever loop is shown but not key, so resign/become
    // key can resume without waiting for a prop change.
    if ctl.loops_indefinitely() && self.is_shown(live) {
      return true
    }
  }
  false
}

///|
/// Max wall-clock delta applied to the controller from one display-link tick.
/// Large enough to absorb typical main-thread stalls; small enough to avoid a
/// multi-minute catch-up after the app sleeps.
let max_tick_dt : Double = 1.0

///|
/// Push the stage container clock from the controller, but only when needed —
/// like Preview `Ui::sync_native`, not every display tick.
///
/// While `ctl.is_running()`, Core Animation owns the clock between ticks
/// (`play` + `speed = rate`). Re-anchor only after remount, run-state/rate
/// changes, or an external controller seek. When not running, `seek(t)` each
/// tick so pause/scrub/hide stay exact.
fn MotionHost::sync_stage_clock(
  _self : MotionHost,
  live : Live,
  ctl : @MotionWidget.Controller,
  t : Double,
) -> Unit {
  guard live.stage is Some(stage) else { return }
  let running = ctl.is_running()
  let rate = live.num("rate", 1.0).max(0.0)
  if running {
    let need = live.clock_dirty ||
      !live.clock_running ||
      (rate - live.clock_rate).abs() > 1.0e-12
    if need {
      stage.play(from=t)
      let timing = stage.container.as_camediatiming()
      timing.set_speed(rate)
      live.clock_running = true
      live.clock_rate = rate
      live.clock_dirty = false
    }
  } else {
    stage.seek(t)
    live.clock_running = false
    live.clock_rate = rate
    live.clock_dirty = false
  }
}

///|
/// Advances every view by `dt` seconds, lowering state-machine transitions onto
/// Core Animation (`Native::react` + `Stage::apply`) and updating the stage clock.
pub fn MotionHost::step(self : MotionHost, dt : Double) -> Unit {
  let reduce = self.reduce_motion()
  // Drop objects retired on the previous frame before this frame's transaction.
  self.drop_retired()
  @QuartzCore.CATransaction::begin()
  @QuartzCore.CATransaction::set_disable_actions(true)
  for _, live in self.views {
    if live.dirty {
      self.apply(live)
    }
    guard live.ctl is Some(ctl) else { continue }
    ctl.set_motion(if reduce { Reduced } else { Full })
    ctl.set_visible(self.is_motion_active(live))
    let eff_before = ctl.effective_scene()
    if (match live.eff_scene {
        Some(prev) => !physical_equal(prev, eff_before)
        None => true
      }) ||
      (reduce && live.native is Some(_)) ||
      (!reduce && live.native is None) {
      self.mount_stage(live, ctl, reduce)
    }
    guard live.stage is Some(stage) else { continue }
    let prev_t = ctl.time()
    // Controller APIs (`seek` / `restart`) can move the clock between ticks.
    if live.last_ctl_t >= 0.0 && (prev_t - live.last_ctl_t).abs() > 1.0e-9 {
      live.clock_dirty = true
    }
    ctl.advance(dt)
    let t = ctl.time()
    match live.native {
      Some(nat) => {
        if t < prev_t {
          self.mount_stage(live, ctl, reduce)
        } else {
          let p = ctl.player()
          while p.next_pass(t) is Some(x) {
            p.advance_to(x)
            stage.apply(nat.react(p, x))
          }
          let ev_len = ctl.event_count()
          if ev_len != live.last_events {
            stage.apply(nat.react(p, t))
            live.last_events = ev_len
          }
        }
        if live.stage is Some(_) {
          self.sync_stage_clock(live, ctl, t)
        }
      }
      None => ()
    }
    live.last_ctl_t = t
    guard live.stage is Some(active_stage) else { continue }
    let b = live.view.bounds()
    let size = (b.size.width, b.size.height)
    let moved = size != live.bounds
    if moved {
      live.bounds = size
      let props = live.view_props()
      let p = @MotionWidget.placement(
        props.fit,
        props.alignment,
        content=ctl.scene.size,
        bounds=size,
      )
      active_stage.container.set_position(
        @CoreFoundation.CGPoint::new(p.x, p.y),
      )
      active_stage.container.set_transform({
        ..@QuartzCore.CATransform3D::identity(),
        m11: p.scale_x,
        m22: p.scale_y,
      })
    }
    if ctl.needs_frame() || moved {
      active_stage.show(ctl.frame())
      ctl.mark_drawn()
    }
  }
  @QuartzCore.CATransaction::commit()
  if self.auto_link && !self.has_active_views() {
    self.suspend_link()
  }
}

///|
fn MotionHost::ensure_link(self : MotionHost) -> Unit {
  match self.display_sub {
    Some(sub) if sub.is_active() => return
    _ => ()
  }
  self.last_tick_ms = -1.0
  let range = @QuartzCore.CAFrameRateRange::new(60.0, 120.0, 120.0)
  let sub = self.surface
    .root_nsview()
    .on_display_frame(
      fn(ts_ms) {
        // Catch up after a main-thread stall so Controller stays aligned with
        // the CA clock that kept running. Cap at 1s (not 0.1s): a tight cap
        // permanently lags the controller behind CA after stalls when we no
        // longer re-anchor every tick. Still capped so a long sleep/background
        // does not dump a multi-minute jump of exit-time passes in one frame.
        let dt = if self.last_tick_ms < 0.0 {
          0.0
        } else {
          ((ts_ms - self.last_tick_ms) / 1000.0).max(0.0).min(max_tick_dt)
        }
        self.last_tick_ms = ts_ms
        self.step(dt)
      },
      preferred_frame_rate_range=range,
    )
  if sub.is_active() {
    self.display_sub = Some(sub)
  }
}

///|
fn MotionHost::suspend_link(self : MotionHost) -> Unit {
  match self.display_sub {
    Some(sub) => {
      self.display_sub = None
      sub.cancel()
    }
    None => ()
  }
  self.last_tick_ms = -1.0
}

///|
fn MotionHost::wake_if_needed(self : MotionHost) -> Unit {
  if self.auto_link && self.has_active_views() {
    self.ensure_link()
  }
}

///|
/// Starts unified 60–120 Hz `NSView::on_display_frame` pacing on the surface's
/// root `NSView` (automatically suspends when all scenes settle and wakes on
/// prop/pointer updates — zero `NSTimer` polling).
fn MotionHost::ensure_key_watch(self : MotionHost) -> Unit {
  if !self.key_subs.is_empty() {
    return
  }
  let win = self.surface.window()
  self.key_subs.push(win.on_did_become_key(fn(_w) { self.wake_if_needed() }))
  self.key_subs.push(win.on_did_resign_key(fn(_w) { self.wake_if_needed() }))
}

///|
fn MotionHost::clear_key_watch(self : MotionHost) -> Unit {
  for sub in self.key_subs {
    sub.cancel()
  }
  self.key_subs.clear()
}

///|
pub fn MotionHost::start(self : MotionHost) -> Unit {
  self.auto_link = true
  self.ensure_key_watch()
  self.ensure_link()
}

///|
/// Wakes the display link when controller state changes programmatically outside `set_prop` / pointer handlers.
pub fn MotionHost::wake(self : MotionHost) -> Unit {
  self.wake_if_needed()
}

///|
/// Stops the display-link subscription on `self`.
pub fn MotionHost::stop(self : MotionHost) -> Unit {
  self.auto_link = false
  self.suspend_link()
  self.clear_key_watch()
  self.drop_retired()
}
