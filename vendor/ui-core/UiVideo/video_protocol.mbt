///|
/// Shared UIHost Video extensibility protocol (`ui:custom:video`) & helpers.

///|
pub const VIDEO_VIEW_NAME : String = "video"

///|
pub const VIDEO_OP_PREFIX : String = "video:"

///|
#derive(Eq, Debug)
pub(all) enum VideoFit {
  Contain
  Cover
  Fill
}

///|
pub fn parse_video_fit(s : String) -> VideoFit {
  match s.trim().to_lower() {
    "cover" => Cover
    "fill" => Fill
    _ => Contain
  }
}

///|
pub fn video_fit_name(fit : VideoFit) -> String {
  match fit {
    Contain => "contain"
    Cover => "cover"
    Fill => "fill"
  }
}

///|
#derive(Eq, Debug)
pub(all) enum VideoPlaybackState {
  Idle
  Loading
  Ready
  Playing
  Paused
  Ended
  Error
}

///|
pub fn video_state_name(state : VideoPlaybackState) -> String {
  match state {
    Idle => "idle"
    Loading => "loading"
    Ready => "ready"
    Playing => "playing"
    Paused => "paused"
    Ended => "ended"
    Error => "error"
  }
}

///|
pub fn validate_video_src(raw : String) -> Result[String, String] {
  let trimmed = raw.trim().to_owned()
  if trimmed.is_empty() {
    return Err("blocked or invalid video src: empty src")
  }
  let lower = trimmed.to_lower()
  if lower.has_prefix("javascript:") || lower.has_prefix("vbscript:") {
    return Err("blocked or invalid video src: \{trimmed}")
  }
  if lower.has_prefix("https://") ||
    lower.has_prefix("http://") ||
    lower.has_prefix("file://") ||
    lower.has_prefix("blob:") ||
    lower.has_prefix("data:video/") ||
    trimmed.has_prefix("/") {
    return Ok(trimmed)
  }
  Err("blocked or invalid video src: \{trimmed}")
}

///|
pub fn clamp_volume(v : Double) -> Double {
  if v * 0.0 != 0.0 || v <= 0.0 {
    0.0
  } else if v >= 1.0 {
    1.0
  } else {
    v
  }
}

///|
pub fn clamp_rate(r : Double) -> Double {
  if r * 0.0 != 0.0 || r <= 0.25 {
    if r * 0.0 != 0.0 {
      1.0
    } else {
      0.25
    }
  } else if r >= 4.0 {
    4.0
  } else {
    r
  }
}

///|
pub fn sanitize_nonneg_time(t : Double) -> Double {
  if t * 0.0 != 0.0 || t < 0.0 {
    0.0
  } else {
    t
  }
}

///|
pub fn video_effective_size(
  layout_w : Double,
  layout_h : Double,
  prop_w : Double,
  prop_h : Double,
) -> (Double, Double) {
  let w = if layout_w > 0.0 { layout_w } else { prop_w }
  let h = if layout_h > 0.0 { layout_h } else { prop_h }
  (if w > 0.0 { w } else { 0.0 }, if h > 0.0 { h } else { 0.0 })
}

///|
fn video_json_escape(s : String) -> String {
  let sb = StringBuilder()
  for ch in s {
    match ch {
      '\\' => sb.write_string("\\\\")
      '"' => sb.write_string("\\\"")
      '\n' => sb.write_string("\\n")
      '\r' => sb.write_string("\\r")
      '\t' => sb.write_string("\\t")
      _ => sb.write_char(ch)
    }
  }
  sb.to_string()
}

///|
pub fn video_info_json(
  backend : String,
  node_id : Int32,
  src : String,
  state : VideoPlaybackState,
  playing : Bool,
  muted : Bool,
  loop_ : Bool,
  volume : Double,
  rate : Double,
  current_time : Double,
  duration : Double,
  fit : VideoFit,
  width : Double,
  height : Double,
) -> String {
  let b = video_json_escape(backend)
  let s = video_json_escape(src)
  let st = video_state_name(state)
  let ft = video_fit_name(fit)
  let vol = clamp_volume(volume)
  let rt = clamp_rate(rate)
  let ct = sanitize_nonneg_time(current_time)
  let dur = sanitize_nonneg_time(duration)
  "{\"backend\":\"\{b}\",\"nodeId\":\{node_id},\"src\":\"\{s}\",\"state\":\"\{st}\",\"playing\":\{playing},\"muted\":\{muted},\"loop\":\{loop_},\"volume\":\{vol},\"rate\":\{rt},\"currentTime\":\{ct},\"duration\":\{dur},\"fit\":\"\{ft}\",\"width\":\{width},\"height\":\{height}}"
}

///|
pub fn video_plugin_info_json(backend : String, nodes : Int32) -> String {
  let b = video_json_escape(backend)
  "{\"backend\":\"\{b}\",\"view\":\"\{VIDEO_VIEW_NAME}\",\"nodes\":\{nodes}}"
}
