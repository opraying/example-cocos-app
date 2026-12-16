///|
/// A yes/no fact about one moment of a trace.
pub type Pred = (@MotionCore.Frame) -> Bool

///|
/// Whether the node named `key` is shown: it and all its ancestors are
/// visible. Opacity is not considered, so a node fading out is still shown.
pub fn shown(key : String) -> Pred {
  frame => frame.nodes.iter().any(n => n.key == key && n.visible)
}

///|
/// Whether the node named `key` draws something (see `bounds`).
pub fn drawn(key : String) -> Pred {
  frame => bounds(frame, key) is Some(_)
}

///|
/// Whether everything `key` draws lies inside `area`. False when it draws
/// nothing.
pub fn on_stage(key : String, area : Box) -> Pred {
  frame => {
    match bounds(frame, key) {
      Some(b) => area.contains(b)
      None => false
    }
  }
}

///|
/// Whether the bounds of `a` and `b` share area. Bounds are boxes, so two
/// shapes can pass this while their outlines do not touch.
pub fn overlaps(a : String, b : String) -> Pred {
  frame => {
    match (bounds(frame, a), bounds(frame, b)) {
      (Some(x), Some(y)) => x.overlaps(y)
      _ => false
    }
  }
}

///|
/// Whether `a` and `b` both draw and their bounds do not share area.
pub fn apart(a : String, b : String) -> Pred {
  frame => {
    match (bounds(frame, a), bounds(frame, b)) {
      (Some(x), Some(y)) => !x.overlaps(y)
      _ => false
    }
  }
}

///|
/// Distance between the bounds of `a` and `b` at this moment; `None` when
/// either draws nothing. 0 when they touch or overlap.
pub fn gap(frame : @MotionCore.Frame, a : String, b : String) -> Double? {
  match (bounds(frame, a), bounds(frame, b)) {
    (Some(x), Some(y)) => Some(x.gap(y))
    _ => None
  }
}

///|
/// Whether `a` and `b` both draw and their bounds are at least `min` apart.
pub fn gap_at_least(a : String, b : String, min : Double) -> Pred {
  frame => {
    match gap(frame, a, b) {
      Some(g) => g >= min
      None => false
    }
  }
}

///|
fn node_named(
  frame : @MotionCore.Frame,
  key : String,
) -> @MotionCore.NodeFrame? {
  for n in frame.nodes {
    if n.key == key {
      return Some(n)
    }
  }
  None
}

///|
/// Whether `layer` is drawn inside `container`. Vacuously true when the
/// layer is not shown or either node draws nothing, matching motionir's
/// `inside` (it only obliges a shown layer that has bounds).
pub fn inside(layer : String, container : String) -> Pred {
  frame => {
    match node_named(frame, layer) {
      Some(n) if n.visible =>
        match (bounds(frame, layer), bounds(frame, container)) {
          (Some(inner), Some(outer)) => outer.contains(inner)
          _ => true
        }
      _ => true
    }
  }
}

///|
fn world_scales(n : @MotionCore.NodeFrame) -> (Double, Double) {
  let m = n.world
  ((m.a * m.a + m.b * m.b).sqrt(), (m.c * m.c + m.d * m.d).sqrt())
}

///|
/// Whether `layer` is small enough to fit in `box`, comparing scaled sizes
/// rather than positions. `padding` is added on both sides of each axis, in
/// the box's scale. Vacuously true when the layer is not shown.
pub fn fits(
  layer : String,
  box : String,
  padding_x~ : Double = 0.0,
  padding_y~ : Double = 0.0,
) -> Pred {
  frame => {
    match (node_named(frame, layer), node_named(frame, box)) {
      (Some(a), Some(b)) if a.visible => {
        let (asx, asy) = world_scales(a)
        let (bsx, bsy) = world_scales(b)
        let need_w = a.size.0 * asx + 2.0 * padding_x * bsx
        let need_h = a.size.1 * asy + 2.0 * padding_y * bsy
        let room_w = b.size.0 * bsx
        let room_h = b.size.1 * bsy
        need_w <= room_w + 1.0e-9 && need_h <= room_h + 1.0e-9
      }
      _ => true
    }
  }
}

///|
fn scalar_prop(n : @MotionCore.NodeFrame, prop : @MotionCore.Prop) -> Double? {
  match prop {
    Opacity => Some(n.opacity)
    Rotation => Some(n.rotation)
    ScaleX => Some(n.scale.0)
    ScaleY => Some(n.scale.1)
    StrokeWidth => Some(n.stroke_width)
    CornerRadius => Some(n.radius)
    _ => None
  }
}

