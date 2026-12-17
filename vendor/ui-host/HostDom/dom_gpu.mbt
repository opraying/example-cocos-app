///|
/// Browser DOM `<canvas data-gpu-surface="true">` GPU Surface plugin (`ui:custom:gpu`)
/// and unified `register_default_plugins` bundle for `HostDom`.

///|
extern "js" fn dom_gpu_dpr_js() -> Double =
  #|() => (typeof globalThis.devicePixelRatio === "number" && globalThis.devicePixelRatio > 0 ? globalThis.devicePixelRatio : 1.0)

///|
extern "js" fn dom_gpu_sync_canvas_js(
  el : @JsRuntime.Any,
  px_w : Int32,
  px_h : Int32,
  fmt : String,
) -> Unit =
  #|(el, px_w, px_h, fmt) => {
  #|  if (!el) return;
  #|  if (el.width !== px_w) el.width = px_w;
  #|  if (el.height !== px_h) el.height = px_h;
  #|  if (typeof el.setAttribute === "function") {
  #|    el.setAttribute("data-gpu-surface", "true");
  #|    el.setAttribute("data-gpu-format", fmt);
  #|  }
  #|}

///|
extern "js" fn dom_gpu_has_webgpu_js() -> Bool =
  #|() => Boolean(typeof navigator !== "undefined" && navigator && navigator.gpu)

///|
extern "js" fn dom_gpu_present_rgba_js(
  el : @JsRuntime.Any,
  pw : Int32,
  ph : Int32,
  bytes : Bytes,
) -> Bool =
  #|(el, pw, ph, bytes) => {
  #|  if (!el || typeof el.getContext !== "function" || el.__uhCtx === "webgpu") return false;
  #|  const ctx = el.getContext("2d");
  #|  if (!ctx || typeof ctx.putImageData !== "function" || typeof ImageData !== "function") return false;
  #|  el.__uhCtx = "2d";
  #|  const arr = bytes instanceof Uint8Array ? bytes : new Uint8Array(bytes);
  #|  ctx.putImageData(new ImageData(new Uint8ClampedArray(arr.subarray(0, pw * ph * 4)), pw, ph), 0, 0);
  #|  return true;
  #|}

///|
/// CSS box of `el` in DIPs (`[w, h]`): the size of a view the browser lays
/// out (flex grow) when UiHost gave it no frame and no width / height prop.
extern "js" fn dom_gpu_css_size_js(el : @JsRuntime.Any) -> @JsRuntime.Any =
  #|(el) => {
  #|  if (!el || typeof el.getBoundingClientRect !== "function") return [0, 0];
  #|  const r = el.getBoundingClientRect();
  #|  return [r.width || 0, r.height || 0];
  #|}

///|
extern "js" fn dom_gpu_num_at_js(arr : @JsRuntime.Any, i : Int32) -> Double =
  #|(arr, i) => (arr && +arr[i]) || 0

///|
/// Re-run `cb` whenever the browser resizes `el` (`ResizeObserver`); returns
/// the disconnect function.
extern "js" fn dom_gpu_observe_resize_js(
  el : @JsRuntime.Any,
  cb : () -> Unit,
) -> () -> Unit =
  #|(el, cb) => {
  #|  if (!el || typeof ResizeObserver !== "function") return () => {};
  #|  let last = "";
  #|  const obs = new ResizeObserver((entries) => {
  #|    const r = entries && entries[0] && entries[0].contentRect;
  #|    const k = r ? (Math.round(r.width) + "x" + Math.round(r.height)) : "";
  #|    if (k === last) return;
  #|    last = k;
  #|    cb();
  #|  });
  #|  obs.observe(el);
  #|  return () => obs.disconnect();
  #|}

///|
/// Logical size of a gpu view: its UiHost frame, else its width / height
/// props, else (CSS-laid-out views) the element's CSS box.
fn dom_gpu_size(v : @UiGpuView.GpuView, el : @Dom.Element) -> (Double, Double) {
  let (w, h) = v.layout_size()
  if w > 0.0 && h > 0.0 {
    return (w, h)
  }
  let css = dom_gpu_css_size_js(el.as_any())
  let cw = dom_gpu_num_at_js(css, 0)
  let ch = dom_gpu_num_at_js(css, 1)
  (if w > 0.0 { w } else { cw }, if h > 0.0 { h } else { ch })
}

///|
/// Snapshot emitted when a DOM `ui:custom:gpu` `<canvas>` becomes ready or resizes.
pub(all) struct DomGpuSurfaceEvent {
  host_node_id : Int32
  handle : Int32
  element : @Dom.Element
  width : Double
  height : Double
  pixel_width : Int32
  pixel_height : Int32
  scale : Double
  format : @UiGpu.GpuPixelFormat
}

///|
/// Native half of a DOM gpu view.
priv struct DomGpuNative {
  el : @Dom.Element
  key : Int32
  stats : DomBatchStats
  mut unobserve : () -> Unit
}

