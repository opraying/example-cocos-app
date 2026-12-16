///|
/// AppKit `CAMetalLayer` GPU Surface plugin (`ui:custom:gpu`) built on top of
/// `UiHostSession` extensibility with zero changes to `UiHost` or bridges.

///|
fn to_mtl_pixel_format(fmt : @UiGpu.GpuPixelFormat) -> @Metal.MTLPixelFormat {
  match fmt {
    Bgra8Unorm => @Metal.MTLPixelFormat::bgra8_unorm()
    Bgra8UnormSrgb => @Metal.MTLPixelFormat::bgra8_unorms_rgb()
    Rgba8Unorm => @Metal.MTLPixelFormat::rgba8_unorm()
    Rgba8UnormSrgb => @Metal.MTLPixelFormat::rgba8_unorms_rgb()
  }
}

///|
/// Snapshot emitted when an AppKit `ui:custom:gpu` `CAMetalLayer` becomes ready or resizes.
pub(all) struct AppKitGpuSurfaceEvent {
  host_node_id : Int32
  handle : Int32
  metal_layer : @QuartzCore.CAMetalLayer
  width : Double
  height : Double
  pixel_width : Int32
  pixel_height : Int32
  scale : Double
  format : @UiGpu.GpuPixelFormat
}

///|
priv struct AppKitGpuCallbacks {
  mut on_ready : ((AppKitGpuSurfaceEvent) -> Unit)?
  mut on_resize : ((AppKitGpuSurfaceEvent) -> Unit)?
  mut on_destroy : ((Int32, Int32) -> Unit)?
}

///|
/// Native half of an AppKit gpu view.
priv struct AppKitGpuNative {
  view : @AppKit.NSView
  metal_layer : @QuartzCore.CAMetalLayer
  size_cache : @QuartzCore.DrawableSizeCache
  mut contents_gravity : String
  mut iosurface_id : UInt32
  /// Dedicated presentation layer of the installed batch renderer
  mut batch_layer : @QuartzCore.CAMetalLayer?
  mut surf_front : @Objc2Runtime.CFRetained[@IOSurface.IOSurface]?
  mut surf_back : @Objc2Runtime.CFRetained[@IOSurface.IOSurface]?
  mut surf_px : (Int32, Int32)
  mut layer_scale : Double
  mut layer_gravity_set : Bool
}

///|
fn appkit_gpu_layer_ptr(layer : @QuartzCore.CAMetalLayer) -> UInt64 {
  let cf = @Objc2Runtime.bridge_to_cf(layer)
  @Objc2Runtime.ptr_addr(cf.as_cftype().as_ptr()).reinterpret_as_uint64()
}

///|
fn appkit_now_ms() -> Double {
  @Foundation.NSProcessInfo::process_info().system_uptime() * 1000.0
}

///|
/// Drop the batch renderer's presentation layer (it gave the surface back).
fn AppKitGpuNative::drop_batch_layer(self : AppKitGpuNative) -> Unit {
  match self.batch_layer {
    Some(bl) => {
      @QuartzCore.CATransaction::without_actions(fn() {
        bl.as_calayer().remove_from_superlayer()
      })
      self.batch_layer = None
    }
    None => ()
  }
}

fn AppKitGpuNative::release_surfaces(self : AppKitGpuNative) -> Unit {
  match self.surf_front {
    Some(s) => s.release()
    None => ()
  }
  match self.surf_back {
    Some(s) => s.release()
    None => ()
  }
  self.surf_front = None
  self.surf_back = None
  self.surf_px = (0, 0)
}

///|
fn AppKitGpuNative::present_iosurface(
  self : AppKitGpuNative,
  surf : @Objc2Runtime.CFRetained[@IOSurface.IOSurface],
  scale : Double,
) -> Unit {
  let layer = self.metal_layer.as_calayer()
  let need_gravity = !self.layer_gravity_set
  let need_scale = self.layer_scale != scale
  @QuartzCore.CATransaction::without_actions(fn() {
    if need_gravity {
      layer.set_contents_gravity("resize")
    }
    if need_scale {
      layer.set_contents_scale(scale)
    }
    surf.with_raw(fn(raw) { layer.set_contents_iosurface(Some(raw)) })
  })
  self.layer_gravity_set = true
  self.layer_scale = scale
  self.iosurface_id = 0U
}

