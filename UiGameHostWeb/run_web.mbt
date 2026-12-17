///|
fn parse_nonneg_double(text : String) -> Double? {
  if text.is_empty() {
    return None
  }
  let mut whole = 0.0
  let mut frac = 0.0
  let mut scale = 1.0
  let mut seen_dot = false
  let mut seen_digit = false
  for ch in text {
    if ch == '.' && !seen_dot {
      seen_dot = true
    } else {
      let d = ch.to_int() - '0'.to_int()
      if d < 0 || d > 9 {
        return None
      }
      seen_digit = true
      if seen_dot {
        scale = scale * 10.0
        frac = frac + d.to_double() / scale
      } else {
        whole = whole * 10.0 + d.to_double()
      }
    }
  }
  if seen_digit {
    Some(whole + frac)
  } else {
    None
  }
}

///|
fn parse_query_params(search : String) -> (String, Double) {
  let mut page = ""
  let mut demo = ""
  let mut seconds = 0.0
  let raw = match search.strip_prefix("?") {
    Some(s) => s.to_owned()
    None => search
  }
  if raw.is_empty() {
    return (page, seconds)
  }
  for part_view in raw.split("&") {
    let part = part_view.to_owned()
    match part.find("=") {
      Some(eq_idx) => {
        let k = part[0:eq_idx].to_owned()
        let v = part[eq_idx + 1:part.length()].to_owned()
        if k == "page" {
          page = v
        } else if k == "demo" {
          demo = v
        } else if k == "seconds" {
          seconds = parse_nonneg_double(v).unwrap_or(0.0)
        }
      }
      None => ()
    }
  }
  if page.is_empty() && demo == "video" {
    page = "video"
  }
  (page, seconds)
}

///|
fn web_mount_container(doc : @Dom.Document) -> @Dom.Element {
  try {
    match doc.query_selector("#root") {
      Some(el) => return el
      None => ()
    }
    match doc.query_selector("#app") {
      Some(el) => return el
      None => ()
    }
  } catch {
    _ => ()
  }
  match doc.body() {
    Some(any_body) =>
      match @Dom.Element::cast(any_body) {
        Some(el) => return el
        None => ()
      }
    None => ()
  }
  match doc.document_element() {
    Some(el) => el
    None =>
      doc.create_element("div") catch {
        _ => abort("UiGameHostWeb: cannot resolve DOM container")
      }
  }
}

///|
priv struct WebThreeSurfaceProxy {
  mut width : Double
  mut height : Double
}

///|
impl @core.TextureHost for WebThreeSurfaceProxy with fn create_texture(
  _self,
  _w,
  _h,
  _pixels,
) {
  abort("WebThreeSurfaceProxy: create_texture unsupported")
}

///|
impl @core.TextureHost for WebThreeSurfaceProxy with fn upload_texture(
  _self,
  _h,
  _w,
  _h2,
  _pixels,
) {
  abort("WebThreeSurfaceProxy: upload_texture unsupported")
}

///|
impl @core.TextureHost for WebThreeSurfaceProxy with fn font_face(
  _self,
  _family,
  _size,
  _weight,
  _res,
  _chars,
) {
  abort("WebThreeSurfaceProxy: font_face unsupported")
}

///|
impl @core.TextureHost for WebThreeSurfaceProxy with fn register_shader(
  _self,
  _name,
  _wgsl,
  _uniform_size,
  _vertex_entry,
  _fragment_entry,
) {
  abort("WebThreeSurfaceProxy: register_shader unsupported")
}

///|
impl @core.TextureHost for WebThreeSurfaceProxy with fn set_shader_uniforms(
  _self,
  _h,
  _bytes,
) {
  ()
}

///|
impl @core.TextureHost for WebThreeSurfaceProxy with fn storage_buffer(
  _self,
  _size,
  _bytes,
) {
  abort("WebThreeSurfaceProxy: storage_buffer unsupported")
}

///|
impl @core.TextureHost for WebThreeSurfaceProxy with fn uniform_buffer(
  _self,
  _size,
  _bytes,
) {
  abort("WebThreeSurfaceProxy: uniform_buffer unsupported")
}

///|
impl @core.TextureHost for WebThreeSurfaceProxy with fn create_storage_texture(
  _self,
  _w,
  _h,
) {
  abort("WebThreeSurfaceProxy: create_storage_texture unsupported")
}

///|
impl @core.TextureHost for WebThreeSurfaceProxy with fn dispatch_compute(
  _self,
  _shader,
  _entry,
  _gx,
  _gy,
  _gz,
  _bindings,
) {
  ()
}

///|
impl @core.TextureHost for WebThreeSurfaceProxy with fn update_uniform_buffer(
  _self,
  _buf,
  _bytes,
) {
  ()
}

///|
impl @core.GameGpu for WebThreeSurfaceProxy with fn viewport(self) {
  @math.Size(self.width, self.height)
}

///|
impl @core.GameGpu for WebThreeSurfaceProxy with fn sync_size(
  self,
  width,
  height,
  _scale,
) {
  self.width = width
  self.height = height
}

