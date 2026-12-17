///|
/// GTK4 Cairo 2D Canvas (`ui:custom:canvas`): a `GtkDrawingArea` whose draw
/// function replays the node's canonical `"HDB1"` batch (`batch` prop or
/// `set_batch` command) with Cairo and PangoCairo, or paints its `rgba`
/// pixels. Registered with the system views by `GtkSurface::new`, so every
/// HostGtk session has it; a session `define_view("canvas", …)` still wins.

///|
const GTK_CANVAS_PI : Double = 3.141592653589793

///|
priv struct GtkCanvasState {
  area : @Gtk.DrawingArea
  mut batch : Bytes?
  mut rgba : Bytes?
  mut rgba_w : Int32
  mut rgba_h : Int32
  mut prop_w : Double
  mut prop_h : Double
  mut layout_w : Double
  mut layout_h : Double
  mut dirty : Bool
  mut last_ops : Int32
  mut renders : Int32
  mut emit : ((@UiHostCore.HostEvent) -> Unit)?
  mut resize_enabled : Bool
}

///|
fn GtkCanvasState::size(self : GtkCanvasState) -> (Double, Double) {
  @UiCanvas.canvas_effective_size(
    self.layout_w,
    self.layout_h,
    self.prop_w,
    self.prop_h,
  )
}

///|
fn GtkCanvasState::invalidate(self : GtkCanvasState) -> Unit {
  self.dirty = true
  self.area.queue_draw()
}

///|
/// Add a rounded-rectangle sub-path (radii clamped to half the box).
fn gtk_canvas_round_rect_path(
  cr : @Cairo.Context,
  x : Double,
  y : Double,
  w : Double,
  h : Double,
  rx : Double,
  ry : Double,
) -> Unit {
  let r = rx.min(ry).max(0.0).min(w * 0.5).min(h * 0.5)
  if r <= 0.0 {
    cr.rectangle(x, y, w, h)
    return
  }
  cr.new_sub_path()
  cr.arc(x + w - r, y + r, r, -GTK_CANVAS_PI * 0.5, 0.0)
  cr.arc(x + w - r, y + h - r, r, 0.0, GTK_CANVAS_PI * 0.5)
  cr.arc(x + r, y + h - r, r, GTK_CANVAS_PI * 0.5, GTK_CANVAS_PI)
  cr.arc(x + r, y + r, r, GTK_CANVAS_PI, GTK_CANVAS_PI * 1.5)
  cr.close_path()
}

///|
fn gtk_canvas_add_path(
  cr : @Cairo.Context,
  path : Array[@UiCanvas.PathVerb],
) -> Unit {
  let mut px = 0.0
  let mut py = 0.0
  for v in path {
    match v {
      MoveTo(x, y) => {
        cr.move_to(x, y)
        px = x
        py = y
      }
      LineTo(x, y) => {
        cr.line_to(x, y)
        px = x
        py = y
      }
      QuadTo(cx, cy, x, y) => {
        // Degree-elevate to the cubic Cairo draws.
        cr.curve_to(
          px + (cx - px) * 2.0 / 3.0,
          py + (cy - py) * 2.0 / 3.0,
          x + (cx - x) * 2.0 / 3.0,
          y + (cy - y) * 2.0 / 3.0,
          x,
          y,
        )
        px = x
        py = y
      }
      CubicTo(c1x, c1y, c2x, c2y, x, y) => {
        cr.curve_to(c1x, c1y, c2x, c2y, x, y)
        px = x
        py = y
      }
      Close => cr.close_path()
    }
  }
}

///|
fn gtk_canvas_set_paint(
  cr : @Cairo.Context,
  paint : @UiCanvas.CanvasPaint,
  ga : Double,
) -> Unit {
  match paint {
    Solid(r, g, b, a) => cr.set_source_rgba(r, g, b, a * ga)
    LinearGradient(x0, y0, x1, y1, stops) => {
      let pat = @Cairo.Pattern::linear_gradient(x0, y0, x1, y1)
      for s in stops {
        pat.add_color_stop_rgba(s.offset, s.r, s.g, s.b, s.a * ga)
      }
      cr.set_source_pattern(pat)
    }
  }
}

///|
/// Scratch Cairo context for measuring outside a draw.
let gtk_measure_cr : Ref[@Cairo.Context?] = { val: None, }

