///|
/// GTK 4 GPU surface plugin (`ui:custom:gpu`): each node is a
/// `GtkDrawingArea` that shows the last presented frame, a Cairo image
/// surface at the view's device-pixel size. Same protocol as the AppKit
/// `CAMetalLayer`, WinUI 3 `SwapChainPanel` and DOM `<canvas>` plugins:
/// `surface_info`, `configure`, `present_rgba` (premultiplied RGBA8),
/// `present_batch` (`"HDB1"`), `clear`, `stats`, `set_backend`,
/// `readback_rgba`, `ready` / `resize` events and the
/// `on_surface_ready` / `on_surface_resize` / `on_surface_destroy`
/// callbacks.
///
/// Renderers (`backend` prop, `@UiGpu` selection): `"native"` rasterizes
/// the batch with Cairo (+ PangoCairo text) into the frame surface;
/// `"webgpu"` hands it to the installed `@UiGpu.GpuBatchRenderer` with a
/// `GpuNativeSurface::Readback` surface and paints the pixels it delivers
/// (`@UiGpu.deliver_gpu_readback`). GTK 4 widgets have no native child
/// windows, so a wgpu surface would cover the whole toplevel; the readback
/// keeps the GPU frame inside the widget tree (clipping, stacking, motion).
/// Without an installed renderer, or when it fails, the view falls back to
/// Cairo and `stats` reports the error.

///|
/// Snapshot passed to the surface callbacks when a GTK `ui:custom:gpu`
/// view becomes ready or resizes.
pub(all) struct GtkGpuSurfaceEvent {
  host_node_id : Int32
  handle : Int32
  width : Double
  height : Double
  pixel_width : Int32
  pixel_height : Int32
  scale : Double
  format : @UiGpu.GpuPixelFormat
}

///|
priv struct GtkGpuCallbacks {
  mut on_ready : ((GtkGpuSurfaceEvent) -> Unit)?
  mut on_resize : ((GtkGpuSurfaceEvent) -> Unit)?
  mut on_destroy : ((Int32, Int32) -> Unit)?
}

///|
/// Native half of a GTK gpu view: the drawing area and its shown frame.
priv struct GtkGpuNative {
  area : @Gtk.DrawingArea
  /// Last presented frame (Cairo ARGB32, `frame_w` x `frame_h` px)
  mut frame : @Cairo.Surface?
  mut frame_w : Int32
  mut frame_h : Int32
  mut draws : Int32
}

///|
fn gtk_gpu_now_ms() -> Double {
  @GLib.get_monotonic_time().to_double() / 1000.0
}

///|
/// Logical size: the UiHost frame, else the width / height props, else
/// (not laid out by UiHost, a plain GTK parent) the allocation.
fn gtk_gpu_size(v : @UiGpuView.GpuView, n : GtkGpuNative) -> (Double, Double) {
  let (w, h) = v.layout_size()
  if w > 0.0 && h > 0.0 {
    return (w, h)
  }
  let aw = n.area.width().to_double()
  let ah = n.area.height().to_double()
  (if w > 0.0 { w } else { aw }, if h > 0.0 { h } else { ah })
}

///|
fn gtk_gpu_device_scale(n : GtkGpuNative) -> Double {
  let sf = n.area.scale_factor()
  if sf > 0 {
    sf.to_double()
  } else {
    1.0
  }
}

///|
/// Paint the last frame into the drawing area (`width` x `height` DIPs).
fn gtk_gpu_draw(
  n : GtkGpuNative,
  cr : @Cairo.Context,
  width : Int32,
  height : Int32,
) -> Unit {
  guard n.frame is Some(img) else { return }
  if n.frame_w <= 0 || n.frame_h <= 0 || width <= 0 || height <= 0 {
    return
  }
  cr.save()
  cr.scale(
    width.to_double() / n.frame_w.to_double(),
    height.to_double() / n.frame_h.to_double(),
  )
  cr.set_source_surface(img)
  cr.paint()
  cr.restore()
  n.draws += 1
}

///|
fn GtkGpuNative::show(
  self : GtkGpuNative,
  img : @Cairo.Surface,
  px_w : Int32,
  px_h : Int32,
) -> Unit {
  self.frame = Some(img)
  self.frame_w = px_w
  self.frame_h = px_h
  self.area.queue_draw()
}

///|
fn GtkGpuNative::clear(self : GtkGpuNative) -> Unit {
  self.frame = None
  self.area.queue_draw()
}

