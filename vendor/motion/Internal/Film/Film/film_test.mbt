///|
/// 512x256 px PNG signature + IHDR header (no pixel data needed).
let tiny_png : Bytes = b"\x89PNG\r\n\x1a\n\x00\x00\x00\x0dIHDR\x00\x00\x02\x00\x00\x00\x01\x00"

///|
let tall_png : Bytes = b"\x89PNG\r\n\x1a\n\x00\x00\x00\x0dIHDR\x00\x00\x01\x00\x00\x00\x02\x00"

///|
test "png_size reads IHDR big-endian" {
  assert_true(@Film.png_size(tiny_png) is Some((512, 256)))
  assert_true(@Film.png_size(b"not a png at all, sorry!!") is None)
  assert_true(@Film.png_size(b"\x89PNG\r\n") is None)
}

///|
fn two_frames() -> @Film.Reel {
  let r = @Film.Reel::new(title="Demo & <co>")
  r.snap("a", tiny_png, hold=1.0, fade=0.5)
  r.snap("b", tiny_png, hold=2.0, fade=0.5)
  r
}

///|
test "keyframe percentages for two frames" {
  // total = 1 + 0.5 + 2 + 0.5 wrap = 4s
  let svg = two_frames().to_svg()
  inspect(
    svg.contains(
      "@keyframes a0{0%{opacity:1}37.5%{opacity:1}37.501%{opacity:0}87.5%{opacity:0}87.501%{opacity:1}100%{opacity:1}}",
    ),
    content="true",
  )
  inspect(
    svg.contains(
      "@keyframes a1{0%{opacity:0}25%{opacity:0}37.5%{opacity:1}87.5%{opacity:1}100%{opacity:0}}",
    ),
    content="true",
  )
  inspect(svg.contains("animation:a1 4s linear infinite"), content="true")
}

///|
test "keyframes for three frames" {
  let r = @Film.Reel::new(title="t")
  r.snap("a", tiny_png, hold=1.0, fade=1.0)
  r.snap("b", tiny_png, hold=1.0, fade=1.0)
  r.snap("c", tiny_png, hold=1.0, fade=1.0)
  // frame b: start 1s, full 2s, next full 4s; total = 5 + 1 wrap = 6s
  let svg = r.to_svg()
  inspect(
    svg.contains(
      "@keyframes a1{0%{opacity:0}16.667%{opacity:0}33.333%{opacity:1}66.667%{opacity:1}66.668%{opacity:0}100%{opacity:0}}",
    ),
    content="true",
  )
}

///|
test "svg has one image per frame, escaped title and reduced motion" {
  let svg = two_frames().to_svg()
  inspect(svg.contains("<title>Demo &amp; &lt;co&gt;</title>"), content="true")
  inspect(svg.contains("prefers-reduced-motion"), content="true")
  inspect(svg.contains("viewBox=\"0 0 256 128\""), content="true")
  let mut images = 0
  for part in svg.split("<image ") {
    ignore(part)
    images += 1
  }
  inspect(images - 1, content="2")
  inspect(svg.contains("data:image/png;base64,iVBORw0KGgo"), content="true")
  inspect(svg.contains("class=\"cur\""), content="false")
}

///|
test "frames align bottom-center and cursor follows the offset" {
  let r = @Film.Reel::new(title="t")
  r.snap("small", tiny_png, cursor=(10.0, 20.0), click=true)
  r.snap("tall", tall_png)
  let svg = r.to_svg()
  // canvas is 256x256; small frame (256x128) sits at y=128, tall (128x256) at x=64
  inspect(svg.contains("viewBox=\"0 0 256 256\""), content="true")
  inspect(
    svg.contains("x=\"0\" y=\"128\" width=\"256\" height=\"128\""),
    content="true",
  )
  inspect(
    svg.contains("x=\"64\" y=\"0\" width=\"128\" height=\"256\""),
    content="true",
  )
  inspect(
    svg.contains("transform:translate(10px,148px);opacity:1"),
    content="true",
  )
  inspect(svg.contains("class=\"ring\""), content="true")
}

///|
fn burst_reel(
  ticks : Int32,
  burst_frames~ : Int32 = 8,
  fps~ : Int32 = 30,
) -> @Film.Reel {
  let r = @Film.Reel::new(title="t", burst_frames~)
  r.snap("start", tiny_png, hold=1.0, fade=0.5)
  for _ in 0..<ticks {
    r.tick(tiny_png, fps~)
  }
  r.snap("end", tiny_png, hold=1.0, fade=0.5)
  r
}

///|
fn count_images(svg : String) -> Int32 {
  svg.split("<image ").count() - 1
}

///|
test "tick frames are 1/fps long with no fade" {
  let r = burst_reel(3)
  inspect(r.frames[1].tick, content="true")
  inspect(r.frames[1].fade, content="0")
  inspect(r.frames[0].tick, content="false")
  assert_true((r.frames[1].hold - 1.0 / 30.0).abs() < 1.0e-9)
}

