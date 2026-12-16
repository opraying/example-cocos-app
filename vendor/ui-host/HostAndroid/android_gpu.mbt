///|
/// Android GPU surface plugin (`ui:custom:gpu`): each node is a
/// `SurfaceView` (translucent, media-overlay z-order so transparent pixels
/// show the views behind it) whose surface is sized by layout in physical
/// pixels. Same protocol as the AppKit, WinUI 3 and DOM plugins:
/// `surface_info`, `configure`, `present_batch` (an `"HDB1"` draw batch,
/// DIPs), `present_rgba` (premultiplied RGBA8 at the surface size), `clear`,
/// `stats`, `set_backend`, `ready` / `resize` events and the
/// `on_surface_ready` / `on_surface_resize` / `on_surface_destroy`
/// callbacks. The `"native"` backend draws a batch on the surface's
/// hardware canvas (`lockHardwareCanvas`, rendered by HWUI on the GPU);
/// `"webgpu"` hands it with the surface's `ANativeWindow` to the installed
/// `@UiGpu.GpuBatchRenderer` (wgpu on Vulkan) and falls back to the
/// hardware canvas without one. A surface that a renderer has connected to
/// stays with it until the renderer releases the node. Frames sent before
/// the surface exists are drawn when it is created.

///|
/// Snapshot passed to the surface callbacks when a `ui:custom:gpu`
/// surface becomes ready or resizes.
pub(all) struct AndroidGpuSurfaceEvent {
  host_node_id : Int32
  handle : Int32
  width : Double
  height : Double
  pixel_width : Int32
  pixel_height : Int32
  scale : Double
  format : @UiGpu.GpuPixelFormat
  /// `ANativeWindow*` of the surface (`0` when it could not be acquired)
  native_window : UInt64
}

///|
priv struct AndroidGpuCallbacks {
  on_ready : ((AndroidGpuSurfaceEvent) -> Unit)?
  on_resize : ((AndroidGpuSurfaceEvent) -> Unit)?
  on_destroy : ((Int32, Int32) -> Unit)?
}

///|
/// Native half of an Android gpu view.
priv struct AndroidGpuNative {
  holder : @AndroidView.SurfaceHolder?
  mut callback : @AndroidView.SurfaceHolder_Callback?
  mut surface_ok : Bool
  mut window : UInt64
}

///|
const ANDROID_GPU_NATIVE_LABEL : String = "Android Canvas (HWUI)"

///|
fn android_gpu_now_ms() -> Double {
  @AndroidOs.SystemClock::elapsed_realtime_nanos().to_double() / 1.0e6
}

///|
fn AndroidGpuNative::release_window(self : AndroidGpuNative) -> Unit {
  if self.window != 0UL {
    @JniRuntime.native_window_release(self.window)
    self.window = 0UL
  }
}

///|
/// Run `draw` on the surface's hardware canvas (cleared to transparent),
/// then post it.
fn AndroidGpuNative::draw_native(
  self : AndroidGpuNative,
  draw : (@AndroidGraphics.Canvas) -> Int32,
) -> Result[Int32, String] {
  guard self.holder is Some(holder) else { return Err("no surface holder") }
  guard holder.lock_hardware_canvas() is Some(canvas) else {
    return Err("lockHardwareCanvas failed")
  }
  canvas.draw_color_blend_mode(0, @AndroidGraphics.BlendMode::get_clear()) catch {
    _ => ()
  }
  let n = draw(canvas)
  holder.unlock_canvas_and_post(canvas)
  Ok(n)
}

///|
fn android_gpu_event(
  v : @UiGpuView.GpuView,
  n : AndroidGpuNative,
) -> AndroidGpuSurfaceEvent {
  let (w, h) = v.layout_size()
  {
    host_node_id: v.id,
    handle: v.handle,
    width: w,
    height: h,
    pixel_width: v.px_w,
    pixel_height: v.px_h,
    scale: v.scale,
    format: v.format,
    native_window: n.window,
  }
}

