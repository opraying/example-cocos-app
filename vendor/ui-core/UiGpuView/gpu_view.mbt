///|
/// One `ui:custom:gpu` view as every host sees it: the props, the
/// logical / pixel size, the frame to redraw and the present stats. The
/// native surface (a `CAMetalLayer`, `SwapChainPanel`, `SurfaceView`, GTK
/// drawing area or DOM `<canvas>`) belongs to the host's `GpuViewDriver`.
pub struct GpuView {
  /// Host node id
  id : Int32
  priv mut prop_w : Double
  priv mut prop_h : Double
  priv mut layout_w : Double
  priv mut layout_h : Double
  priv mut scale_override : Double
  /// App handle (`handle` prop, `-1` when unset)
  mut handle : Int32
  mut format : @UiGpu.GpuPixelFormat
  /// `backend` prop, normalized (`"native"` | `"webgpu"`)
  mut backend : String
  /// Last batch, drawn again when the surface size changes
  mut batch : Bytes?
  /// Layout, scale or format changed since the last `sync`
  mut dirty : Bool
  priv mut ready : Bool
  /// Surface size in device pixels after the last `sync` (`0` before)
  mut px_w : Int32
  mut px_h : Int32
  /// Device pixels per DIP after the last `sync`
  mut scale : Double
  /// Pixel-size changes, the first one included
  mut resizes : Int32
  mut presents : Int32
  mut batch_presents : Int32
  mut rgba_presents : Int32
  mut last_batch_ops : Int32
  mut last_ms : Double
  mut total_ms : Double
  /// Renderer that drew the last frame
  mut renderer : String
  /// Why the selected batch renderer last fell back to the native one
  mut renderer_error : String
  /// Last present failure (`""` after a successful present)
  mut error : String
  /// Batch renderer holding the surface (`""` = none)
  mut external : String
  /// CPU time the batch renderer reported for the frame being presented
  priv mut renderer_ms : Double
  priv mut emit : ((@UiHostCore.HostEvent) -> Unit)?
}

///|
fn GpuView::new(id : Int32, native_label : String) -> GpuView {
  {
    id,
    prop_w: 0.0,
    prop_h: 0.0,
    layout_w: 0.0,
    layout_h: 0.0,
    scale_override: 0.0,
    handle: -1,
    format: Bgra8Unorm,
    backend: @UiGpu.default_gpu_backend(),
    batch: None,
    dirty: false,
    ready: false,
    px_w: 0,
    px_h: 0,
    scale: 1.0,
    resizes: 0,
    presents: 0,
    batch_presents: 0,
    rgba_presents: 0,
    last_batch_ops: 0,
    last_ms: 0.0,
    total_ms: 0.0,
    renderer: native_label,
    renderer_error: "",
    error: "",
    external: "",
    renderer_ms: -1.0,
    emit: None,
  }
}

///|
/// Logical size: the layout frame, else the `width` / `height` props.
pub fn GpuView::layout_size(self : GpuView) -> (Double, Double) {
  @UiGpu.gpu_effective_size(
    self.layout_w,
    self.layout_h,
    self.prop_w,
    self.prop_h,
  )
}

///|
/// The `width` / `height` props (`measure_leaf`).
pub fn GpuView::prop_size(self : GpuView) -> (Double, Double) {
  (self.prop_w.max(0.0), self.prop_h.max(0.0))
}

///|
/// The `scale` prop when set, else `device`.
pub fn GpuView::scale_or(self : GpuView, device : Double) -> Double {
  if self.scale_override > 0.0 {
    self.scale_override
  } else if device > 0.0 {
    device
  } else {
    1.0
  }
}

///|
pub fn GpuView::has_scale_override(self : GpuView) -> Bool {
  self.scale_override > 0.0
}

///|
/// Whether `ready` has fired.
pub fn GpuView::is_ready(self : GpuView) -> Bool {
  self.ready
}

///|
/// Report the CPU time of the frame being presented, measured by the host's
/// own renderer (otherwise the driver's `now_ms` brackets the present).
pub fn GpuView::report_frame_ms(self : GpuView, ms : Double) -> Unit {
  self.renderer_ms = ms
}

///|
/// Record why a batch renderer the host drove itself fell back.
pub fn GpuView::set_renderer_error(self : GpuView, error : String) -> Unit {
  self.renderer_error = error
}

///|
/// Drop the batch renderer's hold on the surface.
pub fn GpuView::release_renderer(self : GpuView) -> Unit {
  if self.external == "" {
    return
  }
  match @UiGpu.gpu_batch_renderer_for(self.external) {
    Some(r) => (r.release)(self.id)
    None => ()
  }
  self.external = ""
}

///|
/// Present `hdb1` with the renderer the `backend` prop selects into
/// `surface` (`None`: the surface cannot take one now), else, or when it
/// fails, with `native` (returns the command count). `on_release` runs
/// when the batch renderer gives the surface back.
pub fn GpuView::present_batch_with(
  self : GpuView,
  hdb1 : Bytes,
  surface~ : () -> @UiGpu.GpuNativeSurface?,
  px_w~ : Int32,
  px_h~ : Int32,
  scale~ : Double,
  native~ : (Bytes) -> Result[Int32, String],
  native_label~ : String,
  on_release? : () -> Unit,
) -> Result[(Int32, String), String] {
  let release = fn() {
    if self.external != "" {
      self.release_renderer()
      match on_release {
        Some(f) => f()
        None => ()
      }
    }
  }
  match @UiGpu.gpu_batch_renderer_for(self.backend) {
    Some(r) if px_w > 0 && px_h > 0 =>
      match surface() {
        Some(target) => {
          if self.external != "" && self.external != r.name {
            release()
          }
          self.external = r.name
          match (r.present)(self.id, target, px_w, px_h, scale, hdb1) {
            Ok(frame) => {
              self.renderer_error = ""
              self.renderer_ms = frame.cpu_ms
              return Ok((frame.ops, (r.label)()))
            }
            Err(e) => {
              self.renderer_error = e
              release()
            }
          }
        }
        None => release()
      }
    _ => release()
  }
  match native(hdb1) {
    Ok(ops) => Ok((ops, native_label))
    Err(e) => Err(e)
  }
}

///|
/// `stats` reply.
pub fn GpuView::stats_json(
  self : GpuView,
  kind : String,
  has_device : Bool,
  extra~ : String = "",
) -> String {
  let err = if self.error != "" { self.error } else { self.renderer_error }
  let err_field = @UiGpu.gpu_renderer_json_field(err).replace(
    old="\"renderer\"",
    new="\"error\"",
  )
  "{\"backend\":\"\{kind}\",\{@UiGpu.gpu_renderer_json_field(self.renderer)},\"gpu_backend\":\"\{self.backend}\",\"nodeId\":\{self.id},\"pixelWidth\":\{self.px_w},\"pixelHeight\":\{self.px_h},\"scale\":\{self.scale},\"presents\":\{self.presents},\"batchPresents\":\{self.batch_presents},\"frames\":\{self.batch_presents},\"rgbaPresents\":\{self.rgba_presents},\"lastBatchOps\":\{self.last_batch_ops},\"lastPresentMs\":\{self.last_ms},\"totalPresentMs\":\{self.total_ms},\"hasDevice\":\{has_device},\{err_field}\{extra}}"
}
