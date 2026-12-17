///|
/// HTML5 `<canvas>` 2D Canvas plugin (`ui:custom:canvas`) for `HostDom` built on
/// `UiHostSession` extensibility (`define_view`, `HostPropValue::Bytes`,
/// `HostEvent::Custom`, `run_command`, `register_op_namespace`,
/// `add_after_flush_hook`, `add_dispose_hook`).

///|
extern "js" fn dom_canvas_dpr_js() -> Double =
  #|() => (typeof globalThis.devicePixelRatio === "number" && globalThis.devicePixelRatio > 0 ? globalThis.devicePixelRatio : 1.0)

///|
extern "js" fn dom_canvas_prepare_2d_js(
  el : @JsRuntime.Any,
  pw : Int32,
  ph : Int32,
  scale : Double,
) -> @JsRuntime.Any =
  #|(el, pw, ph, scale) => {
  #|  if (!el || typeof el.getContext !== "function") return null;
  #|  el.width = pw;
  #|  el.height = ph;
  #|  if (el.__uhCtx === "webgpu") return null;
  #|  const ctx = el.getContext("2d");
  #|  if (!ctx) return null;
  #|  el.__uhCtx = "2d";
  #|  if (typeof ctx.setTransform === "function") ctx.setTransform(scale, 0, 0, scale, 0, 0);
  #|  if (typeof ctx.clearRect === "function") ctx.clearRect(0, 0, pw, ph);
  #|  return ctx;
  #|}

///|
extern "js" fn dom_canvas_clear_js(el : @JsRuntime.Any) -> Unit =
  #|(el) => {
  #|  if (!el || typeof el.getContext !== "function" || el.__uhCtx !== "2d") return;
  #|  const ctx = el.getContext("2d");
  #|  if (ctx && typeof ctx.clearRect === "function") {
  #|    if (typeof ctx.setTransform === "function") ctx.setTransform(1, 0, 0, 1, 0, 0);
  #|    ctx.clearRect(0, 0, el.width || 0, el.height || 0);
  #|  }
  #|}

///|
extern "js" fn dom_canvas_css_rgba_js(
  r : Double,
  g : Double,
  b : Double,
  a : Double,
) -> String =
  #|(r, g, b, a) => {
  #|  const cr = Math.max(0, Math.min(255, Math.round(r * 255)));
  #|  const cg = Math.max(0, Math.min(255, Math.round(g * 255)));
  #|  const cb = Math.max(0, Math.min(255, Math.round(b * 255)));
  #|  const ca = Math.max(0, Math.min(1, a));
  #|  return `rgba(${cr},${cg},${cb},${ca})`;
  #|}

///|
extern "js" fn dom_canvas_save_js(ctx : @JsRuntime.Any) -> Unit =
  #|(ctx) => { if (typeof ctx.save === "function") ctx.save(); }

///|
extern "js" fn dom_canvas_restore_js(ctx : @JsRuntime.Any) -> Unit =
  #|(ctx) => { if (typeof ctx.restore === "function") ctx.restore(); }

///|
extern "js" fn dom_canvas_translate_js(
  ctx : @JsRuntime.Any,
  x : Double,
  y : Double,
) -> Unit =
  #|(ctx, x, y) => { if (typeof ctx.translate === "function") ctx.translate(x, y); }

///|
extern "js" fn dom_canvas_scale_js(
  ctx : @JsRuntime.Any,
  sx : Double,
  sy : Double,
) -> Unit =
  #|(ctx, sx, sy) => { if (typeof ctx.scale === "function") ctx.scale(sx, sy); }

///|
extern "js" fn dom_canvas_rotate_js(ctx : @JsRuntime.Any, ang : Double) -> Unit =
  #|(ctx, ang) => { if (typeof ctx.rotate === "function") ctx.rotate(ang); }

///|
extern "js" fn dom_canvas_set_alpha_js(
  ctx : @JsRuntime.Any,
  a : Double,
) -> Unit =
  #|(ctx, a) => { ctx.globalAlpha = Math.max(0, Math.min(1, a)); }

