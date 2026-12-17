///|
/// Android 2D Canvas (`ui:custom:canvas`): a zero-Java drawing `View`
/// (`View::new_draw_host`) whose `onDraw` replays the node's canonical
/// `"HDB1"` batch (`batch` prop or `set_batch` command) with
/// `android.graphics.Canvas` calls in logical points (the canvas is scaled by
/// the display density first), or paints its `rgba` pixels. With
/// `input_enabled` its touch, hover and scroll events feed a
/// `@UiHostCore.InputStream`, as on the other hosts: one finger drags
/// (`Down` / `Move` / `Up`, leaving with the finger), two fingers pinch
/// (`Magnify`), a mouse hovers and wheels. Registered with the system views
/// by `AndroidSurface::new`; a session `define_view("canvas", …)` wins.

///|
const ANDROID_CANVAS_PI : Double = 3.141592653589793

///|
/// Wheel notch (one `AXIS_VSCROLL` unit) in points.
const ANDROID_WHEEL_NOTCH : Double = 48.0

///|
/// Distance (points) a touch travels before its drag direction decides
/// whether the canvas claims it.
const ANDROID_TOUCH_SLOP : Double = 8.0

///|
priv struct AndroidCanvasState {
  view : @AndroidView.View
  mut density : Double
  mut last_batch : Bytes?
  mut cmds : Array[@UiCanvas.DrawBatchCmd]?
  mut rgba : Bytes?
  mut rgba_w : Int32
  mut rgba_h : Int32
  mut rgba_bitmap : @AndroidGraphics.Bitmap?
  mut prop_w : Double
  mut prop_h : Double
  mut layout_w : Double
  mut layout_h : Double
  mut dirty : Bool
  mut last_ops : Int32
  mut renders : Int32
  mut emit : ((@UiHostCore.HostEvent) -> Unit)?
  mut resize_enabled : Bool
  // Input
  mut input : @UiHostCore.InputStream?
  mut input_enabled : Bool
  mut wheel : @UiHostCore.WheelCapture
  mut listening : Bool
  mut pinching : Bool
  mut pinch_dist : Double
  // Touch-drag claim (see `on_touch`)
  mut down_x : Double
  mut down_y : Double
  mut claim_decided : Bool
}

///|
fn AndroidCanvasState::size(self : AndroidCanvasState) -> (Double, Double) {
  @UiCanvas.canvas_effective_size(
    self.layout_w,
    self.layout_h,
    self.prop_w,
    self.prop_h,
  )
}

///|
fn AndroidCanvasState::invalidate(self : AndroidCanvasState) -> Unit {
  self.dirty = true
  self.view.invalidate()
}

///|
/// Packed `0xAARRGGBB` from unit channels.
fn android_canvas_argb(r : Double, g : Double, b : Double, a : Double) -> Int32 {
  fn ch(v : Double) -> Int32 {
    (v.max(0.0).min(1.0) * 255.0 + 0.5).to_int()
  }
  (ch(a) << 24) | (ch(r) << 16) | (ch(g) << 8) | ch(b)
}

///|
fn android_canvas_f(v : Double) -> Float {
  Float::from_double(v)
}

///|
fn android_canvas_path(
  verbs : ArrayView[@UiCanvas.PathVerb],
) -> @AndroidGraphics.Path {
  let p = @AndroidGraphics.Path::new()
  for v in verbs {
    match v {
      MoveTo(x, y) => p.move_to(x |> android_canvas_f, y |> android_canvas_f)
      LineTo(x, y) => p.line_to(x |> android_canvas_f, y |> android_canvas_f)
      QuadTo(cx, cy, x, y) =>
        p.quad_to(
          cx |> android_canvas_f,
          cy |> android_canvas_f,
          x |> android_canvas_f,
          y |> android_canvas_f,
        )
      CubicTo(c1x, c1y, c2x, c2y, x, y) =>
        p.cubic_to(
          c1x |> android_canvas_f,
          c1y |> android_canvas_f,
          c2x |> android_canvas_f,
          c2y |> android_canvas_f,
          x |> android_canvas_f,
          y |> android_canvas_f,
        )
      Close => p.close()
    }
  }
  p
}

