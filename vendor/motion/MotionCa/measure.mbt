///|
/// Largest absolute difference between presentation-layer values and the
/// core evaluator, per kind of value.
pub struct Errors {
  worst : Map[String, Double]
  where_ : Map[String, String]
  mut flags : Int32
  details : Array[String]
}

///|
pub fn Errors::new() -> Errors {
  { worst: Map([]), where_: Map([]), flags: 0, details: [], }
}

///|
fn Errors::note(
  self : Errors,
  kind : String,
  at : String,
  got : Array[Double],
  want : Array[Double],
) -> Unit {
  let mut err = if got.length() == want.length() { 0.0 } else { 1.0 / 0.0 }
  if got.length() != want.length() && self.details.length() < 10 {
    self.details.push(
      "\{kind} \{at}: \{got.length()} values, want \{want.length()}",
    )
  }
  for
    i in 0..<(if got.length() < want.length() {
      got.length()
    } else {
      want.length()
    }) {
    let d = (got[i] - want[i]).abs()
    if d > err || d.is_nan() {
      err = d
    }
  }
  if err > self.worst.get(kind).unwrap_or(-1.0) {
    self.worst[kind] = err
    self.where_[kind] = at
  }
}

///|
fn Errors::flag(self : Errors, at : String, ok : Bool) -> Unit {
  if !ok {
    self.flags += 1
    if self.details.length() < 10 {
      self.details.push(at)
    }
  }
}

///|
fn rgba(c : (Double, Double, Double, Double)) -> Array[Double] {
  [c.0, c.1, c.2, c.3]
}

