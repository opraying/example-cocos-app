///|
pub struct Checkmark {
  badge : @Motion.Node
  disc : @Motion.Node
  ring : @Motion.Node
  check : @Motion.Node
  burst : @Motion.Node
  dot : @Motion.Node
  pop : @Motion.TriggerInput
  period : Double
}

///|
/// A success badge: the disc pops in, a ring ripples out, eight dots burst
/// and the tick draws on with its stroke trim; then everything fades and
/// the loop starts over. Clicking the badge fires a squash-and-stretch.
pub fn checkmark() -> (@Motion.Scene, Checkmark) {
  let s = @Motion.scene(width=200, height=200, background=@Motion.hex(0x101418))
  let green = @Motion.hex(0x30D158)
  let badge = s.group(name="badge", at=(100, 100))
  let ring = s.circle(
    name="ring",
    parent=badge,
    radius=52,
    stroke=green,
    stroke_width=3,
    opacity=0,
  )
  let dot = s.circle(name="dot", radius=4, at=(0, -70), fill=Solid(green))
  let burst = s.replicator(
    name="burst",
    parent=badge,
    count=8,
    step_rotation=45,
    delay=0.015,
    color_step=(0, -0.04, 0.05, 0),
    children=[dot],
  )
  let disc = s.circle(
    name="disc",
    parent=badge,
    radius=48,
    fill=@Motion.linear([(0, @Motion.hex(0x34E07A)), (1, @Motion.hex(0x1FA84A))]),
    shadow=@Motion.shadow(color=green, opacity=0.45, radius=12, y=0),
  )
  let tick = @Motion.Path::new()
    .move_to(-22, 2)
    .line_to(-7, 17)
    .line_to(23, -15)
  let check = s.path(
    tick,
    name="check",
    parent=badge,
    stroke=@Motion.hex(0xFFFFFF),
    stroke_width=9,
    cap=Round,
    join=Round,
    trim=(0, 0),
  )
  let pop_in = disc.scale.to(1, from=0, dur=0.42, ease=OutBack)
  let ripple = @Motion.par([
    ring.scale.to(1.45, from=0.9, dur=0.7, ease=OutCubic),
    ring.opacity.to(0, from=0.8, dur=0.7, ease=Linear),
  ])
  let sparks = @Motion.par([
    dot.scale.to(1, from=0, dur=0.2, ease=Out),
    dot.position.to((0, -84), from=(0, -58), dur=0.5, ease=OutCubic),
    dot.opacity.to(0, from=1, dur=0.5, ease=In),
  ])
  let draw = check.trim_end.to(1, from=0, dur=0.38, ease=InOutCubic)
  let fade = @Motion.par([
    disc.opacity.to(0, from=1, dur=0.3, ease=In),
    check.opacity.to(0, from=1, dur=0.3, ease=In),
  ])
  let body = @Motion.seq([
    @Motion.par([
      pop_in,
      ripple.delay(0.12),
      sparks.delay(0.14),
      draw.delay(0.3),
    ]),
    @Motion.wait(1.0),
    fade,
    @Motion.wait(0.2),
  ])
  s.play(body.repeat())
  let pop = s.trigger("pop")
  s.on_fire(
    pop,
    @Motion.seq([
      badge.scale_x.to(1.12, dur=0.08, ease=Out),
      badge.scale_x.to(
        1,
        dur=0.5,
        ease=@Motion.spring(duration=0.4, bounce=0.5),
      ),
    ]),
  )
  s.on_fire(
    pop,
    @Motion.seq([
      badge.scale_y.to(0.9, dur=0.08, ease=Out),
      badge.scale_y.to(
        1,
        dur=0.5,
        ease=@Motion.spring(duration=0.4, bounce=0.5),
      ),
    ]),
  )
  s.listen(disc, Click, [pop.fire()])
  (
    s.build(),
    { badge, disc, ring, check, burst, dot, pop, period: body.duration(), },
  )
}

///|
fn checkmark_example() -> Example {
  {
    name: "checkmark",
    about: "badge: disc pop, ripple, replicated burst, trim draw-on; click to squash",
    scene: checkmark().0,
    script: @Motion.click(1.3, 100, 100),
    cycle: checkmark().1.period,
  }
}
