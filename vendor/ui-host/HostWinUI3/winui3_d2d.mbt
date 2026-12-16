///|
/// Native Direct2D replay (`winui3_d2d.cpp`): a `WinUI3D2dPanel` wraps one
/// XAML `SwapChainPanel` whose DXGI composition swap chain is sized in
/// physical pixels; `render_cmds` replays a `plan_d2d_ops` list into it
/// with the shared D3D11 device's Direct2D context and presents. Used by the
/// `ui:custom:canvas` view (`winui3_canvas.mbt`) and the `ui:custom:gpu`
/// view (`winui3_gpu.mbt`).

///|
extern "C" fn c_d2d_device_ok() -> Int32 = "uin_winui3_d2d_device_ok"

///|
extern "C" fn c_d2d_device_hr() -> Int32 = "uin_winui3_d2d_device_hr"

///|
extern "C" fn c_d2d_is_warp() -> Int32 = "uin_winui3_d2d_is_warp"

///|
extern "C" fn c_d2d_adapter_name() -> String = "uin_winui3_d2d_adapter_name"

///|
extern "C" fn c_d2d_panel_new(panel_raw : UInt64) -> UInt64 = "uin_winui3_d2d_panel_new"

///|
extern "C" fn c_d2d_panel_free(h : UInt64) -> Unit = "uin_winui3_d2d_panel_free"

///|
extern "C" fn c_d2d_panel_resize(
  h : UInt64,
  pw : Int32,
  ph : Int32,
  scale : Double,
  fmt : Int32,
) -> Int32 = "uin_winui3_d2d_panel_resize"

///|
extern "C" fn c_d2d_begin(h : UInt64) -> Int32 = "uin_winui3_d2d_begin"

///|
extern "C" fn c_d2d_end(h : UInt64) -> Int32 = "uin_winui3_d2d_end"

///|
extern "C" fn c_d2d_clear(h : UInt64) -> Int32 = "uin_winui3_d2d_clear"

///|
extern "C" fn c_d2d_set_backdrop(h : UInt64, argb : UInt32) = "uin_winui3_d2d_set_backdrop"

///|
extern "C" fn c_d2d_set_transform(
  a : Double,
  b : Double,
  c : Double,
  d : Double,
  e : Double,
  f : Double,
) -> Unit = "uin_winui3_d2d_set_transform"

///|
extern "C" fn c_d2d_push_clip(
  x : Double,
  y : Double,
  w : Double,
  h : Double,
  rx : Double,
  ry : Double,
) -> Unit = "uin_winui3_d2d_push_clip"

///|
extern "C" fn c_d2d_pop_clip() -> Unit = "uin_winui3_d2d_pop_clip"

///|
extern "C" fn c_d2d_clear_rect(
  x : Double,
  y : Double,
  w : Double,
  h : Double,
) -> Unit = "uin_winui3_d2d_clear_rect"

///|
extern "C" fn c_d2d_fill_rect(
  x : Double,
  y : Double,
  w : Double,
  h : Double,
  r : Double,
  g : Double,
  b : Double,
  a : Double,
) -> Unit = "uin_winui3_d2d_fill_rect"

///|
extern "C" fn c_d2d_stroke_rect(
  x : Double,
  y : Double,
  w : Double,
  h : Double,
  lw : Double,
  r : Double,
  g : Double,
  b : Double,
  a : Double,
) -> Unit = "uin_winui3_d2d_stroke_rect"

///|
extern "C" fn c_d2d_round_rect(
  x : Double,
  y : Double,
  w : Double,
  h : Double,
  rad : Double,
  lw : Double,
  r : Double,
  g : Double,
  b : Double,
  a : Double,
  stroke : Int32,
) -> Unit = "uin_winui3_d2d_round_rect"

///|
extern "C" fn c_d2d_line(
  x1 : Double,
  y1 : Double,
  x2 : Double,
  y2 : Double,
  lw : Double,
  r : Double,
  g : Double,
  b : Double,
  a : Double,
) -> Unit = "uin_winui3_d2d_line"

///|
extern "C" fn c_d2d_ellipse(
  cx : Double,
  cy : Double,
  rad : Double,
  lw : Double,
  r : Double,
  g : Double,
  b : Double,
  a : Double,
  stroke : Int32,
) -> Unit = "uin_winui3_d2d_ellipse"

///|
extern "C" fn c_d2d_arc(
  cx : Double,
  cy : Double,
  rad : Double,
  a0 : Double,
  sweep : Double,
  lw : Double,
  r : Double,
  g : Double,
  b : Double,
  a : Double,
  stroke : Int32,
) -> Unit = "uin_winui3_d2d_arc"

