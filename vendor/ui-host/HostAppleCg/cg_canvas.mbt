///|
/// Shared Apple CoreGraphics + CoreText 2D Canvas rasterizer for canonical
/// `"HDB1"` draw batches, shared between `HostAppKit` (macOS) and `HostUIKit` (iOS).

///|
const APPLE_CG_CANVAS_TWO_PI : Double = 6.283185307179586

///|
fn default_apple_ct_font(
  font_weight : Int32,
  size : Double,
) -> @Objc2Runtime.CFRetained[@CoreText.CTFont]? {
  let font_name = if font_weight >= 600 {
    "HelveticaNeue-Bold"
  } else {
    "HelveticaNeue"
  }
  match @CoreText.ct_font_with_name(font_name, size) {
    Some(f) => Some(f)
    None => @CoreText.ct_font_with_name("Helvetica", size)
  }
}

///|
fn apple_flush_cg_batch(
  batch : @CoreGraphics.CGDrawBatch,
  ctx : @CoreGraphics.CGContext,
  session~ : Bool = false,
) -> Int32 {
  if batch.len() == 0 {
    return 0
  }
  let n = if session { batch.replay_continue(ctx) } else { batch.replay(ctx) }
  batch.clear()
  if n < 0 {
    0
  } else {
    n
  }
}

///|
/// A laid-out text run kept across frames: canvases redraw the same axis
/// labels, legends and readouts every frame, and building the CFString,
/// attribute dictionary, font and CTLine per draw cost more than drawing.
priv struct AppleTextLine {
  line : @Objc2Runtime.CFRetained[@CoreText.CTLine]
  width : Double
}

///|
#derive(Eq, Hash)
priv struct AppleFontKey {
  bold : Bool
  size_bits : Int64
}

///|
#derive(Eq, Hash)
priv struct AppleTextKey {
  bold : Bool
  size_bits : Int64
  rgba : UInt32
  text : String
}

///|
let apple_text_lines : Map[AppleTextKey, AppleTextLine] = Map([])

///|
let apple_text_fonts : Map[
  AppleFontKey,
  @Objc2Runtime.CFRetained[@CoreText.CTFont],
] = Map([])

///|
const APPLE_TEXT_LINE_CACHE : Int32 = 2048

///|
let apple_scratch_batch : Ref[@CoreGraphics.CGDrawBatch] = {
  val: @CoreGraphics.CGDrawBatch::new(capacity=4096),
}

///|
let apple_scratch_stops : Array[(Double, Double, Double, Double, Double)] = []

///|
let apple_scratch_dash : Array[Double] = []

///|
fn apple_cg_text_font(
  weight : Int32,
  size : Double,
  resolve_font : (Int32, Double) -> @Objc2Runtime.CFRetained[@CoreText.CTFont]?,
) -> @Objc2Runtime.CFRetained[@CoreText.CTFont]? {
  let key : AppleFontKey = {
    bold: weight >= 600,
    size_bits: size.reinterpret_as_int64(),
  }
  match apple_text_fonts.get(key) {
    Some(f) => Some(f)
    None =>
      match resolve_font(weight, size) {
        Some(f) => {
          apple_text_fonts[key] = f
          Some(f)
        }
        None => None
      }
  }
}

///|
fn apple_cg_text_line(
  text : String,
  size : Double,
  weight : Int32,
  r : Double,
  g : Double,
  b : Double,
  a : Double,
  resolve_font : (Int32, Double) -> @Objc2Runtime.CFRetained[@CoreText.CTFont]?,
) -> AppleTextLine? {
  let q = fn(v : Double) -> UInt32 {
    if v.is_nan() {
      0U
    } else {
      (v.clamp(min=0.0, max=1.0) * 255.0).round().to_int().reinterpret_as_uint() &
      0xFFU
    }
  }
  let rgba = (q(r) << 24) | (q(g) << 16) | (q(b) << 8) | q(a)
  let key : AppleTextKey = {
    bold: weight >= 600,
    size_bits: size.reinterpret_as_int64(),
    rgba,
    text,
  }
  match apple_text_lines.get(key) {
    Some(l) => return Some(l)
    None => ()
  }
  let cf_text = match @CoreFoundation.cfstring_from_string(text) {
    Some(s) => s
    None => return None
  }
  let dict = match @CoreFoundation.cf_mutable_dictionary() {
    Some(d) => d
    None => {
      cf_text.release()
      return None
    }
  }
  match
    (
      @CoreText.k_ct_font_attribute_name(),
      apple_cg_text_font(weight, size, resolve_font),
    ) {
    (Some(key), Some(font)) =>
      @CoreFoundation.cf_dictionary_set_value(dict.raw(), key, font.raw())
    _ => ()
  }
  let col_opt = @CoreGraphics.cg_color_srgb(r, g, b, a)
  match (@CoreText.k_ct_foreground_color_attribute_name(), col_opt) {
    (Some(ckey), Some(col)) =>
      @CoreFoundation.cf_dictionary_set_value(dict.raw(), ckey, col.raw())
    _ => ()
  }
  let attr = @CoreFoundation.cf_attributed_string_create(
    cf_text.raw(),
    dict.raw(),
  )
  let line = match attr {
    Some(at) => @CoreText.ct_line_create_with_attributed_string(at.raw())
    None => None
  }
  match attr {
    Some(at) => at.release()
    None => ()
  }
  match col_opt {
    Some(c) => c.release()
    None => ()
  }
  dict.release()
  cf_text.release()
  guard line is Some(line) else { return None }
  let (width, _, _, _) = @CoreText.ct_line_get_typographic_bounds(line.raw())
  if apple_text_lines.length() >= APPLE_TEXT_LINE_CACHE {
    for _, old in apple_text_lines {
      old.line.release()
    }
    apple_text_lines.clear()
  }
  let entry = { line, width, }
  apple_text_lines[key] = entry
  Some(entry)
}