///|
/// Compares the presentation layers (what Core Animation renders now) with
/// `frame`, which must be the core frame at the stage's current time.
/// With `native_only`, only natively animated channels are compared.
pub fn Stage::measure(
  self : Stage,
  frame : @MotionCore.Frame,
  errors : Errors,
  native_only~ : Bool = false,
) -> Unit {
  for raw in frame.nodes {
    guard self.handles.get(raw.key) is Some(handle) else { continue }
    let n = self.layer_frame(raw)
    let at = "\{n.key} @ \{frame.time}"
    guard handle.layer().presentation_layer() is Some(p) else {
      errors.flag("\{at}: no presentation layer", false)
      continue
    }
    let presented = (l : @QuartzCore.CALayer) => {
      match l.presentation_layer() {
        Some(q) => q
        None => l
      }
    }
    // Stroke and outline live on the fillet's stroke layer when the fill
    // is a gradient.
    let stroke_layer = match handle {
      Shape(_, Some(f)) => presented(f.stroke.as_calayer())
      _ => p
    }
    let shape = () => {
      @QuartzCore.CAShapeLayer::from_object(stroke_layer.as_object())
    }
    let wanted = (c : @MotionLower.Channel) => {
      (!native_only || self.is_animated(n.key, c)) &&
      !(n.replicated && c is (Position | Anchor | Rotation | ScaleX | ScaleY))
    }
    if n.replicated && !native_only {
      let got = p.transform()
      let m = n.matrix
      errors.note("transform", at, [got.m11, got.m12, got.m21, got.m22], [
        m.a,
        m.b,
        m.c,
        m.d,
      ])
      errors.note("position", at, [got.m41, got.m42], [m.e, m.f])
    }
    let mut width = 0.0
    for entry in @MotionLower.expected(n) {
      let (channel, sample) = entry
      if channel is LineWidth && sample is Scalar(w) {
        width = w
      }
      if !wanted(channel) {
        continue
      }
      let is_shape = handle is Shape(_, _)
      match (channel, sample) {
        (Position, Point(x, y)) => {
          let got = p.position()
          errors.note("position", at, [got.x, got.y], [x, y])
        }
        (Anchor, Point(x, y)) => {
          let got = p.anchor_point()
          errors.note("transform", at, [got.x, got.y], [x, y])
        }
        (Opacity, Scalar(o)) => errors.note("opacity", at, [p.opacity()], [o])
        (Hidden, Flag(h)) => errors.flag("\{at}: hidden", p.is_hidden() == h)
        (Bounds, Point(w, h)) => {
          let size = p.bounds().size
          errors.note("size", at, [size.width, size.height], [w, h])
        }
        (ShadowOpacity, Scalar(x)) =>
          errors.note("opacity", at, [p.shadow_opacity()], [x])
        (ShadowRadius, Scalar(x)) =>
          errors.note("shadow", at, [p.shadow_radius()], [x])
        (ShadowOffset, Point(x, y)) => {
          let got = p.shadow_offset()
          errors.note("shadow", at, [got.width, got.height], [x, y])
        }
        (ShadowColor, Rgba(r, g, b, a)) =>
          errors.note("color", at, rgba(color_components(p.shadow_color())), [
            r, g, b, a,
          ])
        (Outline, Shape(g)) if is_shape => {
          let got = path_polyline(shape().path(), steps=96)
          let want = outline_path(g).with_raw(q => {
            path_polyline(q.as_cgpath(), steps=96)
          })
          let dist = shape_distance(got, want)
          errors.note("outline", at, [dist], [0.0])
        }
        (Fill, Rgba(r, g, b, a)) if n.fill is Solid(_) =>
          match handle {
            Shape(_, None) =>
              errors.note(
                "color",
                at,
                rgba(
                  color_components(
                    @QuartzCore.CAShapeLayer::from_object(p.as_object()).fill_color(),
                  ),
                ),
                [r, g, b, a],
              )
            Shape(_, Some(_)) => ()
            Glyph(_, _) =>
              errors.note(
                "color",
                at,
                rgba(color_components(p.background_color())),
                [r, g, b, a],
              )
            Words(_) => {
              let got = color_components(
                @QuartzCore.CATextLayer::from_object(p.as_object()).foreground_color(),
              )
              errors.note("color", at, rgba(got), [r, g, b, a])
            }
            _ => ()
          }
        (LineWidth, Scalar(w)) if is_shape =>
          errors.note("lineWidth", at, [shape().line_width()], [w])
        (Stroke, Rgba(r, g, b, a)) if is_shape => {
          let color = shape().stroke_color()
          if @Objc2Runtime.ptr_is_null(color.as_ptr()) {
            errors.flag("\{at}: stroke dropped", width <= 0.0 || a == 0.0)
          } else {
            errors.note("color", at, rgba(color_components(color)), [r, g, b, a])
          }
        }
        (StrokeStart, Scalar(x)) if is_shape =>
          errors.note("trim", at, [shape().stroke_start()], [x])
        (StrokeEnd, Scalar(x)) if is_shape =>
          errors.note("trim", at, [shape().stroke_end()], [x])
        (DashPhase, Scalar(x)) if is_shape =>
          errors.note("lineWidth", at, [shape().line_dash_phase()], [x])
        (Dashes, List(xs)) if is_shape => {
          let got = match shape().line_dash_pattern() {
            Some(list) =>
              Array::makei(list.count().to_int(), i => {
                match list.object_at_index(i.to_uint64()) {
                  Some(x) => x.double_value()
                  None => 0.0
                }
              })
            None => []
          }
          errors.note("lineWidth", at, got, xs)
        }
        (Gradient, Paint(paint)) =>
          if handle is Shape(_, Some(f)) {
            let g = @QuartzCore.CAGradientLayer::from_object(
              presented(f.gradient.as_calayer()).as_object(),
            )
            errors.note(
              "color",
              at,
              gradient_numbers(g),
              want_gradient(paint, g),
            )
          }
        (Words, Text(s)) => {
          let got = match handle {
            Glyph(_, mask) =>
              // The image shown maps back to the string it was rendered
              // from.
              match self.glyph_string(presented(mask).contents()) {
                Some(content) => content
                None => "<unknown image>"
              }
            _ =>
              match
                @QuartzCore.CATextLayer::from_object(p.as_object()).string() {
                Some(obj) =>
                  @Foundation.NSString::from_object(obj.as_object()).to_string()
                None => ""
              }
          }
          errors.flag("\{at}: string \{got} != \{s}", got == s)
        }
        _ => ()
      }
    }
    if handle is Gpu(_, view) && !native_only {
      // Pixels cannot be checked; the uniform block the GPU got can.
      errors.flag("\{at}: shader not drawn", view.sent.length() > 0)
      if view.error is Some(e) {
        errors.flag("\{at}: shader \{e}", false)
      }
      let want = n.uniform_block()
      let unit = (x : Double) => if x.abs() > 1.0 { x.abs() } else { 1.0 }
      errors.note(
        "uniform",
        at,
        view.sent.mapi((i, x) => x / unit(want.get(i).unwrap_or(1.0))),
        want.map(x => x / unit(x)),
      )
      if view.metal is Some(m) {
        match m.as_calayer().presentation_layer() {
          Some(ml) => {
            let size = ml.bounds().size
            errors.note("size", at, [size.width, size.height], [
              n.size.0,
              n.size.1,
            ])
          }
          None => errors.flag("\{at}: no metal presentation layer", false)
        }
      }
    }
    if wanted(Rotation) || wanted(ScaleX) || wanted(ScaleY) {
      let m = p.transform()
      let r = n.rotation * @math.PI / 180.0
      let (cos, sin) = (@math.cos(r), @math.sin(r))
      let (sx, sy) = n.scale
      errors.note("transform", at, [m.m11, m.m12, m.m21, m.m22], [
        cos * sx,
        sin * sx,
        -sin * sy,
        cos * sy,
      ])
    }
  }
}