///|
/// Register the HTML5 `<canvas data-gpu-surface="true">` GPU Surface plugin
/// (`ui:custom:gpu`) on `session` backed by `surface`.
pub fn register_gpu_view(
  surface : DomNativeSurface,
  session : @UiHost.UiHostSession[Int32],
  on_surface_ready? : (DomGpuSurfaceEvent) -> Unit,
  on_surface_resize? : (DomGpuSurfaceEvent) -> Unit,
  on_surface_destroy? : (Int32, Int32) -> Unit,
) -> Unit {
  let natives : Map[Int32, DomGpuNative] = Map([])
  let views_ref : Ref[@UiGpuView.GpuViews?] = Ref(None)
  let size = fn(v : @UiGpuView.GpuView) {
    match natives.get(v.id) {
      Some(n) => dom_gpu_size(v, n.el)
      None => v.layout_size()
    }
  }
  let driver = @UiGpuView.GpuViewDriver::new(
    kind="dom-webgpu",
    native_label="Canvas 2D",
    has_device=dom_gpu_has_webgpu_js,
    now_ms=dom_now_ms_js,
    size~,
    create=fn() {
      let el = create_el_or_abort(surface.doc, "canvas")
      let id = surface.register_view(el)
      dom_gpu_sync_canvas_js(el.as_any(), 0, 0, "bgra8unorm")
      let n : DomGpuNative = {
        el,
        key: dom_canvas_register_key(el),
        stats: DomBatchStats::new(),
        unobserve: fn() {  },
      }
      natives[id] = n
      // A browser-laid-out canvas changes size without a UiHost frame.
      n.unobserve = dom_gpu_observe_resize_js(el.as_any(), fn() {
        match views_ref.val {
          Some(views) =>
            match views.get(id) {
              Some(v) => views.sync(v)
              None => ()
            }
          None => ()
        }
      })
      (id, true)
    },
    device_scale=fn(_v) { dom_gpu_dpr_js() },
    resize=fn(v, w, h, scale) {
      guard natives.get(v.id) is Some(n) else { return None }
      let (px_w, px_h) = @UiGpu.gpu_pixel_size(w, h, scale)
      dom_gpu_sync_canvas_js(
        n.el.as_any(),
        px_w,
        px_h,
        @UiGpu.gpu_pixel_format_name(v.format),
      )
      Some((px_w, px_h))
    },
    present_batch=fn(v, hdb1) {
      guard natives.get(v.id) is Some(n) else { return Err("gpu node gone") }
      let (w, h) = size(v)
      let r = dom_present_hdb1(
        n.el,
        n.key,
        v.id,
        v.backend,
        w,
        h,
        v.scale_or(dom_gpu_dpr_js()),
        hdb1,
        n.stats,
      )
      v.set_renderer_error(n.stats.error)
      match r {
        Ok(frame) => Ok((frame.ops, n.stats.renderer_label))
        Err(e) => Err(e)
      }
    },
    present_rgba=fn(v, bs) {
      guard natives.get(v.id) is Some(n) else { return Err("gpu node gone") }
      let (w, h) = size(v)
      let (px_w, px_h) = @UiGpu.gpu_pixel_size(
        w,
        h,
        v.scale_or(dom_gpu_dpr_js()),
      )
      if px_w <= 0 || px_h <= 0 {
        return Err("gpu surface has zero dimensions")
      }
      if dom_gpu_present_rgba_js(n.el.as_any(), px_w, px_h, bs) {
        Ok(())
      } else {
        Err("DOM 2D image upload unavailable for gpu present_rgba")
      }
    },
    clear=fn(v) {
      match natives.get(v.id) {
        Some(n) => dom_canvas_clear_js(n.el.as_any())
        None => ()
      }
    },
    backend_changed=fn(v, old) { dom_canvas_release_renderer(v.id, old) },
    command=fn(v, name, _arg) {
      guard natives.get(v.id) is Some(n) else { return None }
      match name {
        "readback_rgba" =>
          Some(
            match dom_canvas_snapshot_rgba(n.el) {
              Some((bs, _, _)) => Ok(Bytes(bs))
              None => Err("gpu surface readback unavailable")
            },
          )
        _ => None
      }
    },
    surface_changed=fn(v, first, changed) {
      guard natives.get(v.id) is Some(n) else { return }
      let (w, h) = size(v)
      let ev : DomGpuSurfaceEvent = {
        host_node_id: v.id,
        handle: v.handle,
        element: n.el,
        width: w,
        height: h,
        pixel_width: v.px_w,
        pixel_height: v.px_h,
        scale: v.scale,
        format: v.format,
      }
      if first {
        match on_surface_ready {
          Some(cb) => cb(ev)
          None => ()
        }
      }
      if changed {
        match on_surface_resize {
          Some(cb) => cb(ev)
          None => ()
        }
      }
    },
    destroy=fn(id, v) {
      match (on_surface_destroy, v) {
        (Some(cb), Some(v)) => cb(id, v.handle)
        _ => ()
      }
      guard natives.get(id) is Some(n) else { return }
      natives.remove(id)
      (n.unobserve)()
      match v {
        Some(v) => dom_canvas_release_renderer(id, v.backend)
        None => ()
      }
      dom_canvas_unregister_key(n.key)
      dom_canvas_clear_js(n.el.as_any())
    },
  )
  let views = @UiGpuView.GpuViews::new(driver)
  views_ref.val = Some(views)
  views.install(session.view_context())
}

///|
/// Default DOM horizontal plugin bundle (`ui:custom:canvas`, `ui:custom:gpu`,
/// `ui:custom:webview`, `ui:custom:video`).
pub fn register_default_plugins(
  surface : DomNativeSurface,
  session : @UiHost.UiHostSession[Int32],
) -> Unit {
  register_canvas_view(surface, session)
  register_gpu_view(surface, session)
  register_webview_view(surface, session)
  register_video_view(surface, session)
}
