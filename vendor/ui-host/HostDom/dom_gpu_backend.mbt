///|
/// Renderer selection for the DOM `<canvas>` gpu / canvas views. The
/// `backend` prop picks Canvas 2D (`"native"`) or an installed
/// `@UiGpu.GpuBatchRenderer` (`"webgpu"`, e.g. `HostWebGPUDom` over
/// `navigator.gpu`); the renderer reaches the view's `<canvas>` through
/// `GpuNativeSurface::DomCanvas(key)` and `dom_canvas_element(key)`.
///
/// A `<canvas>` keeps the first context it hands out (`"2d"` or
/// `"webgpu"`), so a view never mixes them: once a renderer drew into it,
/// Canvas 2D fallback is off for that element and vice versa.

///|
let dom_canvas_by_key : Map[Int32, @Dom.Element] = Map([])

///|
let dom_canvas_next_key : Ref[Int32] = { val: 1, }

///|
/// Register a `<canvas>` the HostDom views do not own (benchmarks, parity
/// renders) so a batch renderer can reach it as `DomCanvas(key)`.
pub fn dom_canvas_register_element(el : @Dom.Element) -> Int32 {
  dom_canvas_register_key(el)
}

///|
/// Forget a key from `dom_canvas_register_element`.
pub fn dom_canvas_unregister_element(key : Int32) -> Unit {
  dom_canvas_unregister_key(key)
}

///|
fn dom_canvas_register_key(el : @Dom.Element) -> Int32 {
  let key = dom_canvas_next_key.val
  dom_canvas_next_key.val = key + 1
  dom_canvas_by_key[key] = el
  key
}

///|
fn dom_canvas_unregister_key(key : Int32) -> Unit {
  dom_canvas_by_key.remove(key)
}

///|
/// The `<canvas>` of a live DOM gpu / canvas view by its key (the payload
/// of `GpuNativeSurface::DomCanvas`).
pub fn dom_canvas_element(key : Int32) -> @Dom.Element? {
  dom_canvas_by_key.get(key)
}

///|
extern "js" fn dom_now_ms_js() -> Double =
  #|() => (typeof performance !== "undefined" && performance && typeof performance.now === "function" ? performance.now() : Date.now())

///|
/// `"2d"`, `"webgpu"` or `""`: the context a host renderer took on `el`.
extern "js" fn dom_canvas_context_kind_js(el : @JsRuntime.Any) -> String =
  #|(el) => (el && typeof el.__uhCtx === "string" ? el.__uhCtx : "")

///|
/// Record that `kind` (`"2d"` / `"webgpu"`) owns `el`'s drawing buffer.
pub fn dom_canvas_mark_context(el : @Dom.Element, kind : String) -> Unit {
  dom_canvas_mark_context_js(el.as_any(), kind)
}

///|
extern "js" fn dom_canvas_mark_context_js(
  el : @JsRuntime.Any,
  kind : String,
) -> Unit =
  #|(el, kind) => { if (el) el.__uhCtx = kind; }

///|
/// Context kind of `el` (`"2d"`, `"webgpu"`, `""` before the first frame).
pub fn dom_canvas_context_kind(el : @Dom.Element) -> String {
  dom_canvas_context_kind_js(el.as_any())
}

///|
/// Copy the displayed pixels of `el` (any context) as RGBA8 at its backing
/// size (`None` when the canvas is empty or tainted). For a `"webgpu"`
/// canvas the copy is taken through `drawImage`, which needs the frame to be
/// the current one (call it in the task that presented).
extern "js" fn dom_canvas_snapshot_rgba_js(
  el : @JsRuntime.Any,
) -> @JsRuntime.Any =
  #|(el) => {
  #|  if (!el || !(el.width > 0) || !(el.height > 0)) return null;
  #|  try {
  #|    let ctx = null;
  #|    if (el.__uhCtx === "2d") ctx = el.getContext("2d");
  #|    if (!ctx) {
  #|      const tmp = (typeof OffscreenCanvas === "function") ? new OffscreenCanvas(el.width, el.height) : Object.assign(document.createElement("canvas"), { width: el.width, height: el.height });
  #|      ctx = tmp.getContext("2d");
  #|      if (!ctx) return null;
  #|      ctx.drawImage(el, 0, 0);
  #|    }
  #|    const img = ctx.getImageData(0, 0, el.width, el.height);
  #|    return new Uint8Array(img.data.buffer, img.data.byteOffset, img.data.byteLength);
  #|  } catch (_) {
  #|    return null;
  #|  }
  #|}

///|
/// RGBA8 copy of `el`'s displayed pixels (see `dom_canvas_snapshot_rgba_js`)
/// with its backing width and height.
pub fn dom_canvas_snapshot_rgba(el : @Dom.Element) -> (Bytes, Int32, Int32)? {
  let any = el.as_any()
  let arr = dom_canvas_snapshot_rgba_js(any)
  if @JsRuntime.is_nullish(arr) {
    return None
  }
  let w = dom_canvas_width_js(any)
  let h = dom_canvas_height_js(any)
  Some((@JsRuntime.from_any(arr), w, h))
}

///|
extern "js" fn dom_canvas_width_js(el : @JsRuntime.Any) -> Int32 =
  #|(el) => (el && el.width ? el.width | 0 : 0)