///|
/// The batch renderer's own `CAMetalLayer`, a full-size sublayer of the
/// view's layer. A layer whose `contents` CoreGraphics frames were assigned
/// to does not show presented drawables, so the two paths never share one.
fn AppKitGpuNative::batch_layer(
  self : AppKitGpuNative,
  w : Double,
  h : Double,
  scale : Double,
) -> @QuartzCore.CAMetalLayer {
  self.release_surfaces()
  self.layer_gravity_set = false
  self.layer_scale = 0.0
  self.iosurface_id = 0U
  let bl = match self.batch_layer {
    Some(bl) => bl
    None => {
      let bl = @QuartzCore.CAMetalLayer::new()
      bl.set_device(@Metal.mtl_create_system_default_device())
      bl.set_framebuffer_only(true)
      @QuartzCore.CATransaction::without_actions(fn() {
        let l = self.metal_layer.as_calayer()
        l.set_contents(None)
        l.add_sublayer(bl.as_calayer())
      })
      self.batch_layer = Some(bl)
      bl
    }
  }
  @QuartzCore.CATransaction::without_actions(fn() {
    let l = bl.as_calayer()
    l.set_frame_rect(0.0, 0.0, w, h)
    l.set_contents_scale(scale)
  })
  bl
}

///|
fn AppKitGpuNative::set_contents_rgba(
  self : AppKitGpuNative,
  pw : Int32,
  ph : Int32,
  rgba : Bytes,
) -> Bool {
  self.release_surfaces()
  self.layer_gravity_set = false
  self.layer_scale = 0.0
  self.iosurface_id = 0U
  match @CoreGraphics.CGImage::create_rgba8(pw, ph, rgba, premultiplied=true) {
    Some(cg) => {
      let layer = self.metal_layer.as_calayer()
      @QuartzCore.CATransaction::without_actions(fn() {
        layer.set_contents_gravity("resize")
        cg.with_raw(fn(raw) { layer.set_contents_cgimage(Some(raw)) })
      })
      cg.release()
      true
    }
    None => false
  }
}

///|
fn AppKitGpuNative::clear_contents(self : AppKitGpuNative) -> Unit {
  self.release_surfaces()
  self.layer_gravity_set = false
  self.layer_scale = 0.0
  self.iosurface_id = 0U
  @QuartzCore.CATransaction::without_actions(fn() {
    self.metal_layer.as_calayer().set_contents(None)
  })
}

///|
fn AppKitGpuNative::bind_iosurface(
  self : AppKitGpuNative,
  sid : UInt32,
) -> Bool {
  self.drop_batch_layer()
  self.release_surfaces()
  self.layer_gravity_set = false
  self.layer_scale = 0.0
  if present_iosurface_id_on_layer(
      self.metal_layer.as_calayer(),
      sid,
      contents_gravity=self.contents_gravity,
    ) {
    self.iosurface_id = sid
    true
  } else {
    self.iosurface_id = 0U
    false
  }
}

///|
fn appkit_gpu_backing_scale(n : AppKitGpuNative) -> Double {
  match n.view.window() {
    Some(w) => w.backing_scale_factor().max(1.0)
    None => 1.0
  }
}