///|
/// Kinds of value `measure` reports, in report order.
pub let kinds : Array[String] = [
  "position", "transform", "opacity", "size", "outline", "color", "lineWidth", "trim",
  "shadow", "uniform",
]

///|
pub fn Errors::worst_of(self : Errors, kind : String) -> Double {
  self.worst.get(kind).unwrap_or(0.0)
}

///|
pub fn Errors::where_of(self : Errors, kind : String) -> String {
  self.where_.get(kind).unwrap_or("")
}

///|
/// Stops (location and colour each), start and end of a presented
/// gradient layer.
fn gradient_numbers(g : @QuartzCore.CAGradientLayer) -> Array[Double] {
  let out = []
  let colors = g.colors()
  let stops = g.locations()
  let count = match colors {
    Some(c) => c.count().to_int()
    None => 0
  }
  for i in 0..<count {
    let at = match stops {
      Some(s) =>
        match s.object_at_index(i.to_uint64()) {
          Some(x) => x.double_value()
          None => 0.0
        }
      None => 0.0
    }
    out.push(at)
    let obj = colors.unwrap().object_at_index(i.to_uint64())
    let ptr = @Objc2Runtime.msg_send_ptr(
      obj.as_object(),
      @Objc2Runtime.sel_register(b"self"),
    )
    let (r, gr, b, a) = color_components(@CoreGraphics.CGColor::from_ptr(ptr))
    out.append([r, gr, b, a])
  }
  let (s, e) = (g.start_point(), g.end_point())
  out.append([s.x, s.y, e.x, e.y])
  out
}

///|
/// The same numbers for a core paint, padded to the layer's stop count.
fn want_gradient(
  paint : @MotionCore.Paint,
  g : @QuartzCore.CAGradientLayer,
) -> Array[Double] {
  let paint = match @MotionLower.sample_of(Gradient, Paint(paint)) {
    Paint(p) => p
    _ => paint
  }
  let (stops, start, end) = match paint {
    Linear(start~, end~, stops~) => (stops, start, end)
    Radial(center~, radius~, stops~) =>
      (stops, center, (center.0 + radius.0, center.1 + radius.1))
    Solid(c) =>
      ([{ at: 0.0, color: c, }, { at: 1.0, color: c, }], (0.5, 0.0), (0.5, 1.0))
  }
  let count = match g.colors() {
    Some(c) => c.count().to_int()
    None => 0
  }
  let out = []
  for i in 0..<count {
    let s = stops[if i < stops.length() { i } else { stops.length() - 1 }]
    out.append([s.at, s.color.r, s.color.g, s.color.b, s.color.a])
  }
  out.append([start.0, start.1, end.0, end.1])
  out
}

