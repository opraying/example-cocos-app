///|
/// Browser Canvas2D Face-A vector scene host (`MotionHost`) mirroring
/// `@HostMotionAppKit::MotionHost`: renders `@MotionWidget.Controller` /
/// `@MotionCore.Frame` scenes onto HiDPI HTML5 `<canvas>` elements with
/// pointer hit-testing, clips, gradients, path morphing, trim arcs,
/// replicators, and automatic rAF lifecycle (`js` target, zero raw `extern "js"`).

///|
/// Name under which the motion scene view is registered with `define_view`.
pub let view_name : String = "motion"

///|
/// Sentinel outside-scene coordinates for pointer leave/cancel.
let dom_pointer_outside : (Double, Double) = (-1.0e6, -1.0e6)

///|
/// Cap per-tick animation delta to 100ms so background tab throttling does
/// not jump state-machine timers cleanly off-screen.
let dom_max_tick_dt : Double = 0.1

///|
/// Controllers by id for `MotionHost` lookup.
let dom_registry : Map[String, @MotionWidget.Controller] = Map([])

///|
/// Register a `@MotionWidget.Controller` so `ui:custom:motion` views can bind to it by id.
pub fn register_motion_controller(ctl : @MotionWidget.Controller) -> Unit {
  dom_registry[ctl.id] = ctl
}

///|
priv struct DomLive {
  el : @Dom.Element
  canvas : @Canvas.HTMLCanvasElement?
  mut mask_canvas : @Canvas.HTMLCanvasElement?
  props : Map[String, @UiHostCore.HostPropValue]
  subs : Array[@JsRuntime.Subscription]
  mut dirty : Bool
  mut needs_draw : Bool
  mut ctl : @MotionWidget.Controller?
  mut bounds : (Double, Double)
  mut prop_w : Double
  mut prop_h : Double
  mut last_events : Int32
  mut last_pw : Int32
  mut last_ph : Int32
  mut last_mask_pw : Int32
  mut last_mask_ph : Int32
  mut pointer_down : Bool
  bound_bools : Map[String, Bool]
  bound_numbers : Map[String, Double]
  bound_choices : Map[String, String]
}

///|
fn DomLive::str(self : DomLive, key : String) -> String? {
  match self.props.get(key) {
    Some(Str(s)) => Some(s)
    _ => None
  }
}

///|
fn DomLive::flag(self : DomLive, key : String, default : Bool) -> Bool {
  match self.props.get(key) {
    Some(Bool(b)) => b
    _ => default
  }
}

///|
fn DomLive::num(self : DomLive, key : String, default : Double) -> Double {
  match self.props.get(key) {
    Some(Num(n)) => n
    _ => default
  }
}

