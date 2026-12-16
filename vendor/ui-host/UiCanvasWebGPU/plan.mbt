///|
/// Frame planning: folds Canvas 2D state (`Save` / `Restore`, transforms,
/// global alpha, clips) of decoded `"HDB1"` commands into instanced
/// primitives (premultiplied colours, absolute transforms), a clip table for
/// the analytic clip test, and draw segments that only break where the
/// pipeline, the bitmap texture or the scissor changes.

///|
pub const INSTANCE_FLOATS : Int32 = 24

///|
pub const INSTANCE_BYTES : Int32 = 96

///|
/// Floats per clip-table entry (4 x vec4).
pub const CLIP_FLOATS : Int32 = 16

///|
pub const KIND_RECT : Int32 = 0

///|
pub const KIND_RECT_STROKE : Int32 = 1

///|
pub const KIND_ROUND_RECT : Int32 = 2

///|
pub const KIND_ROUND_RECT_STROKE : Int32 = 3

///|
pub const KIND_ARC_STROKE : Int32 = 4

///|
pub const KIND_ARC_FILL : Int32 = 5

///|
pub const KIND_GLYPH : Int32 = 6

///|
pub const KIND_IMAGE : Int32 = 7

///|
pub const KIND_CLEAR : Int32 = 8

///|
const PI : Double = 3.141592653589793

///|
/// Which pipeline a segment uses: premultiplied source-over, or the
/// destination-out `ClearRect` pipeline.
#derive(Eq, Debug)
pub(all) enum CanvasPipe {
  Draw
  Clear
}

///|
/// A run of consecutive instances drawn with one `draw` call.
#derive(Eq, Debug)
pub(all) struct CanvasSegment {
  pipe : CanvasPipe
  /// Index into `CanvasFramePlan::images`, `-1` for none
  image : Int32
  scissor_x : Int32
  scissor_y : Int32
  scissor_w : Int32
  scissor_h : Int32
  first : Int32
  mut count : Int32
}

///|
/// One `DrawBitmapRgba` source image of the frame.
pub(all) struct CanvasImage {
  width : Int32
  height : Int32
  pixels : Bytes
  premultiplied : Bool
}

///|
/// GPU-ready description of one frame.
pub struct CanvasFramePlan {
  mut px_w : Int32
  mut px_h : Int32
  /// `INSTANCE_BYTES` per instance
  instances : @gpu.ByteWriter
  mut instance_count : Int32
  /// `CLIP_FLOATS` floats per entry; entry 0 is "no clip"
  clips : @gpu.ByteWriter
  mut clip_count : Int32
  segments : Array[CanvasSegment]
  images : Array[CanvasImage]
  mut ops : Int32
  mut text_runs : Int32
  mut glyphs : Int32
  mut skipped : Int32
}

///|
pub fn CanvasFramePlan::new(capacity~ : Int32 = 1024) -> CanvasFramePlan {
  let plan : CanvasFramePlan = {
    px_w: 0,
    px_h: 0,
    instances: @gpu.ByteWriter::new(capacity=capacity * INSTANCE_BYTES),
    instance_count: 0,
    clips: @gpu.ByteWriter::new(capacity=64 * 16),
    clip_count: 0,
    segments: [],
    images: [],
    ops: 0,
    text_runs: 0,
    glyphs: 0,
    skipped: 0,
  }
  plan
}

///|
priv struct PlanSaved {
  ctm : CanvasAffine
  alpha : Double
  clip : Int32
  sx0 : Int32
  sy0 : Int32
  sx1 : Int32
  sy1 : Int32
  clip_empty : Bool
}

///|
/// Text shaping cache shared across frames (HUD text repeats every frame).
pub struct CanvasShapeCache {
  priv runs : Map[String, Array[@UiCanvas.CanvasGlyph]]
  priv mut text_gen : Int32
  mut hits : Int32
  mut misses : Int32
}

///|
pub fn CanvasShapeCache::new() -> CanvasShapeCache {
  { runs: Map([]), text_gen: 0, hits: 0, misses: 0, }
}

///|
/// Forget every shaped run.
pub fn CanvasShapeCache::clear(self : CanvasShapeCache) -> Unit {
  self.runs.clear()
}

