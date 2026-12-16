///|
/// Portable Apple `GpuSurfaceHost` backed by a single `QuartzCore.CAMetalLayer`
/// surface (node_id = 1) sharing the system `Metal.MTLDevice`.
/// Adapted from `opraying/webgpu`'s apple_window `AppleMetalHost`
/// (which creates 4 surfaces for its multi-view showcase).
pub struct AppleMetalHost {
  priv layer : @QuartzCore.CAMetalLayer
  priv mut width_px : UInt32
  priv mut height_px : UInt32
  priv mut scale : Double
}

///|
/// Create one `CAMetalLayer` surface configured for direct WebGPU Metal
/// presentation at `width_px × height_px` backing pixels.
pub fn AppleMetalHost::new(
  width_px : UInt32,
  height_px : UInt32,
  scale~ : Double = 2.0,
) -> AppleMetalHost {
  let w = if width_px > 0U { width_px } else { 1U }
  let h = if height_px > 0U { height_px } else { 1U }
  let s = if scale > 0.0 { scale } else { 1.0 }
  let mtl_dev = @Metal.mtl_create_system_default_device()
  let layer = @QuartzCore.CAMetalLayer::new()
  layer.set_device(mtl_dev)
  layer.set_framebuffer_only(true)
  // Don't serialize each submit on a vsync wait (the tick timer already
  // paces frames); mirrors apple_window's secondary-layer setting.
  layer.set_display_sync_enabled(false)
  layer.as_calayer().set_contents_scale(s)
  layer.set_drawable_size(
    @CoreFoundation.CGSize::new(w.to_double(), h.to_double()),
  )
  { layer, width_px: w, height_px: h, scale: s, }
}

///|
/// The primary `CAMetalLayer` to attach to an `NSView` or `UIView`.
pub fn AppleMetalHost::layer(self : AppleMetalHost) -> @QuartzCore.CAMetalLayer {
  self.layer
}

///|
/// Current backing pixel width of the primary surface.
pub fn AppleMetalHost::width_px(self : AppleMetalHost) -> UInt32 {
  self.width_px
}

///|
/// Current backing pixel height of the primary surface.
pub fn AppleMetalHost::height_px(self : AppleMetalHost) -> UInt32 {
  self.height_px
}

///|
/// Update drawable pixel dimensions and Retina scale.
/// Returns `true` when the backing pixel dimensions changed.
pub fn AppleMetalHost::resize(
  self : AppleMetalHost,
  width_px : UInt32,
  height_px : UInt32,
  scale : Double,
) -> Bool {
  let w = if width_px > 0U { width_px } else { 1U }
  let h = if height_px > 0U { height_px } else { 1U }
  let s = if scale > 0.0 { scale } else { 1.0 }
  if (s - self.scale).abs() > 0.01 {
    self.scale = s
    self.layer.as_calayer().set_contents_scale(s)
  }
  if w != self.width_px || h != self.height_px {
    self.width_px = w
    self.height_px = h
    self.layer.set_drawable_size(
      @CoreFoundation.CGSize::new(w.to_double(), h.to_double()),
    )
    true
  } else {
    false
  }
}

///|
/// `GpuSurfaceHost` over an **externally-owned** `CAMetalLayer` — e.g. one
/// handed over by `opraying/ui-host`'s `ui:custom:gpu` surface registry,
/// where the UI host creates, sizes, and destroys the layer and this
/// struct only forwards the surface geometry to `WgpuRuntime`.
pub struct ExternalMetalHost {
  priv layer : @QuartzCore.CAMetalLayer
  priv width_px : UInt32
  priv height_px : UInt32
  priv scale : Double
}

///|
pub fn ExternalMetalHost::scale(self : ExternalMetalHost) -> Double {
  self.scale
}

///|
pub fn ExternalMetalHost::new(
  layer : @QuartzCore.CAMetalLayer,
  width_px : UInt32,
  height_px : UInt32,
  scale~ : Double = 2.0,
) -> ExternalMetalHost {
  {
    layer,
    width_px: if width_px > 0U {
      width_px
    } else {
      1U
    },
    height_px: if height_px > 0U {
      height_px
    } else {
      1U
    },
    scale: if scale > 0.0 {
      scale
    } else {
      1.0
    },
  }
}

///|
pub impl @gpu.GpuSurfaceHost for ExternalMetalHost with fn gpu_surface_source(
  self,
  id,
) {
  if id == 1 {
    let cf = @Objc2Runtime.bridge_to_cf(self.layer)
    let raw = @Objc2Runtime.ptr_addr(cf.as_cftype().as_ptr()).reinterpret_as_uint64()
    Some(@gpu.GpuSurfaceSource::MetalLayer(raw))
  } else {
    None
  }
}

///|
pub impl @gpu.GpuSurfaceHost for ExternalMetalHost with fn gpu_surface_size(
  self,
  id,
) {
  if id == 1 {
    // Report the layer's live drawable size, not the size captured at
    // construction: `sync_size` resizes the layer directly, and the
    // executor compares this against the canvas size to decide
    // direct vs staged presentation. A stale size forces the staged
    // path with mismatched dimensions.
    let ds = self.layer.drawable_size()
    if ds.width > 0.0 && ds.height > 0.0 {
      (ds.width.to_int(), ds.height.to_int())
    } else {
      (self.width_px.reinterpret_as_int(), self.height_px.reinterpret_as_int())
    }
  } else {
    (0, 0)
  }
}

///|
pub impl @gpu.GpuSurfaceHost for ExternalMetalHost with fn present_readback(
  _self,
  _id,
  _width,
  _height,
  _rgba,
) {
  ()
}

///|
pub impl @gpu.GpuSurfaceHost for AppleMetalHost with fn gpu_surface_source(
  self,
  id,
) {
  if id == 1 {
    let cf = @Objc2Runtime.bridge_to_cf(self.layer)
    let raw = @Objc2Runtime.ptr_addr(cf.as_cftype().as_ptr()).reinterpret_as_uint64()
    Some(@gpu.GpuSurfaceSource::MetalLayer(raw))
  } else {
    None
  }
}

///|
pub impl @gpu.GpuSurfaceHost for AppleMetalHost with fn gpu_surface_size(
  self,
  id,
) {
  if id == 1 {
    // Report the layer's live drawable size, not the size captured at
    // construction: `sync_size` resizes the layer directly, and the
    // executor compares this against the canvas size to decide
    // direct vs staged presentation. A stale size forces the staged
    // path with mismatched dimensions.
    let ds = self.layer.drawable_size()
    if ds.width > 0.0 && ds.height > 0.0 {
      (ds.width.to_int(), ds.height.to_int())
    } else {
      (self.width_px.reinterpret_as_int(), self.height_px.reinterpret_as_int())
    }
  } else {
    (0, 0)
  }
}

///|
pub impl @gpu.GpuSurfaceHost for AppleMetalHost with fn present_readback(
  _self,
  _id,
  _width,
  _height,
  _rgba,
) {
  ()
}