///|
extern "js" fn dom_canvas_clip_rect_js(
  ctx : @JsRuntime.Any,
  x : Double,
  y : Double,
  w : Double,
  h : Double,
  rx : Double,
  ry : Double,
) -> Unit =
  #|(ctx, x, y, w, h, rx, ry) => {
  #|  if (typeof ctx.beginPath !== "function" || typeof ctx.clip !== "function") return;
  #|  ctx.beginPath();
  #|  if (rx > 0 && ry > 0 && typeof ctx.roundRect === "function") ctx.roundRect(x, y, w, h, Math.min(rx, ry));
  #|  else if (typeof ctx.rect === "function") ctx.rect(x, y, w, h);
  #|  ctx.clip();
  #|}

///|
extern "js" fn dom_canvas_clear_rect_js(
  ctx : @JsRuntime.Any,
  x : Double,
  y : Double,
  w : Double,
  h : Double,
) -> Unit =
  #|(ctx, x, y, w, h) => { if (typeof ctx.clearRect === "function") ctx.clearRect(x, y, w, h); }

///|
extern "js" fn dom_canvas_rect_js(
  ctx : @JsRuntime.Any,
  x : Double,
  y : Double,
  w : Double,
  h : Double,
  rx : Double,
  ry : Double,
  lw : Double,
  color : String,
  fill : Bool,
) -> Unit =
  #|(ctx, x, y, w, h, rx, ry, lw, color, fill) => {
  #|  if (rx > 0 || ry > 0) {
  #|    if (typeof ctx.beginPath === "function") ctx.beginPath();
  #|    if (typeof ctx.roundRect === "function") ctx.roundRect(x, y, w, h, Math.min(rx, ry));
  #|    else if (typeof ctx.rect === "function") ctx.rect(x, y, w, h);
  #|    if (fill) { ctx.fillStyle = color; if (typeof ctx.fill === "function") ctx.fill(); }
  #|    else { ctx.strokeStyle = color; ctx.lineWidth = lw; if (typeof ctx.stroke === "function") ctx.stroke(); }
  #|  } else if (fill) {
  #|    ctx.fillStyle = color;
  #|    if (typeof ctx.fillRect === "function") ctx.fillRect(x, y, w, h);
  #|  } else {
  #|    ctx.strokeStyle = color;
  #|    ctx.lineWidth = lw;
  #|    if (typeof ctx.strokeRect === "function") ctx.strokeRect(x, y, w, h);
  #|  }
  #|}

///|
extern "js" fn dom_canvas_line_js(
  ctx : @JsRuntime.Any,
  x1 : Double,
  y1 : Double,
  x2 : Double,
  y2 : Double,
  lw : Double,
  color : String,
) -> Unit =
  #|(ctx, x1, y1, x2, y2, lw, color) => {
  #|  if (typeof ctx.beginPath !== "function") return;
  #|  ctx.beginPath();
  #|  if (typeof ctx.moveTo === "function") ctx.moveTo(x1, y1);
  #|  if (typeof ctx.lineTo === "function") ctx.lineTo(x2, y2);
  #|  ctx.lineWidth = lw;
  #|  ctx.strokeStyle = color;
  #|  if (typeof ctx.stroke === "function") ctx.stroke();
  #|}

///|
extern "js" fn dom_canvas_arc_js(
  ctx : @JsRuntime.Any,
  cx : Double,
  cy : Double,
  rad : Double,
  a0 : Double,
  a1 : Double,
  ccw : Bool,
  lw : Double,
  color : String,
  fill : Bool,
) -> Unit =
  #|(ctx, cx, cy, rad, a0, a1, ccw, lw, color, fill) => {
  #|  if (typeof ctx.beginPath !== "function" || typeof ctx.arc !== "function") return;
  #|  ctx.beginPath();
  #|  ctx.arc(cx, cy, rad, a0, a1, !!ccw);
  #|  if (fill) { ctx.fillStyle = color; if (typeof ctx.fill === "function") ctx.fill(); }
  #|  else { ctx.strokeStyle = color; ctx.lineWidth = lw; if (typeof ctx.stroke === "function") ctx.stroke(); }
  #|}