///|
/// CoreText advance of `text` in the font canvas text draws with: Apple
/// hosts install it as `UiCanvas.install_text_measurer`.
pub fn coretext_text_advance(
  text : String,
  font_size : Double,
  weight : Int32,
) -> Double {
  if text == "" {
    return 0.0
  }
  let sz = if font_size > 0.0 { font_size } else { 14.0 }
  match
    apple_cg_text_line(
      text, sz, weight, 0.0, 0.0, 0.0, 1.0, default_apple_ct_font,
    ) {
    Some(entry) => entry.width
    None => @UiCanvas.estimate_text_advance(text, sz, weight~)
  }
}

///|
fn apple_cg_draw_text_at(
  ctx : @CoreGraphics.CGContext,
  text : String,
  x : Double,
  y : Double,
  font_size : Double,
  font_weight : Int32,
  r : Double,
  g : Double,
  b : Double,
  a : Double,
  resolve_font : (Int32, Double) -> @Objc2Runtime.CFRetained[@CoreText.CTFont]?,
  align~ : @UiCanvas.TextAlign = Left,
) -> Unit {
  if text == "" {
    return
  }
  let sz = if font_size > 0.0 { font_size } else { 14.0 }
  guard apple_cg_text_line(text, sz, font_weight, r, g, b, a, resolve_font)
    is Some(entry) else {
    return
  }
  let x = match align {
    Left => x
    _ => @UiCanvas.text_align_left(align, x, entry.width)
  }
  @CoreGraphics.cg_context_save_g_state(Some(ctx))
  @CoreGraphics.cg_context_translate_ctm(Some(ctx), x, y)
  @CoreGraphics.cg_context_scale_ctm(Some(ctx), 1.0, -1.0)
  @CoreGraphics.cg_context_set_text_matrix(
    Some(ctx),
    @CoreGraphics.cg_affine_transform_make(1.0, 0.0, 0.0, 1.0, 0.0, 0.0),
  )
  @CoreGraphics.cg_context_set_text_position(Some(ctx), 0.0, 0.0)
  @CoreText.ct_line_draw(entry.line.raw(), ctx)
  @CoreGraphics.cg_context_restore_g_state(Some(ctx))
}

///|
fn apple_append_arc_to_cg_batch(
  batch : @CoreGraphics.CGDrawBatch,
  cx : Double,
  cy : Double,
  rad : Double,
  start_angle : Double,
  end_angle : Double,
  lw : Double,
  r : Double,
  g : Double,
  b : Double,
  a : Double,
  stroke : Bool,
  ccw : Bool,
) -> Unit {
  if rad <= 0.0 {
    return
  }
  let diff = (end_angle - start_angle).abs()
  if diff >= APPLE_CG_CANVAS_TWO_PI - 1.0e-4 {
    if stroke {
      batch.stroke_circle(cx, cy, rad, lw, r, g, b, a)
    } else {
      batch.fill_circle(cx, cy, rad, r, g, b, a)
    }
    return
  }
  let sweep = if ccw {
    if end_angle <= start_angle {
      end_angle - start_angle
    } else {
      end_angle - start_angle - APPLE_CG_CANVAS_TWO_PI
    }
  } else if end_angle >= start_angle {
    end_angle - start_angle
  } else {
    end_angle - start_angle + APPLE_CG_CANVAS_TWO_PI
  }
  let steps = (sweep.abs() / 0.15).ceil().to_int().clamp(min=6, max=64)
  let stroke_w = if stroke { lw.max(1.0) } else { 2.0 }
  let mut px = cx + rad * @math.cos(start_angle)
  let mut py = cy + rad * @math.sin(start_angle)
  for i in 1..<=steps {
    let ang = start_angle + sweep * (i.to_double() / steps.to_double())
    let nx = cx + rad * @math.cos(ang)
    let ny = cy + rad * @math.sin(ang)
    batch.draw_line(px, py, nx, ny, stroke_w, r, g, b, a)
    px = nx
    py = ny
  }
}

///|
fn apple_append_path(
  batch : @CoreGraphics.CGDrawBatch,
  path : Array[@UiCanvas.PathVerb],
) -> Unit {
  batch.begin_path()
  for v in path {
    match v {
      MoveTo(x, y) => batch.move_to(x, y)
      LineTo(x, y) => batch.line_to(x, y)
      QuadTo(cx, cy, x, y) => batch.quad_to(cx, cy, x, y)
      CubicTo(c1x, c1y, c2x, c2y, x, y) =>
        batch.curve_to(c1x, c1y, c2x, c2y, x, y)
      Close => batch.close_path()
    }
  }
}

///|
fn apple_cg_paint(paint : @UiCanvas.CanvasPaint) -> @CoreGraphics.CGBatchPaint {
  match paint {
    Solid(r, g, b, a) => Solid(r, g, b, a)
    LinearGradient(x0, y0, x1, y1, stops) =>
      Linear(
        x0,
        y0,
        x1,
        y1,
        stops.map(fn(s) { (s.offset, s.r, s.g, s.b, s.a) }),
      )
  }
}