///|
/// Pango advance of `text` in the canvas text face (`UiCanvas` measurer).
fn gtk_canvas_text_advance(
  text : String,
  font_size : Double,
  weight : Int32,
) -> Double {
  let cr = match gtk_measure_cr.val {
    Some(cr) => cr
    None => {
      let cr = @Cairo.Context::from_surface(
        @Cairo.Surface::create_image(@Cairo.Format::A8, 4, 4),
      )
      gtk_measure_cr.val = Some(cr)
      cr
    }
  }
  gtk_canvas_text_width(cr, text, font_size, weight)
}

///|
fn gtk_canvas_text_width(
  cr : @Cairo.Context,
  text : String,
  font_size : Double,
  weight : Int32,
) -> Double {
  let layout = @PangoCairo.create_layout(cr)
  let fd = @Pango.FontDescription::new()
  fd.set_family("Sans")
  fd.set_absolute_size(
    (if font_size > 0.0 { font_size } else { 14.0 }) * 1024.0,
  )
  if weight >= 600 {
    fd.set_weight(@Pango.Weight::Bold)
  }
  layout.set_font_description(Some(fd))
  layout.set_text(text, -1)
  let (w, _, _, _) = layout.measure_metrics()
  w
}

///|
/// Replay decoded `"HDB1"` commands on `cr` (logical pixels; GTK applies
/// the display scale). `SetAlpha` multiplies every later colour until the
/// matching `Restore`. Returns the number of commands executed.
fn replay_hdb1_on_cairo(
  cr : @Cairo.Context,
  cmds : Array[@UiCanvas.DrawBatchCmd],
) -> Int32 {
  let alphas : Array[Double] = []
  let mut ga = 1.0
  let mut ops = 0
  for cmd in cmds {
    ops += 1
    match cmd {
      Save => {
        alphas.push(ga)
        cr.save()
      }
      Restore => {
        ga = alphas.pop().unwrap_or(1.0)
        cr.restore()
      }
      Translate(tx, ty) => cr.translate(tx, ty)
      Scale(sx, sy) => cr.scale(sx, sy)
      Rotate(ang) => cr.rotate(ang)
      SetAlpha(a) => ga = a.max(0.0).min(1.0)
      ClipRect(x, y, w, h) => {
        cr.new_path()
        cr.rectangle(x, y, w, h)
        cr.clip()
      }
      ClipRoundRect(x, y, w, h, rx, ry) => {
        cr.new_path()
        gtk_canvas_round_rect_path(cr, x, y, w, h, rx, ry)
        cr.clip()
      }
      ClearRect(x, y, w, h) => {
        cr.save()
        cr.set_operator(@Cairo.Operator::Clear)
        cr.new_path()
        cr.rectangle(x, y, w, h)
        cr.fill()
        cr.restore()
      }
      FillRect(x, y, w, h, r, g, b, a) => {
        cr.set_source_rgba(r, g, b, a * ga)
        cr.new_path()
        cr.rectangle(x, y, w, h)
        cr.fill()
      }
      StrokeRect(x, y, w, h, lw, r, g, b, a) => {
        cr.set_source_rgba(r, g, b, a * ga)
        cr.set_line_width(lw)
        cr.new_path()
        cr.rectangle(x, y, w, h)
        cr.stroke()
      }
      FillRoundRect(x, y, w, h, rx, ry, r, g, b, a) => {
        cr.set_source_rgba(r, g, b, a * ga)
        cr.new_path()
        gtk_canvas_round_rect_path(cr, x, y, w, h, rx, ry)
        cr.fill()
      }
      StrokeRoundRect(x, y, w, h, rx, ry, lw, r, g, b, a) => {
        cr.set_source_rgba(r, g, b, a * ga)
        cr.set_line_width(lw)
        cr.new_path()
        gtk_canvas_round_rect_path(cr, x, y, w, h, rx, ry)
        cr.stroke()
      }
      DrawLine(x1, y1, x2, y2, lw, r, g, b, a) => {
        cr.set_source_rgba(r, g, b, a * ga)
        cr.set_line_width(lw)
        cr.new_path()
        cr.move_to(x1, y1)
        cr.line_to(x2, y2)
        cr.stroke()
      }
      FillCircle(cx, cy, rad, r, g, b, a) => {
        cr.set_source_rgba(r, g, b, a * ga)
        cr.new_path()
        cr.arc(cx, cy, rad, 0.0, GTK_CANVAS_PI * 2.0)
        cr.fill()
      }
      StrokeCircle(cx, cy, rad, lw, r, g, b, a) => {
        cr.set_source_rgba(r, g, b, a * ga)
        cr.set_line_width(lw)
        cr.new_path()
        cr.arc(cx, cy, rad, 0.0, GTK_CANVAS_PI * 2.0)
        cr.stroke()
      }
      DrawArc(cx, cy, rad, a0, a1, lw, r, g, b, a, stroke, ccw) => {
        cr.set_source_rgba(r, g, b, a * ga)
        cr.new_path()
        if ccw {
          cr.arc_negative(cx, cy, rad, a0, a1)
        } else {
          cr.arc(cx, cy, rad, a0, a1)
        }
        if stroke {
          cr.set_line_width(lw)
          cr.stroke()
        } else {
          cr.fill()
        }
      }
      DrawText(text, x, y, font_size, weight, align, r, g, b, a) =>
        if text != "" {
          cr.set_source_rgba(r, g, b, a * ga)
          cr.new_path()
          let x = match align {
            Left => x
            _ =>
              @UiCanvas.text_align_left(
                align,
                x,
                gtk_canvas_text_width(cr, text, font_size, weight),
              )
          }
          // Grayscale run coverage, the masks the WebGPU renderer's Pango
          // glyph atlas draws, under an axis-aligned scale; otherwise a
          // Pango layout path.
          if !pango_replay_run(cr, "Sans", text, x, y, font_size, weight) {
            let layout = @PangoCairo.create_layout(cr)
            let fd = @Pango.FontDescription::new()
            fd.set_family("Sans")
            fd.set_absolute_size(
              (if font_size > 0.0 { font_size } else { 14.0 }) * 1024.0,
            )
            if weight >= 600 {
              fd.set_weight(@Pango.Weight::Bold)
            }
            layout.set_font_description(Some(fd))
            layout.set_text(text, -1)
            // `y` is the alphabetic baseline, as in Canvas 2D and the
            // CoreGraphics backend.
            let baseline = layout.baseline().to_double() / 1024.0
            cr.move_to(x, y - baseline)
            @PangoCairo.show_layout(cr, layout)
          }
        }
      FillPath(path, rule, paint) => {
        cr.new_path()
        gtk_canvas_add_path(cr, path)
        cr.set_fill_rule(
          match rule {
            NonZero => Winding
            EvenOdd => EvenOdd
          },
        )
        gtk_canvas_set_paint(cr, paint, ga)
        cr.fill()
        cr.set_fill_rule(Winding)
      }
      FillBand(x0, dx, tops, bots, paint) => {
        cr.new_path()
        gtk_canvas_add_path(cr, @UiCanvas.band_path(x0, dx, tops, bots))
        gtk_canvas_set_paint(cr, paint, ga)
        cr.fill()
      }
      StrokePath(path, stroke, paint) => {
        cr.save()
        cr.new_path()
        gtk_canvas_add_path(cr, path)
        cr.set_line_width(stroke.width)
        cr.set_line_cap(
          match stroke.cap {
            Butt => Butt
            Round => Round
            Square => Square
          },
        )
        cr.set_line_join(
          match stroke.join {
            Miter => Miter
            Round => Round
            Bevel => Bevel
          },
        )
        if !stroke.dash.is_empty() {
          cr.set_dash(stroke.dash, offset=stroke.dash_offset)
        }
        gtk_canvas_set_paint(cr, paint, ga)
        cr.stroke()
        cr.restore()
      }
      DrawBitmapRgba(dx, dy, dw, dh, iw, ih, pix, alpha, premul) =>
        if iw > 0 && ih > 0 && dw > 0.0 && dh > 0.0 {
          let img = @Cairo.Surface::from_rgba8(
            pix,
            iw,
            ih,
            premultiplied=premul,
          )
          cr.save()
          cr.translate(dx, dy)
          cr.scale(dw / iw.to_double(), dh / ih.to_double())
          cr.set_source_surface(img)
          cr.paint_with_alpha(alpha * ga)
          cr.restore()
        }
    }
  }
  ops
}