///|
extern "js" fn dom_canvas_text_js(
  ctx : @JsRuntime.Any,
  text : String,
  x : Double,
  y : Double,
  size : Double,
  weight : Int32,
  align : Int32,
  color : String,
) -> Unit =
  #|(ctx, text, x, y, size, weight, align, color) => {
  #|  ctx.fillStyle = color;
  #|  ctx.font = `${weight || 400} ${size || 14}px -apple-system, BlinkMacSystemFont, sans-serif`;
  #|  ctx.textAlign = align === 1 ? "center" : align === 2 ? "right" : "left";
  #|  if (typeof ctx.fillText === "function") ctx.fillText(text, x, y);
  #|}

///|
/// Width of `text` in the font `dom_canvas_text_js` draws with.
extern "js" fn dom_canvas_text_advance_js(
  text : String,
  size : Double,
  weight : Int32,
) -> Double =
  #|(text, size, weight) => {
  #|  const g = globalThis;
  #|  if (!g.__uhMeasureCtx) {
  #|    const cv = (typeof OffscreenCanvas === "function") ? new OffscreenCanvas(1, 1) : (typeof document !== "undefined" ? document.createElement("canvas") : null);
  #|    g.__uhMeasureCtx = cv ? cv.getContext("2d") : null;
  #|  }
  #|  const c = g.__uhMeasureCtx;
  #|  if (!c) return text.length * (size || 14) * 0.56;
  #|  c.font = `${weight || 400} ${size || 14}px -apple-system, BlinkMacSystemFont, sans-serif`;
  #|  return c.measureText(text).width;
  #|}

///|
/// Path verbs as a flat array: `[tag, coords...]*` with tags 0 move, 1 line,
/// 2 quad, 3 cubic, 4 close.
extern "js" fn dom_canvas_path_js(
  ctx : @JsRuntime.Any,
  verbs : FixedArray[Double],
) -> Unit =
  #|(ctx, v) => {
  #|  if (typeof ctx.beginPath !== "function") return;
  #|  ctx.beginPath();
  #|  let i = 0;
  #|  while (i < v.length) {
  #|    const t = v[i++];
  #|    if (t === 0) { ctx.moveTo(v[i], v[i + 1]); i += 2; }
  #|    else if (t === 1) { ctx.lineTo(v[i], v[i + 1]); i += 2; }
  #|    else if (t === 2) { ctx.quadraticCurveTo(v[i], v[i + 1], v[i + 2], v[i + 3]); i += 4; }
  #|    else if (t === 3) { ctx.bezierCurveTo(v[i], v[i + 1], v[i + 2], v[i + 3], v[i + 4], v[i + 5]); i += 6; }
  #|    else { ctx.closePath(); }
  #|  }
  #|}

///|
/// Paint: `kind` 0 = solid `color`; 1 = linear gradient
/// `[x0, y0, x1, y1, (offset, r, g, b, a)*]`. Applies to fill (`stroke` false)
/// or stroke style.
extern "js" fn dom_canvas_set_paint_js(
  ctx : @JsRuntime.Any,
  stroke : Bool,
  kind : Int32,
  color : String,
  grad : FixedArray[Double],
) -> Unit =
  #|(ctx, stroke, kind, color, g) => {
  #|  let style = color;
  #|  if (kind === 1 && typeof ctx.createLinearGradient === "function") {
  #|    style = ctx.createLinearGradient(g[0], g[1], g[2], g[3]);
  #|    for (let i = 4; i + 4 < g.length; i += 5) {
  #|      const c = (x) => Math.round(Math.max(0, Math.min(1, x)) * 255);
  #|      style.addColorStop(Math.max(0, Math.min(1, g[i])), `rgba(${c(g[i + 1])},${c(g[i + 2])},${c(g[i + 3])},${g[i + 4]})`);
  #|    }
  #|  }
  #|  if (stroke) ctx.strokeStyle = style; else ctx.fillStyle = style;
  #|}

///|
extern "js" fn dom_canvas_fill_current_js(
  ctx : @JsRuntime.Any,
  even_odd : Bool,
) -> Unit =
  #|(ctx, eo) => { if (typeof ctx.fill === "function") ctx.fill(eo ? "evenodd" : "nonzero"); }