///|
/// Translate canonical `"HDB1"` commands into `@CoreGraphics.CGDrawBatch` and
/// replay onto `ctx`. Non-text frames cross FFI **exactly once**.
///
/// With `repaint` (a rect in points) only that rect is cleared and drawn:
/// everything is clipped to it and text that cannot reach it is skipped.
pub fn replay_hdb1_on_cg_context(
  ctx : @CoreGraphics.CGContext,
  height : Int32,
  cmds : Array[@UiCanvas.DrawBatchCmd],
  scale~ : Double = 1.0,
  repaint~ : (Double, Double, Double, Double)? = None,
) -> Int32 {
  let batch = @CoreGraphics.CGDrawBatch::new(capacity=cmds.length() * 44 + 64)
  let s = if scale > 0.0 { scale } else { 1.0 }
  if height > 0 {
    let ph = (height.to_double() * s).round().to_int().max(1).to_double()
    batch.translate(0.0, ph)
    batch.scale(s, -s)
  } else if s != 1.0 {
    batch.scale(s, s)
  }
  match repaint {
    Some((x, y, w, h)) => {
      batch.save()
      batch.clip_rect(x, y, w, h)
      batch.clear_rect(x, y, w, h)
    }
    None => ()
  }
  let mut has_text = false
  for cmd in cmds {
    if cmd is DrawText(_, _, _, _, _, _, _, _, _, _) {
      has_text = true
      break
    }
  }
  // Text is drawn on `ctx` between batch replays: with text the batch
  // replays as one session, so its saves, clips and alpha stay in effect for
  // the text and stay modelled by the replay (direct blending).
  let mut total = 0
  for cmd in cmds {
    match cmd {
      Save => batch.save()
      Restore => batch.restore()
      Translate(tx, ty) => batch.translate(tx, ty)
      Scale(sx, sy) => batch.scale(sx, sy)
      Rotate(ang) => batch.rotate(ang)
      SetAlpha(alpha) => batch.set_alpha(alpha)
      ClipRect(x, y, w, h) => batch.clip_rect(x, y, w, h)
      ClipRoundRect(x, y, w, h, rx, ry) =>
        batch.clip_rounded_rect(x, y, w, h, rx, ry)
      ClearRect(x, y, w, h) => batch.clear_rect(x, y, w, h)
      FillRect(x, y, w, h, r, g, b, a) =>
        batch.fill_rect(x, y, w, h, r, g, b, a)
      StrokeRect(x, y, w, h, lw, r, g, b, a) =>
        batch.stroke_rect(x, y, w, h, lw, r, g, b, a)
      FillRoundRect(x, y, w, h, rx, ry, r, g, b, a) =>
        batch.fill_rounded_rect(x, y, w, h, rx, ry, r, g, b, a)
      StrokeRoundRect(x, y, w, h, rx, ry, lw, r, g, b, a) =>
        batch.stroke_rounded_rect(x, y, w, h, rx, ry, lw, r, g, b, a)
      DrawLine(x1, y1, x2, y2, lw, r, g, b, a) =>
        batch.draw_line(x1, y1, x2, y2, lw, r, g, b, a)
      FillCircle(cx, cy, rad, r, g, b, a) =>
        batch.fill_circle(cx, cy, rad, r, g, b, a)
      StrokeCircle(cx, cy, rad, lw, r, g, b, a) =>
        batch.stroke_circle(cx, cy, rad, lw, r, g, b, a)
      DrawArc(cx, cy, rad, a0, a1, lw, r, g, b, a, stroke, ccw) =>
        apple_append_arc_to_cg_batch(
          batch, cx, cy, rad, a0, a1, lw, r, g, b, a, stroke, ccw,
        )
      DrawText(text, x, y, font_size, weight, align, r, g, b, a) => {
        if repaint is Some(rect) &&
          !apple_text_may_reach(rect, text, x, y, font_size) {
          continue
        }
        total += apple_flush_cg_batch(batch, ctx, session=true)
        apple_cg_draw_text_at(
          ctx,
          text,
          x,
          y,
          font_size,
          weight,
          r,
          g,
          b,
          a,
          default_apple_ct_font,
          align~,
        )
        total += 1
      }
      FillPath(path, rule, paint) => {
        apple_append_path(batch, path)
        batch.fill_path(apple_cg_paint(paint), even_odd=rule == EvenOdd)
      }
      FillBand(x0, dx, tops, bots, paint) =>
        batch.fill_band(x0, dx, tops, bots, apple_cg_paint(paint))
      StrokePath(path, stroke, paint) => {
        apple_append_path(batch, path)
        batch.stroke_path(
          apple_cg_paint(paint),
          line_width=stroke.width,
          cap=match stroke.cap {
            Butt => Butt
            Round => Round
            Square => Square
          },
          join=match stroke.join {
            Miter => Miter
            Round => Round
            Bevel => Bevel
          },
          miter_limit=stroke.miter_limit,
          dash=stroke.dash,
          dash_offset=stroke.dash_offset,
        )
      }
      DrawBitmapRgba(dx, dy, dw, dh, iw, ih, pix, _alpha, premul) => {
        batch.save()
        batch.translate(dx, dy + dh)
        batch.scale(1.0, -1.0)
        batch.blit_rgba8(
          0.0,
          0.0,
          dw,
          dh,
          iw,
          ih,
          pix,
          premultiplied=premul,
          srgb=true,
        )
        batch.restore()
      }
    }
  }
  if repaint is Some(_) {
    batch.restore()
  }
  total += apple_flush_cg_batch(batch, ctx, session=has_text)
  if has_text {
    @CoreGraphics.cg_context_replay_end(ctx)
  }
  total
}

///|
/// Whether text drawn at baseline `(x, y)` (any alignment) can touch
/// `rect`: a generous box of one em per character either side of `x`.
fn apple_text_may_reach(
  rect : (Double, Double, Double, Double),
  text : String,
  x : Double,
  y : Double,
  font_size : Double,
) -> Bool {
  let (rx, ry, rw, rh) = rect
  let reach = font_size * (text.length() + 1).to_double()
  x + reach > rx &&
  x - reach < rx + rw &&
  y + font_size > ry &&
  y - font_size * 2.0 < ry + rh
}

///|
fn apple_hdb_u16_le(b : Bytes, off : Int32) -> Int32 {
  b[off].to_int() | (b[off + 1].to_int() << 8)
}

///|
fn apple_hdb_u32_le(b : Bytes, off : Int32) -> UInt32 {
  b[off].to_uint() |
  (b[off + 1].to_uint() << 8) |
  (b[off + 2].to_uint() << 16) |
  (b[off + 3].to_uint() << 24)
}

///|
fn apple_hdb_f32_le(b : Bytes, off : Int32) -> Double {
  Float::reinterpret_from_uint(apple_hdb_u32_le(b, off)).to_double()
}