///|
/// Draw an `"HDB1"` batch on the view: through the installed renderer
/// selected by the `backend` prop (WebGPU on its own `CAMetalLayer`), else
/// with CoreGraphics into the layer's contents.
fn appkit_gpu_present_batch(
  v : @UiGpuView.GpuView,
  n : AppKitGpuNative,
  hdb1 : Bytes,
) -> Result[(Int32, String), String] {
  let (w, h) = v.layout_size()
  let scale = v.scale_or(appkit_gpu_backing_scale(n))
  let (pw, ph) = @UiGpu.gpu_pixel_size(w, h, scale)
  if pw <= 0 || ph <= 0 {
    return Err("gpu surface has zero dimensions")
  }
  v.present_batch_with(
    hdb1,
    surface=fn() {
      Some(MetalLayer(appkit_gpu_layer_ptr(n.batch_layer(w, h, scale))))
    },
    px_w=pw,
    px_h=ph,
    scale~,
    native_label="CoreGraphics",
    on_release=fn() { n.drop_batch_layer() },
    native=fn(b) {
      n.drop_batch_layer()
      let dw = w.round().to_int().max(1)
      let dh = h.round().to_int().max(1)
      let px = (
        (dw.to_double() * scale).round().to_int().max(1),
        (dh.to_double() * scale).round().to_int().max(1),
      )
      if n.surf_px != px {
        n.release_surfaces()
        n.surf_px = px
      }
      let fallback_cgimage = fn() {
        n.release_surfaces()
        n.layer_gravity_set = false
        n.layer_scale = 0.0
        n.iosurface_id = 0U
        match @HostAppleCg.render_hdb1_to_cg_image(dw, dh, b, scale~) {
          Some((ops, cg)) => {
            let layer = n.metal_layer.as_calayer()
            @QuartzCore.CATransaction::without_actions(fn() {
              layer.set_contents_gravity("resize")
              layer.set_contents_scale(scale)
              cg.with_raw(fn(raw) { layer.set_contents_cgimage(Some(raw)) })
            })
            cg.release()
            Ok(ops)
          }
          None => {
            n.clear_contents()
            Err("failed to rasterize HDB1 batch")
          }
        }
      }
      match n.surf_front {
        None =>
          match @CoreGraphics.cg_create_bgra8_srgb_iosurface(px.0, px.1) {
            Some(fresh) =>
              match
                @HostAppleCg.render_hdb1_to_iosurface(
                  dw,
                  dh,
                  b,
                  fresh,
                  scale~,
                ) {
                Some(ops) => {
                  n.surf_front = Some(fresh)
                  n.present_iosurface(fresh, scale)
                  Ok(ops)
                }
                None => {
                  fresh.release()
                  n.clear_contents()
                  Err("failed to rasterize HDB1 batch")
                }
              }
            None => fallback_cgimage()
          }
        Some(front) => {
          let back_opt = match n.surf_back {
            Some(existing) => Some(existing)
            None =>
              match @CoreGraphics.cg_create_bgra8_srgb_iosurface(px.0, px.1) {
                Some(allocated) => {
                  n.surf_back = Some(allocated)
                  Some(allocated)
                }
                None => None
              }
          }
          match back_opt {
            Some(back) =>
              match
                @HostAppleCg.render_hdb1_to_iosurface(
                  dw,
                  dh,
                  b,
                  back,
                  scale~,
                ) {
                Some(ops) => {
                  n.surf_front = Some(back)
                  n.surf_back = Some(front)
                  n.present_iosurface(back, scale)
                  Ok(ops)
                }
                None => {
                  n.clear_contents()
                  Err("failed to rasterize HDB1 batch")
                }
              }
            None => fallback_cgimage()
          }
        }
      }
    },
  )
}

///|
/// Handle to live `CAMetalLayer` instances managed by `register_gpu_view`.
pub struct AppKitGpuRegistry {
  priv natives : Map[Int32, AppKitGpuNative]
  priv views : @UiGpuView.GpuViews
  priv cbs : AppKitGpuCallbacks
  priv has_device : Bool
}

///|
pub fn AppKitGpuRegistry::metal_layer_of(
  self : AppKitGpuRegistry,
  host_node_id : Int32,
) -> @QuartzCore.CAMetalLayer? {
  self.natives.get(host_node_id).map(fn(n) { n.metal_layer })
}

///|
pub fn AppKitGpuRegistry::drawable_size_of(
  self : AppKitGpuRegistry,
  host_node_id : Int32,
) -> (Double, Double)? {
  self.natives
  .get(host_node_id)
  .map(fn(n) {
    let sz = n.metal_layer.drawable_size()
    (sz.width, sz.height)
  })
}

///|
/// Label of the renderer that drew `host_node_id`'s last batch
/// (`"CoreGraphics"`, `"WebGPU (Metal)"`).
pub fn AppKitGpuRegistry::renderer_of(
  self : AppKitGpuRegistry,
  host_node_id : Int32,
) -> String? {
  self.views.get(host_node_id).map(fn(v) { v.renderer })
}

///|
/// Draw an `"HDB1"` batch (DIPs) on a node with the renderer its
/// `backend` selects (CoreGraphics, or the installed WebGPU renderer on
/// the `CAMetalLayer`). Returns the decoded command count.
pub fn AppKitGpuRegistry::present_batch(
  self : AppKitGpuRegistry,
  host_node_id : Int32,
  hdb1 : Bytes,
) -> Result[Int32, String] {
  match self.views.get(host_node_id) {
    Some(v) => self.views.present_batch(v, hdb1)
    None => Err("gpu node not found: \{host_node_id}")
  }
}

///|
/// Time of a node's last present, in ms.
pub fn AppKitGpuRegistry::last_present_ms_of(
  self : AppKitGpuRegistry,
  host_node_id : Int32,
) -> Double {
  match self.views.get(host_node_id) {
    Some(v) => v.last_ms
    None => 0.0
  }
}