///|
fn[T : @UiCanvas.CanvasTextRasterizer] CanvasShapeCache::shape(
  self : CanvasShapeCache,
  text : T,
  s : String,
  size : Double,
  weight : Int32,
) -> Array[@UiCanvas.CanvasGlyph] {
  let key = "\{size}|\{weight}|\{s}"
  match self.runs.get(key) {
    Some(g) => {
      self.hits += 1
      g
    }
    None => {
      self.misses += 1
      if self.runs.length() >= 2048 {
        self.runs.clear()
      }
      let g = text.shape_text(s, size, weight)
      self.runs[key] = g
      g
    }
  }
}

///|
priv struct Planner {
  plan : CanvasFramePlan
  stack : Array[PlanSaved]
  mut ctm : CanvasAffine
  mut alpha : Double
  mut clip : Int32
  mut sx0 : Int32
  mut sy0 : Int32
  mut sx1 : Int32
  mut sy1 : Int32
  mut clip_empty : Bool
}

///|
fn Planner::emit(
  self : Planner,
  pipe : CanvasPipe,
  image : Int32,
  kind : Int32,
  m : CanvasAffine,
  x0 : Double,
  y0 : Double,
  x1 : Double,
  y1 : Double,
  p0 : Double,
  p1 : Double,
  p2 : Double,
  p3 : Double,
  u0 : Double,
  v0 : Double,
  u1 : Double,
  v1 : Double,
  r : Double,
  g : Double,
  b : Double,
  a : Double,
) -> Unit {
  let sw = self.sx1 - self.sx0
  let sh = self.sy1 - self.sy0
  if self.clip_empty || sw <= 0 || sh <= 0 {
    self.plan.skipped += 1
    return
  }
  let w = self.plan.instances
  w.put_f32_double(m.a)
  w.put_f32_double(m.b)
  w.put_f32_double(m.c)
  w.put_f32_double(m.d)
  w.put_f32_double(m.e)
  w.put_f32_double(m.f)
  w.put_f32_double(kind.to_double())
  w.put_f32_double(self.clip.to_double())
  w.put_f32_double(x0)
  w.put_f32_double(y0)
  w.put_f32_double(x1)
  w.put_f32_double(y1)
  w.put_f32_double(p0)
  w.put_f32_double(p1)
  w.put_f32_double(p2)
  w.put_f32_double(p3)
  w.put_f32_double(u0)
  w.put_f32_double(v0)
  w.put_f32_double(u1)
  w.put_f32_double(v1)
  w.put_f32_double(r)
  w.put_f32_double(g)
  w.put_f32_double(b)
  w.put_f32_double(a)
  let idx = self.plan.instance_count
  self.plan.instance_count = idx + 1
  let segs = self.plan.segments
  if segs.length() > 0 {
    let last = segs[segs.length() - 1]
    if last.pipe == pipe &&
      last.image == image &&
      last.scissor_x == self.sx0 &&
      last.scissor_y == self.sy0 &&
      last.scissor_w == sw &&
      last.scissor_h == sh &&
      last.first + last.count == idx {
      last.count += 1
      return
    }
  }
  segs.push({
    pipe,
    image,
    scissor_x: self.sx0,
    scissor_y: self.sy0,
    scissor_w: sw,
    scissor_h: sh,
    first: idx,
    count: 1,
  })
}

///|
fn Planner::shape(
  self : Planner,
  kind : Int32,
  m : CanvasAffine,
  x0 : Double,
  y0 : Double,
  x1 : Double,
  y1 : Double,
  p0 : Double,
  p1 : Double,
  p2 : Double,
  p3 : Double,
  r : Double,
  g : Double,
  b : Double,
  a : Double,
) -> Unit {
  let aa = (a * self.alpha).clamp(min=0.0, max=1.0)
  if aa <= 0.0 {
    self.plan.skipped += 1
    return
  }
  self.emit(
    Draw,
    -1,
    kind,
    m,
    x0,
    y0,
    x1,
    y1,
    p0,
    p1,
    p2,
    p3,
    0.0,
    0.0,
    0.0,
    0.0,
    r.clamp(min=0.0, max=1.0) * aa,
    g.clamp(min=0.0, max=1.0) * aa,
    b.clamp(min=0.0, max=1.0) * aa,
    aa,
  )
}

