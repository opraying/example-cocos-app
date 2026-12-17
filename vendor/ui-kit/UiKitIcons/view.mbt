///|
/// Cached canonical HDB1 renderer for `opraying/ui-kit/UiKitIcons`.
#derive(Eq, Hash, Debug)
pub(all) struct IconCacheKey {
  id : IconId
  size_q : Int32
  rgba : UInt32
  stroke_width_q : Int32
}

///|
/// Cache storing pre-compiled canonical `"HDB1"` `Bytes` icon draw batches.
pub(all) struct IconDrawingCache {
  entries : Map[IconCacheKey, Bytes]
}

///|
pub fn IconDrawingCache::new() -> IconDrawingCache {
  { entries: Map([]), }
}

///|
pub fn IconDrawingCache::len(self : IconDrawingCache) -> Int32 {
  self.entries.length()
}

///|
pub fn IconDrawingCache::clear(self : IconDrawingCache) -> Unit {
  self.entries.clear()
}

///|
/// Render `id` to HDB1 `Bytes`, returning a cached instance when present.
pub fn IconDrawingCache::get_or_render(
  self : IconDrawingCache,
  id : IconId,
  size~ : Double = 24.0,
  color~ : @color.Color = @color.Color::black(),
  stroke_width~ : Double = 2.0,
) -> Bytes {
  let key : IconCacheKey = {
    id,
    size_q: (size * 100.0).round().to_int(),
    rgba: color.packed,
    stroke_width_q: (stroke_width * 100.0).round().to_int(),
  }
  match self.entries.get(key) {
    Some(cached) => cached
    None => {
      let batch = render_icon_batch(id, size~, color~, stroke_width~)
      self.entries.set(key, batch)
      batch
    }
  }
}

///|
/// Unified icon view description pairing HDB1 vector batch with optional SF Symbol.
pub(all) struct IconViewSpec {
  id : IconId
  size : Double
  color : @color.Color
  sf_symbol : String?
  prefer_native_symbol : Bool
  batch : Bytes
}

///|
pub fn icon_view_spec(
  id : IconId,
  size~ : Double = 24.0,
  color~ : @color.Color = @color.Color::black(),
  stroke_width~ : Double = 2.0,
  prefer_native_symbol~ : Bool = true,
  cache? : IconDrawingCache,
) -> IconViewSpec {
  let batch = match cache {
    Some(c) => c.get_or_render(id, size~, color~, stroke_width~)
    None => render_icon_batch(id, size~, color~, stroke_width~)
  }
  { id, size, color, sf_symbol: id.sf_symbol(), prefer_native_symbol, batch, }
}

///|
fn icon_line(
  out : @UiCanvas.DrawBatchBuilder,
  x1 : Double,
  y1 : Double,
  x2 : Double,
  y2 : Double,
  sw : Double,
  r : Double,
  g : Double,
  b : Double,
  a : Double,
) -> Unit {
  out.draw_line(x1, y1, x2, y2, sw, r, g, b, a~)
}

///|
fn stroke_cubic_lines(
  out : @UiCanvas.DrawBatchBuilder,
  sx : Double,
  sy : Double,
  c1x : Double,
  c1y : Double,
  c2x : Double,
  c2y : Double,
  ex : Double,
  ey : Double,
  sw : Double,
  r : Double,
  g : Double,
  b : Double,
  a : Double,
) -> Unit {
  let steps = 10
  let mut px0 = sx
  let mut py0 = sy
  let mut i = 1
  while i <= steps {
    let t = i.to_double() / steps.to_double()
    let u = 1.0 - t
    let px = u * u * u * sx +
      3.0 * u * u * t * c1x +
      3.0 * u * t * t * c2x +
      t * t * t * ex
    let py = u * u * u * sy +
      3.0 * u * u * t * c1y +
      3.0 * u * t * t * c2y +
      t * t * t * ey
    icon_line(out, px0, py0, px, py, sw, r, g, b, a)
    px0 = px
    py0 = py
    i = i + 1
  }
}

