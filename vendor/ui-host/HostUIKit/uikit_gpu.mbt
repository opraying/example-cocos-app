///|
/// UIKit `CAMetalLayer` GPU Surface plugin (`ui:custom:gpu`) for iOS / visionOS,
/// on `@UiGpuView.GpuViews`. `"HDB1"` batches draw with the renderer the
/// `backend` prop selects: CoreGraphics into the layer contents, or the
/// installed WebGPU batch renderer on its own `CAMetalLayer` sublayer.

///|
/// Snapshot emitted when a UIKit `ui:custom:gpu` `CAMetalLayer` becomes ready or resizes.
pub(all) struct UIKitGpuSurfaceEvent {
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
priv struct UIKitGpuCallbacks {
  mut on_ready : ((UIKitGpuSurfaceEvent) -> Unit)?
  mut on_resize : ((UIKitGpuSurfaceEvent) -> Unit)?
  mut on_destroy : ((Int32, Int32) -> Unit)?
}

///|
fn uikit_to_mtl_pixel_format(
  fmt : @UiGpu.GpuPixelFormat,
) -> @Metal.MTLPixelFormat {
  match fmt {
    Bgra8Unorm => @Metal.MTLPixelFormat::bgra8_unorm()
    Bgra8UnormSrgb => @Metal.MTLPixelFormat::bgra8_unorms_rgb()
    Rgba8Unorm => @Metal.MTLPixelFormat::rgba8_unorm()
    Rgba8UnormSrgb => @Metal.MTLPixelFormat::rgba8_unorms_rgb()
  }
}

///|
/// Native half of a UIKit gpu view.
priv struct UIKitGpuNative {
  view : @UIKit.UIView
  metal_layer : @QuartzCore.CAMetalLayer
  size_cache : @QuartzCore.DrawableSizeCache
  /// Dedicated presentation layer of the installed batch renderer
  mut batch_layer : @QuartzCore.CAMetalLayer?
  mut surf_front : @Objc2Runtime.CFRetained[@IOSurface.IOSurface]?
  mut surf_back : @Objc2Runtime.CFRetained[@IOSurface.IOSurface]?
  mut surf_px : (Int32, Int32)
  mut layer_scale : Double
  mut layer_gravity_set : Bool
}

///|
fn uikit_gpu_layer_ptr(layer : @QuartzCore.CAMetalLayer) -> UInt64 {
  let cf = @Objc2Runtime.bridge_to_cf(layer)
  @Objc2Runtime.ptr_addr(cf.as_cftype().as_ptr()).reinterpret_as_uint64()
}

///|
fn uikit_now_ms() -> Double {
  @Foundation.NSProcessInfo::process_info().system_uptime() * 1000.0
}

///|
fn UIKitGpuNative::release_surfaces(self : UIKitGpuNative) -> Unit {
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
fn UIKitGpuNative::present_iosurface(
  self : UIKitGpuNative,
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
}

///|
fn UIKitGpuNative::clear_contents(self : UIKitGpuNative) -> Unit {
  self.release_surfaces()
  self.layer_gravity_set = false
  self.layer_scale = 0.0
  @QuartzCore.CATransaction::without_actions(fn() {
    self.metal_layer.as_calayer().set_contents(None)
  })
}

///|
fn UIKitGpuNative::drop_batch_layer(self : UIKitGpuNative) -> Unit {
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

///|
/// The batch renderer's own `CAMetalLayer`: a layer whose `contents`
/// CoreGraphics frames were assigned to does not show presented drawables.
fn UIKitGpuNative::batch_layer(
  self : UIKitGpuNative,
  w : Double,
  h : Double,
  scale : Double,
) -> @QuartzCore.CAMetalLayer {
  self.release_surfaces()
  self.layer_gravity_set = false
  self.layer_scale = 0.0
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
fn UIKitGpuNative::set_contents(
  self : UIKitGpuNative,
  cg : @Objc2Runtime.CFRetained[@CoreGraphics.CGImage],
  scale : Double,
) -> Unit {
  self.release_surfaces()
  self.layer_gravity_set = false
  self.layer_scale = 0.0
  let layer = self.metal_layer.as_calayer()
  @QuartzCore.CATransaction::without_actions(fn() {
    layer.set_contents_gravity("resize")
    layer.set_contents_scale(scale)
    cg.with_raw(fn(raw) { layer.set_contents_cgimage(Some(raw)) })
  })
  cg.release()
}

///|
fn uikit_gpu_present_batch(
  v : @UiGpuView.GpuView,
  n : UIKitGpuNative,
  surface : UIKitSurface,
  hdb1 : Bytes,
) -> Result[(Int32, String), String] {
  let (w, h) = v.layout_size()
  let scale = v.scale_or(surface.display_scale())
  let (pw, ph) = @UiGpu.gpu_pixel_size(w, h, scale)
  if pw <= 0 || ph <= 0 {
    return Err("gpu surface has zero dimensions")
  }
  v.present_batch_with(
    hdb1,
    surface=fn() {
      Some(MetalLayer(uikit_gpu_layer_ptr(n.batch_layer(w, h, scale))))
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
        match @HostAppleCg.render_hdb1_to_cg_image(dw, dh, b, scale~) {
          Some((ops, cg)) => {
            n.set_contents(cg, scale)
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
                @HostAppleCg.render_hdb1_to_iosurface(dw, dh, b, fresh, scale~) {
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
                @HostAppleCg.render_hdb1_to_iosurface(dw, dh, b, back, scale~) {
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
pub struct UIKitGpuRegistry {
  priv natives : Map[Int32, UIKitGpuNative]
  priv views : @UiGpuView.GpuViews
  priv cbs : UIKitGpuCallbacks
  priv has_device : Bool
}

///|
pub fn UIKitGpuRegistry::metal_layer_of(
  self : UIKitGpuRegistry,
  host_node_id : Int32,
) -> @QuartzCore.CAMetalLayer? {
  self.natives.get(host_node_id).map(fn(n) { n.metal_layer })
}

///|
pub fn UIKitGpuRegistry::drawable_size_of(
  self : UIKitGpuRegistry,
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
pub fn UIKitGpuRegistry::node_count(self : UIKitGpuRegistry) -> Int32 {
  self.views.length()
}

///|
pub fn UIKitGpuRegistry::has_device(self : UIKitGpuRegistry) -> Bool {
  self.has_device
}

///|
/// Label of the renderer that drew a node's last batch
/// (`"CoreGraphics"`, `"WebGPU (Metal)"`).
pub fn UIKitGpuRegistry::renderer_of(
  self : UIKitGpuRegistry,
  host_node_id : Int32,
) -> String? {
  self.views.get(host_node_id).map(fn(v) { v.renderer })
}

///|
/// Why the installed batch renderer last fell back to CoreGraphics.
pub fn UIKitGpuRegistry::renderer_error_of(
  self : UIKitGpuRegistry,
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
pub fn UIKitGpuRegistry::set_backend(
  self : UIKitGpuRegistry,
  host_node_id : Int32,
  backend : String,
) -> Unit {
  match self.views.get(host_node_id) {
    Some(v) => self.views.set_backend(v, backend)
    None => ()
  }
}

///|
/// Draw an `"HDB1"` batch (DIPs) on a node with the renderer its
/// `backend` selects. Returns the decoded command count.
pub fn UIKitGpuRegistry::present_batch(
  self : UIKitGpuRegistry,
  host_node_id : Int32,
  hdb1 : Bytes,
) -> Result[Int32, String] {
  match self.views.get(host_node_id) {
    Some(v) => self.views.present_batch(v, hdb1)
    None => Err("gpu node not found: \{host_node_id}")
  }
}

///|
pub fn UIKitGpuRegistry::set_surface_callbacks(
  self : UIKitGpuRegistry,
  on_ready? : (UIKitGpuSurfaceEvent) -> Unit,
  on_resize? : (UIKitGpuSurfaceEvent) -> Unit,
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
/// Register the UIKit `CAMetalLayer` GPU Surface plugin (`ui:custom:gpu`) on
/// `session` backed by `surface`.
pub fn register_gpu_view(
  surface : UIKitSurface,
  session : @UiHost.UiHostSession[Int32],
  on_surface_ready? : (UIKitGpuSurfaceEvent) -> Unit,
  on_surface_resize? : (UIKitGpuSurfaceEvent) -> Unit,
  on_surface_destroy? : (Int32, Int32) -> Unit,
) -> UIKitGpuRegistry {
  let natives : Map[Int32, UIKitGpuNative] = Map([])
  let cbs : UIKitGpuCallbacks = {
    on_ready: on_surface_ready,
    on_resize: on_surface_resize,
    on_destroy: on_surface_destroy,
  }
  let default_device = @Metal.mtl_create_system_default_device()
  let has_device = default_device is Some(_)
  let driver = @UiGpuView.GpuViewDriver::new(
    kind="uikit-metal",
    native_label="CoreGraphics",
    has_device=fn() { has_device },
    now_ms=uikit_now_ms,
    create=fn() {
      let (id, view) = surface.create_custom_view(name=@UiGpu.GPU_VIEW_NAME)
      let metal_layer = @QuartzCore.CAMetalLayer::new()
      metal_layer.set_device(default_device)
      metal_layer.set_pixel_format(uikit_to_mtl_pixel_format(Bgra8Unorm))
      metal_layer.set_framebuffer_only(true)
      @QuartzCore.CATransaction::without_actions(fn() {
        view.layer().add_sublayer(metal_layer.as_calayer())
      })
      natives[id] = {
        view,
        metal_layer,
        size_cache: @QuartzCore.DrawableSizeCache::new(),
        batch_layer: None,
        surf_front: None,
        surf_back: None,
        surf_px: (0, 0),
        layer_scale: 0.0,
        layer_gravity_set: false,
      }
      (id, true)
    },
    device_scale=fn(_v) { surface.display_scale() },
    resize=fn(v, w, h, scale) {
      guard natives.get(v.id) is Some(n) else { return None }
      let layer = n.metal_layer.as_calayer()
      let host = n.view.layer()
      @QuartzCore.CATransaction::without_actions(fn() {
        if layer.superlayer() != Some(host) {
          host.add_sublayer(layer)
        }
        layer.set_masks_to_bounds(true)
        layer.set_frame_rect(0.0, 0.0, w, h)
      })
      if n.metal_layer.update_drawable_size_if_changed(
          w,
          h,
          scale,
          n.size_cache,
        ) {
        n.layer_scale = 0.0
      }
      Some(@UiGpu.gpu_pixel_size(w, h, scale))
    },
    present_batch=fn(v, hdb1) {
      match natives.get(v.id) {
        Some(n) => uikit_gpu_present_batch(v, n, surface, hdb1)
        None => Err("gpu node gone")
      }
    },
    present_rgba=fn(v, bs) {
      guard natives.get(v.id) is Some(n) else { return Err("gpu node gone") }
      let (w, h) = v.layout_size()
      let scale = v.scale_or(surface.display_scale())
      let (pw, ph) = @UiGpu.gpu_pixel_size(w, h, scale)
      if pw <= 0 || ph <= 0 {
        return Err("gpu surface has zero dimensions")
      }
      n.drop_batch_layer()
      match
        @CoreGraphics.CGImage::create_rgba8(pw, ph, bs, premultiplied=true) {
        Some(cg) => {
          n.set_contents(cg, scale)
          Ok(())
        }
        None => Err("failed to upload RGBA8 image to CAMetalLayer")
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
        Some(n) =>
          n.metal_layer.set_pixel_format(uikit_to_mtl_pixel_format(v.format))
        None => ()
      }
    },
    prop=fn(v, prop) {
      match (natives.get(v.id), prop) {
        (Some(n), CustomProp("framebuffer_only", Bool(b))) =>
          n.metal_layer.set_framebuffer_only(b)
        _ => ()
      }
    },
    surface_changed=fn(v, first, changed) {
      guard natives.get(v.id) is Some(n) else { return }
      let (w, h) = v.layout_size()
      let ev : UIKitGpuSurfaceEvent = {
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
      guard natives.get(id) is Some(n) else { return }
      natives.remove(id)
      n.release_surfaces()
      n.drop_batch_layer()
      let layer = n.metal_layer.as_calayer()
      @QuartzCore.CATransaction::without_actions(fn() {
        layer.set_contents(None)
      })
      layer.remove_from_superlayer()
    },
  )
  let views = @UiGpuView.GpuViews::new(driver)
  views.install(session.view_context())
  { natives, views, cbs, has_device, }
}