///|
extern "js" fn dom_canvas_stroke_current_js(
  ctx : @JsRuntime.Any,
  width : Double,
  cap : Int32,
  join : Int32,
  miter : Double,
  dash : FixedArray[Double],
  dash_offset : Double,
) -> Unit =
  #|(ctx, w, cap, join, miter, dash, off) => {
  #|  if (typeof ctx.stroke !== "function") return;
  #|  ctx.save();
  #|  ctx.lineWidth = w;
  #|  ctx.lineCap = cap === 1 ? "round" : cap === 2 ? "square" : "butt";
  #|  ctx.lineJoin = join === 1 ? "round" : join === 2 ? "bevel" : "miter";
  #|  ctx.miterLimit = miter;
  #|  if (typeof ctx.setLineDash === "function") { ctx.setLineDash(dash); ctx.lineDashOffset = off; }
  #|  ctx.stroke();
  #|  ctx.restore();
  #|}

///|
fn dom_canvas_path_array(
  path : Array[@UiCanvas.PathVerb],
) -> FixedArray[Double] {
  let out : Array[Double] = Array(capacity=path.length() * 3)
  for v in path {
    match v {
      MoveTo(x, y) => {
        out.push(0.0)
        out.push(x)
        out.push(y)
      }
      LineTo(x, y) => {
        out.push(1.0)
        out.push(x)
        out.push(y)
      }
      QuadTo(cx, cy, x, y) => {
        out.push(2.0)
        out.push(cx)
        out.push(cy)
        out.push(x)
        out.push(y)
      }
      CubicTo(c1x, c1y, c2x, c2y, x, y) => {
        out.push(3.0)
        out.push(c1x)
        out.push(c1y)
        out.push(c2x)
        out.push(c2y)
        out.push(x)
        out.push(y)
      }
      Close => out.push(4.0)
    }
  }
  FixedArray::makei(out.length(), fn(i) { out[i] })
}

///|
fn dom_canvas_apply_paint(
  ctx : @JsRuntime.Any,
  paint : @UiCanvas.CanvasPaint,
  stroke : Bool,
) -> Unit {
  match paint {
    Solid(r, g, b, a) =>
      dom_canvas_set_paint_js(
        ctx,
        stroke,
        0,
        dom_canvas_css_rgba_js(r, g, b, a),
        [],
      )
    LinearGradient(x0, y0, x1, y1, stops) => {
      let g : Array[Double] = [x0, y0, x1, y1]
      for s in stops {
        g.push(s.offset)
        g.push(s.r)
        g.push(s.g)
        g.push(s.b)
        g.push(s.a)
      }
      dom_canvas_set_paint_js(
        ctx,
        stroke,
        1,
        "",
        FixedArray::makei(g.length(), fn(i) { g[i] }),
      )
    }
  }
}

///|
extern "js" fn dom_canvas_blit_rgba_js(
  ctx : @JsRuntime.Any,
  dx : Double,
  dy : Double,
  dw : Double,
  dh : Double,
  iw : Int32,
  ih : Int32,
  bytes : Bytes,
  alpha : Double,
) -> Unit =
  #|(ctx, dx, dy, dw, dh, iw, ih, bytes, alpha) => {
  #|  if (typeof ctx.putImageData !== "function") return;
  #|  const arr = bytes instanceof Uint8Array ? bytes : new Uint8Array(bytes);
  #|  const clamped = new Uint8ClampedArray(arr.subarray(0, iw * ih * 4));
  #|  const prevAlpha = ctx.globalAlpha;
  #|  ctx.globalAlpha = Math.max(0, Math.min(1, alpha));
  #|  if (typeof ImageData === "function") {
  #|    const img = new ImageData(clamped, iw, ih);
  #|    if (dw === iw && dh === ih || typeof ctx.drawImage !== "function" || typeof document === "undefined") {
  #|      ctx.putImageData(img, dx, dy);
  #|    } else {
  #|      const tmp = document.createElement("canvas");
  #|      tmp.width = iw; tmp.height = ih;
  #|      const tctx = tmp.getContext("2d");
  #|      if (tctx) { tctx.putImageData(img, 0, 0); ctx.drawImage(tmp, dx, dy, dw, dh); }
  #|    }
  #|  }
  #|  ctx.globalAlpha = prevAlpha;
  #|}