///|
/// A fresh anti-aliased `Paint` for `paint` (solid colour or linear
/// gradient), its alpha multiplied by `ga`.
fn android_canvas_paint(
  paint : @UiCanvas.CanvasPaint,
  ga : Double,
) -> @AndroidGraphics.Paint {
  let p = @AndroidGraphics.Paint::new()
  p.set_anti_alias(true)
  match paint {
    Solid(r, g, b, a) => p.set_color(android_canvas_argb(r, g, b, a * ga))
    LinearGradient(x0, y0, x1, y1, stops) => {
      let n = stops.length()
      if n == 0 {
        return p
      }
      let first = stops[0]
      p.set_color(android_canvas_argb(first.r, first.g, first.b, first.a * ga))
      if n < 2 {
        return p
      }
      let colors = FixedArray::make(n, 0)
      let offsets : FixedArray[Float] = FixedArray::make(n, 0.0)
      for i, s in stops {
        colors[i] = android_canvas_argb(s.r, s.g, s.b, s.a * ga)
        offsets[i] = s.offset.max(0.0).min(1.0) |> android_canvas_f
      }
      match
        (
          @JniRuntime.JIntArray::from_array(colors),
          @JniRuntime.JFloatArray::from_array(offsets),
        ) {
        (Some(ca), Some(oa)) =>
          ignore(
            p.set_shader(
              @AndroidGraphics.LinearGradient::new(
                x0 |> android_canvas_f,
                y0 |> android_canvas_f,
                x1 |> android_canvas_f,
                y1 |> android_canvas_f,
                ca,
                Some(oa),
                @AndroidGraphics.Shader_TileMode::get_clamp(),
              ),
            ),
          )
        _ => ()
      }
    }
  }
  p
}

///|
/// An `ARGB_8888` bitmap of `iw` x `ih` RGBA8 pixels (`premultiplied`
/// input is un-premultiplied: `Bitmap.createBitmap(int[])` takes straight
/// colours).
fn android_canvas_bitmap(
  pix : Bytes,
  iw : Int32,
  ih : Int32,
  premultiplied : Bool,
) -> @AndroidGraphics.Bitmap? {
  let n = iw * ih
  if iw <= 0 || ih <= 0 || pix.length() < n * 4 {
    return None
  }
  let px = FixedArray::make(n, 0)
  for i in 0..<n {
    let o = i * 4
    let a = pix[o + 3].to_int()
    let mut r = pix[o].to_int()
    let mut g = pix[o + 1].to_int()
    let mut b = pix[o + 2].to_int()
    if premultiplied && a > 0 && a < 255 {
      r = (r * 255 / a).min(255)
      g = (g * 255 / a).min(255)
      b = (b * 255 / a).min(255)
    }
    px[i] = (a << 24) | (r << 16) | (g << 8) | b
  }
  @JniRuntime.JIntArray::from_array(px).map(fn(arr) {
    @AndroidGraphics.Bitmap::create_bitmap_array_int_int_int_config(
      arr,
      iw,
      ih,
      @AndroidGraphics.Bitmap_Config::get_argb_8888(),
    )
  })
}

///|
fn android_canvas_draw_bitmap(
  canvas : @AndroidGraphics.Canvas,
  bmp : @AndroidGraphics.Bitmap,
  x : Double,
  y : Double,
  w : Double,
  h : Double,
  alpha : Double,
) -> Unit {
  let bp = @AndroidGraphics.Paint::new()
  bp.set_filter_bitmap(true)
  bp.set_alpha((alpha.max(0.0).min(1.0) * 255.0 + 0.5).to_int())
  let no_src : @AndroidGraphics.Rect? = None
  canvas.draw_bitmap_rect_rect_f_paint(
    bmp,
    no_src,
    @AndroidGraphics.RectF::new_float_float_float_float(
      x |> android_canvas_f,
      y |> android_canvas_f,
      (x + w) |> android_canvas_f,
      (y + h) |> android_canvas_f,
    ),
    Some(bp),
  )
}

///|
/// Sweep in degrees of a Canvas 2D `arc(a0, a1, ccw)` (radians).
fn android_canvas_arc_sweep(a0 : Double, a1 : Double, ccw : Bool) -> Double {
  let two_pi = ANDROID_CANVAS_PI * 2.0
  let d = if ccw { a0 - a1 } else { a1 - a0 }
  let s = if d >= two_pi {
    two_pi
  } else {
    let m = d - (d / two_pi).floor() * two_pi
    m
  }
  let deg = s * 180.0 / ANDROID_CANVAS_PI
  if ccw {
    -deg
  } else {
    deg
  }
}