///|
fn stroke_quad_lines(
  out : @UiCanvas.DrawBatchBuilder,
  sx : Double,
  sy : Double,
  qx : Double,
  qy : Double,
  ex : Double,
  ey : Double,
  sw : Double,
  r : Double,
  g : Double,
  b : Double,
  a : Double,
) -> Unit {
  let steps = 8
  let mut px0 = sx
  let mut py0 = sy
  let mut i = 1
  while i <= steps {
    let t = i.to_double() / steps.to_double()
    let u = 1.0 - t
    let px = u * u * sx + 2.0 * u * t * qx + t * t * ex
    let py = u * u * sy + 2.0 * u * t * qy + t * t * ey
    icon_line(out, px0, py0, px, py, sw, r, g, b, a)
    px0 = px
    py0 = py
    i = i + 1
  }
}

///|
fn vector_angle(ux : Double, uy : Double, vx : Double, vy : Double) -> Double {
  let dot = ux * vx + uy * vy
  let len = (ux * ux + uy * uy).sqrt() * (vx * vx + vy * vy).sqrt()
  let ratio = if len == 0.0 { 1.0 } else { dot / len }
  let clamped = if ratio < -1.0 {
    -1.0
  } else if ratio > 1.0 {
    1.0
  } else {
    ratio
  }
  let mut a = @math.acos(clamped)
  if ux * vy - uy * vx < 0.0 {
    a = -a
  }
  a
}

///|
fn stroke_arc_lines(
  out : @UiCanvas.DrawBatchBuilder,
  x1 : Double,
  y1 : Double,
  rx0 : Double,
  ry0 : Double,
  phi_deg : Double,
  large : Bool,
  sweep : Bool,
  x2 : Double,
  y2 : Double,
  sw : Double,
  r : Double,
  g : Double,
  b : Double,
  a : Double,
) -> Unit {
  if rx0 == 0.0 || ry0 == 0.0 {
    icon_line(out, x1, y1, x2, y2, sw, r, g, b, a)
    return
  }
  let phi = phi_deg * @math.PI / 180.0
  let cos_p = @math.cos(phi)
  let sin_p = @math.sin(phi)
  let dx = (x1 - x2) / 2.0
  let dy = (y1 - y2) / 2.0
  let x1p = cos_p * dx + sin_p * dy
  let y1p = -sin_p * dx + cos_p * dy
  let mut rx = if rx0 < 0.0 { -rx0 } else { rx0 }
  let mut ry = if ry0 < 0.0 { -ry0 } else { ry0 }
  let lam = x1p * x1p / (rx * rx) + y1p * y1p / (ry * ry)
  if lam > 1.0 {
    let s = lam.sqrt()
    rx = rx * s
    ry = ry * s
  }
  let rx2 = rx * rx
  let ry2 = ry * ry
  let sign = if large == sweep { -1.0 } else { 1.0 }
  let num = (rx2 * ry2 - rx2 * y1p * y1p - ry2 * x1p * x1p).max(0.0)
  let den = rx2 * y1p * y1p + ry2 * x1p * x1p
  let coef = if den == 0.0 { 0.0 } else { sign * (num / den).sqrt() }
  let cxp = coef * (rx * y1p / ry)
  let cyp = coef * (-(ry * x1p) / rx)
  let cx = cos_p * cxp - sin_p * cyp + (x1 + x2) / 2.0
  let cy = sin_p * cxp + cos_p * cyp + (y1 + y2) / 2.0
  let theta1 = vector_angle(1.0, 0.0, (x1p - cxp) / rx, (y1p - cyp) / ry)
  let mut d_theta = vector_angle(
    (x1p - cxp) / rx,
    (y1p - cyp) / ry,
    (-x1p - cxp) / rx,
    (-y1p - cyp) / ry,
  )
  if !sweep && d_theta > 0.0 {
    d_theta = d_theta - @math.PI * 2.0
  }
  if sweep && d_theta < 0.0 {
    d_theta = d_theta + @math.PI * 2.0
  }
  let abs_dt = if d_theta < 0.0 { -d_theta } else { d_theta }
  let steps = (abs_dt / (@math.PI / 12.0)).ceil().to_int().max(4)
  let mut px0 = x1
  let mut py0 = y1
  let mut i = 1
  while i < steps {
    let t = theta1 + d_theta * (i.to_double() / steps.to_double())
    let ct = @math.cos(t)
    let st = @math.sin(t)
    let px = cos_p * rx * ct - sin_p * ry * st + cx
    let py = sin_p * rx * ct + cos_p * ry * st + cy
    icon_line(out, px0, py0, px, py, sw, r, g, b, a)
    px0 = px
    py0 = py
    i = i + 1
  }
  icon_line(out, px0, py0, x2, y2, sw, r, g, b, a)
}

