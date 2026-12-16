///|
/// Recording settings. Build one with `Options::default()`, overlay the
/// environment with `Options::from_env()`, or write a struct literal:
/// `{ ..Options::default(), fps: 60 }`. Pass it to `Camera::new`.
pub(all) struct Options {
  /// Video frame rate; also the length of one `tick` (1/fps s).
  fps : Int32
  /// Pixels per point of every captured frame.
  scale : Double
  /// Most frames of one burst kept in the SVG (video keeps all of them).
  svg_burst_frames : Int32
  /// Write `BASE.svg` in `Camera::write`.
  svg : Bool
  /// Write `BASE.mp4` in `Camera::write` (needs ffmpeg).
  mp4 : Bool
  /// Write `BASE.webp` in `Camera::write` (needs img2webp or ffmpeg libwebp_anim).
  webp : Bool
  /// Write `BASE.vector.svg` from core Frame paths (not bitmap embeds).
  vector_svg : Bool
  /// Write `BASE.lottie.json` baked Bodymovin from sampled frames.
  lottie : Bool
  /// Overlay film-style input captions on vector SVG / Lottie (off by default).
  vector_captions : Bool
  /// Overlay the film-style drawn cursor on vector SVG / Lottie (off by default).
  vector_cursor : Bool
  /// ffmpeg colour for the canvas padding behind smaller frames.
  mp4_bg : String
  /// x264 constant rate factor: 0 lossless .. 51 worst; lower is sharper.
  mp4_crf : Int32
  /// WebP lossy quality: 0..100 (100 = highest).
  webp_quality : Int32
}

///|
pub fn Options::default() -> Options {
  {
    fps: 30,
    scale: 2.0,
    svg_burst_frames: 8,
    svg: false,
    mp4: true,
    webp: true,
    vector_svg: false,
    lottie: false,
    vector_captions: false,
    vector_cursor: false,
    mp4_bg: "black",
    mp4_crf: 20,
    webp_quality: 85,
  }
}

///|
/// Defaults overlaid with `FILM_FPS`, `FILM_SCALE`, `FILM_SVG_BURST`,
/// `FILM_FORMATS` (`svg,mp4` | `svg` | `mp4`), `FILM_MP4_BG` and
/// `FILM_MP4_CRF`. Unset or empty variables keep the default; an invalid
/// value raises `FilmError::BadOption` naming the variable.
pub fn Options::from_env() -> Options raise FilmError {
  let env = @Foundation.NSProcessInfo::process_info().environment()
  Options::from_lookup(name => env.get_str(name).map(s => s.to_string()))
}

///|
/// Like `from_env`, reading variables through `get` (for tests and tools).
pub fn Options::from_lookup(
  get : (String) -> String?,
) -> Options raise FilmError {
  let o = Options::default()
  let val = fn(name : String) -> String? {
    match get(name) {
      Some(s) => {
        let t = s.trim(chars=" \t\r\n").to_owned()
        if t.is_empty() {
          None
        } else {
          Some(t)
        }
      }
      None => None
    }
  }
  let int_in = fn(
    name : String,
    lo : Int32,
    hi : Int32,
    dflt : Int32,
  ) -> Int32 raise FilmError {
    match val(name) {
      None => dflt
      Some(s) => {
        let n = @string.parse_int(s) catch {
          _ => raise BadOption(name, "\"\{s}\" is not an integer")
        }
        if n < lo || n > hi {
          raise BadOption(name, "\{n} is outside \{lo}..\{hi}")
        }
        n
      }
    }
  }

  let fps = int_in("FILM_FPS", 1, 240, o.fps)
  let burst = int_in("FILM_SVG_BURST", 1, 1000, o.svg_burst_frames)
  let crf = int_in("FILM_MP4_CRF", 0, 51, o.mp4_crf)
  let webp_quality = int_in("FILM_WEBP_QUALITY", 0, 100, o.webp_quality)
  let scale = match val("FILM_SCALE") {
    None => o.scale
    Some(s) => {
      let x = @string.parse_double(s) catch {
        _ => raise BadOption("FILM_SCALE", "\"\{s}\" is not a number")
      }
      if !(x >= 0.5 && x <= 8.0) {
        raise BadOption("FILM_SCALE", "\{s} is outside 0.5..8")
      }
      x
    }
  }
  let (svg, mp4, webp, vector_svg, lottie) = match val("FILM_FORMATS") {
    None => (o.svg, o.mp4, o.webp, o.vector_svg, o.lottie)
    Some(s) => {
      let mut svg = false
      let mut mp4 = false
      let mut webp = false
      let mut vector_svg = false
      let mut lottie = false
      for part in s.split(",") {
        match part.trim(chars=" ").to_owned() {
          "svg" => svg = true
          "mp4" => mp4 = true
          "webp" => webp = true
          "vector" | "vector-svg" | "vector_svg" => vector_svg = true
          "lottie" => lottie = true
          p =>
            raise BadOption(
              "FILM_FORMATS",
              "unknown format \"\{p}\" (use svg, mp4, webp, vector, lottie or a comma list)",
            )
        }
      }
      (svg, mp4, webp, vector_svg, lottie)
    }
  }
  let vector_captions = match val("FILM_VECTOR_CAPTIONS") {
    None => o.vector_captions
    Some(s) => {
      let t = s.trim(chars=" \t\r\n").to_owned()
      if t == "1" || t == "true" || t == "yes" || t == "on" {
        true
      } else if t == "0" || t == "false" || t == "no" || t == "off" {
        false
      } else {
        raise BadOption("FILM_VECTOR_CAPTIONS", "expected true/false, got \"\{s}\"")
      }
    }
  }
    let vector_cursor = match val("FILM_VECTOR_CURSOR") {
    None => o.vector_cursor
    Some(s) => {
      let t = s.trim(chars=" \t\r\n").to_owned()
      if t == "1" || t == "true" || t == "yes" || t == "on" {
        true
      } else if t == "0" || t == "false" || t == "no" || t == "off" {
        false
      } else {
        raise BadOption("FILM_VECTOR_CURSOR", "expected true/false, got \"\{s}\"")
      }
    }
  }
  let bg = match val("FILM_MP4_BG") {
    None => o.mp4_bg
    Some(s) => {
      // The value is spliced into an ffmpeg filter, so allow colour names,
      // #rrggbb and 0xrrggbb[@alpha] only.
      for c in s {
        let ok = (c >= 'a' && c <= 'z') ||
          (c >= 'A' && c <= 'Z') ||
          (c >= '0' && c <= '9') ||
          c == '#' ||
          c == '@' ||
          c == '.'
        if !ok {
          raise BadOption(
            "FILM_MP4_BG",
            "\"\{s}\" is not a colour (e.g. black, #1e1e1e)",
          )
        }
      }
      s
    }
  }
  {
    fps,
    scale,
    svg_burst_frames: burst,
    svg,
    mp4,
    webp,
    vector_svg,
    lottie,
    vector_captions,
    vector_cursor,
    mp4_bg: bg,
    mp4_crf: crf,
    webp_quality,
  }
}