///|
extern "js" fn dom_canvas_height_js(el : @JsRuntime.Any) -> Int32 =
  #|(el) => (el && el.height ? el.height | 0 : 0)

///|
/// Per-view batch presentation state shared by the gpu and canvas views.
priv struct DomBatchStats {
  mut renderer_label : String
  mut frames : Int32
  mut last_ms : Double
  mut error : String
}

///|
fn DomBatchStats::new() -> DomBatchStats {
  { renderer_label: "", frames: 0, last_ms: 0.0, error: "", }
}

///|
/// Draw `hdb1` on a registered `<canvas>` (`key` from
/// `dom_canvas_register_element`, `node` names it to the renderer) the
/// way the gpu / canvas views do: `backend` `"webgpu"` goes through the
/// installed renderer, `"native"` through Canvas 2D. Returns the frame
/// (`cpu_ms` = decode + draw + submit) and the renderer label.
pub fn dom_canvas_present_hdb1(
  el : @Dom.Element,
  key : Int32,
  node : Int32,
  backend : String,
  w : Double,
  h : Double,
  scale : Double,
  hdb1 : Bytes,
) -> Result[(@UiGpu.GpuBatchFrame, String), String] {
  let stats = DomBatchStats::new()
  dom_present_hdb1(
    el,
    key,
    node,
    @UiGpu.normalize_gpu_backend(backend),
    w,
    h,
    scale,
    hdb1,
    stats,
  ).map(fn(f) { (f, stats.renderer_label) })
}

///|
/// Draw `hdb1` (DIPs) on the view's `<canvas>` `el` at `w` x `h` DIPs and
/// `scale` px per DIP: through the renderer installed for `backend` when
/// there is one (and the canvas is not bound to Canvas 2D), else with Canvas
/// 2D. A failed renderer frame falls back to Canvas 2D only while the canvas
/// has no WebGPU context yet.
fn dom_present_hdb1(
  el : @Dom.Element,
  key : Int32,
  node : Int32,
  backend : String,
  w : Double,
  h : Double,
  scale : Double,
  hdb1 : Bytes,
  stats : DomBatchStats,
) -> Result[@UiGpu.GpuBatchFrame, String] {
  if w <= 0.0 || h <= 0.0 {
    return Err("canvas has zero dimensions")
  }
  let (pw, ph) = @UiGpu.gpu_pixel_size(w, h, scale)
  let any = el.as_any()
  if backend != @UiGpu.GPU_BACKEND_NATIVE &&
    dom_canvas_context_kind_js(any) != "2d" {
    match @UiGpu.gpu_batch_renderer_for(backend) {
      Some(r) =>
        match (r.present)(node, DomCanvas(key), pw, ph, scale, hdb1) {
          Ok(frame) => {
            stats.renderer_label = (r.label)()
            stats.frames += 1
            stats.last_ms = frame.cpu_ms
            stats.error = ""
            return Ok(frame)
          }
          Err(e) => {
            stats.error = e
            if dom_canvas_context_kind_js(any) == "webgpu" {
              return Err(e)
            }
          }
        }
      None => ()
    }
  }
  let t0 = dom_now_ms_js()
  let ctx = dom_canvas_prepare_2d_js(any, pw, ph, scale)
  if @JsRuntime.is_nullish(ctx) {
    let e = "Canvas 2D context unavailable"
    stats.error = e
    return Err(e)
  }
  dom_canvas_mark_context_js(any, "2d")
  guard @UiCanvas.draw_batch_decode(hdb1) is Some(cmds) else {
    stats.error = "not an HDB1 draw batch"
    return Err(stats.error)
  }
  let ops = replay_hdb1_on_dom_2d(ctx, cmds)
  let ms = dom_now_ms_js() - t0
  stats.renderer_label = "Canvas 2D"
  stats.frames += 1
  stats.last_ms = ms
  if backend == @UiGpu.GPU_BACKEND_NATIVE {
    stats.error = ""
  }
  Ok({ ops, draw_calls: 0, cpu_ms: ms, })
}

///|
/// Let the renderer of `backend` drop what it holds for view `node`.
fn dom_canvas_release_renderer(node : Int32, backend : String) -> Unit {
  match @UiGpu.gpu_batch_renderer_for(backend) {
    Some(r) => (r.release)(node)
    None => ()
  }
}

///|
/// Append the active renderer (`"Canvas 2D"` / `"WebGPU (Browser)"`), the
/// selected backend, frames, last frame time and error to a canvas `stats`
/// JSON object.
fn dom_canvas_stats_with_renderer(
  json : String,
  backend : String,
  stats : DomBatchStats,
) -> String {
  guard json.has_suffix("}") else { return json }
  let body = json.exact_view(start=0, end=json.length() - 1).to_owned()
  let err = @UiGpu.gpu_renderer_json_field(stats.error).replace(
    old="\"renderer\"",
    new="\"error\"",
  )
  "\{body},\{@UiGpu.gpu_renderer_json_field(stats.renderer_label)},\"gpu_backend\":\"\{backend}\",\"frames\":\{stats.frames},\"last_ms\":\{stats.last_ms},\{err}}"
}