///|
#borrow(text)
extern "C" fn c_d2d_text(
  text : String,
  len : Int32,
  x : Double,
  y : Double,
  size : Double,
  weight : Int32,
  r : Double,
  g : Double,
  b : Double,
  a : Double,
) -> Unit = "uin_winui3_d2d_text"

///|
#borrow(pix)
extern "C" fn c_d2d_bitmap(
  pix : Bytes,
  iw : Int32,
  ih : Int32,
  premul : Int32,
  dx : Double,
  dy : Double,
  dw : Double,
  dh : Double,
  opacity : Double,
) -> Unit = "uin_winui3_d2d_bitmap"

///|
#borrow(pix)
extern "C" fn c_d2d_present_rgba(
  h : UInt64,
  pix : Bytes,
  len : Int32,
  pw : Int32,
  ph : Int32,
) -> Int32 = "uin_winui3_d2d_present_rgba"

///|
extern "C" fn c_d2d_presents(h : UInt64) -> Int64 = "uin_winui3_d2d_presents"

///|
extern "C" fn c_d2d_last_ms(h : UInt64) -> Double = "uin_winui3_d2d_last_ms"

///|
extern "C" fn c_d2d_total_ms(h : UInt64) -> Double = "uin_winui3_d2d_total_ms"

///|
extern "C" fn c_now_ms() -> Double = "uin_winui3_now_ms"

///|
extern "C" fn c_d2d_panel_detach(h : UInt64) -> Unit = "uin_winui3_d2d_panel_detach"

///|
extern "C" fn c_d2d_panel_native(h : UInt64, scale : Double) -> UInt64 = "uin_winui3_d2d_panel_native"

///|
#borrow(text, ids, xs, ys)
extern "C" fn c_dw_shape(
  text : String,
  len : Int32,
  size : Double,
  weight : Int32,
  ids : FixedArray[Int32],
  xs : FixedArray[Double],
  ys : FixedArray[Double],
  cap : Int32,
) -> Int32 = "uin_dw_shape"

///|
#borrow(meta)
extern "C" fn c_dw_glyph_raster(
  id : Int32,
  px_size : Double,
  phase : Double,
  meta : FixedArray[Int32],
) -> Int32 = "uin_dw_glyph_raster"

///|
#borrow(out)
extern "C" fn c_dw_glyph_copy(out : FixedArray[Byte], n : Int32) -> Unit = "uin_dw_glyph_copy"

///|
/// DirectWrite `CanvasTextRasterizer` for the GPU canvas renderers (the
/// WebGPU glyph atlas): Segoe UI at the requested weight like the Direct2D
/// replay, with Segoe UI Symbol / Emoji / Microsoft YaHei fallback, and
/// grayscale glyph-run coverage at quarter-pixel horizontal phases.
pub struct DirectWriteCanvasText {
  priv meta : FixedArray[Int32]
}

///|
pub fn DirectWriteCanvasText::new() -> DirectWriteCanvasText {
  { meta: FixedArray::make(4, 0), }
}

///|
pub impl @UiCanvas.CanvasTextRasterizer for DirectWriteCanvasText with fn shape_text(
  _self,
  text,
  font_size,
  weight,
) {
  if text == "" {
    return []
  }
  let cap = text.length() + 4
  let ids : FixedArray[Int32] = FixedArray::make(cap, 0)
  let xs : FixedArray[Double] = FixedArray::make(cap, 0.0)
  let ys : FixedArray[Double] = FixedArray::make(cap, 0.0)
  let n = c_dw_shape(text, text.length(), font_size, weight, ids, xs, ys, cap)
  let out : Array[@UiCanvas.CanvasGlyph] = Array(capacity=n.max(0))
  for i in 0..<n {
    out.push({ id: ids[i].reinterpret_as_uint(), x: xs[i], y: ys[i], })
  }
  out
}

///|
pub impl @UiCanvas.CanvasTextRasterizer for DirectWriteCanvasText with fn rasterize_glyph(
  self,
  id,
  font_size,
  _weight,
  px_per_dip,
  subpixel_x,
) {
  let n = c_dw_glyph_raster(
    id.reinterpret_as_int(),
    font_size * px_per_dip,
    subpixel_x,
    self.meta,
  )
  if n <= 0 {
    return None
  }
  let buf : FixedArray[Byte] = FixedArray::make(n, b'\x00')
  c_dw_glyph_copy(buf, n)
  Some({
    width: self.meta[0],
    height: self.meta[1],
    left: self.meta[2],
    top: self.meta[3],
    coverage: Bytes::makei(n, fn(i) { buf[i] }),
  })
}

///|
pub impl @UiCanvas.CanvasTextRasterizer for DirectWriteCanvasText with fn text_backend_name(
  _self,
) {
  "DirectWrite"
}

///|
fn d2d_flag(b : Bool) -> Int32 {
  if b {
    1
  } else {
    0
  }
}

