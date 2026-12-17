///|
/// WinUI 3 GPU surface plugin (`ui:custom:gpu`): each node is a XAML
/// `SwapChainPanel` backed by a D3D11 flip-model composition swap chain
/// (`winui3_d2d.cpp`), sized in physical pixels from the layout frame and
/// `dpi_scale` (or a `scale` prop). Same protocol as the AppKit
/// `CAMetalLayer` and DOM `<canvas>` plugins: `surface_info`,
/// `configure`, `present_rgba` (premultiplied RGBA8 uploaded straight into
/// the back buffer), `clear`, `ready` / `resize` events and
/// `on_surface_ready` / `on_surface_resize` / `on_surface_destroy`
/// callbacks. WinUI 3 additions: `present_batch` renders an `"HDB1"` draw
/// batch on the GPU with Direct2D (no CPU raster) and `stats` reports
/// present counts and timings. The swap chain is the surface a WebGPU
/// backend can present into later.

///|
/// Snapshot passed to the surface callbacks when a WinUI 3 `ui:custom:gpu`
/// swap chain becomes ready or resizes.
pub(all) struct WinUI3GpuSurfaceEvent {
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
priv struct WinUI3GpuCallbacks {
  mut on_ready : ((WinUI3GpuSurfaceEvent) -> Unit)?
  mut on_resize : ((WinUI3GpuSurfaceEvent) -> Unit)?
  mut on_destroy : ((Int32, Int32) -> Unit)?
}

///|
/// Escape `s` for a JSON string body.
fn winui3_json_escape(s : String) -> String {
  let buf = StringBuilder()
  for ch in s {
    match ch {
      '"' => buf.write_string("\\\"")
      '\\' => buf.write_string("\\\\")
      c if c.to_int() < 0x20 => buf.write_char(' ')
      c => buf.write_char(c)
    }
  }
  buf.to_string()
}

///|
/// Make sure the swap chain matches the current size before a present.
fn winui3_gpu_ensure(
  v : @UiGpuView.GpuView,
  panel : WinUI3D2dPanel,
  surface : WinUI3Surface,
) -> Result[Unit, String] {
  let (w, h) = v.layout_size()
  if w <= 0.0 || h <= 0.0 {
    return Err("gpu surface has zero dimensions")
  }
  if panel.ensure(
      w,
      h,
      v.scale_or(surface.scale),
      format=d2d_format_code(v.format),
    ) {
    Ok(())
  } else {
    Err(
      "D3D11 swap chain unavailable (\{d2d_hr_hex(panel.last_hr)}, device \{d2d_hr_hex(c_d2d_device_hr())})",
    )
  }
}

///|
fn winui3_gpu_present_batch(
  v : @UiGpuView.GpuView,
  panel : WinUI3D2dPanel,
  surface : WinUI3Surface,
  hdb1 : Bytes,
) -> Result[(Int32, String), String] {
  let (w, h) = v.layout_size()
  if w > 0.0 && h > 0.0 {
    match
      panel.present_external(
        v.id,
        v.backend,
        w,
        h,
        v.scale_or(surface.scale),
        hdb1,
      ) {
      Some(frame) => {
        v.set_renderer_error("")
        v.report_frame_ms(frame.cpu_ms)
        return Ok((frame.ops, panel.renderer_label))
      }
      None => v.set_renderer_error(panel.batch_error)
    }
  }
  guard @UiCanvas.draw_batch_decode(hdb1) is Some(cmds) else {
    return Err("present_batch: not an HDB1 draw batch")
  }
  match winui3_gpu_ensure(v, panel, surface) {
    Err(e) => Err(e)
    Ok(_) => {
      let hr = panel.render_ops(plan_d2d_ops(cmds))
      if hr < 0 {
        Err("present_batch failed: \{d2d_hr_hex(hr)}")
      } else {
        v.report_frame_ms(panel.frame_ms())
        Ok((cmds.length(), "Direct2D"))
      }
    }
  }
}

///|
/// Live WinUI 3 `ui:custom:gpu` swap chains managed by `register_gpu_view`.
pub struct WinUI3GpuRegistry {
  priv panels : Map[Int32, WinUI3D2dPanel]
  priv views : @UiGpuView.GpuViews
  priv cbs : WinUI3GpuCallbacks
}

///|
pub fn WinUI3GpuRegistry::node_count(self : WinUI3GpuRegistry) -> Int32 {
  self.views.length()
}

///|
/// Whether the shared D3D11 device exists (created on first use).
pub fn WinUI3GpuRegistry::has_device(_self : WinUI3GpuRegistry) -> Bool {
  c_d2d_device_ok() == 1
}

///|
/// DXGI adapter description of the shared device (`""` without one).
pub fn WinUI3GpuRegistry::adapter_name(_self : WinUI3GpuRegistry) -> String {
  let (_, name, _) = d2d_device_info()
  name
}

///|
/// Whether the shared device is the WARP software rasterizer.
pub fn WinUI3GpuRegistry::is_warp(_self : WinUI3GpuRegistry) -> Bool {
  let (_, _, warp) = d2d_device_info()
  warp
}

///|
/// Swap chain size `(pixel_width, pixel_height, scale)` of a node.
pub fn WinUI3GpuRegistry::surface_size_of(
  self : WinUI3GpuRegistry,
  host_node_id : Int32,
) -> (Int32, Int32, Double)? {
  match self.panels.get(host_node_id) {
    Some(p) if p.px_w > 0 => Some((p.px_w, p.px_h, p.scale))
    _ => None
  }
}

///|
/// Successful presents (batches and RGBA uploads) of a node.
pub fn WinUI3GpuRegistry::presents_of(
  self : WinUI3GpuRegistry,
  host_node_id : Int32,
) -> Int64 {
  match self.panels.get(host_node_id) {
    Some(p) => p.presents()
    None => 0L
  }
}

///|
/// CPU time of the last present (record + submit + `Present`), in ms, on
/// whichever renderer drew it.
pub fn WinUI3GpuRegistry::last_present_ms_of(
  self : WinUI3GpuRegistry,
  host_node_id : Int32,
) -> Double {
  match self.panels.get(host_node_id) {
    Some(p) => p.frame_ms()
    None => 0.0
  }
}

///|
/// CPU time of all of a node's presents, in ms.
pub fn WinUI3GpuRegistry::total_present_ms_of(
  self : WinUI3GpuRegistry,
  host_node_id : Int32,
) -> Double {
  match self.panels.get(host_node_id) {
    Some(p) => p.total_ms()
    None => 0.0
  }
}

///|
/// Renderer that drew a node's last batch (`"Direct2D"`,
/// `"WebGPU (D3D12)"`).
pub fn WinUI3GpuRegistry::renderer_of(
  self : WinUI3GpuRegistry,
  host_node_id : Int32,
) -> String? {
  self.views.get(host_node_id).map(fn(v) { v.renderer })
}

///|
/// Why the installed batch renderer last fell back to Direct2D (`""` when
/// it did not).
pub fn WinUI3GpuRegistry::renderer_error_of(
  self : WinUI3GpuRegistry,
  host_node_id : Int32,
) -> String {
  match self.views.get(host_node_id) {
    Some(v) => v.renderer_error
    None => ""
  }
}

///|
/// Select a node's renderer (`"native"` = Direct2D, `"webgpu"` = the
/// installed WebGPU batch renderer); same as the `backend` prop.
pub fn WinUI3GpuRegistry::set_backend(
  self : WinUI3GpuRegistry,
  host_node_id : Int32,
  backend : String,
) -> Unit {
  match self.views.get(host_node_id) {
    Some(v) => self.views.set_backend(v, backend)
    None => ()
  }
}

///|
/// Upload premultiplied RGBA8 (exactly the swap chain size) and present.
pub fn WinUI3GpuRegistry::present_rgba(
  self : WinUI3GpuRegistry,
  host_node_id : Int32,
  rgba : Bytes,
) -> Result[Unit, String] {
  match self.views.get(host_node_id) {
    Some(v) => self.views.present_rgba(v, rgba)
    None => Err("gpu node not found: \{host_node_id}")
  }
}

///|
/// Render an `"HDB1"` draw batch (DIP coordinates) on the GPU with
/// Direct2D and present. Returns the command count.
pub fn WinUI3GpuRegistry::present_batch(
  self : WinUI3GpuRegistry,
  host_node_id : Int32,
  hdb1 : Bytes,
) -> Result[Int32, String] {
  match self.views.get(host_node_id) {
    Some(v) => self.views.present_batch(v, hdb1)
    None => Err("gpu node not found: \{host_node_id}")
  }
}

///|
/// Install or replace surface lifecycle callbacks after registration.
pub fn WinUI3GpuRegistry::set_surface_callbacks(
  self : WinUI3GpuRegistry,
  on_ready? : (WinUI3GpuSurfaceEvent) -> Unit,
  on_resize? : (WinUI3GpuSurfaceEvent) -> Unit,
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
/// Register the WinUI 3 D3D11 `SwapChainPanel` GPU surface plugin
/// (`ui:custom:gpu`) on `session` backed by `surface`.
pub fn register_gpu_view(
  surface : WinUI3Surface,
  session : @UiHost.UiHostSession[Int32],
  on_surface_ready? : (WinUI3GpuSurfaceEvent) -> Unit,
  on_surface_resize? : (WinUI3GpuSurfaceEvent) -> Unit,
  on_surface_destroy? : (Int32, Int32) -> Unit,
) -> WinUI3GpuRegistry {
  let panels : Map[Int32, WinUI3D2dPanel] = Map([])
  let cbs : WinUI3GpuCallbacks = {
    on_ready: on_surface_ready,
    on_resize: on_surface_resize,
    on_destroy: on_surface_destroy,
  }
  let driver = @UiGpuView.GpuViewDriver::new(
    kind="winui3-d3d11",
    native_label="Direct2D",
    has_device=fn() { c_d2d_device_ok() == 1 },
    now_ms=c_now_ms,
    create=fn() {
      let placeholder = fn() {
        let id = surface.create_node(Label)
        surface.set_prop(id, Text("GPU surface unavailable on WinUI 3"))
        (id, false)
      }
      guard WinUI3D2dPanel::create() is Some(panel) else {
        return placeholder()
      }
      let id = surface.register_native_view(@UiGpu.GPU_VIEW_NAME, panel.raw) catch {
        _ => {
          panel.free()
          return placeholder()
        }
      }
      panels[id] = panel
      (id, true)
    },
    device_scale=fn(_v) { surface.scale },
    resize=fn(v, w, h, scale) {
      guard panels.get(v.id) is Some(p) else { return None }
      if p.ensure(w, h, scale, format=d2d_format_code(v.format)) {
        Some((p.px_w, p.px_h))
      } else {
        None
      }
    },
    present_batch=fn(v, hdb1) {
      match panels.get(v.id) {
        Some(p) => winui3_gpu_present_batch(v, p, surface, hdb1)
        None => Err("gpu node gone")
      }
    },
    present_rgba=fn(v, bs) {
      guard panels.get(v.id) is Some(p) else { return Err("gpu node gone") }
      p.release_external(v.id)
      match winui3_gpu_ensure(v, p, surface) {
        Err(e) => Err(e)
        Ok(_) => {
          let pw = p.px_w
          let ph = p.px_h
          if bs.length() < pw * ph * 4 {
            return Err(
              "present_rgba expects \{pw}x\{ph} RGBA8 (\{pw * ph * 4} bytes), got \{bs.length()}",
            )
          }
          let hr = c_d2d_present_rgba(p.handle, bs, bs.length(), pw, ph)
          p.last_hr = hr
          if hr < 0 {
            Err("present_rgba failed: \{d2d_hr_hex(hr)}")
          } else {
            Ok(())
          }
        }
      }
    },
    clear=fn(v) {
      match panels.get(v.id) {
        Some(p) => {
          p.release_external(v.id)
          p.clear()
        }
        None => ()
      }
    },
    stats_extra=fn(v) {
      let (_, adapter, warp) = d2d_device_info()
      let hr = match panels.get(v.id) {
        Some(p) => p.last_hr
        None => 0
      }
      ",\"adapter\":\"\{winui3_json_escape(adapter)}\",\"warp\":\{warp},\"lastHr\":\"\{d2d_hr_hex(hr)}\""
    },
    surface_changed=fn(v, first, changed) {
      let (w, h) = v.layout_size()
      let ev : WinUI3GpuSurfaceEvent = {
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
      match panels.get(id) {
        Some(p) => {
          panels.remove(id)
          p.release_external(id)
          p.free()
        }
        None => ()
      }
      surface.destroy_node(id)
    },
  )
  let views = @UiGpuView.GpuViews::new(driver)
  surface.scale_listeners.push(fn(_scale) {
    views.each(fn(v) { if !v.has_scale_override() { views.sync(v) } })
  })
  views.install(session.view_context())
  { panels, views, cbs, }
}