///|
/// Rasterize decoded `"HDB1"` commands with Cairo into a new
/// `px_w` x `px_h` ARGB32 surface (`scale` px per DIP).
fn gtk_gpu_cairo_frame(
  cmds : Array[@UiCanvas.DrawBatchCmd],
  px_w : Int32,
  px_h : Int32,
  scale : Double,
) -> @Cairo.Surface {
  let img = @Cairo.Surface::create_image(@Cairo.Format::Argb32, px_w, px_h)
  let cr = @Cairo.Context::from_surface(img)
  cr.scale(scale, scale)
  ignore(replay_hdb1_on_cairo(cr, cmds))
  img.flush()
  img
}

///|
/// Rasterize an `"HDB1"` draw batch of `width` x `height` DIPs with the
/// Cairo replay the `native` gpu backend uses, at `scale` px per DIP:
/// `(px_w, px_h, premultiplied RGBA8 rows top to bottom)`, `None` for a
/// non-HDB1 buffer.
pub fn gtk_render_hdb1_to_rgba(
  width : Int32,
  height : Int32,
  hdb1 : Bytes,
  scale~ : Double = 1.0,
) -> (Int32, Int32, Bytes)? {
  guard @UiCanvas.draw_batch_decode(hdb1) is Some(cmds) else { return None }
  let s = if scale > 0.0 { scale } else { 1.0 }
  let (px_w, px_h) = @UiGpu.gpu_pixel_size(
    width.to_double(),
    height.to_double(),
    s,
  )
  let img = gtk_gpu_cairo_frame(cmds, px_w, px_h, s)
  let data = img.data_bytes()
  let stride = img.stride()
  let out = Bytes::makei(px_w * px_h * 4, fn(i) {
    let px = i / 4
    let off = px / px_w * stride + px % px_w * 4
    // Cairo ARGB32 is BGRA in memory (little endian).
    match i % 4 {
      0 => data[off + 2]
      1 => data[off + 1]
      2 => data[off]
      _ => data[off + 3]
    }
  })
  Some((px_w, px_h, out))
}

///|
/// Render `hdb1` with the renderer the view's `backend` selects and show
/// it: an installed batch renderer draws offscreen and delivers its pixels
/// through the `Readback` sink, else (or when it fails) Cairo.
fn gtk_gpu_present_batch(
  v : @UiGpuView.GpuView,
  n : GtkGpuNative,
  hdb1 : Bytes,
) -> Result[(Int32, String), String] {
  let (w, h) = gtk_gpu_size(v, n)
  if w <= 0.0 || h <= 0.0 {
    return Err("gpu surface has zero dimensions")
  }
  let scale = v.scale_or(gtk_gpu_device_scale(n))
  let (px_w, px_h) = @UiGpu.gpu_pixel_size(w, h, scale)
  let cairo = fn(b : Bytes) -> Result[Int32, String] {
    guard @UiCanvas.draw_batch_decode(b) is Some(cmds) else {
      return Err("present_batch: not an HDB1 draw batch")
    }
    n.show(gtk_gpu_cairo_frame(cmds, px_w, px_h, scale), px_w, px_h)
    Ok(cmds.length())
  }
  let got : Ref[(Int32, Int32, Bytes)?] = Ref(None)
  @UiGpu.set_gpu_readback_sink(
    v.id,
    Some(fn(rw, rh, px) { got.val = Some((rw, rh, px)) }),
  )
  let res = v.present_batch_with(
    hdb1,
    surface=fn() { Some(Readback) },
    px_w~,
    px_h~,
    scale~,
    native=cairo,
    native_label="Cairo",
  )
  @UiGpu.set_gpu_readback_sink(v.id, None)
  match res {
    Ok((ops, label)) if label != "Cairo" =>
      match got.val {
        Some((rw, rh, px)) if rw > 0 && rh > 0 && px.length() >= rw * rh * 4 => {
          n.show(
            @Cairo.Surface::from_rgba8(px, rw, rh, premultiplied=true),
            rw,
            rh,
          )
          Ok((ops, label))
        }
        _ => {
          v.set_renderer_error("\{label}: no readback frame delivered")
          v.release_renderer()
          cairo(hdb1).map(fn(ops) { (ops, "Cairo") })
        }
      }
    r => r
  }
}

///|
/// The shown frame as premultiplied RGBA8 (rows top to bottom).
fn gtk_gpu_readback(n : GtkGpuNative) -> (Int32, Int32, Bytes)? {
  guard n.frame is Some(img) else { return None }
  let w = n.frame_w
  let h = n.frame_h
  let data = img.data_bytes()
  let stride = img.stride()
  if w <= 0 || h <= 0 || data.length() < stride * h {
    return None
  }
  let out = Bytes::makei(w * h * 4, fn(i) {
    let px = i / 4
    let c = i % 4
    let off = px / w * stride + px % w * 4
    // Cairo ARGB32 is BGRA in memory (little endian).
    match c {
      0 => data[off + 2]
      1 => data[off + 1]
      2 => data[off]
      _ => data[off + 3]
    }
  })
  Some((w, h, out))
}

