///|
/// Headless in-memory GPU Surface plugin (`ui:custom:gpu`, on
/// `@UiGpuView.GpuViews`) and default plugin bundle (`register_default_plugins`)
/// for `MockNativeHost` (`native+js`). The `"native"` renderer only decodes
/// `"HDB1"` batches; an installed batch renderer gets a `Readback` surface.

///|
/// Snapshot emitted when a `HostTesting` `ui:custom:gpu` surface becomes ready or resizes.
pub(all) struct MockGpuSurfaceEvent {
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
priv struct MockGpuCallbacks {
  on_ready : ((MockGpuSurfaceEvent) -> Unit)?
  on_resize : ((MockGpuSurfaceEvent) -> Unit)?
  on_destroy : ((Int32, Int32) -> Unit)?
}

///|
/// Register the headless testing GPU Surface plugin (`ui:custom:gpu`) on
/// `session` backed by `host`.
pub fn register_gpu_view(
  host : MockNativeHost,
  session : @UiHost.UiHostSession[Int32],
  on_surface_ready? : (MockGpuSurfaceEvent) -> Unit,
  on_surface_resize? : (MockGpuSurfaceEvent) -> Unit,
  on_surface_destroy? : (Int32, Int32) -> Unit,
) -> Unit {
  let cbs : MockGpuCallbacks = {
    on_ready: on_surface_ready,
    on_resize: on_surface_resize,
    on_destroy: on_surface_destroy,
  }
  let driver = @UiGpuView.GpuViewDriver::new(
    kind="testing-gpu",
    native_label="Mock",
    create=fn() { (host.alloc_custom_node(@UiGpu.GPU_VIEW_NAME), true) },
    device_scale=fn(_v) { 1.0 },
    resize=fn(_v, w, h, scale) { Some(@UiGpu.gpu_pixel_size(w, h, scale)) },
    present_batch=fn(v, hdb1) {
      let (w, h) = v.layout_size()
      let scale = v.scale_or(1.0)
      let (px_w, px_h) = @UiGpu.gpu_pixel_size(w, h, scale)
      v.present_batch_with(
        hdb1,
        surface=fn() { Some(Readback) },
        px_w~,
        px_h~,
        scale~,
        native_label="Mock",
        native=fn(b) {
          match @UiCanvas.draw_batch_decode(b) {
            Some(cmds) => Ok(cmds.length())
            None => Err("present_batch: not an HDB1 draw batch")
          }
        },
      )
    },
    present_rgba=fn(_v, _bs) { Ok(()) },
    surface_changed=fn(v, first, changed) {
      let (w, h) = v.layout_size()
      let ev : MockGpuSurfaceEvent = {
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
    },
  )
  @UiGpuView.GpuViews::new(driver).install(session.view_context())
}

///|
/// Default headless testing plugin bundle (`ui:custom:canvas`, `ui:custom:gpu`,
/// `ui:custom:webview`, `ui:custom:video`).
pub fn register_default_plugins(
  host : MockNativeHost,
  session : @UiHost.UiHostSession[Int32],
) -> Unit {
  register_canvas_view(host, session)
  register_gpu_view(host, session)
  register_webview_view(host, session)
  register_video_view(host, session)
}
