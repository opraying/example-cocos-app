///|
/// Cross-process `IOSurface` ID publishing & zero-copy `CALayer`/`MTLTexture`
/// import helpers for macOS AppKit / `CAMetalLayer` mirror surfaces.

///|
/// Metadata returned when publishing an `AppKitSurface` or texture into a global `IOSurface`.
#derive(Eq, Debug)
pub(all) struct AppKitIOSurfaceFrame {
  surface_id : UInt32
  pixel_width : Int32
  pixel_height : Int32
  scale : Double
  seed : UInt32
}

///|
pub impl Show for AppKitIOSurfaceFrame with fn output(self, logger) {
  logger.write_string(
    "AppKitIOSurfaceFrame(id=\{self.surface_id}, \{self.pixel_width}x\{self.pixel_height}, scale=\{self.scale}, seed=\{self.seed})",
  )
}

///|
fn create_global_bgra8_iosurface(
  width : Int32,
  height : Int32,
) -> @Objc2Runtime.CFRetained[@IOSurface.IOSurface]? {
  if width <= 0 || height <= 0 {
    return None
  }
  let bpr_raw = width.to_int64() * 4L
  let aligned_u64 = match @IOSurface.k_io_surface_bytes_per_row() {
    Some(key) =>
      @IOSurface.io_surface_align_property(key, bpr_raw.reinterpret_as_uint64())
    None => bpr_raw.reinterpret_as_uint64()
  }
  let raw_u64 = bpr_raw.reinterpret_as_uint64()
  let bpr = if aligned_u64 > raw_u64 { aligned_u64 } else { raw_u64 }
  let bpr_i64 = bpr.reinterpret_as_int64()
  let alloc_i64 = bpr_i64 * height.to_int64()
  guard @CoreFoundation.cf_number_i64(width.to_int64()) is Some(n_w) else {
    return None
  }
  guard @CoreFoundation.cf_number_i64(height.to_int64()) is Some(n_h) else {
    n_w.release()
    return None
  }
  guard @CoreFoundation.cf_number_i64(4L) is Some(n_bpe) else {
    n_w.release()
    n_h.release()
    return None
  }
  guard @CoreFoundation.cf_number_i64(bpr_i64) is Some(n_bpr) else {
    n_w.release()
    n_h.release()
    n_bpe.release()
    return None
  }
  guard @CoreFoundation.cf_number_i64(alloc_i64) is Some(n_sz) else {
    n_w.release()
    n_h.release()
    n_bpe.release()
    n_bpr.release()
    return None
  }
  guard @CoreFoundation.cf_number_i64(
      @IOSurface.IO_SURFACE_PIXEL_FORMAT_BGRA.to_int64(),
    )
    is Some(n_fmt) else {
    n_w.release()
    n_h.release()
    n_bpe.release()
    n_bpr.release()
    n_sz.release()
    return None
  }
  guard @CoreFoundation.cf_dictionary_create_mutable(
      0L,
      @Objc2Runtime.Ptr::null(),
      @Objc2Runtime.Ptr::null(),
    )
    is Some(dict) else {
    n_w.release()
    n_h.release()
    n_bpe.release()
    n_bpr.release()
    n_sz.release()
    n_fmt.release()
    return None
  }
  @CoreFoundation.cf_dictionary_set_value(
    dict.raw(),
    @IOSurface.k_iosurface_width(),
    n_w.raw().as_cftype(),
  )
  @CoreFoundation.cf_dictionary_set_value(
    dict.raw(),
    @IOSurface.k_iosurface_height(),
    n_h.raw().as_cftype(),
  )
  @CoreFoundation.cf_dictionary_set_value(
    dict.raw(),
    @IOSurface.k_iosurface_bytes_per_element(),
    n_bpe.raw().as_cftype(),
  )
  @CoreFoundation.cf_dictionary_set_value(
    dict.raw(),
    @IOSurface.k_iosurface_pixel_format(),
    n_fmt.raw().as_cftype(),
  )
  match @IOSurface.k_io_surface_bytes_per_row() {
    Some(k) =>
      @CoreFoundation.cf_dictionary_set_value(
        dict.raw(),
        k.as_cftype(),
        n_bpr.raw().as_cftype(),
      )
    None => ()
  }
  match @IOSurface.k_io_surface_alloc_size() {
    Some(k) =>
      @CoreFoundation.cf_dictionary_set_value(
        dict.raw(),
        k.as_cftype(),
        n_sz.raw().as_cftype(),
      )
    None => ()
  }
  match
    (@IOSurface.k_io_surface_is_global(), @CoreFoundation.k_cf_boolean_true()) {
    (Some(k), Some(b_true)) =>
      @CoreFoundation.cf_dictionary_set_value(
        dict.raw(),
        k.as_cftype(),
        b_true.as_cftype(),
      )
    _ => ()
  }
  let created = @IOSurface.io_surface_create(dict.raw())
  dict.release()
  n_w.release()
  n_h.release()
  n_bpe.release()
  n_bpr.release()
  n_sz.release()
  n_fmt.release()
  created
}