///|
/// Whether a scalar property of `key` stays in `[low, high]` while the node
/// is shown. Unknown properties pass. Hidden nodes pass.
pub fn within(
  key : String,
  prop : @MotionCore.Prop,
  low : Double,
  high : Double,
) -> Pred {
  frame => {
    match node_named(frame, key) {
      Some(n) if n.visible =>
        match scalar_prop(n, prop) {
          Some(v) => v + 1.0e-9 >= low && v - 1.0e-9 <= high
          None => true
        }
      _ => true
    }
  }
}

///|
fn srgb_lin(c : Double) -> Double {
  if c <= 0.04045 {
    c / 12.92
  } else {
    @math.pow((c + 0.055) / 1.055, 2.4)
  }
}

///|
fn luminance(c : @MotionCore.Color) -> Double {
  0.2126 * srgb_lin(c.r) + 0.7152 * srgb_lin(c.g) + 0.0722 * srgb_lin(c.b)
}

///|
fn contrast_ratio(a : @MotionCore.Color, b : @MotionCore.Color) -> Double {
  let la = luminance(a)
  let lb = luminance(b)
  let hi = if la > lb { la } else { lb }
  let lo = if la > lb { lb } else { la }
  (hi + 0.05) / (lo + 0.05)
}

///|
fn solid_fill(n : @MotionCore.NodeFrame) -> @MotionCore.Color? {
  match n.fill {
    Solid(c) => Some(c)
    Linear(stops~, ..) | Radial(stops~, ..) =>
      if stops.is_empty() {
        None
      } else {
        Some(stops[0].color)
      }
  }
}

///|
fn over(
  fg : @MotionCore.Color,
  bg : @MotionCore.Color,
  opacity : Double,
) -> @MotionCore.Color {
  let a = fg.a * opacity
  {
    r: fg.r * a + bg.r * (1.0 - a),
    g: fg.g * a + bg.g * (1.0 - a),
    b: fg.b * a + bg.b * (1.0 - a),
    a: 1.0,
  }
}

///|
/// WCAG contrast of `key`'s fill against `background`, composited with the
/// node's world opacity. Vacuously true when the node is not shown.
pub fn legible(
  key : String,
  background : @MotionCore.Color,
  min_contrast~ : Double = 4.5,
) -> Pred {
  frame => {
    match node_named(frame, key) {
      Some(n) if n.visible =>
        match solid_fill(n) {
          Some(fg) =>
            contrast_ratio(over(fg, background, n.world_opacity), background) +
            1.0e-9 >=
            min_contrast
          None => true
        }
      _ => true
    }
  }
}

///|
/// Whether a text node renders at least `min` pixels tall, font size times
/// the world y-scale. A shown non-text node has font size 0, so it fails
/// when `min` is positive. Hidden nodes pass.
pub fn readable_size(key : String, min~ : Double = 12.0) -> Pred {
  frame => {
    match node_named(frame, key) {
      Some(n) if n.visible => {
        let font = match n.kind {
          Text(style) => style.size
          _ => 0.0
        }
        let (_, sy) = world_scales(n)
        font * sy + 1.0e-9 >= min
      }
      _ => true
    }
  }
}

///|
/// A predicate that can look at another time of the same trace, used by
/// `speed_limit`.
pub type TimePred = (Trace, Double) -> Bool

///|
/// Whether the centre of `key` moves no faster than `max` pixels per second,
/// measured over the previous `over` seconds. Before `over`, or when the
/// node is missing, the check passes.
pub fn speed_limit(
  key : String,
  max~ : Double,
  over~ : Double = 1.0 / 60.0,
) -> TimePred {
  (trace, t) => {
    if t + 1.0e-12 < over {
      true
    } else {
      let now = trace.frame(t)
      let prev = trace.frame(t - over)
      match (node_named(now, key), bounds(now, key), bounds(prev, key)) {
        (Some(n), Some(b), Some(a)) if n.visible => {
          let (x0, y0) = a.center()
          let (x1, y1) = b.center()
          let speed = ((x1 - x0) * (x1 - x0) + (y1 - y0) * (y1 - y0)).sqrt() /
            over
          speed <= max + 1.0e-6
        }
        _ => true
      }
    }
  }
}
