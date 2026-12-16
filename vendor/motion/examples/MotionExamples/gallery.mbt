///|
/// Exercises every natively lowered channel: nested and autoreversing
/// loops, outlines whose radius clamp bends, path morphs, trims, shadows,
/// discrete text and visibility.
pub fn gallery() -> @Motion.Scene {
  let s = @Motion.scene(width=300, height=200)
  // Backdrop, so recordings and snapshots are not drawn on transparent black.
  ignore(s.rect(size=(300, 200), at=(150, 100), fill=@Motion.solid(0x1c1c1e)))
  let card = s.rect(
    size=(80, 40),
    radius=8,
    at=(60, 60),
    fill=@Motion.solid(0x3366ff),
  )
  let blob = @Motion.Path::polygon([(0, 0), (40, 0), (20, 30)])
  let (from, to) = @Motion.Path::compatible(blob, @Motion.Path::oval(40, 30))
  let shape = s.path(
    from,
    at=(200, 50),
    stroke=@Motion.hex(0xffffff),
    stroke_width=2,
  )
  let label = s.text("one", at=(150, 160), color=@Motion.hex(0xffffff))
  let dot = s.circle(radius=6, at=(20, 180), fill=@Motion.solid(0xff9500))
  s.play(
    @Motion.seq([
      @Motion.par([
        card.size.to((120, 30), dur=0.8, ease=InOutCubic),
        card.radius.to(40, dur=0.8, ease=InOutCubic),
        card.rotation.to(30, dur=0.6, ease=OutBack),
        card.color.to(@Motion.hex(0xff2d55), dur=0.5),
        card.shadow_opacity.to(0.6, dur=0.5),
        card.shadow_offset.to((0, 8), dur=0.5),
        card.shadow_radius.to(10, dur=0.5),
      ]),
      @Motion.par([
        shape.shape.to(to, dur=0.7, ease=InOut),
        shape.trim_end.to(0.4, from=1, dur=0.7, ease=Out),
        shape.stroke_width.to(6, dur=0.7),
        shape.stroke.to(@Motion.hex(0x34c759), dur=0.7),
        label.content.to("two", dur=0.0).delay(0.3),
        label.visible.to(false, dur=0.0).delay(0.6),
      ]),
    ]),
  )
  s.play(
    @Motion.seq([
      dot.position.to((280, 180), dur=0.5, ease=InOutQuad),
      dot.opacity.to(0.2, dur=0.25).repeat(times=2, reverse=true),
    ])
    .repeat(times=3)
    .delay(0.2),
  )
  s.build()
}

///|
fn gallery_example() -> Example {
  {
    name: "gallery",
    about: "every natively lowered channel: outline clamp, morph, trim, shadow, nested loops",
    scene: gallery(),
    script: [],
    cycle: 3.4,
  }
}