///|
/// Run the planned ops on the frame opened by `c_d2d_begin`.
fn d2d_execute(ops : Array[D2dOp]) -> Unit {
  for op in ops {
    match op {
      SetTransform(m) => c_d2d_set_transform(m.a, m.b, m.c, m.d, m.e, m.f)
      PushClip(x, y, w, h, rx, ry) => c_d2d_push_clip(x, y, w, h, rx, ry)
      PopClip => c_d2d_pop_clip()
      ClearRect(x, y, w, h) => c_d2d_clear_rect(x, y, w, h)
      FillRect(x, y, w, h, r, g, b, a) =>
        c_d2d_fill_rect(x, y, w, h, r, g, b, a)
      StrokeRect(x, y, w, h, lw, r, g, b, a) =>
        c_d2d_stroke_rect(x, y, w, h, lw, r, g, b, a)
      RoundRect(x, y, w, h, rad, lw, r, g, b, a, stroke) =>
        c_d2d_round_rect(x, y, w, h, rad, lw, r, g, b, a, d2d_flag(stroke))
      Line(x1, y1, x2, y2, lw, r, g, b, a) =>
        c_d2d_line(x1, y1, x2, y2, lw, r, g, b, a)
      Ellipse(cx, cy, rad, lw, r, g, b, a, stroke) =>
        c_d2d_ellipse(cx, cy, rad, lw, r, g, b, a, d2d_flag(stroke))
      Arc(cx, cy, rad, a0, sweep, lw, r, g, b, a, stroke) =>
        c_d2d_arc(cx, cy, rad, a0, sweep, lw, r, g, b, a, d2d_flag(stroke))
      Text(text, x, y, size, weight, r, g, b, a) =>
        c_d2d_text(text, text.length(), x, y, size, weight, r, g, b, a)
      Bitmap(dx, dy, dw, dh, iw, ih, pix, premul, opacity) =>
        if pix.length() >= iw * ih * 4 {
          c_d2d_bitmap(pix, iw, ih, d2d_flag(premul), dx, dy, dw, dh, opacity)
        }
    }
  }
}

///|
/// Swap chain pixel format code for `c_d2d_panel_resize` (`1` =
/// `R8G8B8A8_UNORM`, else `B8G8R8A8_UNORM`). Flip-model composition swap
/// chains have no sRGB formats, so the `-srgb` variants map to UNORM.
fn d2d_format_code(fmt : @UiGpu.GpuPixelFormat) -> Int32 {
  match fmt {
    Rgba8Unorm | Rgba8UnormSrgb => 1
    Bgra8Unorm | Bgra8UnormSrgb => 0
  }
}

///|
/// One XAML `SwapChainPanel` plus its native Direct2D swap chain state.
priv struct WinUI3D2dPanel {
  raw : @Win32Runtime.ComPtr
  handle : UInt64
  mut px_w : Int32
  mut px_h : Int32
  mut scale : Double
  mut last_hr : Int32
  /// The panel is bound to an installed batch renderer's (WebGPU) swap
  /// chain instead of the Direct2D one
  mut batch_live : Bool
  /// Renderer of the last frame (`"Direct2D"`, `"WebGPU (D3D12)"`)
  mut renderer_label : String
  mut batch_error : String
  mut ext_ms : Double
}

///|
/// Activate a `SwapChainPanel` and wrap it; `None` when WinUI or the
/// native interop interface is unavailable (off Windows, old runtimes).
fn WinUI3D2dPanel::create() -> WinUI3D2dPanel? {
  let raw = @Roapi.ro_activate_instance(
    "Microsoft.UI.Xaml.Controls.SwapChainPanel",
  ) catch {
    _ => return None
  }
  let handle = c_d2d_panel_new(raw.raw())
  if handle == 0UL {
    ignore(raw.release())
    return None
  }
  Some({
    raw,
    handle,
    px_w: 0,
    px_h: 0,
    scale: 1.0,
    last_hr: 0,
    batch_live: false,
    renderer_label: "Direct2D",
    batch_error: "",
    ext_ms: 0.0,
  })
}

///|
/// Size the swap chain for `w` x `h` DIPs at `scale`; `false` when the
/// size is empty or the device / swap chain cannot be created.
fn WinUI3D2dPanel::ensure(
  self : WinUI3D2dPanel,
  w : Double,
  h : Double,
  scale : Double,
  format~ : Int32 = 0,
) -> Bool {
  let (pw, ph) = @UiGpu.gpu_pixel_size(w, h, scale)
  if pw <= 0 || ph <= 0 {
    return false
  }
  if self.batch_live {
    // The batch renderer owns the panel and sizes its own swap chain.
    self.px_w = pw
    self.px_h = ph
    self.scale = scale
    return true
  }
  let hr = c_d2d_panel_resize(self.handle, pw, ph, scale, format)
  self.last_hr = hr
  if hr < 0 {
    return false
  }
  self.px_w = pw
  self.px_h = ph
  self.scale = scale
  true
}