///|
fn apple_hdb_utf8(b : Bytes, off : Int32, len : Int32) -> String? {
  if off < 0 || len < 0 || off + len > b.length() {
    return None
  }
  let sb = StringBuilder()
  let mut i = off
  let end = off + len
  while i < end {
    let b0 = b[i].to_int()
    if b0 < 0x80 {
      sb.write_char(Int32::unsafe_to_char(b0))
      i += 1
    } else if (b0 & 0xE0) == 0xC0 && i + 1 < end {
      let b1 = b[i + 1].to_int()
      sb.write_char(Int32::unsafe_to_char(((b0 & 0x1F) << 6) | (b1 & 0x3F)))
      i += 2
    } else if (b0 & 0xF0) == 0xE0 && i + 2 < end {
      let b1 = b[i + 1].to_int()
      let b2 = b[i + 2].to_int()
      sb.write_char(
        Int32::unsafe_to_char(
          ((b0 & 0x0F) << 12) | ((b1 & 0x3F) << 6) | (b2 & 0x3F),
        ),
      )
      i += 3
    } else if (b0 & 0xF8) == 0xF0 && i + 3 < end {
      let b1 = b[i + 1].to_int()
      let b2 = b[i + 2].to_int()
      let b3 = b[i + 3].to_int()
      sb.write_char(
        Int32::unsafe_to_char(
          ((b0 & 0x07) << 18) |
          ((b1 & 0x3F) << 12) |
          ((b2 & 0x3F) << 6) |
          (b3 & 0x3F),
        ),
      )
      i += 4
    } else {
      sb.write_char(Int32::unsafe_to_char(0xFFFD))
      i += 1
    }
  }
  Some(sb.to_string())
}

///|
fn apple_hdb_read_paint(
  bytes : Bytes,
  pos : Int32,
  n : Int32,
) -> (@CoreGraphics.CGBatchPaint, Int32)? {
  if pos >= n {
    return None
  }
  let tag = bytes[pos].to_int()
  let mut p = pos + 1
  if tag == 0 {
    if p + 16 > n {
      return None
    }
    let paint = @CoreGraphics.CGBatchPaint::Solid(
      apple_hdb_f32_le(bytes, p),
      apple_hdb_f32_le(bytes, p + 4),
      apple_hdb_f32_le(bytes, p + 8),
      apple_hdb_f32_le(bytes, p + 12),
    )
    Some((paint, p + 16))
  } else if tag == 1 {
    if p + 18 > n {
      return None
    }
    let x0 = apple_hdb_f32_le(bytes, p)
    let y0 = apple_hdb_f32_le(bytes, p + 4)
    let x1 = apple_hdb_f32_le(bytes, p + 8)
    let y1 = apple_hdb_f32_le(bytes, p + 12)
    let sc = apple_hdb_u16_le(bytes, p + 16)
    p += 18
    if sc < 0 || p + sc * 20 > n {
      return None
    }
    apple_scratch_stops.clear()
    for _ in 0..<sc {
      apple_scratch_stops.push(
        (
          apple_hdb_f32_le(bytes, p),
          apple_hdb_f32_le(bytes, p + 4),
          apple_hdb_f32_le(bytes, p + 8),
          apple_hdb_f32_le(bytes, p + 12),
          apple_hdb_f32_le(bytes, p + 16),
        ),
      )
      p += 20
    }
    Some(
      (
        @CoreGraphics.CGBatchPaint::Linear(x0, y0, x1, y1, apple_scratch_stops),
        p,
      ),
    )
  } else {
    None
  }
}

///|
fn apple_hdb_stream_path(
  batch : @CoreGraphics.CGDrawBatch,
  bytes : Bytes,
  pos : Int32,
  n : Int32,
) -> Int32? {
  if pos + 4 > n {
    return None
  }
  let count_u = apple_hdb_u32_le(bytes, pos)
  let mut p = pos + 4
  if count_u > 4000000U {
    return None
  }
  let count = count_u.reinterpret_as_int()
  batch.begin_path()
  for _ in 0..<count {
    if p >= n {
      return None
    }
    let verb = bytes[p].to_int()
    p += 1
    if verb == 0 {
      if p + 8 > n {
        return None
      }
      batch.move_to(apple_hdb_f32_le(bytes, p), apple_hdb_f32_le(bytes, p + 4))
      p += 8
    } else if verb == 1 {
      if p + 8 > n {
        return None
      }
      batch.line_to(apple_hdb_f32_le(bytes, p), apple_hdb_f32_le(bytes, p + 4))
      p += 8
    } else if verb == 2 {
      if p + 16 > n {
        return None
      }
      batch.quad_to(
        apple_hdb_f32_le(bytes, p),
        apple_hdb_f32_le(bytes, p + 4),
        apple_hdb_f32_le(bytes, p + 8),
        apple_hdb_f32_le(bytes, p + 12),
      )
      p += 16
    } else if verb == 3 {
      if p + 24 > n {
        return None
      }
      batch.curve_to(
        apple_hdb_f32_le(bytes, p),
        apple_hdb_f32_le(bytes, p + 4),
        apple_hdb_f32_le(bytes, p + 8),
        apple_hdb_f32_le(bytes, p + 12),
        apple_hdb_f32_le(bytes, p + 16),
        apple_hdb_f32_le(bytes, p + 20),
      )
      p += 24
    } else if verb == 4 {
      batch.close_path()
    } else {
      return None
    }
  }
  Some(p)
}