///|
extern "js" fn dom_canvas_put_rgba_js(
  ctx : @JsRuntime.Any,
  rw : Int32,
  rh : Int32,
  bytes : Bytes,
) -> Unit =
  #|(ctx, rw, rh, bytes) => {
  #|  if (typeof ctx.putImageData !== "function" || typeof ImageData !== "function") return;
  #|  const arr = bytes instanceof Uint8Array ? bytes : new Uint8Array(bytes);
  #|  ctx.putImageData(new ImageData(new Uint8ClampedArray(arr.subarray(0, rw * rh * 4)), rw, rh), 0, 0);
  #|}

///|
fn replay_hdb1_on_dom_2d(
  ctx : @JsRuntime.Any,
  cmds : Array[@UiCanvas.DrawBatchCmd],
) -> Int32 {
  let mut ops = 0
  for cmd in cmds {
    match cmd {
      Save => dom_canvas_save_js(ctx)
      Restore => dom_canvas_restore_js(ctx)
      Translate(tx, ty) => dom_canvas_translate_js(ctx, tx, ty)
      Scale(sx, sy) => dom_canvas_scale_js(ctx, sx, sy)
      Rotate(ang) => dom_canvas_rotate_js(ctx, ang)
      SetAlpha(a) => dom_canvas_set_alpha_js(ctx, a)
      ClipRect(x, y, w, h) => dom_canvas_clip_rect_js(ctx, x, y, w, h, 0.0, 0.0)
      ClipRoundRect(x, y, w, h, rx, ry) =>
        dom_canvas_clip_rect_js(ctx, x, y, w, h, rx, ry)
      ClearRect(x, y, w, h) => dom_canvas_clear_rect_js(ctx, x, y, w, h)
      FillRect(x, y, w, h, r, g, b, a) =>
        dom_canvas_rect_js(
          ctx,
          x,
          y,
          w,
          h,
          0.0,
          0.0,
          0.0,
          dom_canvas_css_rgba_js(r, g, b, a),
          true,
        )
      StrokeRect(x, y, w, h, lw, r, g, b, a) =>
        dom_canvas_rect_js(
          ctx,
          x,
          y,
          w,
          h,
          0.0,
          0.0,
          lw,
          dom_canvas_css_rgba_js(r, g, b, a),
          false,
        )
      FillRoundRect(x, y, w, h, rx, ry, r, g, b, a) =>
        dom_canvas_rect_js(
          ctx,
          x,
          y,
          w,
          h,
          rx,
          ry,
          0.0,
          dom_canvas_css_rgba_js(r, g, b, a),
          true,
        )
      StrokeRoundRect(x, y, w, h, rx, ry, lw, r, g, b, a) =>
        dom_canvas_rect_js(
          ctx,
          x,
          y,
          w,
          h,
          rx,
          ry,
          lw,
          dom_canvas_css_rgba_js(r, g, b, a),
          false,
        )
      DrawLine(x1, y1, x2, y2, lw, r, g, b, a) =>
        dom_canvas_line_js(
          ctx,
          x1,
          y1,
          x2,
          y2,
          lw,
          dom_canvas_css_rgba_js(r, g, b, a),
        )
      FillCircle(cx, cy, rad, r, g, b, a) =>
        dom_canvas_arc_js(
          ctx,
          cx,
          cy,
          rad,
          0.0,
          6.283185307179586,
          false,
          0.0,
          dom_canvas_css_rgba_js(r, g, b, a),
          true,
        )
      StrokeCircle(cx, cy, rad, lw, r, g, b, a) =>
        dom_canvas_arc_js(
          ctx,
          cx,
          cy,
          rad,
          0.0,
          6.283185307179586,
          false,
          lw,
          dom_canvas_css_rgba_js(r, g, b, a),
          false,
        )
      DrawArc(cx, cy, rad, a0, a1, lw, r, g, b, a, stroke, ccw) =>
        dom_canvas_arc_js(
          ctx,
          cx,
          cy,
          rad,
          a0,
          a1,
          ccw,
          lw,
          dom_canvas_css_rgba_js(r, g, b, a),
          !stroke,
        )
      DrawText(text, x, y, font_size, weight, align, r, g, b, a) =>
        dom_canvas_text_js(
          ctx,
          text,
          x,
          y,
          font_size,
          weight,
          match align {
            Left => 0
            Center => 1
            Right => 2
          },
          dom_canvas_css_rgba_js(r, g, b, a),
        )
      FillPath(path, rule, paint) => {
        dom_canvas_path_js(ctx, dom_canvas_path_array(path))
        dom_canvas_apply_paint(ctx, paint, false)
        dom_canvas_fill_current_js(ctx, rule == EvenOdd)
      }
      FillBand(x0, dx, tops, bots, paint) => {
        dom_canvas_path_js(
          ctx,
          dom_canvas_path_array(@UiCanvas.band_path(x0, dx, tops, bots)),
        )
        dom_canvas_apply_paint(ctx, paint, false)
        dom_canvas_fill_current_js(ctx, false)
      }
      StrokePath(path, stroke, paint) => {
        dom_canvas_path_js(ctx, dom_canvas_path_array(path))
        dom_canvas_apply_paint(ctx, paint, true)
        dom_canvas_stroke_current_js(
          ctx,
          stroke.width,
          match stroke.cap {
            Butt => 0
            Round => 1
            Square => 2
          },
          match stroke.join {
            Miter => 0
            Round => 1
            Bevel => 2
          },
          stroke.miter_limit,
          FixedArray::makei(stroke.dash.length(), fn(i) { stroke.dash[i] }),
          stroke.dash_offset,
        )
      }
      DrawBitmapRgba(dx, dy, dw, dh, iw, ih, pix, alpha, _premul) =>
        dom_canvas_blit_rgba_js(ctx, dx, dy, dw, dh, iw, ih, pix, alpha)
    }
    ops += 1
  }
  ops
}

