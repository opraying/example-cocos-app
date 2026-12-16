///|
/// Handles of a like button, for tests and for composing it into scenes.
pub struct LikeButton {
  heart : @Motion.Node
  ring : @Motion.Node
  dot : @Motion.Node
  spark : @Motion.Node
  count_old : @Motion.Node
  count_new : @Motion.Node
  hit : @Motion.Node
  liked : @Motion.BoolInput
  pressed : @Motion.BoolInput
}

///|
fn heart_path(w : Double, h : Double) -> @Motion.Path {
  @Motion.Path::new()
  .move_to(0.0, 22.0)
  .cubic_to(-11.0, 12.0, -w, 3.0, -w, -6.0)
  .cubic_to(-w, -6.0 - h * 0.9, -3.0, -8.0 - h * 1.1, 0.0, -8.0)
  .cubic_to(3.0, -8.0 - h * 1.1, w, -6.0 - h * 0.9, w, -6.0)
  .cubic_to(w, 3.0, 11.0, 12.0, 0.0, 22.0)
  .close()
}

///|
/// A like button: the heart squashes while pressed, then pops, morphs from
/// a thin outline into a plump filled heart, a ring and two replicated
/// bursts fly out, and the count rolls 41 -> 42. Unliking deflates the
/// heart and rolls the count back; every change is a spring that keeps
/// the value and velocity of an interrupted one.
pub fn like_button(
  s : @Motion.Builder,
  at~ : (Double, Double),
  name~ : String = "like",
) -> LikeButton {
  let (x, y) = at
  let red = pal_red
  let heart = s.path(
    heart_path(22.0, 13.0),
    name="\{name}.heart",
    at~,
    fill=Solid(red.alpha(0.0)),
    stroke=pal_muted,
    stroke_width=3.0,
    cap=Round,
    join=Round,
    shadow=@Motion.shadow(color=red, opacity=0.0, radius=14.0, y=0.0),
  )
  let ring = s.circle(
    name="\{name}.ring",
    radius=30.0,
    at~,
    stroke=red,
    stroke_width=6.0,
    opacity=0.0,
  )
  let dot = s.circle(
    name="\{name}.dot",
    radius=3.5,
    at=(0.0, -30.0),
    fill=Solid(@Motion.hex(0xFFFFFF)),
    scale=0.0,
  )
  s.replicator(
    name="\{name}.dots",
    count=8,
    at~,
    step_rotation=45.0,
    delay=0.012,
    color=pal_pink,
    color_step=(0.0, 0.03, -0.04, 0.0),
    children=[dot],
  )
  |> ignore
  let spark = s.rect(
    name="\{name}.spark",
    size=(3.0, 9.0),
    radius=1.5,
    at=(0.0, -38.0),
    fill=Solid(@Motion.hex(0xFFFFFF)),
    scale=0.0,
  )
  s.replicator(
    name="\{name}.sparks",
    count=8,
    at~,
    rotation=22.5,
    step_rotation=45.0,
    delay=0.012,
    color=pal_amber,
    color_step=(0.0, -0.02, 0.04, 0.0),
    children=[spark],
  )
  |> ignore
  let clip = s.group(
    name="\{name}.count",
    at=(x, y + 78.0),
    size=(64.0, 26.0),
    clip=true,
  )
  let count_old = s.text(
    "41",
    name="\{name}.count_old",
    parent=clip,
    size=20.0,
    weight=600.0,
    color=pal_muted,
    at=(32.0, 13.0),
    box=(64.0, 26.0),
  )
  let count_new = s.text(
    "42",
    name="\{name}.count_new",
    parent=clip,
    size=20.0,
    weight=700.0,
    color=pal_pink,
    at=(32.0, 31.0),
    box=(64.0, 26.0),
    opacity=0.0,
  )
  let hit = s.circle(name="\{name}.hit", radius=44.0, at~, fill=hit_fill)
  let liked = s.bool("\{name}.liked")
  let pressed = s.bool("\{name}.pressed")
  // Look: colour and glow follow the like.
  let tint = s.layer("\{name}.tint")
  let t_off = tint.state("off", set=[
    heart.color.set(red.alpha(0.0)),
    heart.stroke.set(pal_muted),
    heart.shadow_opacity.set(0.0),
  ])
  let t_on = tint.state("on", set=[
    heart.color.set(red),
    heart.stroke.set(red),
    heart.shadow_opacity.set(0.55),
  ])
  tint.transition(t_off, t_on, when=[liked.is_true()], dur=0.28, ease=Out)
  tint.transition(t_on, t_off, when=[liked.is_false()], dur=0.22, ease=Out)
  // Shape: the thin outline swells into a plump heart.
  let shape = s.layer("\{name}.shape")
  let s_off = shape.state("off", set=[
    heart.shape.set(heart_path(22.0, 13.0)),
    heart.stroke_width.set(3.0),
  ])
  let s_on = shape.state("on", set=[
    heart.shape.set(heart_path(25.0, 17.0)),
    heart.stroke_width.set(2.0),
  ])
  let morph = @Motion.spring(duration=0.5, bounce=0.4)
  shape.transition(s_off, s_on, when=[liked.is_true()], ease=morph)
  shape.transition(s_on, s_off, when=[liked.is_false()], ease=morph)
  // The count rolls like an odometer inside its clip.
  let roll = s.layer("\{name}.roll")
  let r_before = roll.state("before", set=[
    count_old.position.set((32.0, 13.0)),
    count_old.opacity.set(1.0),
    count_new.position.set((32.0, 31.0)),
    count_new.opacity.set(0.0),
  ])
  let r_after = roll.state("after", set=[
    count_old.position.set((32.0, -5.0)),
    count_old.opacity.set(0.0),
    count_new.position.set((32.0, 13.0)),
    count_new.opacity.set(1.0),
  ])
  let rolling = @Motion.spring(duration=0.5, bounce=0.2)
  roll.transition(r_before, r_after, when=[liked.is_true()], ease=rolling)
  roll.transition(r_after, r_before, when=[liked.is_false()], ease=rolling)
  // Burst: ring, dots and sparks, only when liking.
  let fly = s.layer("\{name}.burst")
  let idle = fly.state("idle")
  let boom = fly.state(
    "boom",
    play=@Motion.par([
      ring.scale.to(1.9, from=0.5, dur=0.55, ease=OutCubic),
      ring.opacity.to(0.0, from=0.9, dur=0.55, ease=OutQuad),
      ring.stroke_width.to(0.5, from=7.0, dur=0.55, ease=OutCubic),
      dot.position.to((0.0, -60.0), from=(0.0, -30.0), dur=0.6, ease=OutCubic),
      @Motion.seq([
        dot.scale.to(1.0, from=0.0, dur=0.16, ease=OutBack),
        dot.scale.to(0.0, dur=0.42, ease=InCubic),
      ]),
      spark.position.to(
        (0.0, -66.0),
        from=(0.0, -38.0),
        dur=0.5,
        ease=OutExpo,
        delay=0.05,
      ),
      @Motion.seq([
        spark.scale.to(1.0, from=0.0, dur=0.12, ease=Out),
        spark.scale_y.to(0.2, dur=0.4, ease=In),
      ]).delay(0.05),
    ]),
  )
  fly.transition(idle, boom, when=[liked.is_true()], dur=0.0)
  fly.transition(boom, idle, when=[liked.is_false()], dur=0.0)
  // Pop: anticipation, overshoot and follow-through on the heart's scale.
  let pop = s.layer("\{name}.pop")
  let rest = pop.state("rest")
  let liking = pop.state(
    "liking",
    play=@Motion.seq([
      heart.scale.to(1.3, dur=0.14, ease=OutCubic),
      heart.scale.to(1.0, ease=@Motion.spring(duration=0.5, bounce=0.45)),
    ]),
  )
  let unliking = pop.state(
    "unliking",
    play=@Motion.seq([
      heart.scale.to(0.82, dur=0.1, ease=Out),
      heart.scale.to(1.0, ease=@Motion.spring(duration=0.45, bounce=0.3)),
    ]),
  )
  pop.transition(rest, liking, when=[liked.is_true()], dur=0.06, ease=Out)
  pop.transition(liking, unliking, when=[liked.is_false()], dur=0.06, ease=Out)
  pop.transition(unliking, liking, when=[liked.is_true()], dur=0.06, ease=Out)
  // Press squash sits on top of everything else.
  let press = s.layer("\{name}.press")
  let up = press.state("up")
  let down = press.state("down", set=[heart.scale.set(0.82)])
  press.transition(up, down, when=[pressed.is_true()], dur=0.1, ease=Out)
  press.transition(
    down,
    up,
    when=[pressed.is_false()],
    ease=@Motion.spring(duration=0.4, bounce=0.45),
  )
  s.listen(hit, Down, [pressed.set(true)])
  s.listen(hit, Up, [pressed.set(false)])
  s.listen(hit, Leave, [pressed.set(false)])
  s.listen(hit, Click, [liked.toggle()])
  { heart, ring, dot, spark, count_old, count_new, hit, liked, pressed, }
}

///|
pub fn like() -> (@Motion.Scene, LikeButton) {
  let s = @Motion.scene(width=220, height=220, background=pal_bg)
  let b = like_button(s, at=(110.0, 92.0))
  (s.build(), b)
}

///|
/// Likes, unlikes while the pop is still in flight, likes again, unlikes.
pub let like_script : Array[@Motion.Event] = [
  @Motion.hover(0.2, 110, 92),
  ..@Motion.click(0.5, 110, 92, hold=0.12),
  ..@Motion.click(0.85, 110, 92, hold=0.08),
  ..@Motion.click(1.5, 110, 92, hold=0.12),
  ..@Motion.click(3.3, 110, 92, hold=0.1),
  @Motion.hover(4.0, 10, 10),
]

///|
fn like_example() -> Example {
  {
    name: "like-button",
    about: "heart: press squash, outline-to-fill morph, ring and replicated burst, rolling count",
    scene: like().0,
    script: like_script,
    cycle: 4.4,
  }
}
