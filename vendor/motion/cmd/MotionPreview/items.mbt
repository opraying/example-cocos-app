///|
/// What the picker lists: the library examples plus a scene that exposes
/// every input kind.
priv struct Item {
  name : String
  about : String
  scene : @MotionCore.Scene
  cycle : Double
  script : Array[@MotionCore.Event]
}

///|
fn items() -> Array[Item] {
  let out = @MotionExamples.all().map(e => {
    name: e.name,
    about: e.about,
    scene: e.scene,
    cycle: e.cycle,
    script: e.script,
  })
  out.push(inputs_item())
  out
}

///|
fn find_item(name : String) -> Item? {
  items().search_by(i => i.name == name).map(i => items()[i])
}

///|
fn inputs_item() -> Item {
  let s = @Motion.scene(width=240, height=150, background=@Motion.hex(0x1C1C1E))
  let card = s.rect(
    size=(110, 70),
    radius=18,
    at=(120, 75),
    fill=@Motion.solid(0x5E5CE6),
    shadow=@Motion.shadow(opacity=0.0, radius=14, y=4),
  )
  let size = s.number("size", min=0.5, max=1.5, init=1.0)
  let mood = s.choice("mood", ["calm", "warm", "cool"])
  let glow = s.bool("glow")
  let pulse = s.trigger("pulse")
  s.drive(size, card.scale, 0.5, 1.5)
  let tint = s.layer("tint")
  let calm = tint.state("calm", set=[card.fill.set(@Motion.solid(0x5E5CE6))])
  let warm = tint.state("warm", set=[card.fill.set(@Motion.solid(0xFF9F0A))])
  let cool = tint.state("cool", set=[card.fill.set(@Motion.solid(0x32ADE6))])
  tint.from_any(calm, when=[mood.equals("calm")])
  tint.from_any(warm, when=[mood.equals("warm")])
  tint.from_any(cool, when=[mood.equals("cool")])
  let light = s.layer("glow")
  let off = light.state("off", set=[card.shadow_opacity.set(0.0)])
  let on = light.state("on", set=[card.shadow_opacity.set(0.9)])
  light.transition(off, on, when=[glow.is_true()])
  light.transition(on, off, when=[glow.is_false()])
  s.on_fire(
    pulse,
    @Motion.seq([
      card.rotation.to(12, dur=0.15, ease=Out),
      card.rotation.to(
        0,
        dur=0.6,
        ease=@Motion.spring(duration=0.5, bounce=0.5),
      ),
    ]),
  )
  {
    name: "inputs",
    about: "every input kind: number, choice, bool, trigger",
    scene: s.build(),
    cycle: 3.0,
    script: [],
  }
}