///|
/// Stream canonical `"HDB1"` binary commands directly into the reusable
/// `CGDrawBatch` scratch buffer without intermediate AST/path/float allocations.
fn replay_hdb1_bytes_on_cg_context(
  ctx : @CoreGraphics.CGContext,
  height : Int32,
  hdb1 : Bytes,
  scale~ : Double = 1.0,
  repaint~ : (Double, Double, Double, Double)? = None,
) -> Int32? {
  if !@UiCanvas.draw_batch_is_hdb1(hdb1) {
    return None
  }
  let count_u = apple_hdb_u32_le(hdb1, 4)
  if count_u > 1000000U {
    return None
  }
  let count = count_u.reinterpret_as_int()
  let n = hdb1.length()
  let batch = apple_scratch_batch.val
  batch.clear()
  let s = if scale > 0.0 { scale } else { 1.0 }
  if height > 0 {
    let ph = (height.to_double() * s).round().to_int().max(1).to_double()
    batch.translate(0.0, ph)
    batch.scale(s, -s)
  } else if s != 1.0 {
    batch.scale(s, s)
  }
  match repaint {
    Some((x, y, w, h)) => {
      batch.save()
      batch.clip_rect(x, y, w, h)
      batch.clear_rect(x, y, w, h)
    }
    None => ()
  }
  let mut pos = 8
  let mut total = 0
  let mut in_session = false
  let mut max_bytes = batch.byte_len()
  let abort_clean = fn() -> Int32? {
    max_bytes = max_bytes.max(batch.byte_len())
    batch.clear()
    if in_session {
      @CoreGraphics.cg_context_replay_end(ctx)
    }
    apple_scratch_stops.clear()
    apple_scratch_dash.clear()
    if max_bytes > 524288 {
      apple_scratch_batch.val = @CoreGraphics.CGDrawBatch::new(capacity=4096)
    }
    None
  }
  for _ in 0..<count {
    if pos >= n {
      return abort_clean()
    }
    let op = hdb1[pos]
    pos += 1
    if op == @UiCanvas.DRAW_BATCH_OP_SAVE {
      batch.save()
    } else if op == @UiCanvas.DRAW_BATCH_OP_RESTORE {
      batch.restore()
    } else if op == @UiCanvas.DRAW_BATCH_OP_TRANSLATE {
      if pos + 8 > n {
        return abort_clean()
      }
      batch.translate(
        apple_hdb_f32_le(hdb1, pos),
        apple_hdb_f32_le(hdb1, pos + 4),
      )
      pos += 8
    } else if op == @UiCanvas.DRAW_BATCH_OP_SCALE {
      if pos + 8 > n {
        return abort_clean()
      }
      batch.scale(apple_hdb_f32_le(hdb1, pos), apple_hdb_f32_le(hdb1, pos + 4))
      pos += 8
    } else if op == @UiCanvas.DRAW_BATCH_OP_ROTATE {
      if pos + 4 > n {
        return abort_clean()
      }
      batch.rotate(apple_hdb_f32_le(hdb1, pos))
      pos += 4
    } else if op == @UiCanvas.DRAW_BATCH_OP_SET_ALPHA {
      if pos + 4 > n {
        return abort_clean()
      }
      batch.set_alpha(apple_hdb_f32_le(hdb1, pos))
      pos += 4
    } else if op == @UiCanvas.DRAW_BATCH_OP_CLIP_RECT {
      if pos + 16 > n {
        return abort_clean()
      }
      batch.clip_rect(
        apple_hdb_f32_le(hdb1, pos),
        apple_hdb_f32_le(hdb1, pos + 4),
        apple_hdb_f32_le(hdb1, pos + 8),
        apple_hdb_f32_le(hdb1, pos + 12),
      )
      pos += 16
    } else if op == @UiCanvas.DRAW_BATCH_OP_CLIP_ROUND_RECT {
      if pos + 24 > n {
        return abort_clean()
      }
      batch.clip_rounded_rect(
        apple_hdb_f32_le(hdb1, pos),
        apple_hdb_f32_le(hdb1, pos + 4),
        apple_hdb_f32_le(hdb1, pos + 8),
        apple_hdb_f32_le(hdb1, pos + 12),
        apple_hdb_f32_le(hdb1, pos + 16),
        apple_hdb_f32_le(hdb1, pos + 20),
      )
      pos += 24
    } else if op == @UiCanvas.DRAW_BATCH_OP_CLEAR_RECT {
      if pos + 16 > n {
        return abort_clean()
      }
      batch.clear_rect(
        apple_hdb_f32_le(hdb1, pos),
        apple_hdb_f32_le(hdb1, pos + 4),
        apple_hdb_f32_le(hdb1, pos + 8),
        apple_hdb_f32_le(hdb1, pos + 12),
      )
      pos += 16
    } else if op == @UiCanvas.DRAW_BATCH_OP_FILL_RECT {
      if pos + 32 > n {
        return abort_clean()
      }
      batch.fill_rect(
        apple_hdb_f32_le(hdb1, pos),
        apple_hdb_f32_le(hdb1, pos + 4),
        apple_hdb_f32_le(hdb1, pos + 8),
        apple_hdb_f32_le(hdb1, pos + 12),
        apple_hdb_f32_le(hdb1, pos + 16),
        apple_hdb_f32_le(hdb1, pos + 20),
        apple_hdb_f32_le(hdb1, pos + 24),
        apple_hdb_f32_le(hdb1, pos + 28),
      )
      pos += 32
    } else if op == @UiCanvas.DRAW_BATCH_OP_STROKE_RECT {
      if pos + 36 > n {
        return abort_clean()
      }
      batch.stroke_rect(
        apple_hdb_f32_le(hdb1, pos),
        apple_hdb_f32_le(hdb1, pos + 4),
        apple_hdb_f32_le(hdb1, pos + 8),
        apple_hdb_f32_le(hdb1, pos + 12),
        apple_hdb_f32_le(hdb1, pos + 16),
        apple_hdb_f32_le(hdb1, pos + 20),
        apple_hdb_f32_le(hdb1, pos + 24),
        apple_hdb_f32_le(hdb1, pos + 28),
        apple_hdb_f32_le(hdb1, pos + 32),
      )
      pos += 36
    } else if op == @UiCanvas.DRAW_BATCH_OP_FILL_ROUND_RECT {
      if pos + 40 > n {
        return abort_clean()
      }
      batch.fill_rounded_rect(
        apple_hdb_f32_le(hdb1, pos),
        apple_hdb_f32_le(hdb1, pos + 4),
        apple_hdb_f32_le(hdb1, pos + 8),
        apple_hdb_f32_le(hdb1, pos + 12),
        apple_hdb_f32_le(hdb1, pos + 16),
        apple_hdb_f32_le(hdb1, pos + 20),
        apple_hdb_f32_le(hdb1, pos + 24),
        apple_hdb_f32_le(hdb1, pos + 28),
        apple_hdb_f32_le(hdb1, pos + 32),
        apple_hdb_f32_le(hdb1, pos + 36),
      )
      pos += 40
    } else if op == @UiCanvas.DRAW_BATCH_OP_STROKE_ROUND_RECT {
      if pos + 44 > n {
        return abort_clean()
      }
      batch.stroke_rounded_rect(
        apple_hdb_f32_le(hdb1, pos),
        apple_hdb_f32_le(hdb1, pos + 4),
        apple_hdb_f32_le(hdb1, pos + 8),
        apple_hdb_f32_le(hdb1, pos + 12),
        apple_hdb_f32_le(hdb1, pos + 16),
        apple_hdb_f32_le(hdb1, pos + 20),
        apple_hdb_f32_le(hdb1, pos + 24),
        apple_hdb_f32_le(hdb1, pos + 28),
        apple_hdb_f32_le(hdb1, pos + 32),
        apple_hdb_f32_le(hdb1, pos + 36),
        apple_hdb_f32_le(hdb1, pos + 40),
      )
      pos += 44
    } else if op == @UiCanvas.DRAW_BATCH_OP_DRAW_LINE {
      if pos + 36 > n {
        return abort_clean()
      }
      batch.draw_line(
        apple_hdb_f32_le(hdb1, pos),
        apple_hdb_f32_le(hdb1, pos + 4),
        apple_hdb_f32_le(hdb1, pos + 8),
        apple_hdb_f32_le(hdb1, pos + 12),
        apple_hdb_f32_le(hdb1, pos + 16),
        apple_hdb_f32_le(hdb1, pos + 20),
        apple_hdb_f32_le(hdb1, pos + 24),
        apple_hdb_f32_le(hdb1, pos + 28),
        apple_hdb_f32_le(hdb1, pos + 32),
      )
      pos += 36
    } else if op == @UiCanvas.DRAW_BATCH_OP_FILL_CIRCLE {
      if pos + 28 > n {
        return abort_clean()
      }
      batch.fill_circle(
        apple_hdb_f32_le(hdb1, pos),
        apple_hdb_f32_le(hdb1, pos + 4),
        apple_hdb_f32_le(hdb1, pos + 8),
        apple_hdb_f32_le(hdb1, pos + 12),
        apple_hdb_f32_le(hdb1, pos + 16),
        apple_hdb_f32_le(hdb1, pos + 20),
        apple_hdb_f32_le(hdb1, pos + 24),
      )
      pos += 28
    } else if op == @UiCanvas.DRAW_BATCH_OP_STROKE_CIRCLE {
      if pos + 32 > n {
        return abort_clean()
      }
      batch.stroke_circle(
        apple_hdb_f32_le(hdb1, pos),
        apple_hdb_f32_le(hdb1, pos + 4),
        apple_hdb_f32_le(hdb1, pos + 8),
        apple_hdb_f32_le(hdb1, pos + 12),
        apple_hdb_f32_le(hdb1, pos + 16),
        apple_hdb_f32_le(hdb1, pos + 20),
        apple_hdb_f32_le(hdb1, pos + 24),
        apple_hdb_f32_le(hdb1, pos + 28),
      )
      pos += 32
    } else if op == @UiCanvas.DRAW_BATCH_OP_DRAW_ARC {
      if pos + 41 > n {
        return abort_clean()
      }
      let flags = hdb1[pos + 40].to_int()
      apple_append_arc_to_cg_batch(
        batch,
        apple_hdb_f32_le(hdb1, pos),
        apple_hdb_f32_le(hdb1, pos + 4),
        apple_hdb_f32_le(hdb1, pos + 8),
        apple_hdb_f32_le(hdb1, pos + 12),
        apple_hdb_f32_le(hdb1, pos + 16),
        apple_hdb_f32_le(hdb1, pos + 20),
        apple_hdb_f32_le(hdb1, pos + 24),
        apple_hdb_f32_le(hdb1, pos + 28),
        apple_hdb_f32_le(hdb1, pos + 32),
        apple_hdb_f32_le(hdb1, pos + 36),
        (flags & 1) != 0,
        (flags & 2) != 0,
      )
      pos += 41
    } else if op == @UiCanvas.DRAW_BATCH_OP_DRAW_TEXT {
      if pos + 35 > n {
        return abort_clean()
      }
      let x = apple_hdb_f32_le(hdb1, pos)
      let y = apple_hdb_f32_le(hdb1, pos + 4)
      let font_size = apple_hdb_f32_le(hdb1, pos + 8)
      let r = apple_hdb_f32_le(hdb1, pos + 12)
      let g = apple_hdb_f32_le(hdb1, pos + 16)
      let b = apple_hdb_f32_le(hdb1, pos + 20)
      let a = apple_hdb_f32_le(hdb1, pos + 24)
      let weight = apple_hdb_u16_le(hdb1, pos + 28)
      let align : @UiCanvas.TextAlign = match hdb1[pos + 30].to_int() {
        1 => Center
        2 => Right
        _ => Left
      }
      let utf8_len_u = apple_hdb_u32_le(hdb1, pos + 31)
      pos += 35
      let utf8_len_64 = utf8_len_u.to_int64()
      if utf8_len_64 < 0L || pos.to_int64() + utf8_len_64 > n.to_int64() {
        return abort_clean()
      }
      let utf8_len = utf8_len_u.reinterpret_as_int()
      guard apple_hdb_utf8(hdb1, pos, utf8_len) is Some(text) else {
        return abort_clean()
      }
      pos += utf8_len
      if repaint is Some(rect) &&
        !apple_text_may_reach(rect, text, x, y, font_size) {
        continue
      }
      in_session = true
      max_bytes = max_bytes.max(batch.byte_len())
      total += apple_flush_cg_batch(batch, ctx, session=true)
      apple_cg_draw_text_at(
        ctx,
        text,
        x,
        y,
        font_size,
        weight,
        r,
        g,
        b,
        a,
        default_apple_ct_font,
        align~,
      )
      total += 1
    } else if op == @UiCanvas.DRAW_BATCH_OP_DRAW_BITMAP_RGBA {
      if pos + 33 > n {
        return abort_clean()
      }
      let dx = apple_hdb_f32_le(hdb1, pos)
      let dy = apple_hdb_f32_le(hdb1, pos + 4)
      let dw = apple_hdb_f32_le(hdb1, pos + 8)
      let dh = apple_hdb_f32_le(hdb1, pos + 12)
      let iw = apple_hdb_u32_le(hdb1, pos + 20).reinterpret_as_int()
      let ih = apple_hdb_u32_le(hdb1, pos + 24).reinterpret_as_int()
      let premul = (hdb1[pos + 28].to_int() & 1) != 0
      let byte_len_u = apple_hdb_u32_le(hdb1, pos + 29)
      pos += 33
      let byte_len_64 = byte_len_u.to_int64()
      if iw <= 0 ||
        ih <= 0 ||
        byte_len_64 > 2147483647L ||
        byte_len_64 / 4L / iw.to_int64() < ih.to_int64() ||
        pos.to_int64() + byte_len_64 > n.to_int64() {
        return abort_clean()
      }
      let byte_len = byte_len_u.reinterpret_as_int()
      let pix = Bytes::makei(byte_len, fn(idx) { hdb1[pos + idx] })
      pos += byte_len
      batch.save()
      batch.translate(dx, dy + dh)
      batch.scale(1.0, -1.0)
      batch.blit_rgba8(
        0.0,
        0.0,
        dw,
        dh,
        iw,
        ih,
        pix,
        premultiplied=premul,
        srgb=true,
      )
      batch.restore()
    } else if op == @UiCanvas.DRAW_BATCH_OP_FILL_PATH {
      if pos >= n {
        return abort_clean()
      }
      let even_odd = hdb1[pos].to_int() == 1
      pos += 1
      guard apple_hdb_read_paint(hdb1, pos, n) is Some((paint, next_pos)) else {
        return abort_clean()
      }
      guard apple_hdb_stream_path(batch, hdb1, next_pos, n) is Some(after_path) else {
        return abort_clean()
      }
      batch.fill_path(paint, even_odd~)
      pos = after_path
    } else if op == @UiCanvas.DRAW_BATCH_OP_STROKE_PATH {
      if pos + 16 > n {
        return abort_clean()
      }
      let width = apple_hdb_f32_le(hdb1, pos)
      let cap : @CoreGraphics.CGBatchLineCap = match hdb1[pos + 4].to_int() {
        1 => Round
        2 => Square
        _ => Butt
      }
      let join : @CoreGraphics.CGBatchLineJoin = match hdb1[pos + 5].to_int() {
        1 => Round
        2 => Bevel
        _ => Miter
      }
      let miter_limit = apple_hdb_f32_le(hdb1, pos + 6)
      let dash_offset = apple_hdb_f32_le(hdb1, pos + 10)
      let nd = apple_hdb_u16_le(hdb1, pos + 14)
      pos += 16
      if nd < 0 || pos + nd * 4 > n {
        return abort_clean()
      }
      apple_scratch_dash.clear()
      for _ in 0..<nd {
        apple_scratch_dash.push(apple_hdb_f32_le(hdb1, pos))
        pos += 4
      }
      guard apple_hdb_read_paint(hdb1, pos, n) is Some((paint, next_pos)) else {
        return abort_clean()
      }
      guard apple_hdb_stream_path(batch, hdb1, next_pos, n) is Some(after_path) else {
        return abort_clean()
      }
      batch.stroke_path(
        paint,
        line_width=width,
        cap~,
        join~,
        miter_limit~,
        dash=apple_scratch_dash,
        dash_offset~,
      )
      pos = after_path
    } else if op == @UiCanvas.DRAW_BATCH_OP_FILL_BAND {
      if pos + 12 > n {
        return abort_clean()
      }
      let x0 = apple_hdb_f32_le(hdb1, pos)
      let dx = apple_hdb_f32_le(hdb1, pos + 4)
      let nu = apple_hdb_u32_le(hdb1, pos + 8)
      pos += 12
      if nu > 4000000U {
        return abort_clean()
      }
      let bn = nu.reinterpret_as_int()
      if bn.to_int64() * 8L > (n - pos).to_int64() {
        return abort_clean()
      }
      let tops_off = pos
      let bots_off = pos + bn * 4
      pos += bn * 8
      guard apple_hdb_read_paint(hdb1, pos, n) is Some((paint, next_pos)) else {
        return abort_clean()
      }
      if bn >= 2 {
        batch.fill_band_f32_bytes(x0, dx, bn, hdb1, tops_off, bots_off, paint)
      }
      pos = next_pos
    } else {
      return abort_clean()
    }
  }
  if pos != n {
    return abort_clean()
  }
  if repaint is Some(_) {
    batch.restore()
  }
  max_bytes = max_bytes.max(batch.byte_len())
  total += apple_flush_cg_batch(batch, ctx, session=in_session)
  if in_session {
    @CoreGraphics.cg_context_replay_end(ctx)
  }
  apple_scratch_stops.clear()
  apple_scratch_dash.clear()
  if max_bytes > 524288 {
    apple_scratch_batch.val = @CoreGraphics.CGDrawBatch::new(capacity=4096)
  }
  Some(total)
}