///|
/// Checks native replicator layers against their scene replicators (their
/// copies are not layers: copy 0 is measured, the rest follow from these).
pub fn Stage::measure_replicators(self : Stage, errors : Errors) -> Unit {
  for _, handle in self.handles {
    guard handle is Copies(rep) else { continue }
    for node in self.scene.nodes {
      guard node.kind is Replicator(r) &&
        self.handles.get(node.name) is Some(Copies(other)) &&
        other.as_calayer().as_object() == rep.as_calayer().as_object() else {
        continue
      }
      let at = "\{node.name} replicator"
      errors.flag("\{at}: count", rep.instance_count() == r.count.to_int64())
      let m = rep.instance_transform()
      let step = replicator_step(r)
      errors.note("transform", at, [m.m11, m.m12, m.m21, m.m22], [
        step.a,
        step.b,
        step.c,
        step.d,
      ])
      errors.note("position", at, [m.m41, m.m42], [step.e, step.f])
      errors.note("opacity", at, [rep.instance_delay()], [r.delay])
      let c = r.color
      errors.note("color", at, rgba(color_components(rep.instance_color())), [
        c.r,
        c.g,
        c.b,
        c.a,
      ])
      let (dr, dg, db, da) = r.color_step
      errors.note(
        "color",
        at,
        [
          rep.instance_red_offset(),
          rep.instance_green_offset(),
          rep.instance_blue_offset(),
          rep.instance_alpha_offset(),
        ],
        [dr, dg, db, da],
      )
    }
  }
}

///|
/// Measures the delayed copies of native replicators: copy i at time t is
/// copy 0 at `t - i * delay` (the replicator's `instanceDelay`), so the
/// clock is moved back to each copy's time and copy 0's natively animated
/// channels are compared with the core's copy i. `frame` is the core frame
/// at the stage's current time; the clock is restored. With `player`
/// (the core at that time), a copy whose time sits on a jump of the core's
/// value (a repeat wrapping, a discrete key) is skipped: there the value
/// depends on rounding, as at an exact key time of copy 0. Returns the
/// number of copies measured.
pub fn Stage::measure_copies(
  self : Stage,
  frame : @MotionCore.Frame,
  errors : Errors,
  player? : @MotionCore.Player,
) -> Int32 {
  let lags : Map[String, (Double, Array[@MotionCore.NodeFrame])] = Map([])
  for n in frame.nodes {
    guard self.inside.contains(n.node) &&
      n.instance > 0 &&
      self.delays.get(n.node) is Some((delay, _)) &&
      delay > 0.0 else {
      continue
    }
    let lag = n.instance.to_double() * delay
    let copy = { ..n, key: self.scene.nodes[n.node].name + "#0", }
    match lags.get(lag.to_string()) {
      Some(entry) => entry.1.push(copy)
      None => lags[lag.to_string()] = (lag, [copy])
    }
  }
  let mut count = 0
  for _, entry in lags {
    let (lag, all) = entry
    let nodes = match player {
      None => all
      Some(p) => {
        let eps = 2.0e-5
        let index = (f : @MotionCore.Frame) => {
          let m : Map[String, @MotionCore.NodeFrame] = Map([])
          for n in f.nodes {
            m[n.key] = n
          }
          m
        }
        let before = index(p.frame(frame.time - lag - eps))
        let after = index(p.frame(frame.time - lag + eps))
        all.filter(n => {
          match (before.get(n.key), after.get(n.key)) {
            (Some(a), Some(b)) => {
              let xs = @MotionLower.expected(a)
              let ys = @MotionLower.expected(b)
              xs
              .iter()
              .zip(ys.iter())
              .all(pair => {
                let (x, y) = pair
                let (cx, cy) = (x.1.components(), y.1.components())
                if cx.is_empty() || cx.length() != cy.length() {
                  x.1 == y.1
                } else {
                  cx.iter().zip(cy.iter()).all(c => (c.0 - c.1).abs() < 0.05)
                }
              })
            }
            _ => true
          }
        })
      }
    }
    self.seek(frame.time - lag)
    @QuartzCore.CATransaction::flush()
    self.measure({ ..frame, nodes, }, errors, native_only=true)
    count += nodes.length()
  }
  self.seek(frame.time)
  @QuartzCore.CATransaction::flush()
  count
}