///|
/// The `ui:custom:gpu` host view spec (see the file comment).
fn AndroidSurface::make_android_gpu_spec(
  self : AndroidSurface,
  cbs : AndroidGpuCallbacks,
) -> @UiHostCore.HostCustomViewSpec[Int32] {
  let natives : Map[Int32, AndroidGpuNative] = Map([])
  let views_ref : Ref[@UiGpuView.GpuViews?] = Ref(None)
  let density = fn() { sanitize_density(self.density) }
  let surface_changed = fn(id : Int32, px_w : Int32, px_h : Int32) {
    guard (views_ref.val, natives.get(id)) is (Some(views), Some(n)) else {
      return
    }
    guard views.get(id) is Some(v) else { return }
    n.surface_ok = true
    if n.window == 0UL {
      match n.holder {
        Some(h) =>
          match h.surface() {
            Some(s) if s.is_valid() =>
              n.window = @JniRuntime.native_window_from_surface(s.as_jobject()) catch {
                _ => 0UL
              }
            _ => ()
          }
        None => ()
      }
    }
    with_jni_frame(fn() {
      views.surface_sized(v, px_w, px_h, v.scale_or(density()))
    })
  }
  let surface_destroyed = fn(id : Int32) {
    guard (views_ref.val, natives.get(id)) is (Some(views), Some(n)) else {
      return
    }
    n.surface_ok = false
    match views.get(id) {
      Some(v) => views.surface_lost(v)
      None => ()
    }
    n.release_window()
  }
  let driver = @UiGpuView.GpuViewDriver::new(
    kind="android-surfaceview",
    native_label=ANDROID_GPU_NATIVE_LABEL,
    now_ms=android_gpu_now_ms,
    create=fn() {
      with_jni_frame(fn() {
        let sv = @AndroidView.SurfaceView::new(self.activity)
        let holder = sv.holder()
        sv.set_z_order_media_overlay(true)
        match holder {
          Some(h) => h.set_format(@AndroidGraphics.PixelFormat_TRANSLUCENT)
          None => ()
        }
        let id = self.register_view(sv.as_view())
        let n : AndroidGpuNative = {
          holder,
          callback: None,
          surface_ok: false,
          window: 0UL,
        }
        match holder {
          Some(h) =>
            try {
              let cb = @AndroidView.SurfaceHolder_Callback::implement(
                surface_created=fn(_h) { () },
                surface_changed=fn(_h, _fmt, w, hh) {
                  surface_changed(id, w, hh)
                },
                surface_destroyed=fn(_h) { surface_destroyed(id) },
              )
              h.add_callback(cb)
              n.callback = Some(cb)
            } catch {
              _ => ()
            }
          None => ()
        }
        natives[id] = n
        (id, true)
      })
    },
    device_scale=fn(_v) { density() },
    // The surface size arrives with `surfaceChanged`.
    resize=fn(_v, _w, _h, _s) { None },
    present_batch=fn(v, hdb1) {
      guard natives.get(v.id) is Some(n) else { return Err("gpu node gone") }
      if !n.surface_ok || v.px_w <= 0 || v.px_h <= 0 {
        // Drawn when the surface exists.
        return Ok((-1, ""))
      }
      with_jni_frame(fn() {
        v.present_batch_with(
          hdb1,
          surface=fn() {
            if n.window != 0UL {
              Some(AndroidNativeWindow(n.window))
            } else {
              None
            }
          },
          px_w=v.px_w,
          px_h=v.px_h,
          scale=v.scale,
          native_label=ANDROID_GPU_NATIVE_LABEL,
          native=fn(b) {
            guard @UiCanvas.draw_batch_decode(b) is Some(cmds) else {
              return Err("present_batch: not an HDB1 draw batch")
            }
            let s = v.scale
            n.draw_native(fn(canvas) {
              ignore(canvas.save())
              canvas.scale(Float::from_double(s), Float::from_double(s))
              let ops = replay_hdb1_on_android(canvas, cmds)
              canvas.restore()
              ops
            })
          },
        )
      })
    },
    present_rgba=fn(v, pix) {
      guard natives.get(v.id) is Some(n) else { return Err("gpu node gone") }
      if !n.surface_ok || v.px_w <= 0 || v.px_h <= 0 {
        return Err("gpu surface is not ready")
      }
      let pw = v.px_w
      let ph = v.px_h
      if pix.length() < pw * ph * 4 {
        return Err(
          "present_rgba expects \{pw}x\{ph} RGBA8 (\{pw * ph * 4} bytes), got \{pix.length()}",
        )
      }
      with_jni_frame(fn() {
        guard android_canvas_bitmap(pix, pw, ph, true) is Some(bmp) else {
          return Err("present_rgba: bitmap allocation failed")
        }
        let r = n.draw_native(fn(canvas) {
          android_canvas_draw_bitmap(
            canvas,
            bmp,
            0.0,
            0.0,
            pw.to_double(),
            ph.to_double(),
            1.0,
          )
          1
        })
        bmp.recycle()
        match r {
          Ok(_) => Ok(())
          Err(e) => Err(e)
        }
      })
    },
    clear=fn(v) {
      match natives.get(v.id) {
        Some(n) if n.surface_ok =>
          ignore(with_jni_frame(fn() { n.draw_native(fn(_c) { 0 }) }))
        _ => ()
      }
    },
    stats_extra=fn(v) {
      match natives.get(v.id) {
        Some(n) =>
          ",\"hasSurface\":\{n.surface_ok},\"hasNativeWindow\":\{n.window != 0UL}"
        None => ""
      }
    },
    surface_changed=fn(v, first, changed) {
      guard natives.get(v.id) is Some(n) else { return }
      let ev = android_gpu_event(v, n)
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
      guard natives.get(id) is Some(n) else { return }
      natives.remove(id)
      with_jni_frame(fn() {
        match (n.holder, n.callback) {
          (Some(h), Some(cb)) => h.remove_callback(cb)
          _ => ()
        }
        n.release_window()
      })
      n.callback = None
    },
  )
  let views = @UiGpuView.GpuViews::new(driver)
  views_ref.val = Some(views)
  views.spec()
}

///|
/// Register the `SurfaceView` GPU surface plugin (`ui:custom:gpu`) on
/// `session` with surface lifecycle callbacks (`AndroidSurface::new`
/// already registers one without callbacks; this definition wins).
pub fn register_gpu_view(
  surface : AndroidSurface,
  session : @UiHost.UiHostSession[Int32],
  on_surface_ready? : (AndroidGpuSurfaceEvent) -> Unit,
  on_surface_resize? : (AndroidGpuSurfaceEvent) -> Unit,
  on_surface_destroy? : (Int32, Int32) -> Unit,
) -> Unit {
  let cbs : AndroidGpuCallbacks = {
    on_ready: on_surface_ready,
    on_resize: on_surface_resize,
    on_destroy: on_surface_destroy,
  }
  session.define_view(@UiGpu.GPU_VIEW_NAME, surface.make_android_gpu_spec(cbs))
}