///|
/// Why the installed batch renderer last fell back to CoreGraphics.
pub fn AppKitGpuRegistry::renderer_error_of(
  self : AppKitGpuRegistry,
  host_node_id : Int32,
) -> String {
  match self.views.get(host_node_id) {
    Some(v) => v.renderer_error
    None => ""
  }
}

///|
/// Select a node's renderer (`"native"` | `"webgpu"`); same as the
/// `backend` prop.
pub fn AppKitGpuRegistry::set_backend(
  self : AppKitGpuRegistry,
  host_node_id : Int32,
  backend : String,
) -> Unit {
  match self.views.get(host_node_id) {
    Some(v) => self.views.set_backend(v, backend)
    None => ()
  }
}

///|
pub fn AppKitGpuRegistry::node_count(self : AppKitGpuRegistry) -> Int32 {
  self.views.length()
}

///|
pub fn AppKitGpuRegistry::has_device(self : AppKitGpuRegistry) -> Bool {
  self.has_device
}

///|
/// Return the currently mirrored `IOSurfaceID` for `host_node_id` (`0U` when none).
pub fn AppKitGpuRegistry::iosurface_id_of(
  self : AppKitGpuRegistry,
  host_node_id : Int32,
) -> UInt32 {
  match self.natives.get(host_node_id) {
    Some(n) => n.iosurface_id
    None => 0U
  }
}

///|
/// Look up `surface_id` via `IOSurfaceLookup` and bind it zero-copy onto the
/// `CAMetalLayer` registered for `host_node_id`.
pub fn AppKitGpuRegistry::present_iosurface_id(
  self : AppKitGpuRegistry,
  host_node_id : Int32,
  surface_id : UInt32,
  contents_gravity? : String,
) -> Bool {
  guard self.natives.get(host_node_id) is Some(n) else { return false }
  match contents_gravity {
    Some(g) => n.contents_gravity = g
    None => ()
  }
  n.bind_iosurface(surface_id)
}

