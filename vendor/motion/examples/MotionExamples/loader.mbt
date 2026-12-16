///|
/// Handles of the loader, for tests.
pub struct Loader {
  body : @Motion.Node
  glyph : @Motion.Node
  disc : @Motion.Node
  label : @Motion.Node
  result : @Motion.ChoiceInput
}

///|
fn loader_ring() -> @Motion.Path {
  let r = 30.0
  let k = r * 0.5523
  @Motion.Path::new()
  .move_to(0.0, -r)
  .cubic_to(k, -r, r, -k, r, 0.0)
  .cubic_to(r, k, k, r, 0.0, r)
  .move_to(0.0, r)
  .cubic_to(-k, r, -r, k, -r, 0.0)
  .cubic_to(-r, -k, -k, -r, 0.0, -r)
}

///|
/// Two open contours of two cubics each, like the ring, so every glyph
/// morphs into every other one.
fn loader_two_strokes(
  a : (Double, Double),
  b : (Double, Double),
  c : (Double, Double),
  d : (Double, Double),
  e : (Double, Double),
  f : (Double, Double),
) -> @Motion.Path {
  let mid = (p : (Double, Double), q : (Double, Double)) => {
    ((p.0 + q.0) / 2.0, (p.1 + q.1) / 2.0)
  }
  let p = @Motion.Path::new().move_to(a.0, a.1)
  let p = line_cubic(line_cubic(p, a, mid(a, b)), mid(a, b), b)
  let p = p.move_to(d.0, d.1)
  ignore(c)
  ignore(e)
  line_cubic(line_cubic(p, d, mid(d, f)), mid(d, f), f)
}

