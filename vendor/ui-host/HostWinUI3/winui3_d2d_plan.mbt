///|
/// Pure translation of decoded `"HDB1"` commands into a flat Direct2D op
/// list (`winui3_d2d.cpp` replays it): Canvas 2D state (`Save` / `Restore`
/// of the transform, `SetAlpha` and clips) is folded here, so the native
/// side only sees absolute transforms, balanced clip layers and colours with
/// the global alpha already multiplied in. Mirrors the HostGtk Cairo replay
/// (`replay_hdb1_on_cairo`): round-rect radii are `min(rx, ry)` clamped to
/// half the box, arcs follow Cairo's angle normalisation, text `y` is the
/// alphabetic baseline and a 0 font size means 14.

///|
const D2D_PI : Double = 3.141592653589793

///|
/// 2D affine transform `x' = a x + c y + e`, `y' = b x + d y + f`
/// (`D2D1_MATRIX_3X2_F` member order).
#derive(Eq)
priv struct D2dAffine {
  a : Double
  b : Double
  c : Double
  d : Double
  e : Double
  f : Double
}

///|
fn D2dAffine::identity() -> D2dAffine {
  { a: 1.0, b: 0.0, c: 0.0, d: 1.0, e: 0.0, f: 0.0, }
}

///|
/// `self` after applying `local` first (Canvas 2D `translate` / `scale` /
/// `rotate` post-multiply the current transform).
fn D2dAffine::then_local(self : D2dAffine, l : D2dAffine) -> D2dAffine {
  {
    a: l.a * self.a + l.b * self.c,
    b: l.a * self.b + l.b * self.d,
    c: l.c * self.a + l.d * self.c,
    d: l.c * self.b + l.d * self.d,
    e: l.e * self.a + l.f * self.c + self.e,
    f: l.e * self.b + l.f * self.d + self.f,
  }
}

///|
/// One native Direct2D call (see `winui3_d2d.cpp`). Colours are straight
/// RGBA in `0..1` with the batch's global alpha already applied.
priv enum D2dOp {
  SetTransform(D2dAffine)
  PushClip(Double, Double, Double, Double, Double, Double) // x y w h rx ry
  PopClip
  ClearRect(Double, Double, Double, Double)
  FillRect(Double, Double, Double, Double, Double, Double, Double, Double)
  StrokeRect(
    Double,
    Double,
    Double,
    Double,
    Double,
    Double,
    Double,
    Double,
    Double,
  ) // x y w h lw r g b a
  RoundRect(
    Double,
    Double,
    Double,
    Double,
    Double,
    Double,
    Double,
    Double,
    Double,
    Double,
    Bool,
  ) // x y w h radius lw r g b a stroke
  Line(Double, Double, Double, Double, Double, Double, Double, Double, Double)
  Ellipse(Double, Double, Double, Double, Double, Double, Double, Double, Bool) // cx cy r lw r g b a stroke
  Arc(
    Double,
    Double,
    Double,
    Double,
    Double,
    Double,
    Double,
    Double,
    Double,
    Double,
    Bool,
  ) // cx cy r start sweep lw r g b a stroke
  Text(String, Double, Double, Double, Int32, Double, Double, Double, Double) // text x y size weight r g b a
  Bitmap(Double, Double, Double, Double, Int32, Int32, Bytes, Bool, Double) // dx dy dw dh iw ih pixels premultiplied opacity
}

///|
/// Rectangle with non-negative width / height (Canvas 2D accepts negative
/// sizes and draws the mirrored box).
fn d2d_norm_rect(
  x : Double,
  y : Double,
  w : Double,
  h : Double,
) -> (Double, Double, Double, Double) {
  let (x1, w1) = if w < 0.0 { (x + w, -w) } else { (x, w) }
  let (y1, h1) = if h < 0.0 { (y + h, -h) } else { (y, h) }
  (x1, y1, w1, h1)
}

///|
/// Round-rect corner radius: `min(rx, ry)` clamped to half the box (the
/// Cairo backend's rule).
fn d2d_round_radius(w : Double, h : Double, rx : Double, ry : Double) -> Double {
  rx.min(ry).max(0.0).min(w * 0.5).min(h * 0.5)
}

///|
/// Signed sweep (radians, positive = clockwise on screen) of an arc from
/// `a0` to `a1`: Cairo's `arc` adds 2π to `a1` until it is `>= a0`,
/// `arc_negative` subtracts 2π until it is `<= a0`; a full turn at most.
fn d2d_arc_sweep(a0 : Double, a1 : Double, ccw : Bool) -> Double {
  let two_pi = D2D_PI * 2.0
  if ccw {
    let mut end = a1
    while end > a0 {
      end = end - two_pi
    }
    (end - a0).max(-two_pi)
  } else {
    let mut end = a1
    while end < a0 {
      end = end + two_pi
    }
    (end - a0).min(two_pi)
  }
}

///|
/// DWrite font weight for an HDB1 `DrawText` weight (`0` = regular).
fn d2d_font_weight(weight : Int32) -> Int32 {
  if weight <= 0 {
    400
  } else if weight > 950 {
    950
  } else {
    weight
  }
}

///|
priv struct D2dSaved {
  ctm : D2dAffine
  alpha : Double
  clips : Int32
}