///|
fn norm_rect(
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
/// Cairo / Direct2D backends' rule).
fn round_radius(w : Double, h : Double, rx : Double, ry : Double) -> Double {
  rx.min(ry).max(0.0).min(w * 0.5).min(h * 0.5)
}

///|
/// Signed sweep of an arc from `a0` to `a1` (Cairo `arc` /
/// `arc_negative` normalisation), at most a full turn.
pub fn canvas_arc_sweep(a0 : Double, a1 : Double, ccw : Bool) -> Double {
  let two_pi = PI * 2.0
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
fn Planner::half_width(self : Planner, lw : Double) -> Double {
  if lw > 0.0 {
    lw * 0.5
  } else {
    // Zero width: a hairline of one device pixel.
    0.5 / self.ctm.px_scale().max(1.0e-6)
  }
}

///|
fn Planner::push_clip(
  self : Planner,
  x : Double,
  y : Double,
  w : Double,
  h : Double,
  radius : Double,
) -> Unit {
  if self.clip_empty {
    return
  }
  if w <= 0.0 || h <= 0.0 {
    self.clip_empty = true
    return
  }
  let m = self.ctm
  // Device bounding box of the clip shape.
  let (ax, ay) = m.apply(x, y)
  let (bx, by) = m.apply(x + w, y)
  let (cx, cy) = m.apply(x + w, y + h)
  let (dx, dy) = m.apply(x, y + h)
  let minx = ax.min(bx).min(cx).min(dx)
  let maxx = ax.max(bx).max(cx).max(dx)
  let miny = ay.min(by).min(cy).min(dy)
  let maxy = ay.max(by).max(cy).max(dy)
  let fx0 = minx.floor().to_int()
  let fy0 = miny.floor().to_int()
  let fx1 = maxx.ceil().to_int()
  let fy1 = maxy.ceil().to_int()
  self.sx0 = self.sx0.max(fx0)
  self.sy0 = self.sy0.max(fy0)
  self.sx1 = self.sx1.min(fx1)
  self.sy1 = self.sy1.min(fy1)
  if self.sx1 <= self.sx0 || self.sy1 <= self.sy0 {
    self.clip_empty = true
    return
  }
  // A pixel-aligned axis-aligned rectangle is exactly the scissor.
  let pixel_aligned = radius <= 0.0 &&
    m.is_axis_aligned() &&
    (minx - minx.round()).abs() < 1.0e-3 &&
    (miny - miny.round()).abs() < 1.0e-3 &&
    (maxx - maxx.round()).abs() < 1.0e-3 &&
    (maxy - maxy.round()).abs() < 1.0e-3
  if pixel_aligned {
    return
  }
  guard m.invert() is Some(inv) else {
    self.clip_empty = true
    return
  }
  let c = self.plan.clips
  c.put_f32_double(inv.a)
  c.put_f32_double(inv.b)
  c.put_f32_double(inv.c)
  c.put_f32_double(inv.d)
  c.put_f32_double(inv.e)
  c.put_f32_double(inv.f)
  c.put_f32_double(1.0 / m.px_scale().max(1.0e-9))
  c.put_f32_double(self.clip.to_double())
  c.put_f32_double(x)
  c.put_f32_double(y)
  c.put_f32_double(x + w)
  c.put_f32_double(y + h)
  c.put_f32_double(radius)
  c.put_f32_double(0.0)
  c.put_f32_double(0.0)
  c.put_f32_double(0.0)
  self.clip = self.plan.clip_count
  self.plan.clip_count += 1
}

///|
fn[T : @UiCanvas.CanvasTextRasterizer] Planner::text(
  self : Planner,
  text_backend : T,
  atlas : GlyphAtlas,
  shapes : CanvasShapeCache,
  s : String,
  x : Double,
  y : Double,
  font_size : Double,
  weight : Int32,
  align : @UiCanvas.TextAlign,
  r : Double,
  g : Double,
  b : Double,
  a : Double,
) -> Unit {
  if s == "" {
    return
  }
  let aa = (a * self.alpha).clamp(min=0.0, max=1.0)
  if aa <= 0.0 || self.clip_empty {
    return
  }
  let size = if font_size > 0.0 { font_size } else { 14.0 }
  let m = self.ctm
  let s_eff = m.px_scale()
  if s_eff <= 1.0e-6 {
    return
  }
  self.plan.text_runs += 1
  let glyphs = shapes.shape(text_backend, s, size, weight)
  let x = match align {
    Left => x
    _ => {
      // The host measurer when installed; otherwise the shaped pen
      // position of the last glyph plus its estimated advance.
      let width = match glyphs.last() {
        _ if @UiCanvas.has_text_measurer() =>
          @UiCanvas.measure_text_advance(s, size, weight~)
        Some(last) => {
          let mut tail = ""
          for c in s {
            tail = c.to_string()
          }
          last.x + @UiCanvas.estimate_text_advance(tail, size, weight~)
        }
        None => @UiCanvas.estimate_text_advance(s, size, weight~)
      }
      @UiCanvas.text_align_left(align, x, width)
    }
  }
  let inv_atlas = 1.0 / atlas.size.to_double()
  let axis = m.is_axis_aligned() && (m.a - m.d).abs() < 1.0e-6
  let pr = r.clamp(min=0.0, max=1.0) * aa
  let pg = g.clamp(min=0.0, max=1.0) * aa
  let pb = b.clamp(min=0.0, max=1.0) * aa
  let grid = text_backend.glyph_grid(size, weight, s_eff)
  for gl in glyphs {
    let (ox, oy) = m.apply(x + gl.x, y + gl.y)
    if axis {
      // Whole pixels plus the backend's subpixel phase horizontally (each
      // phase is rasterized at its offset); whole pixels vertically.
      let (fx, phase) = grid.snap(ox)
      let phase_q = (phase * GLYPH_PHASES.to_double())
        .round()
        .to_int()
        .clamp(min=0, max=GLYPH_PHASES - 1)
      guard atlas.lookup(text_backend, gl.id, size, weight, s_eff, phase_q)
        is Some(slot) else {
        continue
      }
      let qx = fx + slot.left.to_double()
      let qy = oy.round() - slot.top.to_double()
      self.plan.glyphs += 1
      self.emit(
        Draw,
        -1,
        KIND_GLYPH,
        CanvasAffine::identity(),
        qx,
        qy,
        qx + slot.width.to_double(),
        qy + slot.height.to_double(),
        0.0,
        0.0,
        0.0,
        0.0,
        slot.x.to_double() * inv_atlas,
        slot.y.to_double() * inv_atlas,
        (slot.x + slot.width).to_double() * inv_atlas,
        (slot.y + slot.height).to_double() * inv_atlas,
        pr,
        pg,
        pb,
        aa,
      )
    } else {
      guard atlas.lookup(text_backend, gl.id, size, weight, s_eff, 0)
        is Some(slot) else {
        continue
      }
      let lx = x + gl.x + slot.left.to_double() / s_eff
      let ly = y + gl.y - slot.top.to_double() / s_eff
      self.plan.glyphs += 1
      self.emit(
        Draw,
        -1,
        KIND_GLYPH,
        m,
        lx,
        ly,
        lx + slot.width.to_double() / s_eff,
        ly + slot.height.to_double() / s_eff,
        0.0,
        0.0,
        0.0,
        0.0,
        slot.x.to_double() * inv_atlas,
        slot.y.to_double() * inv_atlas,
        (slot.x + slot.width).to_double() * inv_atlas,
        (slot.y + slot.height).to_double() * inv_atlas,
        pr,
        pg,
        pb,
        aa,
      )
    }
  }
}

///|
/// Plan one frame of `cmds` (DIPs) for a `px_w` x `px_h` target at
/// `scale` device px per DIP into `plan` (cleared first). Glyphs come
/// from `atlas` (rasterized through `text` on first use).
pub fn[T : @UiCanvas.CanvasTextRasterizer] plan_canvas_frame(
  plan : CanvasFramePlan,
  cmds : Array[@UiCanvas.DrawBatchCmd],
  px_w : Int32,
  px_h : Int32,
  scale : Double,
  text : T,
  atlas : GlyphAtlas,
  shapes : CanvasShapeCache,
) -> Unit {
  // Glyph ids from an older text generation are stale.
  let gen = text.begin_text_frame()
  if gen != shapes.text_gen {
    shapes.text_gen = gen
    shapes.runs.clear()
  }
  if gen != atlas.text_gen {
    atlas.text_gen = gen
    atlas.reset()
  }
  let cmds = @UiCanvas.lower_draw_batch(cmds)
  plan.instances.clear()
  plan.clips.clear()
  plan.segments.clear()
  plan.images.clear()
  plan.instance_count = 0
  plan.ops = cmds.length()
  plan.text_runs = 0
  plan.glyphs = 0
  plan.skipped = 0
  // Clip entry 0: "no clip".
  for _ in 0..<CLIP_FLOATS {
    plan.clips.put_f32_double(0.0)
  }
  plan.clip_count = 1
  plan.px_w = px_w
  plan.px_h = px_h
  let s = if scale > 0.0 { scale } else { 1.0 }
  let p : Planner = {
    plan,
    stack: [],
    ctm: CanvasAffine::scale(s, s),
    alpha: 1.0,
    clip: 0,
    sx0: 0,
    sy0: 0,
    sx1: px_w,
    sy1: px_h,
    clip_empty: false,
  }
  let mut last_image_bytes : Bytes? = None
  for cmd in cmds {
    match cmd {
      Save =>
        p.stack.push({
          ctm: p.ctm,
          alpha: p.alpha,
          clip: p.clip,
          sx0: p.sx0,
          sy0: p.sy0,
          sx1: p.sx1,
          sy1: p.sy1,
          clip_empty: p.clip_empty,
        })
      Restore =>
        match p.stack.pop() {
          Some(sv) => {
            p.ctm = sv.ctm
            p.alpha = sv.alpha
            p.clip = sv.clip
            p.sx0 = sv.sx0
            p.sy0 = sv.sy0
            p.sx1 = sv.sx1
            p.sy1 = sv.sy1
            p.clip_empty = sv.clip_empty
          }
          None => ()
        }
      Translate(tx, ty) => p.ctm = p.ctm.translated(tx, ty)
      Scale(sx, sy) => p.ctm = p.ctm.then_local(CanvasAffine::scale(sx, sy))
      Rotate(ang) => {
        let cs = @math.cos(ang)
        let sn = @math.sin(ang)
        p.ctm = p.ctm.then_local({
          a: cs,
          b: sn,
          c: -sn,
          d: cs,
          e: 0.0,
          f: 0.0,
        })
      }
      SetAlpha(a) => p.alpha = a.clamp(min=0.0, max=1.0)
      ClipRect(x, y, w, h) => {
        let (x1, y1, w1, h1) = norm_rect(x, y, w, h)
        p.push_clip(x1, y1, w1, h1, 0.0)
      }
      ClipRoundRect(x, y, w, h, rx, ry) => {
        let (x1, y1, w1, h1) = norm_rect(x, y, w, h)
        p.push_clip(x1, y1, w1, h1, round_radius(w1, h1, rx, ry))
      }
      ClearRect(x, y, w, h) => {
        let (x1, y1, w1, h1) = norm_rect(x, y, w, h)
        if w1 > 0.0 && h1 > 0.0 {
          p.emit(
            Clear,
            -1,
            KIND_CLEAR,
            p.ctm,
            x1,
            y1,
            x1 + w1,
            y1 + h1,
            0.0,
            0.0,
            0.0,
            0.0,
            0.0,
            0.0,
            0.0,
            0.0,
            0.0,
            0.0,
            0.0,
            1.0,
          )
        }
      }
      FillRect(x, y, w, h, r, g, b, a) => {
        let (x1, y1, w1, h1) = norm_rect(x, y, w, h)
        if w1 > 0.0 && h1 > 0.0 {
          p.shape(
            KIND_RECT,
            p.ctm,
            x1,
            y1,
            x1 + w1,
            y1 + h1,
            0.0,
            0.0,
            0.0,
            0.0,
            r,
            g,
            b,
            a,
          )
        }
      }
      StrokeRect(x, y, w, h, lw, r, g, b, a) => {
        let (x1, y1, w1, h1) = norm_rect(x, y, w, h)
        p.shape(
          KIND_RECT_STROKE,
          p.ctm,
          x1,
          y1,
          x1 + w1,
          y1 + h1,
          0.0,
          p.half_width(lw),
          0.0,
          0.0,
          r,
          g,
          b,
          a,
        )
      }
      FillRoundRect(x, y, w, h, rx, ry, r, g, b, a) => {
        let (x1, y1, w1, h1) = norm_rect(x, y, w, h)
        if w1 > 0.0 && h1 > 0.0 {
          let rad = round_radius(w1, h1, rx, ry)
          p.shape(
            if rad > 0.0 {
              KIND_ROUND_RECT
            } else {
              KIND_RECT
            },
            p.ctm,
            x1,
            y1,
            x1 + w1,
            y1 + h1,
            rad,
            0.0,
            0.0,
            0.0,
            r,
            g,
            b,
            a,
          )
        }
      }
      StrokeRoundRect(x, y, w, h, rx, ry, lw, r, g, b, a) => {
        let (x1, y1, w1, h1) = norm_rect(x, y, w, h)
        let rad = round_radius(w1, h1, rx, ry)
        p.shape(
          if rad > 0.0 {
            KIND_ROUND_RECT_STROKE
          } else {
            KIND_RECT_STROKE
          },
          p.ctm,
          x1,
          y1,
          x1 + w1,
          y1 + h1,
          rad,
          p.half_width(lw),
          0.0,
          0.0,
          r,
          g,
          b,
          a,
        )
      }
      DrawLine(x1, y1, x2, y2, lw, r, g, b, a) => {
        let dx = x2 - x1
        let dy = y2 - y1
        let len = (dx * dx + dy * dy).sqrt()
        if len > 1.0e-9 {
          let cs = dx / len
          let sn = dy / len
          let m = p.ctm
            .translated(x1, y1)
            .then_local({ a: cs, b: sn, c: -sn, d: cs, e: 0.0, f: 0.0, })
          let hw = p.half_width(lw)
          p.shape(
            KIND_RECT,
            m,
            0.0,
            -hw,
            len,
            hw,
            0.0,
            0.0,
            0.0,
            0.0,
            r,
            g,
            b,
            a,
          )
        }
      }
      FillCircle(cx, cy, rad, r, g, b, a) => {
        let rr = rad.abs()
        if rr > 0.0 {
          p.shape(
            KIND_ROUND_RECT,
            p.ctm,
            cx - rr,
            cy - rr,
            cx + rr,
            cy + rr,
            rr,
            0.0,
            0.0,
            0.0,
            r,
            g,
            b,
            a,
          )
        }
      }
      StrokeCircle(cx, cy, rad, lw, r, g, b, a) => {
        let rr = rad.abs()
        p.shape(
          KIND_ROUND_RECT_STROKE,
          p.ctm,
          cx - rr,
          cy - rr,
          cx + rr,
          cy + rr,
          rr,
          p.half_width(lw),
          0.0,
          0.0,
          r,
          g,
          b,
          a,
        )
      }
      DrawArc(cx, cy, rad, a0, a1, lw, r, g, b, a, stroke, ccw) => {
        let sweep = canvas_arc_sweep(a0, a1, ccw)
        if rad > 0.0 && sweep != 0.0 {
          let full = sweep.abs() >= PI * 2.0 - 1.0e-4
          let start = if sweep < 0.0 { a0 + sweep } else { a0 }
          let hw = if stroke { p.half_width(lw) } else { 0.0 }
          let kind = match (stroke, full) {
            (true, true) => KIND_ROUND_RECT_STROKE
            (false, true) => KIND_ROUND_RECT
            (true, false) => KIND_ARC_STROKE
            (false, false) => KIND_ARC_FILL
          }
          p.shape(
            kind,
            p.ctm,
            cx - rad,
            cy - rad,
            cx + rad,
            cy + rad,
            rad,
            hw,
            start,
            sweep.abs(),
            r,
            g,
            b,
            a,
          )
        }
      }
      DrawText(_, _, _, _, _, _, _, _, _, _) => ()
      // Lowered to primitives before planning.
      FillPath(_, _, _) | StrokePath(_, _, _) | FillBand(_, _, _, _, _) => ()
      DrawBitmapRgba(dx, dy, dw, dh, iw, ih, pix, alpha, premul) =>
        if iw > 0 && ih > 0 && dw > 0.0 && dh > 0.0 {
          let k = (alpha * p.alpha).clamp(min=0.0, max=1.0)
          if k > 0.0 {
            let reuse = match last_image_bytes {
              Some(prev) => physical_equal(prev, pix)
              None => false
            }
            if !reuse {
              p.plan.images.push({
                width: iw,
                height: ih,
                pixels: pix,
                premultiplied: premul,
              })
              last_image_bytes = Some(pix)
            }
            p.emit(
              Draw,
              p.plan.images.length() - 1,
              KIND_IMAGE,
              p.ctm,
              dx,
              dy,
              dx + dw,
              dy + dh,
              if premul {
                1.0
              } else {
                0.0
              },
              0.0,
              0.0,
              0.0,
              0.0,
              0.0,
              1.0,
              1.0,
              k,
              k,
              k,
              k,
            )
          }
        }
    }
    // Text needs the rasterizer: handled outside the big match to keep the
    // trait-generic call in one place.
    if cmd is DrawText(s, x, y, size, weight, align, r, g, b, a) {
      p.text(text, atlas, shapes, s, x, y, size, weight, align, r, g, b, a)
    }
  }
}