///|
/// Live GTK `ui:custom:gpu` views managed by `register_gpu_view`.
pub struct GtkGpuRegistry {
  priv natives : Map[Int32, GtkGpuNative]
  priv views : @UiGpuView.GpuViews
  priv cbs : GtkGpuCallbacks
}

///|
pub fn GtkGpuRegistry::node_count(self : GtkGpuRegistry) -> Int32 {
  self.views.length()
}

///|
/// Cairo always draws, so a GTK gpu view always has a device.
pub fn GtkGpuRegistry::has_device(_self : GtkGpuRegistry) -> Bool {
  true
}

///|
/// Frame size `(pixel_width, pixel_height, scale)` of a node.
pub fn GtkGpuRegistry::surface_size_of(
  self : GtkGpuRegistry,
  host_node_id : Int32,
) -> (Int32, Int32, Double)? {
  match self.views.get(host_node_id) {
    Some(v) if v.px_w > 0 => Some((v.px_w, v.px_h, v.scale))
    _ => None
  }
}

///|
/// Frames shown on a node (batches and RGBA uploads).
pub fn GtkGpuRegistry::presents_of(
  self : GtkGpuRegistry,
  host_node_id : Int32,
) -> Int64 {
  match self.views.get(host_node_id) {
    Some(v) => v.presents.to_int64()
    None => 0L
  }
}

///|
/// CPU time of the last present in ms: Cairo rasterization, or the WebGPU
/// renderer's encode + submit + readback.
pub fn GtkGpuRegistry::last_present_ms_of(
  self : GtkGpuRegistry,
  host_node_id : Int32,
) -> Double {
  match self.views.get(host_node_id) {
    Some(v) => v.last_ms
    None => 0.0
  }
}

///|
/// Renderer that drew a node's last batch (`"Cairo"`, `"WebGPU (Vulkan)"`).
pub fn GtkGpuRegistry::renderer_of(
  self : GtkGpuRegistry,
  host_node_id : Int32,
) -> String? {
  self.views.get(host_node_id).map(fn(v) { v.renderer })
}

///|
/// Why the selected renderer last fell back to Cairo (`""` when it did
/// not).
pub fn GtkGpuRegistry::renderer_error_of(
  self : GtkGpuRegistry,
  host_node_id : Int32,
) -> String {
  match self.views.get(host_node_id) {
    Some(v) => v.renderer_error
    None => ""
  }
}

///|
/// Select a node's renderer (`"native"` = Cairo, `"webgpu"` = the
/// installed WebGPU batch renderer); same as the `backend` prop.
pub fn GtkGpuRegistry::set_backend(
  self : GtkGpuRegistry,
  host_node_id : Int32,
  backend : String,
) -> Unit {
  match self.views.get(host_node_id) {
    Some(v) => self.views.set_backend(v, backend)
    None => ()
  }
}

///|
/// Render an `"HDB1"` draw batch (DIP coordinates) and show it. Returns
/// the command count.
pub fn GtkGpuRegistry::present_batch(
  self : GtkGpuRegistry,
  host_node_id : Int32,
  hdb1 : Bytes,
) -> Result[Int32, String] {
  match self.views.get(host_node_id) {
    Some(v) => self.views.present_batch(v, hdb1)
    None => Err("gpu node not found: \{host_node_id}")
  }
}

///|
/// The shown frame of a node as `(width, height, premultiplied RGBA8)`.
pub fn GtkGpuRegistry::readback_rgba(
  self : GtkGpuRegistry,
  host_node_id : Int32,
) -> (Int32, Int32, Bytes)? {
  match self.natives.get(host_node_id) {
    Some(n) => gtk_gpu_readback(n)
    None => None
  }
}

///|
/// Install or replace surface lifecycle callbacks after registration.
pub fn GtkGpuRegistry::set_surface_callbacks(
  self : GtkGpuRegistry,
  on_ready? : (GtkGpuSurfaceEvent) -> Unit,
  on_resize? : (GtkGpuSurfaceEvent) -> Unit,
  on_destroy? : (Int32, Int32) -> Unit,
) -> Unit {
  if on_ready is Some(_) {
    self.cbs.on_ready = on_ready
  }
  if on_resize is Some(_) {
    self.cbs.on_resize = on_resize
  }
  if on_destroy is Some(_) {
    self.cbs.on_destroy = on_destroy
  }
}