///|
/// Draw `st` into `cr` (the drawing area's `width` x `height`).
fn gtk_canvas_draw(
  st : GtkCanvasState,
  cr : @Cairo.Context,
  width : Int32,
  height : Int32,
) -> Unit {
  let mut ops = 0
  match st.batch {
    Some(hdb1) =>
      if !@UiCanvas.draw_batch_is_visually_empty(hdb1) {
        match @UiCanvas.draw_batch_decode(hdb1) {
          Some(cmds) => ops = replay_hdb1_on_cairo(cr, cmds)
          None => ()
        }
      }
    None =>
      match st.rgba {
        Some(pix) => {
          let rw = if st.rgba_w > 0 { st.rgba_w } else { width }
          let rh = if st.rgba_h > 0 { st.rgba_h } else { height }
          if rw > 0 && rh > 0 && pix.length() >= rw * rh * 4 {
            let img = @Cairo.Surface::from_rgba8(
              pix,
              rw,
              rh,
              premultiplied=true,
            )
            cr.save()
            cr.scale(
              width.to_double() / rw.to_double(),
              height.to_double() / rh.to_double(),
            )
            cr.set_source_surface(img)
            cr.paint()
            cr.restore()
            ops = 1
          }
        }
        None => ()
      }
  }
  st.last_ops = ops
  st.renders += 1
  if st.dirty {
    st.dirty = false
    match st.emit {
      Some(emit) =>
        emit(
          Custom("rendered", [
            Num(ops.to_double()),
            Num(width.to_double()),
            Num(height.to_double()),
          ]),
        )
      None => ()
    }
  }
}