///|
/// Reusable producer holding a global `BGRA8` `IOSurface` whose `surface_id`
/// can be shipped over IPC/WS and imported zero-copy in another process via
/// `IOSurfaceLookup` / `CALayer.set_contents_iosurface`.
pub struct AppKitIOSurfacePublisher {
  priv mut surface : @Objc2Runtime.CFRetained[@IOSurface.IOSurface]?
  priv mut width : Int32
  priv mut height : Int32
  priv mut surface_id : UInt32
}

///|
pub fn AppKitIOSurfacePublisher::new() -> AppKitIOSurfacePublisher {
  { surface: None, width: 0, height: 0, surface_id: 0U, }
}

///|
pub fn AppKitIOSurfacePublisher::surface_id(
  self : AppKitIOSurfacePublisher,
) -> UInt32 {
  self.surface_id
}

///|
pub fn AppKitIOSurfacePublisher::dimensions(
  self : AppKitIOSurfacePublisher,
) -> (Int32, Int32) {
  (self.width, self.height)
}

///|
pub fn AppKitIOSurfacePublisher::seed(
  self : AppKitIOSurfacePublisher,
) -> UInt32 {
  match self.surface {
    Some(s) => s.raw().seed()
    None => 0U
  }
}

///|
pub fn AppKitIOSurfacePublisher::iosurface(
  self : AppKitIOSurfacePublisher,
) -> @IOSurface.IOSurface? {
  match self.surface {
    Some(s) => Some(s.raw())
    None => None
  }
}

///|
pub fn AppKitIOSurfacePublisher::ensure_size(
  self : AppKitIOSurfacePublisher,
  width : Int32,
  height : Int32,
) -> UInt32? {
  if width <= 0 || height <= 0 {
    return None
  }
  if self.surface is Some(_) && self.width == width && self.height == height {
    return Some(self.surface_id)
  }
  match self.surface {
    Some(prev) => prev.release()
    None => ()
  }
  self.surface = None
  self.width = 0
  self.height = 0
  self.surface_id = 0U
  guard create_global_bgra8_iosurface(width, height) is Some(surf) else {
    return None
  }
  let sid = surf.raw().id()
  if sid == 0U {
    surf.release()
    return None
  }
  self.surface = Some(surf)
  self.width = width
  self.height = height
  self.surface_id = sid
  Some(sid)
}

///|
/// Upload tight `width * height * 4` RGBA8 bytes into this publisher's global
/// `BGRA8` `IOSurface` (swizzling `R<->B`) and return its `IOSurfaceID`.
pub fn AppKitIOSurfacePublisher::publish_rgba8(
  self : AppKitIOSurfacePublisher,
  width : Int32,
  height : Int32,
  rgba : Bytes,
) -> UInt32? {
  guard self.ensure_size(width, height) is Some(sid) else { return None }
  guard self.surface is Some(surf) else { return None }
  if surf.raw().upload_pixels(width, height, rgba, swizzle_rb=true) {
    Some(sid)
  } else {
    None
  }
}

///|
/// Upload tight `width * height * 4` BGRA8 bytes into this publisher's global
/// `IOSurface` and return its `IOSurfaceID`.
pub fn AppKitIOSurfacePublisher::publish_bgra8(
  self : AppKitIOSurfacePublisher,
  width : Int32,
  height : Int32,
  bgra : Bytes,
) -> UInt32? {
  guard self.ensure_size(width, height) is Some(sid) else { return None }
  guard self.surface is Some(surf) else { return None }
  if surf.raw().upload_pixels(width, height, bgra, swizzle_rb=false) {
    Some(sid)
  } else {
    None
  }
}