///|
priv struct DomCanvasState {
  el : @Dom.Element
  id : Int32
  key : Int32
  mut backend : String
  stats : DomBatchStats
  mut batch : Bytes?
  mut rgba : Bytes?
  mut rgba_w : Int32
  mut rgba_h : Int32
  mut prop_w : Double
  mut prop_h : Double
  mut layout_w : Double
  mut layout_h : Double
  mut scale_override : Double
  mut dirty : Bool
  mut last_ops : Int32
  mut renders : Int32
  mut emit : ((@UiHostCore.HostEvent) -> Unit)?
  mut unobserve : () -> Unit
}

///|
fn DomCanvasState::new(el : @Dom.Element, id : Int32) -> DomCanvasState {
  {
    el,
    id,
    key: dom_canvas_register_key(el),
    backend: @UiGpu.default_gpu_backend(),
    stats: DomBatchStats::new(),
    batch: None,
    rgba: None,
    rgba_w: 0,
    rgba_h: 0,
    prop_w: 0.0,
    prop_h: 0.0,
    layout_w: 0.0,
    layout_h: 0.0,
    scale_override: 0.0,
    dirty: false,
    last_ops: 0,
    renders: 0,
    emit: None,
    unobserve: fn() {  },
  }
}

///|
/// Logical size of a canvas view: its UiHost frame, else its width / height
/// props, else the element's CSS box. Sessions without engine layout (the
/// browser lays the page out) never give a canvas a frame, so a flex-grown
/// `ui:custom:canvas` is sized from the CSS box, like the gpu view.
fn dom_canvas_size(st : DomCanvasState) -> (Double, Double) {
  let (w, h) = @UiCanvas.canvas_effective_size(
    st.layout_w,
    st.layout_h,
    st.prop_w,
    st.prop_h,
  )
  if w > 0.0 && h > 0.0 {
    return (w, h)
  }
  let css = dom_gpu_css_size_js(st.el.as_any())
  let cw = dom_gpu_num_at_js(css, 0)
  let ch = dom_gpu_num_at_js(css, 1)
  (if w > 0.0 { w } else { cw }, if h > 0.0 { h } else { ch })
}