///|
/// A spinner that resolves into a check or a cross. While loading, an arc
/// chases its own tail (trim start and end) as the ring rotates. On
/// `result` = success the arc morphs into a green check with a pop and a
/// ripple; on error into a red cross with a shake. It can be interrupted
/// in either direction at any moment.
pub fn loader(
  s : @Motion.Builder,
  at~ : (Double, Double),
  name~ : String = "loader",
) -> Loader {
  let body = s.group(name="\{name}.body", at~)
  let disc = s.circle(
    name="\{name}.disc",
    parent=body,
    radius=42.0,
    fill=Solid(pal_blue.alpha(0.0)),
    scale=0.7,
  )
  let pulse = s.circle(
    name="\{name}.pulse",
    parent=body,
    radius=42.0,
    stroke=pal_green,
    stroke_width=3.0,
    opacity=0.0,
  )
  let glyph = s.path(
    loader_ring(),
    name="\{name}.glyph",
    parent=body,
    stroke=pal_blue,
    stroke_width=5.0,
    cap=Round,
    join=Round,
    trim=(0.0, 0.1),
  )
  let label = s.text(
    "Uploading",
    name="\{name}.label",
    size=14.0,
    weight=600.0,
    color=pal_muted,
    at=(at.0, at.1 + 76.0),
    box=(160.0, 20.0),
  )
  let result = s.choice("\{name}.result", ["pending", "success", "error"])
  let check = loader_two_strokes(
    (-20.0, 2.0),
    (-8.0, 14.0),
    (0.0, 0.0),
    (-8.0, 14.0),
    (0.0, 0.0),
    (20.0, -12.0),
  )
  let cross = loader_two_strokes(
    (-15.0, -15.0),
    (15.0, 15.0),
    (0.0, 0.0),
    (15.0, -15.0),
    (0.0, 0.0),
    (-15.0, 15.0),
  )
  let layer = s.layer("\{name}.result")
  let loading = layer.state(
    "loading",
    set=[
      glyph.shape.set(loader_ring()),
      glyph.stroke_width.set(5.0),
      disc.scale.set(0.7),
      label.content.set("Uploading"),
    ],
    play=@Motion.par([
      glyph.rotation.to(360.0, from=0.0, dur=1.0, ease=Linear).repeat(),
      @Motion.par([
        glyph.trim_end.to(0.82, from=0.1, dur=0.7, ease=InOutCubic),
        glyph.trim_start.to(0.55, from=0.0, dur=0.7, ease=InOutCubic).delay(0.1),
      ]).repeat(reverse=true),
    ]),
  )
  let success = layer.state(
    "success",
    set=[
      glyph.shape.set(check),
      glyph.stroke_width.set(6.0),
      glyph.rotation.set(360.0),
      glyph.trim_start.set(0.0),
      glyph.trim_end.set(1.0),
      disc.scale.set(1.0),
      label.content.set("Complete"),
    ],
    play=@Motion.seq([
      glyph.scale.to(1.18, dur=0.14, ease=Out),
      glyph.scale.to(1.0, ease=@Motion.spring(duration=0.5, bounce=0.5)),
    ]),
  )
  let failure = layer.state(
    "error",
    set=[
      glyph.shape.set(cross),
      glyph.stroke_width.set(6.0),
      glyph.rotation.set(360.0),
      glyph.trim_start.set(0.0),
      glyph.trim_end.set(1.0),
      disc.scale.set(1.0),
      label.content.set("Failed"),
    ],
    play=@Motion.seq([
      body.position.to((at.0 - 10.0, at.1), dur=0.05, ease=InOutQuad),
      body.position.to((at.0 + 9.0, at.1), dur=0.08, ease=InOutQuad),
      body.position.to((at.0 - 7.0, at.1), dur=0.08, ease=InOutQuad),
      body.position.to((at.0 + 5.0, at.1), dur=0.08, ease=InOutQuad),
      body.position.to((at.0 - 3.0, at.1), dur=0.07, ease=InOutQuad),
      body.position.to(at, dur=0.07, ease=InOutQuad),
    ]),
  )
  let morph = @Motion.spring(duration=0.6, bounce=0.3)
  layer.transition(
    loading,
    success,
    when=[result.equals("success")],
    ease=morph,
  )
  layer.transition(loading, failure, when=[result.equals("error")], ease=morph)
  layer.transition(success, failure, when=[result.equals("error")], ease=morph)
  layer.transition(
    failure,
    success,
    when=[result.equals("success")],
    ease=morph,
  )
  layer.transition(
    success,
    loading,
    when=[result.equals("pending")],
    ease=morph,
  )
  layer.transition(
    failure,
    loading,
    when=[result.equals("pending")],
    ease=morph,
  )
  // Colours blend on a plain ease: a spring would overshoot out of range.
  let tint = s.layer("\{name}.tint")
  let colours = (c : @Motion.Color, a : Double, text : @Motion.Color) => {
    [glyph.stroke.set(c), disc.color.set(c.alpha(a)), label.color.set(text)]
  }
  let t_load = tint.state("loading", set=colours(pal_blue, 0.0, pal_muted))
  let t_ok = tint.state("success", set=colours(pal_green, 0.16, pal_green))
  let t_bad = tint.state("error", set=colours(pal_red, 0.16, pal_red))
  let fade = 0.3
  tint.transition(
    t_load,
    t_ok,
    when=[result.equals("success")],
    dur=fade,
    ease=Out,
  )
  tint.transition(
    t_load,
    t_bad,
    when=[result.equals("error")],
    dur=fade,
    ease=Out,
  )
  tint.transition(
    t_ok,
    t_bad,
    when=[result.equals("error")],
    dur=fade,
    ease=Out,
  )
  tint.transition(
    t_bad,
    t_ok,
    when=[result.equals("success")],
    dur=fade,
    ease=Out,
  )
  tint.transition(
    t_ok,
    t_load,
    when=[result.equals("pending")],
    dur=fade,
    ease=Out,
  )
  tint.transition(
    t_bad,
    t_load,
    when=[result.equals("pending")],
    dur=fade,
    ease=Out,
  )
  // A ripple leaves the disc each time a result lands.
  let fx = s.layer("\{name}.fx")
  let quiet = fx.state("quiet")
  let ok = fx.state(
    "ok",
    set=[pulse.stroke.set(pal_green)],
    play=@Motion.par([
      pulse.scale.to(1.55, from=1.0, dur=0.6, ease=OutCubic),
      pulse.opacity.to(0.0, from=0.8, dur=0.6, ease=OutQuad),
    ]),
  )
  let bad = fx.state(
    "bad",
    set=[pulse.stroke.set(pal_red)],
    play=@Motion.par([
      pulse.scale.to(1.55, from=1.0, dur=0.6, ease=OutCubic),
      pulse.opacity.to(0.0, from=0.8, dur=0.6, ease=OutQuad),
    ]),
  )
  fx.transition(quiet, ok, when=[result.equals("success")], dur=0.0)
  fx.transition(quiet, bad, when=[result.equals("error")], dur=0.0)
  fx.transition(ok, bad, when=[result.equals("error")], dur=0.0)
  fx.transition(bad, ok, when=[result.equals("success")], dur=0.0)
  fx.transition(ok, quiet, when=[result.equals("pending")], dur=0.0)
  fx.transition(bad, quiet, when=[result.equals("pending")], dur=0.0)
  { body, glyph, disc, label, result, }
}

///|
pub fn loader_scene() -> (@Motion.Scene, Loader) {
  let s = @Motion.scene(width=220, height=220, background=pal_bg)
  let l = loader(s, at=(110.0, 90.0))
  (s.build(), l)
}

///|
/// Resolves to success, resets, fails, then flips to success mid-shake.
pub fn loader_script(l : Loader) -> Array[@Motion.Event] {
  [
    @Motion.at(1.6, l.result.set("success")),
    @Motion.at(3.6, l.result.set("pending")),
    @Motion.at(4.4, l.result.set("error")),
    @Motion.at(4.62, l.result.set("success")),
    @Motion.at(6.2, l.result.set("pending")),
  ]
}

///|
fn loader_example() -> Example {
  let (scene, l) = loader_scene()
  {
    name: "loader-to-result",
    about: "spinner arc chases its tail, then morphs into a check or a shaking cross; interruptible",
    scene,
    script: loader_script(l),
    cycle: 7.0,
  }
}