///|
impl @core.GameGpu for WebThreeSurfaceProxy with fn submit(_self, _plan) {
  ()
}

///|
impl @core.GameGpu for WebThreeSurfaceProxy with fn present_frame(_self) {
  ()
}

///|
impl @core.GameGpu for WebThreeSurfaceProxy with fn gpu_device(_self) {
  abort("WebThreeSurfaceProxy: gpu_device unavailable")
}

///|
impl @core.GameGpu for WebThreeSurfaceProxy with fn canvas_context(_self) {
  abort("WebThreeSurfaceProxy: canvas_context unavailable")
}

///|
impl @core.GameGpu for WebThreeSurfaceProxy with fn register_external_texture(
  _self,
  _tex,
  _w,
  _h,
) {
  abort("WebThreeSurfaceProxy: register_external_texture unsupported")
}

///|
impl @core.GameGpu for WebThreeSurfaceProxy with fn release(_self) {
  ()
}

///|
/// Web HostDom shell for the embedded playground (`DomNativeSurface` +
/// `WebGpuDomHub` + `GpuBrowser` + `BrowserAudioDriver` + `CapsWeb` video).
pub fn run_web() -> Unit {
  let doc = @Window.document() catch {
    err => abort("UiGameHostWeb: document unavailable: \{err}")
  }
  let container = web_mount_container(doc)
  let surface = @HostDom.DomNativeSurface::new(
    doc,
    container,
    viewport_mode=@UiHostCore.WebViewportMode::AppShell,
  )
  let session = @UiHost.UiHostSession::new(
    surface.host_ops(),
    use_engine_layout=false,
  )
  @browser_backend.install_web_video_provider()
  let shared_hub : Ref[@HostWebGPUDom.WebGpuDomHub?] = { val: None, }
  let caps = @uicore.GameCaps::new(
    open_gpu=fn(ev, cb) {
      @HostWebGPUDom.WebGpuDomHub::acquire_shared(
        fn(hub) {
          shared_hub.val = Some(hub)
          let w = if ev.width > 0.0 {
            ev.width
          } else {
            ev.pixel_width.to_double() / ev.scale.max(1.0)
          }
          let h = if ev.height > 0.0 {
            ev.height
          } else {
            ev.pixel_height.to_double() / ev.scale.max(1.0)
          }
          match
            hub.acquire_engine_surface(
              ev.host_node_id,
              ev.surface,
              ev.pixel_width,
              ev.pixel_height,
            ) {
            Ok(handle) =>
              cb(
                Ok(
                  (
                    @browser_backend.GpuBrowser::from_surface_handle(
                      handle,
                      w,
                      h,
                      scale=ev.scale,
                    ) : &@core.GameGpu),
                ),
              )
            Err(err) => cb(Err(err))
          }
        },
        fn(err) { cb(Err(err)) },
      )
    },
    open_three_gpu=fn(ev, cb) {
      @HostWebGPUDom.WebGpuDomHub::acquire_shared(
        fn(hub) {
          shared_hub.val = Some(hub)
          let w = if ev.width > 0.0 {
            ev.width
          } else {
            ev.pixel_width.to_double() / ev.scale.max(1.0)
          }
          let h = if ev.height > 0.0 {
            ev.height
          } else {
            ev.pixel_height.to_double() / ev.scale.max(1.0)
          }
          cb(Ok(({ width: w, height: h, } : WebThreeSurfaceProxy)))
        },
        fn(err) { cb(Err(err)) },
      )
    },
    make_audio=fn() {
      match @browser_backend.BrowserAudioDriver::try_new() {
        Some(drv) => (drv : &@game.AudioDriver)
        None => (@game.NullAudioDriver::new() : &@game.AudioDriver)
      }
    },
  )
  let pages = @uicore.PageFactories::new(
    attach_three=fn(gpu, ev, controls) {
      match shared_hub.val {
        Some(hub) =>
          build_web_three_direct(gpu, ev, controls, raw_device=hub.raw_device())
        None => abort("UiGameHostWeb: WebGpuDomHub not ready for Three page")
      }
    },
    attach_video=fn(gpu) {
      @browser_backend.build_video_demo_browser((gpu : &@core.TextureHost))
    },
  )
  let search = @Window.location().search() catch { _ => "" }
  let (start_page, seconds) = parse_query_params(search)
  let playground = @uicore.UiPlayground::new(session, caps, pages~, seconds~)
  @HostDom.register_gpu_view(
    surface,
    session,
    on_gpu_ready=fn(ev) { playground.on_gpu_surface_ready(ev) },
    on_gpu_resize=fn(ev) { playground.on_gpu_surface_resize(ev) },
    on_surface_destroy=fn(_id, _handle) { playground.on_gpu_surface_destroy() },
  )
  ignore(
    session.add_global_event_sink(fn(id, ev) { playground.on_event(id, ev) }),
  )
  playground.build_menu()
  if !start_page.is_empty() {
    playground.show_page_by_name(start_page)
  }
  let stop_loop = surface.start_frame_loop(fn(ts_ms) {
    playground.tick_at(ts_ms)
  })
  playground.set_cancel_display(stop_loop)
}