///|
fn dom_canvas_scale(st : DomCanvasState) -> Double {
  if st.scale_override > 0.0 {
    st.scale_override
  } else {
    dom_canvas_dpr_js()
  }
}

///|
fn dom_canvas_paint(st : DomCanvasState, emit_event : Bool) -> Int32 {
  let (w, h) = dom_canvas_size(st)
  if w <= 0.0 || h <= 0.0 {
    return 0
  }
  let scale = dom_canvas_scale(st)
  let pw = (w * scale).round().to_int().max(1)
  let ph = (h * scale).round().to_int().max(1)
  let mut ops = 0
  match st.batch {
    Some(hdb1) =>
      match
        dom_present_hdb1(
          st.el,
          st.key,
          st.id,
          st.backend,
          w,
          h,
          scale,
          hdb1,
          st.stats,
        ) {
        Ok(frame) => ops = frame.ops
        Err(_) => return 0
      }
    None => {
      let ctx = dom_canvas_prepare_2d_js(st.el.as_any(), pw, ph, scale)
      if @JsRuntime.is_nullish(ctx) {
        return 0
      }
      match st.rgba {
        Some(bs) => {
          let rw = if st.rgba_w > 0 { st.rgba_w } else { pw }
          let rh = if st.rgba_h > 0 { st.rgba_h } else { ph }
          dom_canvas_put_rgba_js(ctx, rw, rh, bs)
          ops = 1
        }
        None => dom_canvas_clear_js(st.el.as_any())
      }
    }
  }
  st.dirty = false
  st.last_ops = ops
  st.renders += 1
  if emit_event {
    match st.emit {
      Some(emit) =>
        emit(Custom("rendered", [Num(ops.to_double()), Num(w), Num(h)]))
      None => ()
    }
  }
  ops
}

