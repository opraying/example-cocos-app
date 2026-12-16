///|
/// One page-wide browser WebGPU device (`navigator.gpu`) for every DOM gpu /
/// canvas view whose `backend` prop is `"webgpu"`: each view's `<canvas>`
/// gets a `GPUCanvasContext` registered on the shared `WebGpuExecutor`
/// (region id = host node id), and frames are drawn by one shared
/// `CanvasWebGpuRenderer` (pipelines, buffers and the glyph atlas are reused
/// across views and frames).

///|
extern "js" fn hub_now_ms_js() -> Double =
  #|() => (typeof performance !== "undefined" && performance && typeof performance.now === "function" ? performance.now() : Date.now())

///|
extern "js" fn hub_canvas_webgpu_context_js(
  el : @JsRuntime.Any,
  px_w : Int32,
  px_h : Int32,
) -> @JsRuntime.Any =
  #|(el, pw, ph) => {
  #|  if (!el || typeof el.getContext !== "function") return null;
  #|  if (el.__uhCtx === "2d") return null;
  #|  if (el.width !== pw) el.width = pw;
  #|  if (el.height !== ph) el.height = ph;
  #|  const ctx = el.getContext("webgpu");
  #|  if (ctx) el.__uhCtx = "webgpu";
  #|  return ctx || null;
  #|}

///|
extern "js" fn hub_canvas_resize_js(
  el : @JsRuntime.Any,
  px_w : Int32,
  px_h : Int32,
) -> Unit =
  #|(el, pw, ph) => {
  #|  if (!el) return;
  #|  if (el.width !== pw) el.width = pw;
  #|  if (el.height !== ph) el.height = ph;
  #|}

///|
/// HDB1 colours are sRGB-encoded already and blended in that space (as
/// Canvas 2D does), so an `*-srgb` format is swapped for its UNORM twin.
fn dom_hub_surface_format(preferred : @gpu.TextureFormat) -> @gpu.TextureFormat {
  match preferred {
    BGRA8UnormSrgb => BGRA8Unorm
    RGBA8UnormSrgb => RGBA8Unorm
    f => f
  }
}

///|
priv struct DomHubSlot {
  key : Int32
  canvas : @gpu.GpuCanvasContext
  mut px_w : Int32
  mut px_h : Int32
}

///|
/// Shared browser WebGPU device + HDB1 renderer for a page's DOM views.
pub struct WebGpuDomHub {
  priv exec : @browser.WebGpuExecutor
  priv context : @gpu.GpuContext
  priv device : @gpu.GpuDevice
  priv renderer : @UiCanvasWebGPU.CanvasWebGpuRenderer
  priv slots : Map[Int32, DomHubSlot]
  priv now_ms : () -> Double
  /// Last error (`""` when the last present succeeded)
  mut last_error : String
  /// Frames presented
  mut frames : Int32
  /// CPU time of the last present (decode + plan + encode + submit), ms
  mut last_ms : Double
  /// Stats of the last frame
  mut last_stats : @UiCanvasWebGPU.CanvasRenderStats?
  priv mut clear : @gpu.Color
}

///|
/// `true` when the page exposes `navigator.gpu`.
pub fn webgpu_dom_available() -> Bool {
  @browser.WebGpuExecutor::is_webgpu_available()
}

///|
/// Build a hub on an acquired browser executor (`text` shapes and
/// rasterizes `DrawText` glyphs; `DomCanvasText` by default).
pub fn WebGpuDomHub::new(
  exec : @browser.WebGpuExecutor,
  text~ : &@UiCanvas.CanvasTextRasterizer = DomCanvasText::new(),
) -> WebGpuDomHub raise @gpu.GpuError {
  let context = @gpu.GpuContext::new(exec)
  let device = context.device()
  let renderer = @UiCanvasWebGPU.CanvasWebGpuRenderer::new(device, text~)
  {
    exec,
    context,
    device,
    renderer,
    slots: Map([]),
    now_ms: hub_now_ms_js,
    last_error: "",
    frames: 0,
    last_ms: 0.0,
    last_stats: None,
    clear: { r: 0.0, g: 0.0, b: 0.0, a: 0.0, },
  }
}

///|
/// Acquire the browser's default adapter + device (asynchronous) and build
/// a hub on it; `on_error` gets the reason when WebGPU is unavailable.
pub fn WebGpuDomHub::request(
  on_ready : (WebGpuDomHub) -> Unit,
  on_error : (String) -> Unit,
  text~ : &@UiCanvas.CanvasTextRasterizer = DomCanvasText::new(),
) -> Unit {
  @browser.WebGpuExecutor::request_default_async(
    fn(exec) {
      let hub = WebGpuDomHub::new(exec, text~) catch {
        e => {
          on_error("renderer init failed: \{e.message()}")
          return
        }
      }
      on_ready(hub)
    },
    on_error,
  )
}

///|
/// Install this hub as the `"webgpu"` batch renderer of every gpu / canvas
/// view (`@UiGpu.install_gpu_batch_renderer`).
pub fn WebGpuDomHub::install(self : WebGpuDomHub) -> Unit {
  @UiGpu.install_gpu_batch_renderer(self.batch_renderer())
}

///|
/// Clear colour of every frame (transparent by default).
pub fn WebGpuDomHub::set_clear_color(
  self : WebGpuDomHub,
  r : Double,
  g : Double,
  b : Double,
  a : Double,
) -> Unit {
  self.clear = { r, g, b, a, }
}

///|
/// `"WebGPU (Browser)"`.
pub fn WebGpuDomHub::label(self : WebGpuDomHub) -> String {
  ignore(self)
  "WebGPU (Browser)"
}

