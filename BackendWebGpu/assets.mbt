///|
/// File/asset services for `CocosGpu`, mirroring upstream's
/// `NativeGpu::load_texture` / `fetch_text` contract (synchronous on
/// desktop; callbacks fire before return):
/// - `fetch_text`: tries the path as-is, then under `Game/assets/`
///   (where this app keeps its data files), for dev convenience.
/// - `load_texture`: decodes image files (PNG/JPEG/…) via ImageIO into
///   straight-alpha RGBA8 and uploads through `create_texture`.
///
/// ## AssetLoader adapter

///|
pub struct GpuLoader {
  priv gpu : CocosGpu
}

///|
pub fn gpu_loader(gpu : CocosGpu) -> GpuLoader {
  { gpu, }
}

///|
/// Create an `@asset.Assets` manager backed by this GPU.
pub fn assets(gpu : CocosGpu) -> @asset.Assets {
  @asset.Assets::new(gpu_loader(gpu))
}

///|
pub impl @asset.AssetLoader for GpuLoader with fn load_text(
  _self,
  path,
  on_done,
  on_err,
) {
  fetch_text_file(path, on_done, on_error=msg => {
    on_err(@asset.classify_io_error(path, msg))
  })
}

///|
pub impl @asset.AssetLoader for GpuLoader with fn load_texture(
  self,
  path,
  on_done,
  on_err,
) {
  ignore(
    self.gpu.load_texture(path, on_ready=(h, info) => on_done(h, info), on_error=msg => {
      on_err(@asset.classify_io_error(path, msg))
    }),
  )
}

///|
pub impl @asset.AssetLoader for GpuLoader with fn destroy_texture(self, h) {
  self.gpu.destroy_texture(h)
}

///|
/// Read a text file synchronously. On success `on_done` runs before this
/// returns; on failure `on_error` runs (or a log line is printed).
pub fn fetch_text_file(
  path : String,
  on_done : (String) -> Unit,
  on_error~ : (String) -> Unit = msg => println(msg),
) -> Unit {
  let candidates = [path, "Game/assets/" + path]
  let mut found : String? = None
  for cand in candidates {
    match read_text_file(cand) {
      Some(text) => {
        found = Some(text)
        break
      }
      None => ()
    }
  }
  match found {
    Some(text) => on_done(text)
    None => on_error("could not read file \{path}")
  }
}

///|
fn read_text_file(path : String) -> String? {
  let ok = Ref(true)
  let text = @Foundation.NSString::string_with_contents_of_file_encoding(
    path,
    @Foundation.NSStringEncoding::from_raw(4), // NSUTF8StringEncoding
  ) catch {
    _ => {
      ok.val = false
      ""
    }
  }
  if ok.val {
    Some(text)
  } else {
    None
  }
}

///|
/// Fetch text through this GPU's file services (see `fetch_text_file`).
pub fn CocosGpu::fetch_text(
  self : CocosGpu,
  url : String,
  on_done : (String) -> Unit,
  on_error~ : (String) -> Unit = msg => println(msg),
) -> Unit {
  ignore(self)
  fetch_text_file(url, on_done, on_error~)
}

///|
/// Load and decode an image file into a texture. `on_ready` runs before
/// this returns on success; on failure the returned handle is a 0×0
/// placeholder (draws as the backend's missing-texture fallback) and
/// `on_error` runs.
pub fn CocosGpu::load_texture(
  self : CocosGpu,
  path : String,
  on_ready? : (@arena.Handle[@render.Texture], @render.Texture) -> Unit,
  on_error? : (String) -> Unit,
) -> @arena.Handle[@render.Texture] {
  let candidates = [path, "Game/assets/" + path]
  let mut decoded : (Int32, Int32, Bytes)? = None
  for cand in candidates {
    match decode_image_file(cand) {
      Some(d) => {
        decoded = Some(d)
        break
      }
      None => ()
    }
  }
  match decoded {
    Some((w, h, pixels)) => {
      let tex_h = self.create_texture(w, h, pixels)
      let info : @render.Texture = { width: w, height: h, }
      match on_ready {
        Some(f) => f(tex_h, info)
        None => ()
      }
      tex_h
    }
    None => {
      let msg = "could not load image \{path}"
      match on_error {
        Some(f) => f(msg)
        None => println("cocos2d: \{msg}")
      }
      self.core.placeholder_texture()
    }
  }
}

///|
/// Decode an image file to straight-alpha RGBA8 rows (top-to-bottom) by
/// drawing it into a known-format bitmap context (sRGB, 32-bit big-endian,
/// alpha-last), independent of the source image's native format.
fn decode_image_file(path : String) -> (Int32, Int32, Bytes)? {
  // CGImageSource needs an absolute file URL; relative paths are
  // resolved against the process working directory first.
  let abs_path = if path.has_prefix("/") {
    path
  } else {
    @Foundation.NSFileManager::default_manager().current_directory_path() +
    "/" +
    path
  }
  let url = @Foundation.NSURL::file_url_with_path(abs_path)
  let cf_url = url.to_cf()
  cf_url.with_raw(fn(raw_url) {
    match @ImageIO.cg_image_source_create_with_url(raw_url, None) {
      Some(src) =>
        src.with_raw(fn(raw_src) {
          match
            @ImageIO.cg_image_source_create_image_at_index(raw_src, 0UL, None) {
            Some(img) =>
              img.with_raw(fn(raw_img) {
                let w = @CoreGraphics.cg_image_get_width(Some(raw_img)).to_int()
                let h = @CoreGraphics.cg_image_get_height(Some(raw_img)).to_int()
                if w <= 0 || h <= 0 {
                  return None
                }
                draw_image_rgba(raw_img, w, h)
              })
            None => None
          }
        })
      None => None
    }
  })
}

///|
fn draw_image_rgba(
  raw_img : @CoreGraphics.CGImage,
  w : Int32,
  h : Int32,
) -> (Int32, Int32, Bytes)? {
  // Premultiplied BGRA (host byte order) from the verified objc2 helper,
  // converted to straight-alpha RGBA below.
  match @CoreGraphics.cg_bitmap_context_rgba8(w, h) {
    Some(ctx) =>
      ctx.with_raw(fn(raw_ctx) {
        @CoreGraphics.cg_context_draw_image(
          Some(raw_ctx),
          @CoreFoundation.CGRect::new(0.0, 0.0, w.to_double(), h.to_double()),
          Some(raw_img),
        )
        let ptr = @CoreGraphics.cg_bitmap_context_get_data(Some(raw_ctx))
        let bgra = ptr.read_bytes(w * h * 4)

        // Empirically (arm64): the premultiplied context lays pixels
        // out as A,R,G,B in memory. Un-premultiply into straight RGBA.
        let rgba = Bytes::makei(w * h * 4, i => {
          let a = bgra[i - i % 4]
          let straight = (c : Byte) => {
            if a == 0 {
              0
            } else {
              (c.to_int() * 255 / a.to_int()).min(255)
            }
          }
          match i % 4 {
            3 => a
            _ => straight(bgra[i + 1]).to_byte()
          }
        })
        Some((w, h, rgba))
      })
    None => None
  }
}