///|
/// Replay decoded `"HDB1"` commands on `canvas` (logical points).
/// `SetAlpha` multiplies every later colour until the matching `Restore`.
/// `ClearRect` is skipped: a `View` starts every `onDraw` transparent, and
/// `PorterDuff.CLEAR` on a hardware canvas would also erase what lies
/// behind it. Returns the number of commands executed.
fn replay_hdb1_on_android(
  canvas : @AndroidGraphics.Canvas,
  cmds : Array[@UiCanvas.DrawBatchCmd],
) -> Int32 {
  let fill = @AndroidGraphics.Paint::new()
  fill.set_anti_alias(true)
  fill.set_style(@AndroidGraphics.Paint_Style::get_fill())
  let stroke = @AndroidGraphics.Paint::new()
  stroke.set_anti_alias(true)
  stroke.set_style(@AndroidGraphics.Paint_Style::get_stroke())
  let text = @AndroidGraphics.Paint::new()
  text.set_anti_alias(true)
  let regular = @AndroidGraphics.Typeface::get_default()
  let bold = @AndroidGraphics.Typeface::get_default_bold()
  let mut text_bold = false
  let alphas : Array[Double] = []
  let mut ga = 1.0
  let mut ops = 0
  let f = android_canvas_f
  for cmd in cmds {
    ops += 1
    match cmd {
      Save => {
        alphas.push(ga)
        ignore(canvas.save())
      }
      Restore => {
        ga = alphas.pop().unwrap_or(1.0)
        canvas.restore()
      }
      Translate(tx, ty) => canvas.translate(f(tx), f(ty))
      Scale(sx, sy) => canvas.scale(f(sx), f(sy))
      Rotate(ang) => canvas.rotate(f(ang * 180.0 / ANDROID_CANVAS_PI))
      SetAlpha(a) => ga = a.max(0.0).min(1.0)
      ClipRect(x, y, w, h) =>
        ignore(
          canvas.clip_rect_float_float_float_float(
            f(x),
            f(y),
            f(x + w),
            f(y + h),
          ),
        )
      ClipRoundRect(x, y, w, h, rx, ry) => {
        let p = @AndroidGraphics.Path::new()
        p.add_round_rect_float_float_float_float_float_float_direction(
          f(x),
          f(y),
          f(x + w),
          f(y + h),
          f(rx),
          f(ry),
          @AndroidGraphics.Path_Direction::get_cw(),
        )
        ignore(canvas.clip_path(p))
      }
      ClearRect(_, _, _, _) => ()
      FillRect(x, y, w, h, r, g, b, a) => {
        fill.set_color(android_canvas_argb(r, g, b, a * ga))
        canvas.draw_rect_float_float_float_float_paint(
          f(x),
          f(y),
          f(x + w),
          f(y + h),
          fill,
        )
      }
      StrokeRect(x, y, w, h, lw, r, g, b, a) => {
        stroke.set_color(android_canvas_argb(r, g, b, a * ga))
        stroke.set_stroke_width(f(lw))
        canvas.draw_rect_float_float_float_float_paint(
          f(x),
          f(y),
          f(x + w),
          f(y + h),
          stroke,
        )
      }
      FillRoundRect(x, y, w, h, rx, ry, r, g, b, a) => {
        fill.set_color(android_canvas_argb(r, g, b, a * ga))
        canvas.draw_round_rect_float_float_float_float_float_float_paint(
          f(x),
          f(y),
          f(x + w),
          f(y + h),
          f(rx),
          f(ry),
          fill,
        )
      }
      StrokeRoundRect(x, y, w, h, rx, ry, lw, r, g, b, a) => {
        stroke.set_color(android_canvas_argb(r, g, b, a * ga))
        stroke.set_stroke_width(f(lw))
        canvas.draw_round_rect_float_float_float_float_float_float_paint(
          f(x),
          f(y),
          f(x + w),
          f(y + h),
          f(rx),
          f(ry),
          stroke,
        )
      }
      DrawLine(x1, y1, x2, y2, lw, r, g, b, a) => {
        stroke.set_color(android_canvas_argb(r, g, b, a * ga))
        stroke.set_stroke_width(f(lw))
        canvas.draw_line(f(x1), f(y1), f(x2), f(y2), stroke)
      }
      FillCircle(cx, cy, rad, r, g, b, a) => {
        fill.set_color(android_canvas_argb(r, g, b, a * ga))
        canvas.draw_circle(f(cx), f(cy), f(rad), fill)
      }
      StrokeCircle(cx, cy, rad, lw, r, g, b, a) => {
        stroke.set_color(android_canvas_argb(r, g, b, a * ga))
        stroke.set_stroke_width(f(lw))
        canvas.draw_circle(f(cx), f(cy), f(rad), stroke)
      }
      DrawArc(cx, cy, rad, a0, a1, lw, r, g, b, a, is_stroke, ccw) => {
        let p = if is_stroke {
          stroke.set_stroke_width(f(lw))
          stroke
        } else {
          fill
        }
        p.set_color(android_canvas_argb(r, g, b, a * ga))
        canvas.draw_arc_float_float_float_float_float_float_bool_paint(
          f(cx - rad),
          f(cy - rad),
          f(cx + rad),
          f(cy + rad),
          f(a0 * 180.0 / ANDROID_CANVAS_PI),
          f(android_canvas_arc_sweep(a0, a1, ccw)),
          false,
          p,
        )
      }
      DrawText(s, x, y, font_size, weight, align, r, g, b, a) =>
        if s != "" {
          text.set_text_size(f(if font_size > 0.0 { font_size } else { 14.0 }))
          let want_bold = weight >= 600
          if want_bold != text_bold {
            text_bold = want_bold
            match (if want_bold { bold } else { regular }) {
              Some(tf) => ignore(text.set_typeface(tf))
              None => text.set_fake_bold_text(want_bold)
            }
          }
          text.set_color(android_canvas_argb(r, g, b, a * ga))
          let x = match align {
            Left => x
            _ =>
              @UiCanvas.text_align_left(
                align,
                x,
                text.measure_text(s).to_double(),
              )
          }
          // `y` is the alphabetic baseline, as in Canvas 2D.
          canvas.draw_text(s, f(x), f(y), text)
        }
      FillPath(path, rule, paint) => {
        let p = android_canvas_path(path)
        p.set_fill_type(
          match rule {
            NonZero => @AndroidGraphics.Path_FillType::get_winding()
            EvenOdd => @AndroidGraphics.Path_FillType::get_even_odd()
          },
        )
        canvas.draw_path(p, android_canvas_paint(paint, ga))
      }
      FillBand(x0, dx, tops, bots, paint) =>
        canvas.draw_path(
          android_canvas_path(@UiCanvas.band_path(x0, dx, tops, bots)),
          android_canvas_paint(paint, ga),
        )
      StrokePath(path, st, paint) => {
        let sp = android_canvas_paint(paint, ga)
        sp.set_style(@AndroidGraphics.Paint_Style::get_stroke())
        sp.set_stroke_width(f(st.width))
        match st.cap {
          Butt => sp.set_stroke_cap(@AndroidGraphics.Paint_Cap::get_butt())
          Round => sp.set_stroke_cap(@AndroidGraphics.Paint_Cap::get_round())
          Square => sp.set_stroke_cap(@AndroidGraphics.Paint_Cap::get_square())
        }
        match st.join {
          Miter => sp.set_stroke_join(@AndroidGraphics.Paint_Join::get_miter())
          Round => sp.set_stroke_join(@AndroidGraphics.Paint_Join::get_round())
          Bevel => sp.set_stroke_join(@AndroidGraphics.Paint_Join::get_bevel())
        }
        if st.dash.length() >= 2 {
          let dash : FixedArray[Float] = FixedArray::make(
            st.dash.length() + st.dash.length() % 2,
            0.0,
          )
          for i in 0..<dash.length() {
            dash[i] = st.dash[i % st.dash.length()].max(0.0) |> android_canvas_f
          }
          match @JniRuntime.JFloatArray::from_array(dash) {
            Some(arr) =>
              ignore(
                sp.set_path_effect(
                  @AndroidGraphics.DashPathEffect::new(arr, f(st.dash_offset)),
                ),
              )
            None => ()
          }
        }
        canvas.draw_path(android_canvas_path(path), sp)
      }
      DrawBitmapRgba(dx, dy, dw, dh, iw, ih, pix, alpha, premul) =>
        if dw > 0.0 && dh > 0.0 {
          match android_canvas_bitmap(pix, iw, ih, premul) {
            Some(bmp) => {
              android_canvas_draw_bitmap(
                canvas,
                bmp,
                dx,
                dy,
                dw,
                dh,
                alpha * ga,
              )
              bmp.recycle()
            }
            None => ()
          }
        }
    }
  }
  ops
}