///|
/// Draw `hdb1` through the batch renderer installed for `backend`
/// (WebGPU on D3D12, presenting into this `SwapChainPanel` through a proxy
/// that keeps the 1/scale swap chain matrix). `None` when `backend` is
/// native, nothing is installed or the renderer failed: the caller then
/// draws with Direct2D (which takes the panel back).
fn WinUI3D2dPanel::present_external(
  self : WinUI3D2dPanel,
  node : Int32,
  backend : String,
  w : Double,
  h : Double,
  scale : Double,
  hdb1 : Bytes,
) -> @UiGpu.GpuBatchFrame? {
  guard @UiGpu.gpu_batch_renderer_for(backend) is Some(r) else {
    self.release_external(node)
    return None
  }
  let (pw, ph) = @UiGpu.gpu_pixel_size(w, h, scale)
  if pw <= 0 || ph <= 0 {
    return None
  }
  if !self.batch_live {
    c_d2d_panel_detach(self.handle)
    self.batch_live = true
  }
  let native = c_d2d_panel_native(self.handle, scale)
  if native == 0UL {
    self.batch_error = "SwapChainPanel native interface unavailable"
    self.release_external(node)
    return None
  }
  match (r.present)(node, SwapChainPanel(native), pw, ph, scale, hdb1) {
    Ok(frame) => {
      self.px_w = pw
      self.px_h = ph
      self.scale = scale
      self.renderer_label = (r.label)()
      self.batch_error = ""
      self.ext_ms = frame.cpu_ms
      Some(frame)
    }
    Err(e) => {
      self.batch_error = e
      self.release_external(node)
      None
    }
  }
}

///|
/// Hand the panel back to Direct2D (the next `ensure` rebinds its swap
/// chain).
fn WinUI3D2dPanel::release_external(
  self : WinUI3D2dPanel,
  node : Int32,
) -> Unit {
  if self.batch_live {
    self.batch_live = false
    match @UiGpu.gpu_batch_renderer_for(@UiGpu.GPU_BACKEND_WEBGPU) {
      Some(r) => (r.release)(node)
      None => ()
    }
    self.px_w = 0
    self.px_h = 0
  }
  self.renderer_label = "Direct2D"
}

///|
/// CPU time of the last frame on whichever renderer drew it, in ms.
fn WinUI3D2dPanel::frame_ms(self : WinUI3D2dPanel) -> Double {
  if self.batch_live {
    self.ext_ms
  } else {
    c_d2d_last_ms(self.handle)
  }
}

///|
/// Replay `ops` into the panel and present. Returns the HRESULT.
fn WinUI3D2dPanel::render_ops(
  self : WinUI3D2dPanel,
  ops : Array[D2dOp],
) -> Int32 {
  let hr = c_d2d_begin(self.handle)
  if hr < 0 {
    self.last_hr = hr
    return hr
  }
  d2d_execute(ops)
  let hr2 = c_d2d_end(self.handle)
  self.last_hr = hr2
  hr2
}

///|
fn WinUI3D2dPanel::clear(self : WinUI3D2dPanel) -> Unit {
  if self.px_w > 0 && self.px_h > 0 {
    self.last_hr = c_d2d_clear(self.handle)
  }
}

///|
fn WinUI3D2dPanel::presents(self : WinUI3D2dPanel) -> Int64 {
  c_d2d_presents(self.handle)
}

///|
fn WinUI3D2dPanel::total_ms(self : WinUI3D2dPanel) -> Double {
  c_d2d_total_ms(self.handle)
}

///|
fn WinUI3D2dPanel::free(self : WinUI3D2dPanel) -> Unit {
  c_d2d_panel_free(self.handle)
}

///|
/// `(has_device, adapter_name, is_warp)` of the shared D3D11 device
/// (created on first use).
fn d2d_device_info() -> (Bool, String, Bool) {
  let ok = c_d2d_device_ok() == 1
  (ok, c_d2d_adapter_name(), c_d2d_is_warp() == 1)
}

///|
/// Format an HRESULT as `0x8007000E`.
fn d2d_hr_hex(hr : Int32) -> String {
  let digits = "0123456789ABCDEF"
  let u = hr.reinterpret_as_uint()
  let buf = StringBuilder()
  buf.write_string("0x")
  for i = 7; i >= 0; i = i - 1 {
    let nib = ((u >> (i * 4)) & 0xFU).reinterpret_as_int()
    buf.write_char(digits.get_char(nib).unwrap_or('0'))
  }
  buf.to_string()
}
