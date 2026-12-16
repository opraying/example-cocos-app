///|
/// Handles of the lab scene, for tests.
pub struct Lab {
  card : @Motion.Node
  badge : @Motion.Node
  ring : @Motion.Node
  blob : @Motion.Node
  knob : @Motion.Node
  meter : @Motion.Node
  hot : @Motion.BoolInput
  mode : @Motion.ChoiceInput
  level : @Motion.NumberInput
  progress : @Motion.NumberInput
  pop : @Motion.TriggerInput
}

///|
fn star(points : Int32, outer : Double, inner : Double) -> @Motion.Path {
  let corners = []
  for i in 0..<(points * 2) {
    let r = if i % 2 == 0 { outer } else { inner }
    let a = i.to_double() * @math.PI / points.to_double() - @math.PI / 2.0
    corners.push((r * @math.cos(a), r * @math.sin(a)))
  }
  @Motion.Path::polygon(corners)
}

///|
/// Everything interactive at once: a card whose state springs in and tweens
/// out (and is interrupted), a ring whose mode plays a looping timeline and
/// leaves it by exit time, a trigger one-shot that ends away from where it
/// started, a smoothed number drive and an unsmoothed scrub, gradients,
/// dashes, a path morph, an autoplay spring and a replicator.
pub fn lab() -> (@Motion.Scene, Lab) {
  let s = @Motion.scene(width=320, height=240, background=@Motion.hex(0x14161A))
  let white = @Motion.hex(0xFFFFFF)
  let blue = @Motion.hex(0x0A84FF)
  let cool = @Motion.linear([(0, @Motion.hex(0x5E5CE6)), (1, blue)])
  let warm = @Motion.linear(
    [(0, @Motion.hex(0xFF9F0A)), (1, @Motion.hex(0xFF375F))],
    start=(0, 0),
    end=(1, 1),
  )
  let card = s.rect(
    name="card",
    size=(120, 70),
    radius=14,
    at=(80, 60),
    fill=cool,
    stroke=white,
    stroke_width=3,
    shadow=@Motion.shadow(opacity=0.3, radius=8, y=4),
  )
  let badge = s.circle(
    name="badge",
    radius=10,
    at=(134, 28),
    fill=@Motion.solid(0xFF453A),
  )
  let ring = s.circle(
    name="ring",
    radius=26,
    at=(250, 60),
    stroke=blue,
    stroke_width=4,
    dashes=[6, 4],
  )
  let (from, to) = @Motion.Path::compatible(
    star(5, 24, 10),
    @Motion.Path::oval(40, 40),
  )
  let blob = s.path(
    from,
    name="blob",
    at=(180, 150),
    fill=@Motion.solid(0x30D158),
  )
  let glow = s.circle(
    name="glow",
    radius=20,
    at=(110, 150),
    fill=@Motion.radial([(0, @Motion.hex(0xFFD60A)), (1, @Motion.hex(0xFF9F0A))]),
  )
  let ball = s.circle(name="ball", radius=8, at=(30, 160), fill=Solid(white))
  let bar = s.rect(
    name="bar",
    size=(6, 18),
    radius=3,
    at=(0, -16),
    fill=Solid(white),
  )
  let _bars = s.replicator(
    name="bars",
    count=8,
    step_rotation=45,
    delay=0.08,
    color_step=(0, -0.06, 0, -0.06),
    children=[bar],
    at=(260, 150),
  )
  let track = s.rect(
    name="track",
    size=(200, 8),
    radius=4,
    at=(110, 210),
    fill=@Motion.solid(0x3A3A3C),
  )
  ignore(track)
  let line = @Motion.Path::new().move_to(10, 210).line_to(210, 210)
  let meter = s.path(
    line,
    name="meter",
    stroke=blue,
    stroke_width=8,
    cap=Round,
    trim=(0, 0),
  )
  let knob = s.circle(name="knob", radius=9, at=(10, 210), fill=Solid(white))
  let value = s.text(
    "0",
    name="value",
    at=(270, 210),
    box=(60, 20),
    color=white,
  )
  // Autoplay: dashes, a gradient whose stops move, a spring, a morph and
  // the replicated bars.
  s.play(ring.dashes.to([2, 10], dur=1.0).repeat(reverse=true))
  s.play(ring.dash_phase.to(20, dur=2.0, ease=Linear).repeat())
  s.play(
    glow.fill
    .to(
      @Motion.radial(
        [
          (0, white),
          (0.4, @Motion.hex(0xFFD60A)),
          (1, @Motion.hex(0xFF375F, alpha=0.2)),
        ],
        radius=(0.6, 0.6),
      ),
      dur=1.2,
      ease=InOutSine,
    )
    .repeat(reverse=true),
  )
  let bounce = @Motion.spring(duration=0.5, bounce=0.45)
  s.play(
    @Motion.seq([
      ball.position.to((30, 120), dur=0.9, ease=bounce),
      ball.position.to((30, 160), dur=0.9, ease=bounce),
    ]).repeat(),
  )
  s.play(blob.shape.to(to, dur=1.0, ease=InOut).repeat(reverse=true))
  s.play(bar.opacity.to(0.25, from=1, dur=0.64, ease=Linear).repeat())
  // The card: hover lifts it with a spring, leaving tweens it back.
  let hot = s.bool("hot")
  let lift = s.layer("card")
  let rest = lift.state("rest", set=[
    card.position.set((80, 60)),
    card.scale.set(1),
    card.rotation.set(0),
    card.fill.set(cool),
  ])
  let lifted = lift.state("lifted", set=[
    card.position.set((80, 52)),
    card.scale.set(1.08),
    card.rotation.set(-4),
    card.fill.set(warm),
    card.shadow_offset.set((0, 12)),
    badge.visible.set(false),
  ])
  lift.transition(
    rest,
    lifted,
    when=[hot.is_true()],
    ease=@Motion.spring(duration=0.4, bounce=0.3),
  )
  lift.transition(
    lifted,
    rest,
    when=[hot.is_false()],
    dur=0.35,
    ease=InOutCubic,
  )
  s.listen(card, Enter, [hot.set(true)])
  s.listen(card, Leave, [hot.set(false)])
  // The ring: busy spins it (a looping state timeline) and finishes by
  // exit time.
  let mode = s.choice("mode", ["idle", "busy", "done"])
  let modes = s.layer("mode")
  let idle = modes.state("idle")
  let busy = modes.state(
    "busy",
    set=[ring.stroke.set(@Motion.hex(0xFF9F0A))],
    play=ring.rotation.to(360, from=0, dur=0.8, ease=Linear).repeat(),
  )
  let done = modes.state("done", set=[
    ring.stroke.set(@Motion.hex(0x30D158)),
    ring.stroke_width.set(7),
  ])
  modes.transition(idle, busy, when=[mode.equals("busy")], dur=0.25)
  modes.transition(busy, done, after=1.1, dur=0.4, ease=OutBack)
  modes.from_any(
    idle,
    when=[mode.equals("idle")],
    ease=@Motion.spring(duration=0.5, bounce=0.2),
  )
  // Clicking the card turns the blob a quarter (and it stays turned) with
  // a squash on the way.
  let pop = s.trigger("pop")
  s.on_fire(pop, blob.rotation.to(90, dur=0.5, ease=OutBack))
  s.on_fire(
    pop,
    @Motion.seq([
      blob.scale.to(1.3, dur=0.1, ease=Out),
      blob.scale.to(1, dur=0.6, ease=@Motion.spring(duration=0.35, bounce=0.5)),
    ]),
  )
  s.listen(card, Click, [pop.fire()])
  // A smoothed level drives the knob and its label; progress scrubs the
  // meter's trim without smoothing.
  let level = s.number(
    "level",
    max=100,
    smooth=@Motion.spring(duration=0.4, bounce=0.3),
  )
  s.drive(level, knob.position, (10, 210), (210, 210))
  s.label(value, level, x => x.round().to_int().to_string())
  let progress = s.number("progress")
  s.scrub(progress, meter.trim_end.to(1, from=0, dur=1, ease=InOutQuad))
  (
    s.build(),
    { card, badge, ring, blob, knob, meter, hot, mode, level, progress, pop, },
  )
}

///|
/// Hover in, out mid-spring and in again; click; run the ring's modes
/// through an exit-time finish; move the level twice (the second move
/// interrupts the first) and scrub the meter.
pub fn lab_script() -> Array[@Motion.Event] {
  let l = lab().1
  [
    @Motion.hover(0.3, 80, 60),
    @Motion.hover(0.5, 300, 230),
    @Motion.hover(0.62, 80, 60),
    ..@Motion.click(0.9, 80, 60),
    @Motion.at(1.1, l.mode.set("busy")),
    @Motion.at(1.4, l.level.set(70)),
    @Motion.at(1.6, l.progress.set(0.4)),
    @Motion.at(1.65, l.level.set(20)),
    @Motion.at(2.0, l.progress.set(0.9)),
    @Motion.hover(2.3, 300, 230),
    ..@Motion.click(2.6, 80, 60),
    @Motion.hover(2.7, 300, 230),
    @Motion.at(3.0, l.mode.set("idle")),
  ]
}

///|
fn lab_example() -> Example {
  {
    name: "lab",
    about: "interactive native lowering: blends, interruptions, modes, triggers, drives, gradients, dashes, morph",
    scene: lab().0,
    script: lab_script(),
    cycle: 4.0,
  }
}