///|
/// Draw `st` into `canvas` (`w` x `h` device pixels).
fn android_canvas_draw(
  st : AndroidCanvasState,
  canvas : @AndroidGraphics.Canvas,
) -> Unit {
  let d = sanitize_density(st.density)
  let (w, h) = st.size()
  let mut ops = 0
  ignore(canvas.save())
  canvas.scale(d |> android_canvas_f, d |> android_canvas_f)
  match st.cmds {
    Some(cmds) => ops = replay_hdb1_on_android(canvas, cmds)
    None =>
      match st.rgba {
        Some(pix) => {
          if st.rgba_bitmap is None {
            let rw = if st.rgba_w > 0 { st.rgba_w } else { (w * d).to_int() }
            let rh = if st.rgba_h > 0 { st.rgba_h } else { (h * d).to_int() }
            st.rgba_bitmap = android_canvas_bitmap(pix, rw, rh, true)
          }
          match st.rgba_bitmap {
            Some(bmp) => {
              android_canvas_draw_bitmap(canvas, bmp, 0.0, 0.0, w, h, 1.0)
              ops = 1
            }
            None => ()
          }
        }
        None => ()
      }
  }
  canvas.restore()
  st.last_ops = ops
  st.renders += 1
  if st.dirty {
    st.dirty = false
    match st.emit {
      Some(emit) =>
        emit(
          Custom("rendered", [
            Num(ops.to_double()),
            Num((w * d).round()),
            Num((h * d).round()),
          ]),
        )
      None => ()
    }
  }
}

///|
fn AndroidCanvasState::set_batch(
  self : AndroidCanvasState,
  bs : Bytes,
) -> Int32 {
  self.last_batch = Some(bs)
  self.cmds = if @UiCanvas.draw_batch_is_visually_empty(bs) {
    None
  } else {
    @UiCanvas.draw_batch_decode(bs)
  }
  self.set_rgba(None)
  match self.cmds {
    Some(c) => c.length()
    None => 0
  }
}

///|
fn AndroidCanvasState::set_rgba(
  self : AndroidCanvasState,
  pix : Bytes?,
) -> Unit {
  match self.rgba_bitmap {
    Some(bmp) => bmp.recycle()
    None => ()
  }
  self.rgba_bitmap = None
  self.rgba = pix
}

