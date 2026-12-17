///|
/// Typed declarative builders for the 4 built-in `ui-host` extensible view
/// plugins (`canvas`, `gpu`, `webview`, `video`).

///|
pub using @UiCanvas {type DrawBatchBuilder}

///|
pub using @UiGpu {type GpuPixelFormat}

///|
pub using @UiVideo {type VideoFit, type VideoPlaybackState}

///|
/// Build a 2D `ui:custom:canvas` element backed by `register_canvas_view`.
pub fn[Msg, R] canvas_view(
  batch? : Bytes,
  rgba? : Bytes,
  scale? : Double,
  clear? : Bool,
  width? : Double,
  height? : Double,
  min_width? : Double,
  max_width? : Double,
  min_height? : Double,
  max_height? : Double,
  grow? : Bool,
  surface? : SurfaceToken,
  corner_radius? : Double,
  border? : Bool,
  key? : String,
  testid? : String,
  ref_? : @Ui.ElemRef[Unit],
  tooltip? : String,
) -> @Ui.ViewNode[Msg, R] {
  let props : Array[(String, @Ui.PropValue)] = []
  match batch {
    Some(bs) => props.push(("batch", Bytes(bs)))
    Option::None => ()
  }
  match rgba {
    Some(bs) => props.push(("rgba", Bytes(bs)))
    Option::None => ()
  }
  match scale {
    Some(s) => props.push(("scale", Num(s)))
    Option::None => ()
  }
  match clear {
    Some(c) => props.push(("clear", Bool(c)))
    Option::None => ()
  }
  custom_view(
    @UiCanvas.CANVAS_VIEW_NAME,
    props~,
    width?,
    height?,
    min_width?,
    max_width?,
    min_height?,
    max_height?,
    grow?,
    surface?,
    corner_radius?,
    border?,
    key?,
    testid?,
    ref_?,
    tooltip?,
  )
}

///|
/// Build a GPU render surface (`ui:custom:gpu`) backed by `register_gpu_view`.
pub fn[Msg, R] gpu_surface(
  handle? : Int32,
  format? : @UiGpu.GpuPixelFormat,
  scale? : Double,
  iosurface_id? : UInt32,
  contents_gravity? : String,
  width? : Double,
  height? : Double,
  min_width? : Double,
  max_width? : Double,
  min_height? : Double,
  max_height? : Double,
  grow? : Bool,
  surface? : SurfaceToken,
  corner_radius? : Double,
  border? : Bool,
  key? : String,
  testid? : String,
  ref_? : @Ui.ElemRef[Unit],
  tooltip? : String,
) -> @Ui.ViewNode[Msg, R] {
  let props : Array[(String, @Ui.PropValue)] = []
  match handle {
    Some(h) => props.push(("handle", Num(h.to_double())))
    Option::None => ()
  }
  match format {
    Some(fmt) => props.push(("format", Str(@UiGpu.gpu_pixel_format_name(fmt))))
    Option::None => ()
  }
  match scale {
    Some(s) => props.push(("scale", Num(s)))
    Option::None => ()
  }
  match contents_gravity {
    Some(g) if !g.is_empty() => props.push(("contents_gravity", Str(g)))
    _ => ()
  }
  match iosurface_id {
    Some(sid) => props.push(("iosurface_id", Num(sid.to_double())))
    Option::None => ()
  }
  custom_view(
    @UiGpu.GPU_VIEW_NAME,
    props~,
    width?,
    height?,
    min_width?,
    max_width?,
    min_height?,
    max_height?,
    grow?,
    surface?,
    corner_radius?,
    border?,
    key?,
    testid?,
    ref_?,
    tooltip?,
  )
}

///|
/// Build an embedded `ui:custom:webview` element backed by `register_webview_view`.
pub fn[Msg, R] webview(
  src? : String,
  html? : String,
  base_url? : String,
  title? : String,
  allow_js? : Bool,
  width? : Double,
  height? : Double,
  min_width? : Double,
  max_width? : Double,
  min_height? : Double,
  max_height? : Double,
  grow? : Bool,
  surface? : SurfaceToken,
  corner_radius? : Double,
  border? : Bool,
  key? : String,
  testid? : String,
  ref_? : @Ui.ElemRef[Unit],
  tooltip? : String,
) -> @Ui.ViewNode[Msg, R] {
  let props : Array[(String, @Ui.PropValue)] = []
  match src {
    Some(u) => props.push(("src", Str(u)))
    Option::None => ()
  }
  match html {
    Some(h) => props.push(("html", Str(h)))
    Option::None => ()
  }
  match base_url {
    Some(b) => props.push(("base_url", Str(b)))
    Option::None => ()
  }
  match title {
    Some(t) => props.push(("title", Str(t)))
    Option::None => ()
  }
  match allow_js {
    Some(b) => props.push(("allow_js", Bool(b)))
    Option::None => ()
  }
  custom_view(
    @UiWebView.WEBVIEW_VIEW_NAME,
    props~,
    width?,
    height?,
    min_width?,
    max_width?,
    min_height?,
    max_height?,
    grow?,
    surface?,
    corner_radius?,
    border?,
    key?,
    testid?,
    ref_?,
    tooltip?,
  )
}

///|
/// Build a native `ui:custom:video` element backed by `register_video_view`.
pub fn[Msg, R] video(
  src? : String,
  autoplay? : Bool,
  playing? : Bool,
  muted? : Bool,
  loop_? : Bool,
  volume? : Double,
  rate? : Double,
  fit? : @UiVideo.VideoFit,
  width? : Double,
  height? : Double,
  min_width? : Double,
  max_width? : Double,
  min_height? : Double,
  max_height? : Double,
  grow? : Bool,
  surface? : SurfaceToken,
  corner_radius? : Double,
  border? : Bool,
  key? : String,
  testid? : String,
  ref_? : @Ui.ElemRef[Unit],
  tooltip? : String,
) -> @Ui.ViewNode[Msg, R] {
  let props : Array[(String, @Ui.PropValue)] = []
  match src {
    Some(s) => props.push(("src", Str(s)))
    Option::None => ()
  }
  match autoplay {
    Some(b) => props.push(("autoplay", Bool(b)))
    Option::None => ()
  }
  match playing {
    Some(b) => props.push(("playing", Bool(b)))
    Option::None => ()
  }
  match muted {
    Some(b) => props.push(("muted", Bool(b)))
    Option::None => ()
  }
  match loop_ {
    Some(b) => props.push(("loop", Bool(b)))
    Option::None => ()
  }
  match volume {
    Some(v) => props.push(("volume", Num(v)))
    Option::None => ()
  }
  match rate {
    Some(r) => props.push(("rate", Num(r)))
    Option::None => ()
  }
  match fit {
    Some(f) => props.push(("fit", Str(@UiVideo.video_fit_name(f))))
    Option::None => ()
  }
  custom_view(
    @UiVideo.VIDEO_VIEW_NAME,
    props~,
    width?,
    height?,
    min_width?,
    max_width?,
    min_height?,
    max_height?,
    grow?,
    surface?,
    corner_radius?,
    border?,
    key?,
    testid?,
    ref_?,
    tooltip?,
  )
}