///|
/// Snapshot `surface`'s live window content view into this publisher's global
/// `IOSurface`, returning its `surface_id`, dimensions, scale, and `seed`.
pub fn AppKitIOSurfacePublisher::publish_window(
  self : AppKitIOSurfacePublisher,
  surface : AppKitSurface,
) -> AppKitIOSurfaceFrame? {
  let content = match surface.window {
    Some(win) =>
      match win.content_view() {
        Some(cv) => cv
        None => surface.root_view
      }
    None => surface.root_view
  }
  content.layout_subtree_if_needed()
  let bounds = content.bounds()
  if bounds.size.width <= 0.0 || bounds.size.height <= 0.0 {
    return None
  }
  guard content.bitmap_image_rep_for_caching_display_in_rect(bounds)
    is Some(rep) else {
    return None
  }
  content.cache_display_in_rect(bounds, to_bitmap_image_rep=rep)
  guard rep.to_rgba_bytes() is Some((px_w, px_h, rgba)) else { return None }
  guard self.publish_rgba8(px_w, px_h, rgba) is Some(sid) else { return None }
  let scale = (px_w.to_double() / bounds.size.width).max(1.0)
  Some({
    surface_id: sid,
    pixel_width: px_w,
    pixel_height: px_h,
    scale,
    seed: self.seed(),
  })
}

///|
pub fn AppKitIOSurfacePublisher::dispose(
  self : AppKitIOSurfacePublisher,
) -> Unit {
  match self.surface {
    Some(surf) => surf.release()
    None => ()
  }
  self.surface = None
  self.width = 0
  self.height = 0
  self.surface_id = 0U
}

///|
/// Return the backing `IOSurfaceID` of an `MTLTexture` created from an `IOSurface` (e.g. a `CAMetalDrawable` texture).
pub fn publish_metal_texture_iosurface(texture : @Metal.MTLTexture) -> UInt32? {
  let raw_surf = texture.iosurface()
  match @IOSurface.adopt_iosurface(raw_surf) {
    Some(surf) => {
      let sid = surf.id()
      if sid != 0U {
        Some(sid)
      } else {
        None
      }
    }
    None => None
  }
}

///|
/// Look up a shared `IOSurface` by its cross-process `IOSurfaceID` (`+1 CFRetained`).
pub fn lookup_iosurface(
  surface_id : UInt32,
) -> @Objc2Runtime.CFRetained[@IOSurface.IOSurface]? {
  if surface_id == 0U {
    return None
  }
  @IOSurface.IOSurface::lookup(surface_id)
}

///|
/// Import `surface_id` via `IOSurfaceLookup` and bind it zero-copy as `layer.contents`.
pub fn present_iosurface_id_on_layer(
  layer : @QuartzCore.CALayer,
  surface_id : UInt32,
  contents_gravity~ : String = "resizeAspect",
) -> Bool {
  if surface_id == 0U {
    @QuartzCore.CATransaction::without_actions(fn() { layer.set_contents(None) })
    return false
  }
  guard @IOSurface.IOSurface::lookup(surface_id) is Some(surf) else {
    return false
  }
  @QuartzCore.CATransaction::without_actions(fn() {
    layer.set_contents_gravity(contents_gravity)
    layer.set_contents_iosurface(Some(surf.raw()))
  })
  surf.release()
  true
}

///|
/// Import `surface_id` via `IOSurfaceLookup` as a zero-copy `MTLTexture` on `device`.
pub fn import_iosurface_as_mtl_texture(
  device : @Metal.MTLDevice,
  surface_id : UInt32,
  pixel_format~ : @Metal.MTLPixelFormat = @Metal.MTLPixelFormat::bgra8_unorm(),
) -> @Metal.MTLTexture? {
  guard lookup_iosurface(surface_id) is Some(surf) else { return None }
  let tex = device.new_texture_from_iosurface(surf.raw(), pixel_format~)
  surf.release()
  tex
}