///|
fn AndroidCanvasState::clear_content(self : AndroidCanvasState) -> Unit {
  self.last_batch = None
  self.cmds = None
  self.set_rgba(None)
}

///|
/// `KeyEvent` meta-state bits to modifiers.
fn android_input_mods(meta : Int32) -> @UiHostCore.InputModifiers {
  {
    shift: (meta & @AndroidView.KeyEvent_META_SHIFT_ON) != 0,
    control: (meta & @AndroidView.KeyEvent_META_CTRL_ON) != 0,
    alt: (meta & @AndroidView.KeyEvent_META_ALT_ON) != 0,
    meta: (meta & @AndroidView.KeyEvent_META_META_ON) != 0,
  }
}

///|
/// Wheel deltas in points (positive moves content right / down) from
/// `AXIS_HSCROLL` / `AXIS_VSCROLL` (positive = right / away from the user).
fn android_wheel_deltas(hscroll : Double, vscroll : Double) -> (Double, Double) {
  (-hscroll * ANDROID_WHEEL_NOTCH, vscroll * ANDROID_WHEEL_NOTCH)
}

///|
/// Centre and distance of the first two pointers, in points.
fn android_pinch(
  ev : @AndroidView.MotionEvent,
  d : Double,
) -> (Double, Double, Double) {
  let x0 = ev.get_x(0).to_double() / d
  let y0 = ev.get_y(0).to_double() / d
  let x1 = ev.get_x(1).to_double() / d
  let y1 = ev.get_y(1).to_double() / d
  let dx = x1 - x0
  let dy = y1 - y0
  ((x0 + x1) * 0.5, (y0 + y1) * 0.5, (dx * dx + dy * dy).sqrt())
}

///|
/// The stream's hit bounds follow the view's laid-out size.
fn AndroidCanvasState::sync_bounds(
  self : AndroidCanvasState,
  stream : @UiHostCore.InputStream,
) -> Unit {
  let d = sanitize_density(self.density)
  let w = self.view.width()
  let h = self.view.height()
  if w > 0 && h > 0 {
    stream.set_bounds(w.to_double() / d, h.to_double() / d)
  }
}

///|
/// DOM key name for an Android key code and the character it types (`0` =
/// none); `""` for keys without one.
fn android_key_name(code : Int32, ch : Int32) -> String {
  match code {
    19 => "ArrowUp"
    20 => "ArrowDown"
    21 => "ArrowLeft"
    22 => "ArrowRight"
    61 => "Tab"
    62 => " "
    66 | 160 => "Enter"
    67 => "Backspace"
    92 => "PageUp"
    93 => "PageDown"
    111 => "Escape"
    112 => "Delete"
    122 => "Home"
    123 => "End"
    57 | 58 => "Alt"
    59 | 60 => "Shift"
    113 | 114 => "Control"
    117 | 118 => "Meta"
    _ if code >= 131 && code <= 142 => "F\{code - 130}"
    _ =>
      if ch > 0 {
        match ch.to_char() {
          Some(c) => c.to_string()
          None => ""
        }
      } else {
        ""
      }
  }
}

///|
/// Keep the rest of this touch gesture from the enclosing scroll views.
fn AndroidCanvasState::claim_touch(self : AndroidCanvasState) -> Unit {
  self.claim_decided = true
  match self.view.parent() {
    Some(p) => p.request_disallow_intercept_touch_event(true)
    None => ()
  }
}