///|
/// The `ui:custom:canvas` host view spec (see the file comment).
fn GtkSurface::make_gtk_canvas_spec(
  self : GtkSurface,
) -> @UiHostCore.HostCustomViewSpec[Int32] {
  let states : Map[Int32, GtkCanvasState] = Map([])
  @UiHostCore.HostCustomViewSpec::make(
    create=fn() {
      let area = @Gtk.DrawingArea::new()
      let id = self.register_widget(area.as_gtk_widget())
      let st : GtkCanvasState = {
        area,
        batch: None,
        rgba: None,
        rgba_w: 0,
        rgba_h: 0,
        prop_w: 0.0,
        prop_h: 0.0,
        layout_w: 0.0,
        layout_h: 0.0,
        dirty: false,
        last_ops: 0,
        renders: 0,
        emit: None,
        resize_enabled: false,
      }
      area.set_draw_func(
        Some(fn(_area, cr, w, h) { gtk_canvas_draw(st, cr, w, h) }),
      )
      states[id] = st
      id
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
        CustomProp("batch", Bytes(bs)) =>
          match (st.rgba, st.batch) {
            (None, Some(prev)) if physical_equal(prev, bs) => return
            (None, Some(prev)) if @UiCanvas.draw_batch_is_visually_empty(prev) &&
              @UiCanvas.draw_batch_is_visually_empty(bs) => {
              st.batch = Some(bs)
              return
            }
            _ => {
              st.batch = Some(bs)
              st.rgba = None
            }
          }
        CustomProp("rgba", Bytes(bs)) => {
          st.rgba = Some(bs)
          st.batch = None
        }
        CustomProp("rgba_width", Num(n)) => st.rgba_w = n.to_int()
        CustomProp("rgba_height", Num(n)) => st.rgba_h = n.to_int()
        Width(n) | CustomProp("width", Num(n)) => st.prop_w = n
        Height(n) | CustomProp("height", Num(n)) => st.prop_h = n
        CustomProp("clear", Bool(true)) => {
          st.batch = None
          st.rgba = None
        }
        CustomProp("resize_enabled", Bool(on)) => {
          st.resize_enabled = on
          return
        }
        _ => return
      }
      st.invalidate()
    },
    unset_prop=fn(id, key) {
      guard states.get(id) is Some(st) else { return }
      match key {
        "batch" => st.batch = None
        "rgba" => st.rgba = None
        "rgba_width" => st.rgba_w = 0
        "rgba_height" => st.rgba_h = 0
        "width" => st.prop_w = 0.0
        "height" => st.prop_h = 0.0
        "resize_enabled" => {
          st.resize_enabled = false
          return
        }
        _ => return
      }
      st.invalidate()
    },
    set_frame=fn(id, _x, _y, w, h) {
      guard states.get(id) is Some(st) else { return }
      if st.layout_w != w || st.layout_h != h {
        st.layout_w = w
        st.layout_h = h
        st.invalidate()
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
          st.batch = Some(bs)
          st.rgba = None
          st.invalidate()
          let n = match @UiCanvas.draw_batch_decode(bs) {
            Some(cmds) => cmds.length()
            None => 0
          }
          Ok(Num(n.to_double()))
        }
        ("flush", _) => {
          if st.dirty {
            st.area.queue_draw()
          }
          Ok(Num(st.last_ops.to_double()))
        }
        ("clear", _) => {
          st.batch = None
          st.rgba = None
          st.last_ops = 0
          st.invalidate()
          Ok(Bool(true))
        }
        ("stats", _) => {
          let (w, h) = st.size()
          Ok(
            Str(
              @UiCanvas.canvas_stats_json(
                "gtk-cairo",
                w,
                h,
                st.area.scale_factor().to_double(),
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
      match states.get(id) {
        Some(st) => {
          st.area.set_draw_func(None)
          st.emit = None
          states.remove(id)
        }
        None => ()
      }
    },
    should_recycle=fn(_id) { false },
  )
}