///|
/// Register the GTK 4 gpu surface plugin (`ui:custom:gpu`) on `session`
/// backed by `surface`.
pub fn register_gpu_view(
  surface : GtkSurface,
  session : @UiHost.UiHostSession[Int32],
  on_surface_ready? : (GtkGpuSurfaceEvent) -> Unit,
  on_surface_resize? : (GtkGpuSurfaceEvent) -> Unit,
  on_surface_destroy? : (Int32, Int32) -> Unit,
) -> GtkGpuRegistry {
  let natives : Map[Int32, GtkGpuNative] = Map([])
  let cbs : GtkGpuCallbacks = {
    on_ready: on_surface_ready,
    on_resize: on_surface_resize,
    on_destroy: on_surface_destroy,
  }
  let driver = @UiGpuView.GpuViewDriver::new(
    kind="gtk-cairo",
    native_label="Cairo",
    has_device=fn() { true },
    now_ms=gtk_gpu_now_ms,
    size=fn(v) {
      match natives.get(v.id) {
        Some(n) => gtk_gpu_size(v, n)
        None => v.layout_size()
      }
    },
    create=fn() {
      let area = @Gtk.DrawingArea::new()
      let id = surface.register_widget(area.as_gtk_widget())
      let n : GtkGpuNative = {
        area,
        frame: None,
        frame_w: 0,
        frame_h: 0,
        draws: 0,
      }
      area.set_draw_func(Some(fn(_a, cr, w, h) { gtk_gpu_draw(n, cr, w, h) }))
      natives[id] = n
      (id, true)
    },
    device_scale=fn(v) {
      match natives.get(v.id) {
        Some(n) => gtk_gpu_device_scale(n)
        None => 1.0
      }
    },
    resize=fn(_v, w, h, scale) { Some(@UiGpu.gpu_pixel_size(w, h, scale)) },
    present_batch=fn(v, hdb1) {
      match natives.get(v.id) {
        Some(n) => gtk_gpu_present_batch(v, n, hdb1)
        None => Err("gpu node gone")
      }
    },
    present_rgba=fn(v, bs) {
      guard natives.get(v.id) is Some(n) else { return Err("gpu node gone") }
      let (w, h) = gtk_gpu_size(v, n)
      if w <= 0.0 || h <= 0.0 {
        return Err("gpu surface has zero dimensions")
      }
      let (pw, ph) = @UiGpu.gpu_pixel_size(
        w,
        h,
        v.scale_or(gtk_gpu_device_scale(n)),
      )
      if bs.length() < pw * ph * 4 {
        return Err(
          "present_rgba expects \{pw}x\{ph} RGBA8 (\{pw * ph * 4} bytes), got \{bs.length()}",
        )
      }
      n.show(@Cairo.Surface::from_rgba8(bs, pw, ph, premultiplied=true), pw, ph)
      Ok(())
    },
    clear=fn(v) {
      match natives.get(v.id) {
        Some(n) => n.clear()
        None => ()
      }
    },
    stats_extra=fn(v) {
      match natives.get(v.id) {
        Some(n) => ",\"draws\":\{n.draws}"
        None => ""
      }
    },
    command=fn(v, name, _arg) {
      guard natives.get(v.id) is Some(n) else { return None }
      match name {
        "readback_rgba" =>
          Some(
            match gtk_gpu_readback(n) {
              Some((_, _, px)) => Ok(Bytes(px))
              None => Err("gpu surface has no frame")
            },
          )
        _ => None
      }
    },
    surface_changed=fn(v, first, changed) {
      let (w, h) = match natives.get(v.id) {
        Some(n) => gtk_gpu_size(v, n)
        None => v.layout_size()
      }
      let ev : GtkGpuSurfaceEvent = {
        host_node_id: v.id,
        handle: v.handle,
        width: w,
        height: h,
        pixel_width: v.px_w,
        pixel_height: v.px_h,
        scale: v.scale,
        format: v.format,
      }
      if first {
        match cbs.on_ready {
          Some(cb) => cb(ev)
          None => ()
        }
      }
      if changed {
        match cbs.on_resize {
          Some(cb) => cb(ev)
          None => ()
        }
      }
    },
    destroy=fn(id, v) {
      match (cbs.on_destroy, v) {
        (Some(cb), Some(v)) => cb(id, v.handle)
        _ => ()
      }
      @UiGpu.set_gpu_readback_sink(id, None)
      match natives.get(id) {
        Some(n) => {
          natives.remove(id)
          n.area.set_draw_func(None)
          n.frame = None
        }
        None => ()
      }
    },
  )
  let views = @UiGpuView.GpuViews::new(driver)
  views.install(session.view_context())
  { natives, views, cbs, }
}
