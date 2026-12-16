///|
/// Browser file/image services for `GpuBrowser`: `fetch_text` via
/// `fetch()` and `load_texture` via HTML Image decode + Canvas2D
/// `getImageData`. All operations are asynchronous (callbacks fire
/// when the promise/image load completes), matching upstream's async
/// `AssetLoader` contract.

///|
extern "js" fn bw_fetch_text(
  url : String,
  on_ok : (String) -> Unit,
  on_err : (String) -> Unit,
) -> Unit =
  #|(url, ok, err) => {
  #|  fetch(url)
  #|    .then(r => { if (!r.ok) throw new Error("http " + r.status); return r.text(); })
  #|    .then(ok, e => err(String((e && e.message) || e)));
  #|}

///|
extern "js" fn bw_load_image(
  url : String,
  on_ok : (Int32, Int32, @JsRuntime.Any) -> Unit,
  on_err : (String) -> Unit,
) -> Unit =
  #|(url, ok, err) => {
  #|  const img = new Image();
  #|  img.onload = () => {
  #|    const c = document.createElement("canvas");
  #|    c.width = img.naturalWidth;
  #|    c.height = img.naturalHeight;
  #|    const g = c.getContext("2d", { willReadFrequently: true });
  #|    g.drawImage(img, 0, 0);
  #|    const d = g.getImageData(0, 0, c.width, c.height);
  #|    ok(c.width, c.height, d.data);
  #|  };
  #|  img.onerror = () => err("image load failed: " + url);
  #|  img.src = url;
  #|}

///|
fn fetch_text_via(
  path : String,
  on_done : (String) -> Unit,
  on_error~ : (String) -> Unit = msg => println(msg),
) -> Unit {
  bw_fetch_text(path, on_done, _err1 => {
    bw_fetch_text("Game/assets/" + path, on_done, _err2 => {
      on_error("could not read file \{path}")
    })
  })
}

///|
/// Fetch text (tries `url`, then `Game/assets/<url>`).
pub fn GpuBrowser::fetch_text(
  self : GpuBrowser,
  url : String,
  on_done : (String) -> Unit,
  on_error~ : (String) -> Unit = msg => println(msg),
) -> Unit {
  ignore(self)
  fetch_text_via(url, on_done, on_error~)
}

///|
/// Load and decode an image into a texture. Returns a placeholder
/// handle immediately; `on_ready` fires with the same handle once the
/// image has decoded and uploaded.
pub fn GpuBrowser::load_texture(
  self : GpuBrowser,
  path : String,
  on_ready? : (@arena.Handle[@render.Texture], @render.Texture) -> Unit,
  on_error? : (String) -> Unit,
) -> @arena.Handle[@render.Texture] {
  let placeholder = self.core.placeholder_texture()
  self.load_texture_try(path, false, placeholder, on_ready, on_error)
  placeholder
}

///|
fn GpuBrowser::load_texture_try(
  self : GpuBrowser,
  path : String,
  is_retry : Bool,
  placeholder : @arena.Handle[@render.Texture],
  on_ready : ((@arena.Handle[@render.Texture], @render.Texture) -> Unit)?,
  on_error : ((String) -> Unit)?,
) -> Unit {
  let fail = (msg : String) => {
    match on_error {
      Some(f) => f(msg)
      None => println("cocos2d: \{msg}")
    }
  }
  let url = if is_retry { "Game/assets/" + path } else { path }
  bw_load_image(
    url,
    (w, h, pixels_any) => {
      let pixels = @JsRuntime.bytes_from_uint8_array(pixels_any) catch {
        _ => Bytes::make(0, b'\x00')
      }
      if pixels.length() == w * h * 4 {
        self.core.upload_texture(placeholder, w, h, pixels)
        match on_ready {
          Some(f) => f(placeholder, { width: w, height: h, })
          None => ()
        }
      } else if !is_retry {
        self.load_texture_try(path, true, placeholder, on_ready, on_error)
      } else {
        fail("could not decode image \{path}")
      }
    },
    _msg => {
      if !is_retry {
        self.load_texture_try(path, true, placeholder, on_ready, on_error)
      } else {
        fail("could not load image \{path}")
      }
    },
  )
}

///|
/// `AssetLoader` over the browser GPU (see `BackendWebGpu` for the
/// native twin).
pub struct GpuLoaderBrowser {
  priv gpu : GpuBrowser
}

///|
pub fn gpu_loader_browser(gpu : GpuBrowser) -> GpuLoaderBrowser {
  { gpu, }
}

///|
/// Create an `@asset.Assets` manager backed by the browser GPU.
pub fn assets_browser(gpu : GpuBrowser) -> @asset.Assets {
  @asset.Assets::new(gpu_loader_browser(gpu))
}

///|
pub impl @asset.AssetLoader for GpuLoaderBrowser with fn load_text(
  _self,
  path,
  on_done,
  on_err,
) {
  fetch_text_via(path, on_done, on_error=msg => {
    on_err(@asset.classify_io_error(path, msg))
  })
}

///|
pub impl @asset.AssetLoader for GpuLoaderBrowser with fn load_texture(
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
pub impl @asset.AssetLoader for GpuLoaderBrowser with fn destroy_texture(
  self,
  h,
) {
  self.gpu.destroy_texture(h)
}