///|
/// GPU adapter description (vendor / architecture) of the device.
pub fn WebGpuDomHub::adapter(self : WebGpuDomHub) -> String {
  let info = self.device.adapter_info()
  let parts = [info.vendor, info.architecture, info.description].filter(fn(s) {
    s != ""
  })
  parts.join(" ")
}

///|
/// Live views drawing through this hub.
pub fn WebGpuDomHub::view_count(self : WebGpuDomHub) -> Int32 {
  self.slots.length()
}

///|
/// The shared renderer (stats in `last`).
pub fn WebGpuDomHub::renderer(
  self : WebGpuDomHub,
) -> @UiCanvasWebGPU.CanvasWebGpuRenderer {
  self.renderer
}

///|
/// Render `hdb1` (DIPs) into the `<canvas>` of DOM view `node`
/// (`surface` = `DomCanvas(key)`) at `px_w` x `px_h` device pixels
/// (`scale` px per DIP); the browser shows it at the end of the task.
pub fn WebGpuDomHub::present(
  self : WebGpuDomHub,
  node : Int32,
  surface : @UiGpu.GpuNativeSurface,
  px_w : Int32,
  px_h : Int32,
  scale : Double,
  hdb1 : Bytes,
) -> Result[@UiGpu.GpuBatchFrame, String] {
  let t0 = (self.now_ms)()
  guard surface is DomCanvas(key) else {
    return Err("webgpu (browser) present: needs a DOM canvas surface")
  }
  if px_w <= 0 || px_h <= 0 {
    return Err("webgpu present: zero-size surface")
  }
  guard @HostDom.dom_canvas_element(key) is Some(el) else {
    return Err("webgpu present: canvas \{key} is gone")
  }
  guard @UiCanvas.draw_batch_decode(hdb1) is Some(cmds) else {
    return Err("webgpu present: not an HDB1 draw batch")
  }
  let result = try {
    let slot = match self.slots.get(node) {
      Some(s) if s.key == key => {
        if s.px_w != px_w || s.px_h != px_h {
          hub_canvas_resize_js(el.as_any(), px_w, px_h)
          s.canvas.configure(
            width=px_w.reinterpret_as_uint(),
            height=px_h.reinterpret_as_uint(),
            format=s.canvas.format(),
            usage=@gpu.TEXTURE_USAGE_RENDER_ATTACHMENT,
          )
          s.px_w = px_w
          s.px_h = px_h
        }
        s
      }
      old => {
        if old is Some(_) {
          self.release(node)
        }
        let raw = hub_canvas_webgpu_context_js(el.as_any(), px_w, px_h)
        guard @jsgpu.GPUCanvasContext::cast(raw) is Some(ctx) else {
          raise @gpu.GpuError::GpuError(
            "canvas has no WebGPU context (bound to Canvas 2D?)",
          )
        }
        self.exec.register_surface_context(node, ctx)
        let format = dom_hub_surface_format(
          self.device.preferred_surface_format(node),
        )
        let c = self.device.get_canvas_context(
          node,
          width=px_w.reinterpret_as_uint(),
          height=px_h.reinterpret_as_uint(),
          format~,
          usage=@gpu.TEXTURE_USAGE_RENDER_ATTACHMENT,
        )
        c.set_preserve_drawing_buffer(false)
        c.set_alpha_opaque(false)
        c.configure(
          width=px_w.reinterpret_as_uint(),
          height=px_h.reinterpret_as_uint(),
          format~,
          usage=@gpu.TEXTURE_USAGE_RENDER_ATTACHMENT,
        )
        let s : DomHubSlot = { key, canvas: c, px_w, px_h, }
        self.slots[node] = s
        s
      }
    }
    let view = slot.canvas.get_current_texture_view()
    let encoder = self.device.create_command_encoder(label="hdb1-present")
    let stats = self.renderer.encode(
      encoder,
      view,
      slot.canvas.format(),
      px_w,
      px_h,
      scale,
      cmds,
      clear=Some(self.clear),
    )
    ignore(self.device.submit([encoder.finish()]))
    self.context.present_frame()
    Ok(stats)
  } catch {
    e => Err("webgpu present failed: \{e.message()}")
  }
  let errors = self.device.take_uncaptured_errors()
  match result {
    Ok(stats) => {
      let ms = (self.now_ms)() - t0
      self.frames += 1
      self.last_ms = ms
      self.last_stats = Some(stats)
      self.last_error = if errors.is_empty() { "" } else { errors[0].message }
      Ok({ ops: stats.ops, draw_calls: stats.draw_calls, cpu_ms: ms, })
    }
    Err(e) => {
      self.last_error = e
      Err(e)
    }
  }
}

///|
/// Drop view `node`'s canvas context (the view is going away).
pub fn WebGpuDomHub::release(self : WebGpuDomHub, node : Int32) -> Unit {
  match self.slots.get(node) {
    Some(s) => {
      s.canvas.unconfigure()
      self.slots.remove(node)
    }
    None => ()
  }
  self.exec.unregister_surface_context(node)
}

///|
/// This hub as the `"webgpu"` batch renderer HostDom views draw through.
pub fn WebGpuDomHub::batch_renderer(
  self : WebGpuDomHub,
) -> @UiGpu.GpuBatchRenderer {
  {
    name: @UiGpu.GPU_BACKEND_WEBGPU,
    label: fn() { self.label() },
    present: fn(node, surface, px_w, px_h, scale, hdb1) {
      self.present(node, surface, px_w, px_h, scale, hdb1)
    },
    release: fn(node) { self.release(node) },
  }
}

///|
/// Tear down every canvas context and the device.
pub fn WebGpuDomHub::destroy(self : WebGpuDomHub) -> Unit {
  for node in self.slots.keys().collect() {
    self.release(node)
  }
  self.exec.destroy()
}