///|
/// Rasterize canonical `"HDB1"` bytes into an offscreen premultiplied sRGB
/// `CGBitmapContext` and return `(executed_ops, rgba8_bytes)`.
pub fn render_hdb1_to_rgba(
  width : Int32,
  height : Int32,
  hdb1 : Bytes,
  scale~ : Double = 1.0,
) -> (Int32, Bytes)? {
  if width <= 0 || height <= 0 || !@UiCanvas.draw_batch_is_hdb1(hdb1) {
    return None
  }
  let s = if scale > 0.0 { scale } else { 1.0 }
  let pw = (width.to_double() * s).round().to_int().max(1)
  let ph = (height.to_double() * s).round().to_int().max(1)
  let ctx = match
    @CoreGraphics.cg_bitmap_context_rgba8_srgb(pw, ph, premultiplied=true) {
    Some(c) => c
    None => return None
  }
  let executed = match
    ctx.with_raw(fn(raw) {
      replay_hdb1_bytes_on_cg_context(raw, height, hdb1, scale=s)
    }) {
    Some(n) => n
    None => {
      ctx.release()
      return None
    }
  }
  let rgba = match ctx.with_raw(fn(raw) { raw.read_rgba8() }) {
    Some((_, _, pix)) => Some(pix)
    None => None
  }
  ctx.release()
  match rgba {
    Some(pix) => Some((executed, pix))
    None => None
  }
}