///|
/// Register the built-in HTML5 `<canvas>` 2D Canvas plugin (`ui:custom:canvas`)
/// on `session` backed by `surface`.
pub fn register_canvas_view(
  surface : DomNativeSurface,
  session : @UiHost.UiHostSession[Int32],
) -> Unit {
  // Canvas 2D measureText and canvas text alignment measure with the
  // browser's measureText in the replay's font.
  @UiCanvas.install_text_measurer(Some(dom_canvas_text_advance_js))
  let states : Map[Int32, DomCanvasState] = Map([])
  session.define_view(
    @UiCanvas.CANVAS_VIEW_NAME,
    @UiHostCore.HostCustomViewSpec::make(
      create=fn() {
        let el = surface.take_adopted_or_create_el("canvas")
        let id = surface.register_view(el)
        let st = DomCanvasState::new(el, id)
        states[id] = st
        // A browser-laid-out canvas changes size without a UiHost frame:
        // repaint at the new CSS size and tell listeners (`resize` with
        // the logical width / height) so they can rebuild their batch.
        st.unobserve = dom_gpu_observe_resize_js(el.as_any(), fn() {
          let (w, h) = dom_canvas_size(st)
          if w <= 0.0 || h <= 0.0 {
            return
          }
          ignore(dom_canvas_paint(st, false))
          match st.emit {
            Some(emit) => emit(Custom("resize", [Num(w), Num(h)]))
            None => ()
          }
        })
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
              (None, Some(prev)) if physical_equal(prev, bs) => ()
              (None, Some(prev)) if @UiCanvas.draw_batch_is_visually_empty(prev) &&
                @UiCanvas.draw_batch_is_visually_empty(bs) =>
                st.batch = Some(bs)
              _ => {
                st.batch = Some(bs)
                st.rgba = None
                st.dirty = true
              }
            }
          CustomProp("rgba", Bytes(bs)) => {
            st.rgba = Some(bs)
            st.batch = None
            st.dirty = true
          }
          CustomProp("rgba_width", Num(n)) => {
            st.rgba_w = n.to_int()
            st.dirty = true
          }
          CustomProp("rgba_height", Num(n)) => {
            st.rgba_h = n.to_int()
            st.dirty = true
          }
          Width(n) | CustomProp("width", Num(n)) => {
            st.prop_w = n
            st.dirty = true
          }
          Height(n) | CustomProp("height", Num(n)) => {
            st.prop_h = n
            st.dirty = true
          }
          CustomProp("scale", Num(n)) => {
            st.scale_override = n
            st.dirty = true
          }
          CustomProp("clear", Bool(true)) => {
            st.batch = None
            st.rgba = None
            st.last_ops = 0
            st.dirty = true
          }
          CustomProp("backend", Str(s)) => {
            let b = @UiGpu.normalize_gpu_backend(s)
            if b != st.backend {
              st.backend = b
              st.dirty = true
            }
          }
          CustomProp("resize_enabled", Bool(_)) => ()
          _ => ()
        }
      },
      unset_prop=fn(id, key) {
        guard states.get(id) is Some(st) else { return }
        match key {
          "batch" => {
            st.batch = None
            st.dirty = true
          }
          "rgba" => {
            st.rgba = None
            st.dirty = true
          }
          "width" => {
            st.prop_w = 0.0
            st.dirty = true
          }
          "height" => {
            st.prop_h = 0.0
            st.dirty = true
          }
          "scale" => {
            st.scale_override = 0.0
            st.dirty = true
          }
          "backend" => {
            st.backend = @UiGpu.default_gpu_backend()
            st.dirty = true
          }
          "resize_enabled" => ()
          _ => ()
        }
      },
      set_frame=fn(id, _x, _y, w, h) {
        guard states.get(id) is Some(st) else { return }
        if st.layout_w != w || st.layout_h != h {
          st.layout_w = w
          st.layout_h = h
          st.dirty = true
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
            st.dirty = true
            Ok(Num(dom_canvas_paint(st, true).to_double()))
          }
          ("flush", _) => {
            let ops = if st.dirty {
              dom_canvas_paint(st, true)
            } else {
              st.last_ops
            }
            Ok(Num(ops.to_double()))
          }
          ("clear", _) => {
            st.batch = None
            st.rgba = None
            st.last_ops = 0
            st.dirty = false
            dom_canvas_clear_js(st.el.as_any())
            Ok(Bool(true))
          }
          ("readback_rgba", _) => {
            let (w, h) = dom_canvas_size(st)
            let scale = dom_canvas_scale(st)
            let pw = (w * scale).round().to_int()
            let ph = (h * scale).round().to_int()
            if pw <= 0 || ph <= 0 {
              return Err("canvas has zero dimensions")
            }
            match dom_canvas_snapshot_rgba(st.el) {
              Some((bs, _, _)) => Ok(Bytes(bs))
              None =>
                match st.rgba {
                  Some(bs) => Ok(Bytes(bs))
                  None => Err("DOM 2D context readback_rgba unavailable")
                }
            }
          }
          ("stats", _) => {
            let (w, h) = dom_canvas_size(st)
            Ok(
              Str(
                dom_canvas_stats_with_renderer(
                  @UiCanvas.canvas_stats_json(
                    "dom-2d",
                    w,
                    h,
                    dom_canvas_scale(st),
                    st.last_ops,
                    st.renders,
                  ),
                  st.backend,
                  st.stats,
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
            (st.unobserve)()
            dom_canvas_release_renderer(st.id, st.backend)
            dom_canvas_unregister_key(st.key)
            dom_canvas_clear_js(st.el.as_any())
            states.remove(id)
          }
          None => ()
        }
      },
    ),
  )
  ignore(
    session.add_after_flush_hook(fn() {
      for _, st in states {
        if st.dirty {
          ignore(dom_canvas_paint(st, true))
        }
      }
    }),
  )
  session.register_op_namespace(@UiCanvas.CANVAS_OP_PREFIX, fn(
    name,
    _target,
    _arg,
  ) {
    match name {
      "canvas:info" =>
        Ok(Str(@UiCanvas.canvas_info_json("dom-2d", states.length())))
      _ => Err("unknown canvas op: \{name}")
    }
  })
  ignore(
    session.add_dispose_hook(fn() {
      for _, st in states {
        (st.unobserve)()
        dom_canvas_release_renderer(st.id, st.backend)
        dom_canvas_unregister_key(st.key)
        dom_canvas_clear_js(st.el.as_any())
        st.emit = None
      }
      states.clear()
    }),
  )
}