///|
test "short burst is kept whole, long burst is subsampled to 8" {
  inspect(count_images(burst_reel(5).to_svg()), content="7")
  inspect(count_images(burst_reel(8).to_svg()), content="10")
  inspect(count_images(burst_reel(132).to_svg()), content="10")
}

///|
test "subsampled burst keeps its real duration and hard cuts" {
  // start 1s + burst 60/30 = 2s + end (0.5 fade + 1s) + 0.5 wrap = 5s
  let svg = burst_reel(60).to_svg()
  inspect(svg.contains("animation:a0 5s linear infinite"), content="true")
  // ticks have no fade: the burst starts at 1s, and each of the 8 samples
  // holds 2s/8 = 0.25s, so sample 2 hard-cuts in at 1.25s (25%)
  inspect(
    svg.contains("@keyframes a2{0%{opacity:0}25%{opacity:0}25.001%{opacity:1}"),
    content="true",
  )
}

///|
test "snap-only reels are unchanged by burst support" {
  inspect(count_images(two_frames().to_svg()), content="2")
  inspect(
    two_frames().to_svg().contains("@keyframes a0{0%{opacity:1}37.5%"),
    content="true",
  )
}

///|
test "video_frames repeats key frames hold*fps and ticks once" {
  let r = burst_reel(10)
  // frames: start(30 repeats), 10 ticks (1 each), end(30)
  let v = r.video_frames(30)
  inspect(v.length(), content="12")
  assert_true(v[0] == (0, 30))
  assert_true(v[1] == (1, 1))
  assert_true(v[10] == (10, 1))
  assert_true(v[11] == (11, 30))
  let mut total = 0
  for p in v {
    total += p.1
  }
  inspect(total, content="70")
}

///|
test "video_frames resamples ticks recorded at another fps" {
  let r = @Film.Reel::new(title="t")
  for _ in 0..<60 {
    r.tick(tiny_png, fps=60)
  }
  // 1 second at 60fps -> 30 frames at 30fps, every other tick is dropped
  let v = r.video_frames(30)
  inspect(v.length(), content="30")
  let mut total = 0
  for p in v {
    total += p.1
  }
  inspect(total, content="30")
  // and the reverse: 15fps ticks played at 30fps repeat twice
  let r2 = @Film.Reel::new(title="t")
  for _ in 0..<15 {
    r2.tick(tiny_png, fps=15)
  }
  let v2 = r2.video_frames(30)
  inspect(v2.length(), content="15")
  assert_true(v2[0] == (0, 2))
}

///|
test "video_size is the largest frame rounded up to even" {
  let r = @Film.Reel::new(title="t")
  r.snap("a", tiny_png)
  r.snap("b", tall_png)
  assert_true(r.video_size() == (512, 512))
  let odd = b"\x89PNG\r\n\x1a\n\x00\x00\x00\x0dIHDR\x00\x00\x01\x01\x00\x00\x00\x65"
  let r2 = @Film.Reel::new(title="t")
  r2.snap("o", odd)
  assert_true(r2.video_size() == (258, 102))
}

///|
test "pixel_extent scales points and rounds up" {
  assert_eq(@Film.pixel_extent(920.0, 2.0), 1840L)
  assert_eq(@Film.pixel_extent(920.0, 3.0), 2760L)
  assert_eq(@Film.pixel_extent(100.5, 2.0), 201L)
  assert_eq(@Film.pixel_extent(100.25, 2.0), 201L)
  assert_eq(@Film.pixel_extent(333.3333333, 3.0), 1000L)
  assert_eq(@Film.pixel_extent(0.0, 2.0), 1L)
}

///|
test "burst cap is configurable and keeps the burst's real duration" {
  // 12 frames kept, 2s burst: 1s + 2s + 1.5s + 0.5s wrap = 5s
  let svg = burst_reel(60, burst_frames=12).to_svg()
  inspect(count_images(svg), content="14")
  inspect(svg.contains("animation:a0 5s linear infinite"), content="true")
  // a cap of 1 keeps a single sample holding the whole burst
  inspect(count_images(burst_reel(60, burst_frames=1).to_svg()), content="3")
  // a cap below 1 is clamped to 1
  inspect(count_images(burst_reel(60, burst_frames=0).to_svg()), content="3")
}

///|
test "tick length follows fps, and the burst cap does not change it" {
  let r = burst_reel(60, fps=60)
  assert_true((r.frames[1].hold - 1.0 / 60.0).abs() < 1.0e-9)
  // 1s + 60 ticks at 60 fps (1s) + 1s = 3s of video: 180 frames at 60 fps
  let n = r.video_frames(60).fold(init=0, fn(a, p) { a + p.1 })
  inspect(n, content="180")
}
