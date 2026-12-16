///|
/// Handles of the progress ring, for tests.
pub struct ProgressRing {
  face : @Motion.Node
  arc : @Motion.Node
  percent : @Motion.Node
  check : @Motion.Node
  pulse : @Motion.Node
  progress : @Motion.NumberInput
}

///|
fn ring_gradient(a : Int32, b : Int32, c : Int32) -> @Motion.Paint {
  @Motion.linear(
    [(0.0, @Motion.hex(a)), (0.55, @Motion.hex(b)), (1.0, @Motion.hex(c))],
    start=(0.0, 0.0),
    end=(1.0, 1.0),
  )
}

///|
/// A gradient ring driven by the `progress` number (0..1). The input is
/// spring-smoothed, so the arc and the percentage overshoot and settle
/// together. Reaching 1 swaps the gradient to green, pops the ring, sends
/// out a pulse, fades the percentage and draws a check; dropping below 1
/// undoes all of it.
pub fn progress_ring(
  s : @Motion.Builder,
  at~ : (Double, Double),
  name~ : String = "ring",
) -> ProgressRing {
  let r = 56.0
  let box = 2.0 * r
  let progress = s.number(
    "progress",
    smooth=@Motion.spring(duration=0.8, bounce=0.3),
  )
  let oval = @Motion.Path::oval(box, box)
  s.path(
    oval,
    name="\{name}.track",
    at~,
    size=(box, box),
    rotation=-90.0,
    stroke=pal_panel,
    stroke_width=14.0,
  )
  |> ignore
  let pulse = s.path(
    oval,
    name="\{name}.pulse",
    at~,
    size=(box, box),
    stroke=pal_green,
    stroke_width=8.0,
    opacity=0.0,
  )
  // The gradient face is masked by the progress arc.
  let face = s.rect(
    name="\{name}.face",
    size=(box + 24.0, box + 24.0),
    at~,
    fill=ring_gradient(0x0A84FF, 0xBF5AF2, 0xFF2D55),
  )
  let arc = s.path(
    oval,
    name="\{name}.arc",
    at=(r + 12.0, r + 12.0),
    size=(box, box),
    rotation=-90.0,
    stroke=@Motion.hex(0xFFFFFF),
    stroke_width=14.0,
    cap=Round,
    trim=(0.0, 0.0),
  )
  s.mask(face, arc)
  let percent = s.text(
    "0%",
    name="\{name}.percent",
    size=34.0,
    weight=700.0,
    color=pal_snow,
    at~,
    box=(100.0, 44.0),
  )
  let check = s.path(
    @Motion.Path::new()
    .move_to(-20.0, 1.0)
    .line_to(-6.0, 15.0)
    .line_to(21.0, -14.0),
    name="\{name}.check",
    at~,
    stroke=pal_snow,
    stroke_width=9.0,
    cap=Round,
    join=Round,
    trim=(0.0, 0.0),
  )
  s.drive(progress, arc.trim_end, 0.0, 1.0)
  s.label(percent, progress, v => {
    let p = (v * 100.0 + 0.5).floor().to_int()
    let p = if p < 0 { 0 } else if p > 100 { 100 } else { p }
    "\{p}%"
  })
  let done = s.layer("\{name}.done")
  let running = done.state("running", set=[
    face.fill.set(ring_gradient(0x0A84FF, 0xBF5AF2, 0xFF2D55)),
    percent.opacity.set(1.0),
    percent.scale.set(1.0),
  ])
  let complete = done.state(
    "complete",
    set=[
      face.fill.set(ring_gradient(0x30D158, 0x34E0A1, 0x30D158)),
      percent.opacity.set(0.0),
      percent.scale.set(0.6),
    ],
    play=@Motion.par([
      @Motion.seq([
        face.scale.to(1.08, dur=0.12, ease=Out),
        face.scale.to(1.0, ease=@Motion.spring(duration=0.5, bounce=0.5)),
      ]),
      check.trim_end.to(1.0, from=0.0, dur=0.4, ease=InOutCubic).delay(0.14),
    ]),
  )
  done.transition(
    running,
    complete,
    when=[progress.above(0.999)],
    dur=0.3,
    ease=Out,
  )
  done.transition(
    complete,
    running,
    when=[progress.below(0.999)],
    dur=0.35,
    ease=InOut,
  )
  let fx = s.layer("\{name}.fx")
  let quiet = fx.state("quiet")
  let burst = fx.state(
    "burst",
    play=@Motion.par([
      pulse.scale.to(1.45, from=1.0, dur=0.7, ease=OutCubic).delay(0.05),
      pulse.opacity.to(0.0, from=0.85, dur=0.7, ease=OutQuad).delay(0.05),
      pulse.stroke_width.to(1.0, from=10.0, dur=0.7, ease=OutCubic).delay(0.05),
    ]),
  )
  fx.transition(quiet, burst, when=[progress.above(0.999)], dur=0.0)
  fx.transition(burst, quiet, when=[progress.below(0.999)], dur=0.0)
  { face, arc, percent, check, pulse, progress, }
}

///|
pub fn ring() -> (@Motion.Scene, ProgressRing) {
  let s = @Motion.scene(width=240, height=240, background=pal_bg)
  let r = progress_ring(s, at=(120.0, 120.0))
  (s.build(), r)
}

///|
pub fn ring_script(r : ProgressRing) -> Array[@Motion.Event] {
  [
    @Motion.at(0.3, r.progress.set(0.35)),
    @Motion.at(1.0, r.progress.set(0.6)),
    @Motion.at(1.5, r.progress.set(0.66)),
    @Motion.at(1.9, r.progress.set(0.82)),
    @Motion.at(2.4, r.progress.set(1.0)),
    @Motion.at(4.4, r.progress.set(0.4)),
    @Motion.at(4.9, r.progress.set(1.0)),
    @Motion.at(6.6, r.progress.set(0.0)),
  ]
}

///|
fn ring_example() -> Example {
  let (scene, r) = ring()
  {
    name: "progress-ring",
    about: "spring-smoothed gradient ring and percentage; completion pulse and check morph",
    scene,
    script: ring_script(r),
    cycle: 7.6,
  }
}
