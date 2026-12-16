///|
fn lookup(pairs : Array[(String, String)]) -> (String) -> String? {
  name => pairs.iter().find_first(p => p.0 == name).map(p => p.1)
}

///|
test "defaults when nothing is set" {
  let o = @FilmAppKit.Options::from_lookup(lookup([]))
  inspect(o.fps, content="30")
  inspect(o.scale, content="2")
  inspect(o.svg_burst_frames, content="8")
  inspect((o.svg, o.mp4, o.webp, o.vector_svg, o.lottie), content="(false, true, true, false, false)")
  inspect(o.mp4_bg, content="black")
  inspect(o.mp4_crf, content="20")
  inspect(o.webp_quality, content="85")
}

///|
test "env overlays every setting; empty values keep the default" {
  let o = @FilmAppKit.Options::from_lookup(
    lookup([
      ("FILM_FPS", "60"),
      ("FILM_SCALE", "3"),
      ("FILM_SVG_BURST", "12"),
      ("FILM_FORMATS", "mp4"),
      ("FILM_MP4_BG", "#1e1e1e"),
      ("FILM_MP4_CRF", "18"),
    ]),
  )
  inspect(o.fps, content="60")
  inspect(o.scale, content="3")
  inspect(o.svg_burst_frames, content="12")
  inspect((o.svg, o.mp4), content="(false, true)")
  inspect(o.mp4_bg, content="#1e1e1e")
  inspect(o.mp4_crf, content="18")
  inspect(
    @FilmAppKit.Options::from_lookup(lookup([("FILM_FPS", "  ")])).fps,
    content="30",
  )
  let both = @FilmAppKit.Options::from_lookup(
    lookup([("FILM_FORMATS", "svg, mp4, webp"), ("FILM_WEBP_QUALITY", "90")]),
  )
  inspect(
    (both.svg, both.mp4, both.webp, both.webp_quality),
    content="(true, true, true, 90)",
  )
}

///|
fn bad(name : String, value : String) -> String {
  try
    @FilmAppKit.Options::from_lookup(lookup([(name, value)])) |> ignore
  catch {
    e => "\{e}"
  } noraise {
    _ => "no error"
  }
}

///|
test "invalid values raise an error naming the variable" {
  inspect(
    bad("FILM_FPS", "abc"),
    content="invalid FILM_FPS: \"abc\" is not an integer",
  )
  inspect(bad("FILM_FPS", "0"), content="invalid FILM_FPS: 0 is outside 1..240")
  inspect(
    bad("FILM_SCALE", "x"),
    content="invalid FILM_SCALE: \"x\" is not a number",
  )
  inspect(
    bad("FILM_SCALE", "99"),
    content="invalid FILM_SCALE: 99 is outside 0.5..8",
  )
  inspect(
    bad("FILM_SVG_BURST", "0"),
    content="invalid FILM_SVG_BURST: 0 is outside 1..1000",
  )
  inspect(
    bad("FILM_MP4_CRF", "52"),
    content="invalid FILM_MP4_CRF: 52 is outside 0..51",
  )
  inspect(
    bad("FILM_FORMATS", "gif"),
    content="invalid FILM_FORMATS: unknown format \"gif\" (use svg, mp4, webp, vector, lottie or a comma list)",
  )
  inspect(
    bad("FILM_MP4_BG", "red,drawbox=x"),
    content="invalid FILM_MP4_BG: \"red,drawbox=x\" is not a colour (e.g. black, #1e1e1e)",
  )
}


///|
test "FILM_FORMATS vector and lottie" {
  let o = @FilmAppKit.Options::from_lookup(
    lookup([("FILM_FORMATS", "vector, lottie")]),
  )
  inspect((o.vector_svg, o.lottie, o.mp4, o.webp), content="(true, true, false, false)")
}