///|
/// Route a touch `MotionEvent` into `stream`; `true` keeps the gesture.
/// Drags follow `input_wheel`: the node claims a drag its wheel capture
/// would take (by default a mostly horizontal one) once it passes the touch
/// slop, so vertical swipes over a chart still scroll the page (the scroll
/// view intercepts them and the stream sees `Cancel`). Two fingers always
/// claim the gesture.
fn AndroidCanvasState::on_touch(
  self : AndroidCanvasState,
  stream : @UiHostCore.InputStream,
  ev : @AndroidView.MotionEvent,
) -> Bool {
  let d = sanitize_density(self.density)
  let act = ev.action_masked()
  let x = ev.x().to_double() / d
  let y = ev.y().to_double() / d
  let t = ev.event_time().to_double()
  let mods = android_input_mods(ev.meta_state())
  let finger = ev.get_tool_type(0) != @AndroidView.MotionEvent_TOOL_TYPE_MOUSE
  self.sync_bounds(stream)
  if act == @AndroidView.MotionEvent_ACTION_DOWN {
    if !finger {
      // A click focuses the node for keys, as on the desktop hosts.
      ignore(self.view.request_focus())
    }
    self.down_x = x
    self.down_y = y
    self.claim_decided = false
    if self.wheel == All {
      self.claim_touch()
    }
    let button = if (
        ev.button_state() & @AndroidView.MotionEvent_BUTTON_SECONDARY
      ) !=
      0 {
      1
    } else {
      0
    }
    stream.pointer(Down, x, y, mods~, time_ms=t, button~)
  } else if act == @AndroidView.MotionEvent_ACTION_MOVE {
    if self.pinching {
      if ev.pointer_count() >= 2 {
        let (cx, cy, dist) = android_pinch(ev, d)
        if self.pinch_dist > 0.0 && dist > 0.0 {
          stream.magnify(cx, cy, dist / self.pinch_dist - 1.0, time_ms=t)
        }
        self.pinch_dist = dist
      }
    } else {
      if !self.claim_decided {
        let dx = x - self.down_x
        let dy = y - self.down_y
        if dx * dx + dy * dy >= ANDROID_TOUCH_SLOP * ANDROID_TOUCH_SLOP {
          self.claim_decided = true
          if self.wheel.captures(dx, dy, mods) {
            self.claim_touch()
          }
        }
      }
      stream.pointer(Move, x, y, mods~, time_ms=t)
    }
  } else if act == @AndroidView.MotionEvent_ACTION_POINTER_DOWN {
    if !self.pinching && ev.pointer_count() == 2 {
      self.claim_touch()
      // A second finger turns the drag into a pinch.
      if stream.pressed() {
        stream.pointer(Cancel, x, y, mods~, time_ms=t)
      }
      let (cx, cy, dist) = android_pinch(ev, d)
      self.pinching = true
      self.pinch_dist = dist
      stream.magnify(cx, cy, 0.0, phase=Start, time_ms=t)
    }
  } else if act == @AndroidView.MotionEvent_ACTION_POINTER_UP {
    if self.pinching && ev.pointer_count() <= 2 {
      self.pinching = false
      stream.magnify(x, y, 0.0, phase=End, time_ms=t)
    }
  } else if act == @AndroidView.MotionEvent_ACTION_UP {
    if self.pinching {
      self.pinching = false
      stream.magnify(x, y, 0.0, phase=End, time_ms=t)
    } else {
      stream.pointer(Up, x, y, mods~, time_ms=t)
    }
    // Touches leave with the finger.
    if finger && !stream.pressed() {
      stream.pointer(Leave, x, y, mods~, time_ms=t)
    }
  } else if act == @AndroidView.MotionEvent_ACTION_CANCEL {
    if self.pinching {
      self.pinching = false
      stream.magnify(x, y, 0.0, phase=Cancel, time_ms=t)
    }
    stream.pointer(Cancel, x, y, mods~, time_ms=t)
    stream.pointer(Leave, x, y, mods~, time_ms=t)
  }
  true
}

///|
/// Attach the touch, hover and generic-motion (wheel) listeners once; they
/// do nothing while `input_enabled` is off.
fn AndroidCanvasState::listen(self : AndroidCanvasState) -> Unit {
  if self.listening {
    return
  }
  self.listening = true
  let active = fn() { if self.input_enabled { self.input } else { None } }
  try {
    let tl = @AndroidView.View_OnTouchListener::implement(fn(_v, ev_opt) {
      match (active(), ev_opt) {
        (Some(stream), Some(ev)) => self.on_touch(stream, ev)
        _ => false
      }
    })
    self.view.set_on_touch_listener(tl)
    let hl = @AndroidView.View_OnHoverListener::implement(fn(_v, ev_opt) {
      guard (active(), ev_opt) is (Some(stream), Some(ev)) else { return false }
      self.sync_bounds(stream)
      let d = sanitize_density(self.density)
      let x = ev.x().to_double() / d
      let y = ev.y().to_double() / d
      let t = ev.event_time().to_double()
      let mods = android_input_mods(ev.meta_state())
      let act = ev.action_masked()
      if act == @AndroidView.MotionEvent_ACTION_HOVER_ENTER {
        stream.pointer(Enter, x, y, mods~, time_ms=t)
      } else if act == @AndroidView.MotionEvent_ACTION_HOVER_MOVE {
        stream.pointer(Move, x, y, mods~, time_ms=t)
      } else if act == @AndroidView.MotionEvent_ACTION_HOVER_EXIT {
        stream.pointer(Leave, x, y, mods~, time_ms=t)
      } else {
        return false
      }
      true
    })
    self.view.set_on_hover_listener(hl)
    let gl = @AndroidView.View_OnGenericMotionListener::implement(fn(
      _v,
      ev_opt,
    ) {
      guard (active(), ev_opt) is (Some(stream), Some(ev)) else { return false }
      if ev.action_masked() != @AndroidView.MotionEvent_ACTION_SCROLL {
        return false
      }
      let d = sanitize_density(self.density)
      let (dx, dy) = android_wheel_deltas(
        ev.get_axis_value(@AndroidView.MotionEvent_AXIS_HSCROLL).to_double(),
        ev.get_axis_value(@AndroidView.MotionEvent_AXIS_VSCROLL).to_double(),
      )
      stream.wheel(
        ev.x().to_double() / d,
        ev.y().to_double() / d,
        dx,
        dy,
        mods=android_input_mods(ev.meta_state()),
        time_ms=ev.event_time().to_double(),
      )
    })
    self.view.set_on_generic_motion_listener(gl)
    let kl = @AndroidView.View_OnKeyListener::implement(fn(_v, code, ev_opt) {
      guard (active(), ev_opt) is (Some(stream), Some(ev)) else { return false }
      let act = ev.action()
      if act != @AndroidView.KeyEvent_ACTION_DOWN &&
        act != @AndroidView.KeyEvent_ACTION_UP {
        return false
      }
      let meta = ev.meta_state()
      let mods = android_input_mods(meta)
      // The character without Ctrl / Alt / Meta, as the DOM `key` reports.
      let name = android_key_name(
        code,
        ev.get_unicode_char(meta & @AndroidView.KeyEvent_META_SHIFT_ON),
      )
      let taken = stream.key(
        name,
        down=act == @AndroidView.KeyEvent_ACTION_DOWN,
        repeat=ev.repeat_count() > 0,
        mods~,
      )
      taken && @UiHostCore.input_key_moves_view(name, mods)
    })
    self.view.set_on_key_listener(kl)
    let fl = @AndroidView.View_OnFocusChangeListener::implement(fn(
      _v,
      has_focus,
    ) {
      match active() {
        Some(stream) => stream.focus(has_focus)
        None => ()
      }
    })
    self.view.set_on_focus_change_listener(fl)
  } catch {
    _ => ()
  }
}