///|
/// Rasterize canonical `"HDB1"` bytes into `(executed_ops, retained_CGImage)`
/// backed by native little-endian `BGRA8888` in sRGB (`kCGColorSpaceSRGB`).
///
/// With `base` (the previous frame, same pixel size) and `repaint` (a rect
/// in device pixels, see `@UiCanvas.CanvasDamage::repaint_rect`) the image
/// starts as a copy of `base` and only `repaint` is redrawn.
pub fn render_hdb1_to_cg_image(
  width : Int32,
  height : Int32,
  hdb1 : Bytes,
  scale~ : Double = 1.0,
  base~ : @Objc2Runtime.CFRetained[@CoreGraphics.CGImage]? = None,
  repaint~ : (Int32, Int32, Int32, Int32)? = None,
) -> (Int32, @Objc2Runtime.CFRetained[@CoreGraphics.CGImage])? {
  if width <= 0 || height <= 0 || !@UiCanvas.draw_batch_is_hdb1(hdb1) {
    return None
  }
  let s = if scale > 0.0 { scale } else { 1.0 }
  let pw = (width.to_double() * s).round().to_int().max(1)
  let ph = (height.to_double() * s).round().to_int().max(1)
  let mut executed = 0
  let ok : Ref[Bool] = { val: true, }
  // The image takes over the bitmap: no per-frame copy of the canvas.
  let (base, repaint) = match (base, repaint) {
    (Some(img), Some((x, y, w, h))) =>
      (
        Some(img),
        Some(
          (
            x.to_double() / s,
            y.to_double() / s,
            w.to_double() / s,
            h.to_double() / s,
          ),
        ),
      )
    _ => (None, None)
  }
  let cg_opt = @CoreGraphics.cg_render_bgra8_image(
    pw,
    ph,
    fn(raw) {
      match
        replay_hdb1_bytes_on_cg_context(raw, height, hdb1, scale=s, repaint~) {
        Some(n) => executed = n
        None => ok.val = false
      }
    },
    base~,
  )
  match cg_opt {
    Some(cg) =>
      if ok.val {
        Some((executed, cg))
      } else {
        cg.release()
        None
      }
    None => None
  }
}