///|
/// Update or install surface lifecycle callbacks on an already-registered
/// `AppKitGpuRegistry` (intended for `caps_mount::GpuHost` wiring).
pub fn AppKitGpuRegistry::set_surface_callbacks(
  self : AppKitGpuRegistry,
  on_ready? : (AppKitGpuSurfaceEvent) -> Unit,
  on_resize? : (AppKitGpuSurfaceEvent) -> Unit,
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
/// Register the AppKit `CAMetalLayer` GPU Surface plugin (`ui:custom:gpu`) on
/// `session` backed by `surface`.
pub fn register_gpu_view(
  surface : AppKitSurface,
  session : @UiHost.UiHostSession[Int32],
  on_surface_ready? : (AppKitGpuSurfaceEvent) -> Unit,
  on_surface_resize? : (AppKitGpuSurfaceEvent) -> Unit,
  on_surface_destroy? : (Int32, Int32) -> Unit,
) -> AppKitGpuRegistry {
  let natives : Map[Int32, AppKitGpuNative] = Map([])
  let cbs : AppKitGpuCallbacks = {
    on_ready: on_surface_ready,
    on_resize: on_surface_resize,
    on_destroy: on_surface_destroy,
  }
  let default_device = @Metal.mtl_create_system_default_device()
  let has_device = default_device is Some(_)
  let free = fn(n : AppKitGpuNative) {
    n.release_surfaces()
    n.drop_batch_layer()
    let layer = n.metal_layer.as_calayer()
    @QuartzCore.CATransaction::without_actions(fn() { layer.set_contents(None) })
    layer.remove_from_superlayer()
  }
  let driver = @UiGpuView.GpuViewDriver::new(
    kind="appkit-metal",
    native_label="CoreGraphics",
    has_device=fn() { has_device },
    now_ms=appkit_now_ms,
    create=fn() {
      let (id, view) = surface.create_custom_view(name=@UiGpu.GPU_VIEW_NAME)
      view.set_wants_layer(true)
      let metal_layer = @QuartzCore.CAMetalLayer::new()
      metal_layer.set_device(default_device)
      metal_layer.set_pixel_format(to_mtl_pixel_format(Bgra8Unorm))
      metal_layer.set_framebuffer_only(true)
      @QuartzCore.CATransaction::without_actions(fn() {
        match view.ensure_layer() {
          Some(host) => host.add_sublayer(metal_layer.as_calayer())
          None => ()
        }
      })
      natives[id] = {
        view,
        metal_layer,
        size_cache: @QuartzCore.DrawableSizeCache::new(),
        contents_gravity: "resizeAspect",
        iosurface_id: 0U,
        batch_layer: None,
        surf_front: None,
        surf_back: None,
        surf_px: (0, 0),
        layer_scale: 0.0,
        layer_gravity_set: false,
      }
      (id, true)
    },
    device_scale=fn(v) {
      match natives.get(v.id) {
        Some(n) => appkit_gpu_backing_scale(n)
        None => 1.0
      }
    },
    resize=fn(v, w, h, scale) {
      guard natives.get(v.id) is Some(n) else { return None }
      let layer = n.metal_layer.as_calayer()
      @QuartzCore.CATransaction::without_actions(fn() {
        match n.view.ensure_layer() {
          Some(host) =>
            if layer.superlayer() != Some(host) {
              host.add_sublayer(layer)
            }
          None => ()
        }
        layer.set_masks_to_bounds(true)
        layer.set_frame_rect(0.0, 0.0, w, h)
      })
      if n.metal_layer.update_drawable_size_if_changed(w, h, scale, n.size_cache) {
        n.layer_scale = 0.0
      }
      Some(@UiGpu.gpu_pixel_size(w, h, scale))
    },
    present_batch=fn(v, hdb1) {
      match natives.get(v.id) {
        Some(n) => appkit_gpu_present_batch(v, n, hdb1)
        None => Err("gpu node gone")
      }
    },
    present_rgba=fn(v, bs) {
      guard natives.get(v.id) is Some(n) else { return Err("gpu node gone") }
      let (w, h) = v.layout_size()
      let (pw, ph) = @UiGpu.gpu_pixel_size(
        w,
        h,
        v.scale_or(appkit_gpu_backing_scale(n)),
      )
      if pw <= 0 || ph <= 0 {
        return Err("gpu surface has zero dimensions")
      }
      n.drop_batch_layer()
      if n.set_contents_rgba(pw, ph, bs) {
        Ok(())
      } else {
        Err("failed to upload RGBA8 image to CAMetalLayer")
      }
    },
    clear=fn(v) {
      match natives.get(v.id) {
        Some(n) => {
          n.drop_batch_layer()
          n.clear_contents()
        }
        None => ()
      }
    },
    format_changed=fn(v) {
      match natives.get(v.id) {
        Some(n) => n.metal_layer.set_pixel_format(to_mtl_pixel_format(v.format))
        None => ()
      }
    },
    prop=fn(v, prop) {
      guard natives.get(v.id) is Some(n) else { return }
      match prop {
        CustomProp("framebuffer_only", Bool(b)) =>
          n.metal_layer.set_framebuffer_only(b)
        CustomProp("presents_with_transaction", Bool(b)) =>
          n.metal_layer.set_presents_with_transaction(b)
        CustomProp("contents_gravity", Str(g)) => {
          let eff = if g.is_empty() { "resizeAspect" } else { g }
          n.contents_gravity = eff
          n.layer_gravity_set = false
          @QuartzCore.CATransaction::without_actions(fn() {
            n.metal_layer.as_calayer().set_contents_gravity(eff)
          })
        }
        CustomProp("iosurface_id", Num(x)) =>
          if x > 0.0 {
            ignore(n.bind_iosurface(x.to_int().reinterpret_as_uint()))
          } else {
            n.clear_contents()
          }
        _ => ()
      }
    },
    unset=fn(v, key) {
      guard natives.get(v.id) is Some(n) else { return }
      match key {
        "iosurface_id" => n.clear_contents()
        "contents_gravity" => n.contents_gravity = "resizeAspect"
        _ => ()
      }
    },
    command=fn(v, name, arg) {
      guard natives.get(v.id) is Some(n) else { return None }
      match (name, arg) {
        ("present_iosurface", Num(x)) =>
          Some(
            if x <= 0.0 {
              n.clear_contents()
              Ok(Bool(true))
            } else {
              let sid = x.to_int().reinterpret_as_uint()
              if n.bind_iosurface(sid) {
                Ok(Bool(true))
              } else {
                Err("failed to import IOSurface ID: \{sid}")
              }
            },
          )
        _ => None
      }
    },
    surface_changed=fn(v, first, changed) {
      guard natives.get(v.id) is Some(n) else { return }
      let (w, h) = v.layout_size()
      let ev : AppKitGpuSurfaceEvent = {
        host_node_id: v.id,
        handle: v.handle,
        metal_layer: n.metal_layer,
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
      match natives.get(id) {
        Some(n) => {
          natives.remove(id)
          free(n)
        }
        None => ()
      }
    },
  )
  let views = @UiGpuView.GpuViews::new(driver)
  views.install(session)
  { natives, views, cbs, has_device, }
}