///|
fn AndroidCanvasState::set_input_enabled(
  self : AndroidCanvasState,
  on : Bool,
) -> Unit {
  if on == self.input_enabled {
    return
  }
  self.input_enabled = on
  if on {
    if self.input is None {
      let stream = @UiHostCore.InputStream::new(fn(ev) {
        match self.emit {
          Some(emit) => emit(ev)
          None => ()
        }
      })
      stream.set_wheel_capture(self.wheel)
      let (w, h) = self.size()
      stream.set_bounds(w, h)
      self.input = Some(stream)
    }
    self.listen()
    self.view.set_focusable(true)
    self.view.set_focusable_in_touch_mode(true)
  } else {
    self.view.set_focusable_in_touch_mode(false)
    self.view.set_focusable(false)
    match self.input {
      Some(stream) => if stream.pressed() { stream.pointer(Cancel, 0.0, 0.0) }
      None => ()
    }
  }
}

///|
fn AndroidCanvasState::unlisten(self : AndroidCanvasState) -> Unit {
  if !self.listening {
    return
  }
  self.listening = false
  self.view.set_on_touch_listener(
    @AndroidView.View_OnTouchListener::from_jobject(@JniRuntime.null_object()),
  )
  self.view.set_on_hover_listener(
    @AndroidView.View_OnHoverListener::from_jobject(@JniRuntime.null_object()),
  )
  self.view.set_on_generic_motion_listener(
    @AndroidView.View_OnGenericMotionListener::from_jobject(
      @JniRuntime.null_object(),
    ),
  )
  self.view.set_on_key_listener(
    @AndroidView.View_OnKeyListener::from_jobject(@JniRuntime.null_object()),
  )
  self.view.set_on_focus_change_listener(
    @AndroidView.View_OnFocusChangeListener::from_jobject(
      @JniRuntime.null_object(),
    ),
  )
}