///|
fn hdb1_starts_with_opaque_full_fill(
  hdb1 : Bytes,
  width : Double,
  height : Double,
  scale : Double,
  surf_w : Double,
  surf_h : Double,
) -> Bool {
  if surf_w <= 0.0 ||
    surf_h <= 0.0 ||
    scale <= 0.0 ||
    scale.is_nan() ||
    scale.is_inf() ||
    width.is_nan() ||
    width.is_inf() ||
    height.is_nan() ||
    height.is_inf() ||
    width <= 0.0 ||
    height <= 0.0 {
    return false
  }
  if hdb1.length() < 41 || !@UiCanvas.draw_batch_is_hdb1(hdb1) {
    return false
  }
  if apple_hdb_u32_le(hdb1, 4) < 1U ||
    hdb1[8] != @UiCanvas.DRAW_BATCH_OP_FILL_RECT {
    return false
  }
  let x = apple_hdb_f32_le(hdb1, 9)
  let y = apple_hdb_f32_le(hdb1, 13)
  let w = apple_hdb_f32_le(hdb1, 17)
  let h = apple_hdb_f32_le(hdb1, 21)
  let r = apple_hdb_f32_le(hdb1, 25)
  let g = apple_hdb_f32_le(hdb1, 29)
  let b = apple_hdb_f32_le(hdb1, 33)
  let a = apple_hdb_f32_le(hdb1, 37)
  let finite = fn(v : Double) { !v.is_nan() && !v.is_inf() }
  if !finite(x) ||
    !finite(y) ||
    !finite(w) ||
    !finite(h) ||
    !finite(r) ||
    !finite(g) ||
    !finite(b) ||
    !finite(a) ||
    w <= 0.0 ||
    h <= 0.0 ||
    a < 1.0 {
    return false
  }
  let ph = (height * scale).round().to_int().max(1).to_double()
  let px0 = x * scale
  let px1 = (x + w) * scale
  let py_top = ph - (y + h) * scale
  let py_bot = ph - y * scale
  px0 <= 0.0 && py_top <= 0.0 && px1 >= surf_w && py_bot >= surf_h
}

///|
/// Rasterize canonical `"HDB1"` bytes directly into a pre-allocated sRGB BGRA8
/// `IOSurface` (`target`), streaming opcodes without allocating an intermediate
/// `DrawBatchCmd` array or `CGImage`.
///
/// When `copy_from` is `Some(prev)` and `repaint` is `Some((x, y, w, h))` in
/// device pixels, `prev`'s pixels are `memcpy`'d into `target` before only
/// `repaint` is redrawn.
pub fn render_hdb1_to_iosurface(
  width : Int32,
  height : Int32,
  hdb1 : Bytes,
  target : @Objc2Runtime.CFRetained[@IOSurface.IOSurface],
  scale~ : Double = 1.0,
  copy_from~ : @Objc2Runtime.CFRetained[@IOSurface.IOSurface]? = None,
  repaint~ : (Int32, Int32, Int32, Int32)? = None,
) -> Int32? {
  if width <= 0 || height <= 0 || !@UiCanvas.draw_batch_is_hdb1(hdb1) {
    return None
  }
  let s = if scale > 0.0 { scale } else { 1.0 }
  let (copy_from, repaint) = match (copy_from, repaint) {
    (Some(prev), Some((x, y, w, h))) =>
      (
        Some(prev),
        Some(
          (
            x.to_double() / s,
            y.to_double() / s,
            w.to_double() / s,
            h.to_double() / s,
          ),
        ),
      )
    _ => (None, None)
  }
  let (surf_w, surf_h) = target.with_raw(fn(raw) {
    (raw.width().to_double(), raw.height().to_double())
  })
  let mut executed = 0
  let ok : Ref[Bool] = { val: true, }
  let locked = @CoreGraphics.cg_render_into_iosurface(
    target,
    fn(raw) {
      match
        replay_hdb1_bytes_on_cg_context(raw, height, hdb1, scale=s, repaint~) {
        Some(n) => executed = n
        None => ok.val = false
      }
    },
    clear=copy_from is None &&
      !hdb1_starts_with_opaque_full_fill(
        hdb1,
        width.to_double(),
        height.to_double(),
        scale,
        surf_w,
        surf_h,
      ),
    copy_from~,
  )
  if locked && ok.val {
    Some(executed)
  } else {
    None
  }
}