///|
/// Emit an `IconId` directly into an HDB1 `@UiCanvas.DrawBatchBuilder`.
pub fn emit_icon_ops(
  out : @UiCanvas.DrawBatchBuilder,
  id : IconId,
  size~ : Double = 24.0,
  color~ : @color.Color = @color.Color::black(),
  stroke_width~ : Double = 2.0,
) -> Unit {
  let spec = lucide_spec(id)
  let scale = if spec.view_box > 0.0 { size / spec.view_box } else { 1.0 }
  let r = color.r().to_double() / 255.0
  let g = color.g().to_double() / 255.0
  let b = color.b().to_double() / 255.0
  let a = color.a().to_double() / 255.0
  let sw = stroke_width
  out.save()
  out.scale(scale, scale)
  let mut cx = 0.0
  let mut cy = 0.0
  let mut sx = 0.0
  let mut sy = 0.0
  for cmd in spec.cmds {
    match cmd {
      MoveTo(x, y) => {
        cx = x
        cy = y
        sx = x
        sy = y
      }
      LineTo(x, y) => {
        icon_line(out, cx, cy, x, y, sw, r, g, b, a)
        cx = x
        cy = y
      }
      HLineTo(x) => {
        icon_line(out, cx, cy, x, cy, sw, r, g, b, a)
        cx = x
      }
      VLineTo(y) => {
        icon_line(out, cx, cy, cx, y, sw, r, g, b, a)
        cy = y
      }
      CubicTo(c1x, c1y, c2x, c2y, ex, ey) => {
        stroke_cubic_lines(
          out, cx, cy, c1x, c1y, c2x, c2y, ex, ey, sw, r, g, b, a,
        )
        cx = ex
        cy = ey
      }
      QuadTo(qx, qy, ex, ey) => {
        stroke_quad_lines(out, cx, cy, qx, qy, ex, ey, sw, r, g, b, a)
        cx = ex
        cy = ey
      }
      ArcTo(rx, ry, phi, large, sweep, ex, ey) => {
        stroke_arc_lines(
          out, cx, cy, rx, ry, phi, large, sweep, ex, ey, sw, r, g, b, a,
        )
        cx = ex
        cy = ey
      }
      Close => {
        if cx != sx || cy != sy {
          icon_line(out, cx, cy, sx, sy, sw, r, g, b, a)
        }
        cx = sx
        cy = sy
      }
      Rect(x, y, w, h, rx) => {
        let rr = if rx < 0.0 {
          0.0
        } else if rx > w / 2.0 || rx > h / 2.0 {
          (w / 2.0).min(h / 2.0)
        } else {
          rx
        }
        if rr <= 0.0 {
          out.stroke_rect(x, y, w, h, sw, r, g, b, a~)
        } else {
          out.stroke_round_rect(x, y, w, h, rr, rr, sw, r, g, b, a~)
        }
        cx = x
        cy = y
        sx = x
        sy = y
      }
      Circle(x, y, rad) => {
        let cr = if rad < 0.0 { -rad } else { rad }
        if cr > 0.0 {
          out.stroke_circle(x, y, cr, sw, r, g, b, a~)
        }
        cx = x + cr
        cy = y
        sx = x + cr
        sy = y
      }
      Line(x1, y1, x2, y2) => {
        icon_line(out, x1, y1, x2, y2, sw, r, g, b, a)
        cx = x2
        cy = y2
        sx = x1
        sy = y1
      }
    }
  }
  out.restore()
}

///|
/// Compile an `IconId` into canonical HDB1 `Bytes` without XML parsing.
pub fn render_icon_batch(
  id : IconId,
  size~ : Double = 24.0,
  color~ : @color.Color = @color.Color::black(),
  stroke_width~ : Double = 2.0,
) -> Bytes {
  let out = @UiCanvas.DrawBatchBuilder::new()
  emit_icon_ops(out, id, size~, color~, stroke_width~)
  out.to_bytes()
}