///|
fn DomLive::view_props(self : DomLive) -> @MotionWidget.Props {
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
fn dom_set_css(el : @Dom.Element, prop : String, value : String) -> Unit {
  let style = el.as_any().get_prop("style")
  if !@JsRuntime.is_nullish(style) {
    style.set_prop(prop, @JsRuntime.any(value))
  }
}

///|
fn dom_css_rgba(c : @MotionCore.Color, tint : @MotionCore.Color) -> String {
  let r = (c.r * tint.r * 255.0).round().to_int().clamp(min=0, max=255)
  let g = (c.g * tint.g * 255.0).round().to_int().clamp(min=0, max=255)
  let b = (c.b * tint.b * 255.0).round().to_int().clamp(min=0, max=255)
  let a = @MotionCore.clamp(c.a * tint.a, 0.0, 1.0)
  "rgba(\{r},\{g},\{b},\{a})"
}

///|
fn dom_read_dpr() -> Double {
  let v = @JsRuntime.global_this().get_prop("devicePixelRatio")
  if @JsRuntime.js_typeof(v) == "number" {
    let d : Double = @JsRuntime.from_any(v)
    if d >= 1.0 {
      d
    } else {
      1.0
    }
  } else {
    1.0
  }
}

///|
fn dom_read_reduce_motion() -> Bool {
  let mm = @JsRuntime.global_this().get_prop("matchMedia")
  if @JsRuntime.js_typeof(mm) != "function" {
    return false
  }
  let mql = @JsRuntime.global_this().call("matchMedia", [
    @JsRuntime.any("(prefers-reduced-motion: reduce)"),
  ])
  if @JsRuntime.is_nullish(mql) {
    return false
  }
  let matches = mql.get_prop("matches")
  @JsRuntime.js_typeof(matches) == "boolean" && @JsRuntime.from_any(matches)
}

///|
fn dom_read_doc_visible(doc : @Dom.Document) -> Bool {
  let hidden = doc.as_any().get_prop("hidden")
  !(@JsRuntime.js_typeof(hidden) == "boolean" && @JsRuntime.from_any(hidden))
}

///|
fn dom_pointer_event_client(ev : @Event.Event) -> (Double, Double, Int32?) {
  let e = ev.as_any()
  let cx_any = e.get_prop("clientX")
  let cy_any = e.get_prop("clientY")
  let cx : Double = if @JsRuntime.js_typeof(cx_any) == "number" {
    @JsRuntime.from_any(cx_any)
  } else {
    0.0
  }
  let cy : Double = if @JsRuntime.js_typeof(cy_any) == "number" {
    @JsRuntime.from_any(cy_any)
  } else {
    0.0
  }
  let pid_any = e.get_prop("pointerId")
  let pid : Int32? = if @JsRuntime.js_typeof(pid_any) == "number" {
    let p : Double = @JsRuntime.from_any(pid_any)
    Some(p.to_int())
  } else {
    None
  }
  (cx, cy, pid)
}

///|
/// Hosts `motion_view` vector scenes on one `DomNativeSurface` using HTML5 Canvas2D.
pub struct MotionHost {
  surface : @HostDom.DomNativeSurface
  priv views : Map[Int32, DomLive]
  priv mut running : Bool
  priv mut raf_active : Bool
  priv mut raf_id : Int32
  priv mut last_tick_ms : Double
  priv mut playback_rate : Double
  priv mut reduce_override : Bool?
  priv mut vis_sub : @JsRuntime.Subscription?
}

///|
/// Registers the `"motion"` custom view with `surface`. Call inside `mount(..., setup=fn(s) { ... })`.
pub fn MotionHost::attach(surface : @HostDom.DomNativeSurface) -> MotionHost {
  let host = {
    surface,
    views: Map([]),
    running: false,
    raf_active: false,
    raf_id: 0,
    last_tick_ms: -1.0,
    playback_rate: 1.0,
    reduce_override: None,
    vis_sub: None,
  }
  surface.define_view(
    view_name,
    @UiHostCore.HostCustomViewSpec::make(
      create=fn() { host.create() },
      set_prop=fn(id, prop) { host.set_prop(id, prop) },
      unset_prop=fn(id, key) { host.unset_prop(id, key) },
      measure_leaf=fn(id, _aw, _ah) { host.measure(id) },
      set_frame=fn(id, _x, _y, w, h) { host.on_frame(id, w, h) },
      destroy=fn(id) { host.destroy(id) },
    ),
  )
  host
}

///|
pub fn MotionHost::override_reduce_motion(
  self : MotionHost,
  reduce : Bool?,
) -> Unit {
  self.reduce_override = reduce
  for _, live in self.views {
    live.dirty = true
    live.needs_draw = true
  }
  self.wake_if_needed()
}

///|
pub fn MotionHost::set_playback_rate(self : MotionHost, rate : Double) -> Unit {
  self.playback_rate = if rate > 0.0 { rate } else { 1.0 }
}

///|
fn MotionHost::reduce_motion(self : MotionHost) -> Bool {
  match self.reduce_override {
    Some(r) => r
    None => dom_read_reduce_motion()
  }
}

///|
fn MotionHost::create(self : MotionHost) -> Int32 {
  let doc = self.surface.document()
  let el = doc.create_element("canvas") catch {
    err => abort("HostMotionDom::MotionHost create canvas failed: \{err}")
  }
  dom_set_css(el, "display", "block")
  dom_set_css(el, "touchAction", "none")
  dom_set_css(el, "userSelect", "none")
  dom_set_css(el, "cursor", "pointer")
  let id = self.surface.register_view(el)
  let live : DomLive = {
    el,
    canvas: @Canvas.HTMLCanvasElement::cast(el),
    mask_canvas: None,
    props: Map([]),
    subs: [],
    dirty: false,
    needs_draw: true,
    ctl: None,
    bounds: (-1.0, -1.0),
    prop_w: 0.0,
    prop_h: 0.0,
    last_events: -1,
    last_pw: -1,
    last_ph: -1,
    last_mask_pw: -1,
    last_mask_ph: -1,
    pointer_down: false,
    bound_bools: Map([]),
    bound_numbers: Map([]),
    bound_choices: Map([]),
  }
  live.subs.push(
    el.on("pointerdown", fn(ev) {
      let (cx, cy, pid) = dom_pointer_event_client(ev)
      if pid is Some(p) {
        ignore(el.set_pointer_capture(p) catch { _ => () })
      }
      live.pointer_down = true
      self.dispatch_pointer(id, Press, Some((cx, cy)))
    }),
  )
  live.subs.push(
    el.on("pointermove", fn(ev) {
      let (cx, cy, _) = dom_pointer_event_client(ev)
      self.dispatch_pointer(id, Move, Some((cx, cy)))
    }),
  )
  live.subs.push(
    el.on("pointerup", fn(ev) {
      let (cx, cy, _) = dom_pointer_event_client(ev)
      live.pointer_down = false
      self.dispatch_pointer(id, Release, Some((cx, cy)))
    }),
  )
  live.subs.push(
    el.on("pointercancel", fn(_ev) {
      live.pointer_down = false
      self.dispatch_pointer(id, Release, None)
    }),
  )
  live.subs.push(
    el.on("pointerleave", fn(_ev) {
      if !live.pointer_down {
        self.dispatch_pointer(id, Move, None)
      }
    }),
  )
  self.views[id] = live
  id
}

///|
fn DomLive::client_to_scene(
  self : DomLive,
  ctl : @MotionWidget.Controller,
  cx : Double,
  cy : Double,
) -> (Double, Double)? {
  let rect = self.el.get_bounding_client_rect() catch { _ => return None }
  let bw = rect.width()
  let bh = rect.height()
  if bw <= 0.0 || bh <= 0.0 {
    return None
  }
  let vx = cx - rect.left()
  let vy = cy - rect.top()
  let props = self.view_props()
  let place = @MotionWidget.placement(
    props.fit,
    props.alignment,
    content=ctl.scene.size,
    bounds=(bw, bh),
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
fn MotionHost::dispatch_pointer(
  self : MotionHost,
  id : Int32,
  kind : @MotionCore.PointerKind,
  client_xy : (Double, Double)?,
) -> Unit {
  guard self.views.get(id) is Some(live) else { return }
  if live.ctl is None && live.dirty {
    self.apply(live)
  }
  guard live.ctl is Some(ctl) else { return }
  let (sx, sy) = match client_xy {
    Some((cx, cy)) =>
      live.client_to_scene(ctl, cx, cy).unwrap_or(dom_pointer_outside)
    None => dom_pointer_outside
  }
  ctl.pointer(kind, sx, sy)
  live.needs_draw = true
  self.wake_if_needed()
}

///|
fn MotionHost::set_prop(
  self : MotionHost,
  id : Int32,
  prop : @UiHostCore.HostProp,
) -> Unit {
  guard self.views.get(id) is Some(live) else { return }
  match prop {
    CustomProp(key, value) => {
      live.props[key] = value
      if key == "width" && value is Num(w) {
        live.prop_w = w.max(0.0)
        dom_set_css(live.el, "width", "\{live.prop_w}px")
      } else if key == "height" && value is Num(h) {
        live.prop_h = h.max(0.0)
        dom_set_css(live.el, "height", "\{live.prop_h}px")
      } else if key == "radius" && value is Num(r) {
        dom_set_css(live.el, "borderRadius", "\{r.max(0.0)}px")
      }
      live.dirty = true
      live.needs_draw = true
      self.wake_if_needed()
    }
    Width(w) => {
      live.prop_w = w.max(0.0)
      dom_set_css(live.el, "width", "\{live.prop_w}px")
      live.needs_draw = true
      self.wake_if_needed()
    }
    Height(h) => {
      live.prop_h = h.max(0.0)
      dom_set_css(live.el, "height", "\{live.prop_h}px")
      live.needs_draw = true
      self.wake_if_needed()
    }
    _ => ()
  }
}

///|
fn MotionHost::unset_prop(self : MotionHost, id : Int32, key : String) -> Unit {
  guard self.views.get(id) is Some(live) else { return }
  live.props.remove(key)
  live.dirty = true
  live.needs_draw = true
  self.wake_if_needed()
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
    live.needs_draw = true
    self.wake_if_needed()
  }
}

///|
fn MotionHost::measure(self : MotionHost, id : Int32) -> (Double, Double) {
  guard self.views.get(id) is Some(live) else { return (0.0, 0.0) }
  let (sw, sh) = match
    live.str("controller").bind(fn(cid) { dom_registry.get(cid) }) {
    Some(ctl) => ctl.scene.size
    None => (0.0, 0.0)
  }
  let w = if live.prop_w > 0.0 { live.prop_w } else { sw }
  let h = if live.prop_h > 0.0 { live.prop_h } else { sh }
  (w, h)
}

///|
fn MotionHost::destroy(self : MotionHost, id : Int32) -> Unit {
  if self.views.get(id) is Some(live) {
    for sub in live.subs {
      sub.cancel()
    }
    live.subs.clear()
    self.views.remove(id)
  }
  if self.views.is_empty() {
    self.suspend_link()
  }
}

///|
fn MotionHost::apply(self : MotionHost, live : DomLive) -> Unit {
  live.dirty = false
  guard live.str("controller") is Some(cid) else { return }
  guard dom_registry.get(cid) is Some(ctl) else { return }
  let reduce = self.reduce_motion()
  let ctl_changed = match live.ctl {
    Some(old) => old.id != ctl.id
    None => true
  }
  if ctl_changed {
    live.ctl = Some(ctl)
    live.bound_bools.clear()
    live.bound_numbers.clear()
    live.bound_choices.clear()
    live.last_events = -1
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
  if live.prop_w <= 0.0 && live.prop_h <= 0.0 {
    let (sw, sh) = ctl.scene.size
    if sw > 0.0 && sh > 0.0 {
      dom_set_css(live.el, "width", "\{sw}px")
      dom_set_css(live.el, "height", "\{sh}px")
    }
  }
  live.needs_draw = true
}

///|
fn MotionHost::is_motion_active(self : MotionHost, live : DomLive) -> Bool {
  dom_read_doc_visible(self.surface.document()) && live.el.is_connected()
}

///|
pub fn MotionHost::has_active_views(self : MotionHost) -> Bool {
  for _, live in self.views {
    if live.dirty || live.needs_draw {
      return true
    }
    if live.ctl is Some(ctl) && ctl.needs_frame() && self.is_motion_active(live) {
      return true
    }
  }
  false
}

///|
fn dom_make_fill_style(
  ctx : @Canvas.CanvasRenderingContext2D,
  paint : @MotionCore.Paint,
  tint : @MotionCore.Color,
  bx : Double,
  by : Double,
  bw : Double,
  bh : Double,
) -> @JsRuntime.Any? {
  match paint {
    Solid(c) =>
      if c.a * tint.a <= 0.0 {
        None
      } else {
        Some(@JsRuntime.any(dom_css_rgba(c, tint)))
      }
    Linear(start~, end~, stops~) => {
      let x0 = bx + start.0 * bw
      let y0 = by + start.1 * bh
      let x1 = bx + end.0 * bw
      let y1 = by + end.1 * bh
      let grad = ctx.create_linear_gradient(x0, y0, x1, y1) catch {
        _ => return None
      }
      for s in stops {
        ignore(
          grad.add_color_stop(
            @MotionCore.clamp(s.at, 0.0, 1.0),
            dom_css_rgba(s.color, tint),
          ) catch {
            _ => ()
          },
        )
      }
      Some(grad.as_any())
    }
    Radial(center~, radius~, stops~) => {
      let cx = bx + center.0 * bw
      let cy = by + center.1 * bh
      let r = (radius.0 * bw).max(radius.1 * bh).max(1.0e-3)
      let grad = ctx.create_radial_gradient(cx, cy, 0.0, cx, cy, r) catch {
        _ => return None
      }
      for s in stops {
        ignore(
          grad.add_color_stop(
            @MotionCore.clamp(s.at, 0.0, 1.0),
            dom_css_rgba(s.color, tint),
          ) catch {
            _ => ()
          },
        )
      }
      Some(grad.as_any())
    }
  }
}

///|
fn dom_apply_stroke_style(
  ctx : @Canvas.CanvasRenderingContext2D,
  n : @MotionCore.NodeFrame,
) -> Bool {
  if n.stroke_width <= 0.0 || n.stroke.a * n.tint.a <= 0.0 {
    return false
  }
  ctx.set_stroke_style(@JsRuntime.any(dom_css_rgba(n.stroke, n.tint)))
  ctx.set_line_width(n.stroke_width)
  ctx.set_line_cap(
    match n.cap {
      Butt => Butt
      Round => Round
      Square => Square
    },
  )
  ctx.set_line_join(
    match n.join {
      Miter => Miter
      Round => Round
      Bevel => Bevel
    },
  )
  ignore(ctx.set_line_dash(n.dashes[:]) catch { _ => () })
  ctx.set_line_dash_offset(n.dash_phase)
  true
}

///|
fn dom_emit_full_path(
  ctx : @Canvas.CanvasRenderingContext2D,
  path : @MotionCore.Path,
) -> Unit {
  ignore(ctx.begin_path() catch { _ => () })
  for c in path.contours {
    ignore(ctx.move_to(c.start.0, c.start.1) catch { _ => () })
    for seg in c.segments {
      match seg {
        Line(x, y) => ignore(ctx.line_to(x, y) catch { _ => () })
        Cubic(x1, y1, x2, y2, x, y) =>
          ignore(ctx.bezier_curve_to(x1, y1, x2, y2, x, y) catch { _ => () })
      }
    }
    if c.closed {
      ignore(ctx.close_path() catch { _ => () })
    }
  }
}

///|
fn dom_emit_trimmed_path(
  ctx : @Canvas.CanvasRenderingContext2D,
  path : @MotionCore.Path,
  trim_start : Double,
  trim_end : Double,
) -> Bool {
  let s0 = @MotionCore.clamp(trim_start, 0.0, 1.0)
  let s1 = @MotionCore.clamp(trim_end, 0.0, 1.0)
  let lo = if s0 < s1 { s0 } else { s1 }
  let hi = if s0 > s1 { s0 } else { s1 }
  if hi - lo <= 1.0e-6 {
    return false
  }
  let polys = path.flatten(steps=16)
  let mut total = 0.0
  for poly in polys {
    for i in 0..<(poly.length() - 1) {
      let dx = poly[i + 1].0 - poly[i].0
      let dy = poly[i + 1].1 - poly[i].1
      total += (dx * dx + dy * dy).sqrt()
    }
  }
  if total <= 1.0e-6 {
    return false
  }
  let target0 = lo * total
  let target1 = hi * total
  ignore(ctx.begin_path() catch { _ => () })
  let mut acc = 0.0
  let mut pen_active = false
  for poly in polys {
    pen_active = false
    for i in 0..<(poly.length() - 1) {
      let ax = poly[i].0
      let ay = poly[i].1
      let bx = poly[i + 1].0
      let by = poly[i + 1].1
      let seg_len = ((bx - ax) * (bx - ax) + (by - ay) * (by - ay)).sqrt()
      if seg_len <= 1.0e-9 {
        continue
      }
      let next_acc = acc + seg_len
      if next_acc >= target0 && acc <= target1 {
        let t0 = @MotionCore.clamp((target0 - acc) / seg_len, 0.0, 1.0)
        let t1 = @MotionCore.clamp((target1 - acc) / seg_len, 0.0, 1.0)
        if t1 > t0 {
          let sx = ax + (bx - ax) * t0
          let sy = ay + (by - ay) * t0
          let ex = ax + (bx - ax) * t1
          let ey = ay + (by - ay) * t1
          if !pen_active || t0 > 1.0e-6 {
            ignore(ctx.move_to(sx, sy) catch { _ => () })
          }
          ignore(ctx.line_to(ex, ey) catch { _ => () })
          pen_active = t1 >= 1.0 - 1.0e-6
        }
      } else {
        pen_active = false
      }
      acc = next_acc
    }
  }
  true
}

///|
fn dom_path_bbox(path : @MotionCore.Path) -> (Double, Double, Double, Double) {
  let polys = path.flatten(steps=8)
  let mut min_x = 1.0e9
  let mut min_y = 1.0e9
  let mut max_x = -1.0e9
  let mut max_y = -1.0e9
  for poly in polys {
    for pt in poly {
      if pt.0 < min_x {
        min_x = pt.0
      }
      if pt.1 < min_y {
        min_y = pt.1
      }
      if pt.0 > max_x {
        max_x = pt.0
      }
      if pt.1 > max_y {
        max_y = pt.1
      }
    }
  }
  if max_x < min_x || max_y < min_y {
    (0.0, 0.0, 1.0, 1.0)
  } else {
    (min_x, min_y, (max_x - min_x).max(1.0), (max_y - min_y).max(1.0))
  }
}

///|
fn dom_is_descendant(
  nodes : Array[@MotionCore.NodeFrame],
  ancestor_idx : Int32,
  idx : Int32,
) -> Bool {
  let mut cur = nodes[idx].parent
  while cur is Some(p) {
    if p == ancestor_idx {
      return true
    }
    cur = nodes[p].parent
  }
  false
}

///|
fn dom_draw_node(
  ctx : @Canvas.CanvasRenderingContext2D,
  n : @MotionCore.NodeFrame,
) -> Unit {
  let w = n.size.0
  let h = n.size.1
  let m = n.world
  ignore(ctx.save() catch { _ => () })
  ignore(ctx.transform(m.a, m.b, m.c, m.d, m.e, m.f) catch { _ => () })
  ctx.set_global_alpha(@MotionCore.clamp(n.world_opacity, 0.0, 1.0))
  if n.shadow.opacity > 0.0 && n.shadow.color.a > 0.0 {
    let sc = n.shadow.color.alpha(n.shadow.color.a * n.shadow.opacity)
    ctx.set_shadow_color(dom_css_rgba(sc, n.tint))
    ctx.set_shadow_blur(n.shadow.radius * 2.0)
    ctx.set_shadow_offset_x(n.shadow.offset.0)
    ctx.set_shadow_offset_y(n.shadow.offset.1)
  }
  match n.kind {
    Rect => {
      ignore(ctx.begin_path() catch { _ => () })
      let r = @MotionCore.clamp_radius(w, h, n.radius)
      if r > 0.0 {
        ignore(
          ctx.round_rect(0.0, 0.0, w, h, radii=@JsRuntime.any(r)) catch {
            _ => ignore(ctx.rect(0.0, 0.0, w, h) catch { _ => () })
          },
        )
      } else {
        ignore(ctx.rect(0.0, 0.0, w, h) catch { _ => () })
      }
      if dom_make_fill_style(ctx, n.fill, n.tint, 0.0, 0.0, w, h) is Some(fs) {
        ctx.set_fill_style(fs)
        ignore(ctx.fill() catch { _ => () })
      }
      if dom_apply_stroke_style(ctx, n) {
        ignore(ctx.stroke() catch { _ => () })
      }
    }
    Ellipse => {
      let cx = w * 0.5
      let cy = h * 0.5
      let rx = w * 0.5
      let ry = h * 0.5
      if rx > 0.0 && ry > 0.0 {
        if dom_make_fill_style(ctx, n.fill, n.tint, 0.0, 0.0, w, h) is Some(fs) {
          ignore(ctx.begin_path() catch { _ => () })
          ignore(
            ctx.ellipse(cx, cy, rx, ry, 0.0, 0.0, @math.PI * 2.0) catch {
              _ => ()
            },
          )
          ctx.set_fill_style(fs)
          ignore(ctx.fill() catch { _ => () })
        }
        if dom_apply_stroke_style(ctx, n) {
          if n.trim == (0.0, 1.0) {
            ignore(ctx.begin_path() catch { _ => () })
            ignore(
              ctx.ellipse(cx, cy, rx, ry, 0.0, 0.0, @math.PI * 2.0) catch {
                _ => ()
              },
            )
            ignore(ctx.stroke() catch { _ => () })
          } else {
            let full = @math.PI * 2.0
            let a0 = -@math.PI * 0.5 + n.trim.0 * full
            let a1 = -@math.PI * 0.5 + n.trim.1 * full
            if (a1 - a0).abs() > 1.0e-6 {
              ignore(ctx.begin_path() catch { _ => () })
              ignore(
                ctx.ellipse(
                  cx,
                  cy,
                  rx,
                  ry,
                  0.0,
                  a0,
                  a1,
                  counterclockwise=a1 < a0,
                ) catch {
                  _ => ()
                },
              )
              ignore(ctx.stroke() catch { _ => () })
            }
          }
        }
      }
    }
    Path => {
      let (px, py, pw, ph) = dom_path_bbox(n.path)
      if dom_make_fill_style(ctx, n.fill, n.tint, px, py, pw, ph) is Some(fs) {
        dom_emit_full_path(ctx, n.path)
        ctx.set_fill_style(fs)
        ignore(ctx.fill() catch { _ => () })
      }
      if dom_apply_stroke_style(ctx, n) {
        if n.trim == (0.0, 1.0) {
          dom_emit_full_path(ctx, n.path)
          ignore(ctx.stroke() catch { _ => () })
        } else if dom_emit_trimmed_path(ctx, n.path, n.trim.0, n.trim.1) {
          ignore(ctx.stroke() catch { _ => () })
        }
      }
    }
    Text(style) =>
      if !n.content.is_empty() &&
        dom_make_fill_style(ctx, n.fill, n.tint, 0.0, 0.0, w, h) is Some(fs) {
        ctx.set_fill_style(fs)
        let wt = style.weight.round().to_int().clamp(min=100, max=900)
        ctx.set_font(
          "\{wt} \{style.size}px -apple-system, BlinkMacSystemFont, 'SF Pro Text', sans-serif",
        )
        let (align_enum, ax_ratio) : (@Canvas.CanvasTextAlign, Double) = match
          style.align {
          Left => (Left, 0.0)
          Center => (Center, 0.5)
          Right => (Right, 1.0)
        }
        ctx.set_text_align(align_enum)
        ctx.set_text_baseline(Middle)
        ignore(
          ctx.fill_text(n.content, ax_ratio * w, 0.5 * h) catch {
            _ => ()
          },
        )
      }
    Group | Replicator(_) | Image(_) | Shader(_) => ()
  }
  ignore(ctx.restore() catch { _ => () })
}

///|
fn MotionHost::ensure_mask_canvas(
  self : MotionHost,
  live : DomLive,
  pw : Int32,
  ph : Int32,
) -> (@Canvas.HTMLCanvasElement, @Canvas.CanvasRenderingContext2D)? {
  let mc = match live.mask_canvas {
    Some(existing) => existing
    None => {
      let el = self.surface.document().create_element("canvas") catch {
          _ => return None
        }
      guard @Canvas.HTMLCanvasElement::cast(el) is Some(c) else { return None }
      live.mask_canvas = Some(c)
      c
    }
  }
  if live.last_mask_pw != pw {
    mc.set_width(pw)
    live.last_mask_pw = pw
  }
  if live.last_mask_ph != ph {
    mc.set_height(ph)
    live.last_mask_ph = ph
  }
  guard (mc.get_context("2d") catch { _ => None }) is Some(ctx_any) else {
    return None
  }
  guard @Canvas.CanvasRenderingContext2D::cast(ctx_any) is Some(mctx) else {
    return None
  }
  Some((mc, mctx))
}

///|
fn MotionHost::render_live(
  self : MotionHost,
  live : DomLive,
  ctl : @MotionWidget.Controller,
) -> Unit {
  live.needs_draw = false
  guard live.canvas is Some(canvas) else { return }
  let rect = live.el.get_bounding_client_rect() catch { _ => return }
  let (sw, sh) = ctl.scene.size
  let lw = if rect.width() > 0.0 {
    rect.width()
  } else if live.prop_w > 0.0 {
    live.prop_w
  } else {
    sw
  }
  let lh = if rect.height() > 0.0 {
    rect.height()
  } else if live.prop_h > 0.0 {
    live.prop_h
  } else {
    sh
  }
  if lw <= 0.0 || lh <= 0.0 {
    return
  }
  let dpr = dom_read_dpr()
  let pw = (lw * dpr).round().to_int().max(1)
  let ph = (lh * dpr).round().to_int().max(1)
  if live.last_pw != pw {
    canvas.set_width(pw)
    live.last_pw = pw
  }
  if live.last_ph != ph {
    canvas.set_height(ph)
    live.last_ph = ph
  }
  guard (canvas.get_context("2d") catch { _ => None }) is Some(ctx_any) else {
    return
  }
  guard @Canvas.CanvasRenderingContext2D::cast(ctx_any) is Some(ctx) else {
    return
  }
  ignore(ctx.set_transform(dpr, 0.0, 0.0, dpr, 0.0, 0.0) catch { _ => () })
  ignore(ctx.clear_rect(0.0, 0.0, lw, lh) catch { _ => () })
  let bg = ctl.scene.background
  if bg.a > 0.0 {
    ctx.set_fill_style(@JsRuntime.any(dom_css_rgba(bg, @MotionCore.white)))
    ignore(ctx.fill_rect(0.0, 0.0, lw, lh) catch { _ => () })
  }
  let props = live.view_props()
  let place = @MotionWidget.placement(
    props.fit,
    props.alignment,
    content=ctl.scene.size,
    bounds=(lw, lh),
  )
  let base_a = dpr * place.scale_x
  let base_d = dpr * place.scale_y
  let base_e = dpr * place.x
  let base_f = dpr * place.y
  ignore(ctx.save() catch { _ => () })
  ignore(
    ctx.set_transform(base_a, 0.0, 0.0, base_d, base_e, base_f) catch {
      _ => ()
    },
  )
  let frame = ctl.frame()
  let mask_for : Map[Int32, Array[Int32]] = Map([])
  for i in 0..<frame.nodes.length() {
    if frame.nodes[i].mask_of is Some(target) {
      match mask_for.get(target) {
        Some(arr) => arr.push(i)
        None => mask_for[target] = [i]
      }
    }
  }
  let clip_stack : Array[Int32] = []
  for idx in 0..<frame.nodes.length() {
    while !clip_stack.is_empty() &&
          !dom_is_descendant(
            frame.nodes,
            clip_stack[clip_stack.length() - 1],
            idx,
          ) {
      ignore(clip_stack.pop())
      ignore(ctx.restore() catch { _ => () })
    }
    let n = frame.nodes[idx]
    if !n.shown || !n.visible || n.world_opacity <= 0.0 || n.mask_of is Some(_) {
      continue
    }
    let w = n.size.0
    let h = n.size.1
    let m = n.world
    if n.clip && (n.kind is Group || n.kind is Rect) {
      ignore(ctx.save() catch { _ => () })
      ignore(ctx.transform(m.a, m.b, m.c, m.d, m.e, m.f) catch { _ => () })
      ignore(ctx.begin_path() catch { _ => () })
      let r = @MotionCore.clamp_radius(w, h, n.radius)
      if r > 0.0 {
        ignore(
          ctx.round_rect(0.0, 0.0, w, h, radii=@JsRuntime.any(r)) catch {
            _ => ignore(ctx.rect(0.0, 0.0, w, h) catch { _ => () })
          },
        )
      } else {
        ignore(ctx.rect(0.0, 0.0, w, h) catch { _ => () })
      }
      ignore(ctx.clip() catch { _ => () })
      // Restore scene transform while preserving the clipped region in device space.
      ignore(
        ctx.set_transform(base_a, 0.0, 0.0, base_d, base_e, base_f) catch {
          _ => ()
        },
      )
      clip_stack.push(idx)
    }
    match mask_for.get(idx) {
      None => dom_draw_node(ctx, n)
      Some(mask_indices) =>
        if self.ensure_mask_canvas(live, pw, ph) is Some((mc, mctx)) {
          mctx.set_global_composite_operation("source-over")
          ignore(
            mctx.set_transform(1.0, 0.0, 0.0, 1.0, 0.0, 0.0) catch {
              _ => ()
            },
          )
          ignore(
            mctx.clear_rect(0.0, 0.0, pw.to_double(), ph.to_double()) catch {
              _ => ()
            },
          )
          ignore(
            mctx.set_transform(base_a, 0.0, 0.0, base_d, base_e, base_f) catch {
              _ => ()
            },
          )
          for mi in mask_indices {
            let mn = frame.nodes[mi]
            if mn.shown && mn.visible && mn.world_opacity > 0.0 {
              dom_draw_node(mctx, mn)
            }
          }
          mctx.set_global_composite_operation("source-in")
          dom_draw_node(mctx, n)
          mctx.set_global_composite_operation("source-over")
          ignore(ctx.save() catch { _ => () })
          ignore(
            ctx.set_transform(1.0, 0.0, 0.0, 1.0, 0.0, 0.0) catch {
              _ => ()
            },
          )
          ignore(ctx.draw_image(@JsRuntime.any(mc), 0.0, 0.0) catch { _ => () })
          ignore(ctx.restore() catch { _ => () })
        }
    }
  }
  while !clip_stack.is_empty() {
    ignore(clip_stack.pop())
    ignore(ctx.restore() catch { _ => () })
  }
  ignore(ctx.restore() catch { _ => () })
}

///|
/// Advances active vector scenes by `dt` seconds and redraws dirty or running canvases.
pub fn MotionHost::step(self : MotionHost, dt : Double) -> Unit {
  let reduce = self.reduce_motion()
  for _, live in self.views {
    if live.dirty {
      self.apply(live)
    }
    guard live.ctl is Some(ctl) else { continue }
    ctl.set_motion(if reduce { Reduced } else { Full })
    ctl.set_visible(self.is_motion_active(live))
    ctl.advance(dt * self.playback_rate)
    let ev_len = ctl.event_count()
    let moved = ev_len != live.last_events
    if moved {
      live.last_events = ev_len
    }
    if live.needs_draw || moved || ctl.needs_frame() {
      self.render_live(live, ctl)
      ctl.mark_drawn()
    }
  }
}

///|
fn MotionHost::ensure_link(self : MotionHost) -> Unit {
  if self.raf_active {
    return
  }
  self.raf_active = true
  fn schedule_next() -> Unit {
    if !self.raf_active {
      return
    }
    let handle = @JsRuntime.request_animation_frame(fn(ts_ms) {
      if !self.raf_active {
        return
      }
      let dt = if self.last_tick_ms < 0.0 {
        0.0
      } else {
        ((ts_ms - self.last_tick_ms) / 1000.0).max(0.0).min(dom_max_tick_dt)
      }
      self.last_tick_ms = ts_ms
      self.step(dt)
      if self.running && self.has_active_views() {
        schedule_next()
      } else {
        self.raf_active = false
        self.last_tick_ms = -1.0
      }
    }) catch {
      _ => {
        self.raf_active = false
        return
      }
    }
    self.raf_id = handle
  }
  schedule_next()
}

///|
fn MotionHost::suspend_link(self : MotionHost) -> Unit {
  if !self.raf_active {
    return
  }
  self.raf_active = false
  self.last_tick_ms = -1.0
  @JsRuntime.cancel_animation_frame(self.raf_id)
}

///|
fn MotionHost::wake_if_needed(self : MotionHost) -> Unit {
  if self.running && self.has_active_views() {
    self.ensure_link()
  }
}

///|
/// Starts event-driven `requestAnimationFrame` scheduling (automatically suspends when settled).
pub fn MotionHost::start(self : MotionHost) -> Unit {
  self.running = true
  if self.vis_sub is None {
    let doc = self.surface.document()
    self.vis_sub = Some(
      doc.on("visibilitychange", fn(_ev) { self.wake_if_needed() }),
    )
  }
  self.step(0.0)
  self.wake_if_needed()
}

///|
/// Wakes the rAF loop when controller state changes programmatically outside `set_prop` / pointer handlers.
pub fn MotionHost::wake(self : MotionHost) -> Unit {
  self.wake_if_needed()
}

///|
/// Stops the rAF loop on `self`.
pub fn MotionHost::stop(self : MotionHost) -> Unit {
  self.running = false
  self.suspend_link()
  match self.vis_sub {
    Some(sub) => {
      self.vis_sub = None
      sub.cancel()
    }
    None => ()
  }
}