///|
/// Translate decoded commands into Direct2D ops. Every pushed clip is popped
/// by the matching `Restore` or at the end, so layers always balance.
fn plan_d2d_ops(cmds : Array[@UiCanvas.DrawBatchCmd]) -> Array[D2dOp] {
  let out : Array[D2dOp] = []
  let stack : Array[D2dSaved] = []
  let mut ctm = D2dAffine::identity()
  let mut emitted = D2dAffine::identity()
  let mut ga = 1.0
  let mut clips = 0
  fn sync_transform() {
    if ctm != emitted {
      emitted = ctm
      out.push(SetTransform(ctm))
    }
  }

  for cmd in @UiCanvas.lower_draw_batch(cmds) {
    match cmd {
      Save => stack.push({ ctm, alpha: ga, clips, })
      Restore =>
        match stack.pop() {
          Some(s) => {
            while clips > s.clips {
              out.push(PopClip)
              clips -= 1
            }
            ctm = s.ctm
            ga = s.alpha
          }
          None => ()
        }
      Translate(tx, ty) =>
        ctm = ctm.then_local({ a: 1.0, b: 0.0, c: 0.0, d: 1.0, e: tx, f: ty, })
      Scale(sx, sy) =>
        ctm = ctm.then_local({ a: sx, b: 0.0, c: 0.0, d: sy, e: 0.0, f: 0.0, })
      Rotate(ang) => {
        let cs = @math.cos(ang)
        let sn = @math.sin(ang)
        ctm = ctm.then_local({ a: cs, b: sn, c: -sn, d: cs, e: 0.0, f: 0.0, })
      }
      SetAlpha(a) => ga = a.max(0.0).min(1.0)
      ClipRect(x, y, w, h) => {
        sync_transform()
        let (x1, y1, w1, h1) = d2d_norm_rect(x, y, w, h)
        out.push(PushClip(x1, y1, w1, h1, 0.0, 0.0))
        clips += 1
      }
      ClipRoundRect(x, y, w, h, rx, ry) => {
        sync_transform()
        let (x1, y1, w1, h1) = d2d_norm_rect(x, y, w, h)
        let r = d2d_round_radius(w1, h1, rx, ry)
        out.push(PushClip(x1, y1, w1, h1, r, r))
        clips += 1
      }
      ClearRect(x, y, w, h) => {
        sync_transform()
        let (x1, y1, w1, h1) = d2d_norm_rect(x, y, w, h)
        out.push(ClearRect(x1, y1, w1, h1))
      }
      FillRect(x, y, w, h, r, g, b, a) => {
        sync_transform()
        let (x1, y1, w1, h1) = d2d_norm_rect(x, y, w, h)
        out.push(FillRect(x1, y1, w1, h1, r, g, b, a * ga))
      }
      StrokeRect(x, y, w, h, lw, r, g, b, a) => {
        sync_transform()
        let (x1, y1, w1, h1) = d2d_norm_rect(x, y, w, h)
        out.push(StrokeRect(x1, y1, w1, h1, lw, r, g, b, a * ga))
      }
      FillRoundRect(x, y, w, h, rx, ry, r, g, b, a) => {
        sync_transform()
        let (x1, y1, w1, h1) = d2d_norm_rect(x, y, w, h)
        let rad = d2d_round_radius(w1, h1, rx, ry)
        out.push(RoundRect(x1, y1, w1, h1, rad, 0.0, r, g, b, a * ga, false))
      }
      StrokeRoundRect(x, y, w, h, rx, ry, lw, r, g, b, a) => {
        sync_transform()
        let (x1, y1, w1, h1) = d2d_norm_rect(x, y, w, h)
        let rad = d2d_round_radius(w1, h1, rx, ry)
        out.push(RoundRect(x1, y1, w1, h1, rad, lw, r, g, b, a * ga, true))
      }
      DrawLine(x1, y1, x2, y2, lw, r, g, b, a) => {
        sync_transform()
        out.push(Line(x1, y1, x2, y2, lw, r, g, b, a * ga))
      }
      FillCircle(cx, cy, rad, r, g, b, a) => {
        sync_transform()
        out.push(Ellipse(cx, cy, rad.abs(), 0.0, r, g, b, a * ga, false))
      }
      StrokeCircle(cx, cy, rad, lw, r, g, b, a) => {
        sync_transform()
        out.push(Ellipse(cx, cy, rad.abs(), lw, r, g, b, a * ga, true))
      }
      DrawArc(cx, cy, rad, a0, a1, lw, r, g, b, a, stroke, ccw) => {
        let sweep = d2d_arc_sweep(a0, a1, ccw)
        if sweep != 0.0 && rad > 0.0 {
          sync_transform()
          out.push(Arc(cx, cy, rad, a0, sweep, lw, r, g, b, a * ga, stroke))
        }
      }
      DrawText(text, x, y, font_size, weight, align, r, g, b, a) =>
        if text != "" {
          sync_transform()
          let size = if font_size > 0.0 { font_size } else { 14.0 }
          // Anchored with the installed measurer (DirectWrite once the
          // canvas view is registered).
          let x = match align {
            Left => x
            _ =>
              @UiCanvas.text_align_left(
                align,
                x,
                @UiCanvas.measure_text_advance(text, size, weight~),
              )
          }
          out.push(
            Text(text, x, y, size, d2d_font_weight(weight), r, g, b, a * ga),
          )
        }
      // Lowered to primitives before planning.
      FillPath(_, _, _) | FillBand(_, _, _, _, _) | StrokePath(_, _, _) => ()
      DrawBitmapRgba(dx, dy, dw, dh, iw, ih, pix, alpha, premul) =>
        if iw > 0 && ih > 0 && dw > 0.0 && dh > 0.0 {
          sync_transform()
          out.push(Bitmap(dx, dy, dw, dh, iw, ih, pix, premul, alpha * ga))
        }
    }
  }
  while clips > 0 {
    out.push(PopClip)
    clips -= 1
  }
  out
}