///|
/// The `ui:custom:canvas` host view spec (see the file comment).
fn AndroidSurface::make_android_canvas_spec(
  self : AndroidSurface,
) -> @UiHostCore.HostCustomViewSpec[Int32] {
  let states : Map[Int32, AndroidCanvasState] = Map([])
  @UiHostCore.HostCustomViewSpec::make(
    create=fn() {
      with_jni_frame(fn() {
        let cell : @ref.Ref[AndroidCanvasState?] = @ref.Ref(None)
        let view = @AndroidView.View::new_draw_host(self.activity, on_draw=fn(
          _v,
          canvas,
        ) {
          match cell.val {
            Some(st) => android_canvas_draw(st, canvas)
            None => ()
          }
        }) catch {
          _ => @AndroidView.View::new(self.activity)
        }
        let id = self.register_view(view)
        let st : AndroidCanvasState = {
          view,
          density: self.density,
          last_batch: None,
          cmds: None,
          rgba: None,
          rgba_w: 0,
          rgba_h: 0,
          rgba_bitmap: None,
          prop_w: 0.0,
          prop_h: 0.0,
          layout_w: 0.0,
          layout_h: 0.0,
          dirty: false,
          last_ops: 0,
          renders: 0,
          emit: None,
          resize_enabled: false,
          input: None,
          input_enabled: false,
          wheel: Horizontal,
          listening: false,
          pinching: false,
          pinch_dist: 0.0,
          down_x: 0.0,
          down_y: 0.0,
          claim_decided: false,
        }
        cell.val = Some(st)
        states[id] = st
        id
      })
    },
    attach=fn(id, emit) {
      match states.get(id) {
        Some(st) => st.emit = Some(emit)
        None => ()
      }
    },
    measure_leaf=fn(id, _aw, _ah) {
      match states.get(id) {
        Some(st) => (st.prop_w.max(0.0), st.prop_h.max(0.0))
        None => (0.0, 0.0)
      }
    },
    set_prop=fn(id, prop) {
      guard states.get(id) is Some(st) else { return }
      match prop {
        CustomProp("batch", Bytes(bs)) => {
          match (st.rgba, st.last_batch) {
            (None, Some(prev)) if physical_equal(prev, bs) => return
            (None, Some(prev)) if @UiCanvas.draw_batch_is_visually_empty(prev) &&
              @UiCanvas.draw_batch_is_visually_empty(bs) => {
              st.last_batch = Some(bs)
              st.cmds = None
              return
            }
            _ => ()
          }
          with_jni_frame(fn() {
            ignore(st.set_batch(bs))
            st.invalidate()
          })
          return
        }
        CustomProp("resize_enabled", Bool(on)) => {
          st.resize_enabled = on
          return
        }
        _ => ()
      }
      with_jni_frame(fn() {
        match prop {
          CustomProp("rgba", Bytes(bs)) => {
            st.last_batch = None
            st.cmds = None
            st.set_rgba(Some(bs))
          }
          CustomProp("rgba_width", Num(n)) => {
            st.rgba_w = n.to_int()
            st.set_rgba(st.rgba)
          }
          CustomProp("rgba_height", Num(n)) => {
            st.rgba_h = n.to_int()
            st.set_rgba(st.rgba)
          }
          Width(n) | CustomProp("width", Num(n)) => st.prop_w = n
          Height(n) | CustomProp("height", Num(n)) => st.prop_h = n
          CustomProp("clear", Bool(true)) => st.clear_content()
          CustomProp("input_enabled", Bool(on)) => {
            st.set_input_enabled(on)
            return
          }
          CustomProp("input_wheel", Str(raw)) => {
            st.wheel = @UiHostCore.WheelCapture::from_token(raw).unwrap_or(
              Horizontal,
            )
            match st.input {
              Some(stream) => stream.set_wheel_capture(st.wheel)
              None => ()
            }
            return
          }
          _ => return
        }
        st.invalidate()
      })
    },
    unset_prop=fn(id, key) {
      guard states.get(id) is Some(st) else { return }
      with_jni_frame(fn() {
        match key {
          "batch" => {
            st.last_batch = None
            st.cmds = None
          }
          "rgba" => st.set_rgba(None)
          "rgba_width" => st.rgba_w = 0
          "rgba_height" => st.rgba_h = 0
          "width" => st.prop_w = 0.0
          "height" => st.prop_h = 0.0
          "input_enabled" => {
            st.set_input_enabled(false)
            return
          }
          "resize_enabled" => {
            st.resize_enabled = false
            return
          }
          _ => return
        }
        st.invalidate()
      })
    },
    set_frame=fn(id, _x, _y, w, h) {
      guard states.get(id) is Some(st) else { return }
      st.density = self.density
      match st.input {
        Some(stream) => stream.set_bounds(w, h)
        None => ()
      }
      if st.layout_w != w || st.layout_h != h {
        st.layout_w = w
        st.layout_h = h
        with_jni_frame(fn() { st.invalidate() })
        if st.resize_enabled && w > 0.0 && h > 0.0 {
          match st.emit {
            Some(emit) => emit(Custom("resize", [Num(w), Num(h)]))
            None => ()
          }
        }
      }
    },
    run_command=fn(id, name, arg) {
      guard states.get(id) is Some(st) else {
        return Err("canvas node not found: \{id}")
      }
      match (name, arg) {
        ("set_batch", Bytes(bs)) => {
          let n = st.set_batch(bs)
          with_jni_frame(fn() { st.invalidate() })
          Ok(Num(n.to_double()))
        }
        ("flush", _) => {
          if st.dirty {
            with_jni_frame(fn() { st.view.invalidate() })
          }
          Ok(Num(st.last_ops.to_double()))
        }
        ("clear", _) => {
          st.clear_content()
          st.last_ops = 0
          with_jni_frame(fn() { st.invalidate() })
          Ok(Bool(true))
        }
        ("stats", _) => {
          let (w, h) = st.size()
          Ok(
            Str(
              @UiCanvas.canvas_stats_json(
                "android-canvas",
                w,
                h,
                sanitize_density(st.density),
                st.last_ops,
                st.renders,
              ),
            ),
          )
        }
        _ => Err("unknown canvas command: \{name}")
      }
    },
    destroy=fn(id) {
      guard states.get(id) is Some(st) else { return }
      with_jni_frame(fn() {
        st.unlisten()
        st.set_rgba(None)
      })
      st.input = None
      st.emit = None
      st.cmds = None
      states.remove(id)
    },
    should_recycle=fn(_id) { false },
  )
}
