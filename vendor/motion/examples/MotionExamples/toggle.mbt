///|
let grey : @Motion.Color = @Motion.hex(0xE5E5EA)

///|
let green : @Motion.Color = @Motion.hex(0x34C759)

///|
/// Handles of a switch, for tests and for composing it into bigger scenes.
pub struct Switch {
  track : @Motion.Node
  knob : @Motion.Node
  label : @Motion.Node
  on : @Motion.BoolInput
  pressed : @Motion.BoolInput
}

///|
/// An iOS-style switch as a reusable component: the knob springs across,
/// the track tints, and the knob stretches into a pill while pressed.
pub fn switch_(
  s : @Motion.Builder,
  at~ : (Double, Double),
  name~ : String = "switch",
) -> Switch {
  let (x, y) = at
  let travel = 28.0
  let track = s.rect(
    name="\{name}.track",
    size=(104, 60),
    radius=30,
    at~,
    fill=Solid(grey),
  )
  let knob = s.rect(
    name="\{name}.knob",
    size=(52, 52),
    radius=26,
    at=(x - travel, y),
    fill=Solid(@Motion.hex(0xFFFFFF)),
    shadow=@Motion.shadow(opacity=0.22, radius=5, y=3),
  )
  let label = s.text(
    "OFF",
    name="\{name}.label",
    size=13,
    weight=600,
    color=@Motion.hex(0x8E8E93),
    at=(x, y + 50),
    box=(80, 18),
  )
  let on = s.bool("\{name}.on")
  let pressed = s.bool("\{name}.pressed")
  let flip = s.layer("\{name}.flip")
  let off_ = flip.state("off", set=[
    knob.position.set((x - travel, y)),
    track.color.set(grey),
    label.content.set("OFF"),
  ])
  let on_ = flip.state("on", set=[
    knob.position.set((x + travel, y)),
    track.color.set(green),
    label.content.set("ON"),
    label.color.set(green),
  ])
  let springy = @Motion.spring(duration=0.45, bounce=0.32)
  flip.transition(off_, on_, when=[on.is_true()], ease=springy)
  flip.transition(on_, off_, when=[on.is_false()], ease=springy)
  // Pressed, the knob stretches into a pill towards the middle: the anchor
  // moves to the knob's outer edge so that edge stays put.
  let press = s.layer("\{name}.press")
  let up = press.state("up")
  let stretched = (anchor : Double) => {
    [knob.size.set((64, 52)), knob.anchor.set((anchor, 0.5))]
  }
  let left = press.state("left", set=stretched(26.0 / 64.0))
  let right = press.state("right", set=stretched(38.0 / 64.0))
  let release = @Motion.spring(duration=0.3, bounce=0.2)
  press.transition(
    up,
    left,
    when=[pressed.is_true(), on.is_false()],
    dur=0.12,
    ease=Out,
  )
  press.transition(
    up,
    right,
    when=[pressed.is_true(), on.is_true()],
    dur=0.12,
    ease=Out,
  )
  press.transition(left, up, when=[pressed.is_false()], ease=release)
  press.transition(right, up, when=[pressed.is_false()], ease=release)
  s.listen(track, Down, [pressed.set(true)])
  s.listen(track, Up, [pressed.set(false)])
  s.listen(track, Click, [on.toggle()])
  s.listen(track, Leave, [pressed.set(false)])
  { track, knob, label, on, pressed, }
}

///|
pub fn toggle() -> (@Motion.Scene, Switch) {
  let s = @Motion.scene(width=200, height=150, background=@Motion.hex(0xF2F2F7))
  let sw = switch_(s, at=(100, 62))
  (s.build(), sw)
}

///|
/// Clicks on, interrupts the spring halfway back to off, then on again.
pub let toggle_script : Array[@Motion.Event] = [
  @Motion.hover(0.3, 100, 62),
  ..@Motion.click(0.5, 100, 62),
  ..@Motion.click(0.75, 100, 62),
  ..@Motion.click(1.6, 100, 62, hold=0.35),
  @Motion.hover(2.4, 20, 20),
]

///|
fn toggle_example() -> Example {
  {
    name: "toggle",
    about: "switch: spring flip, pressed stretch, interrupted mid-flight",
    scene: toggle().0,
    script: toggle_script,
    cycle: 3.2,
  }
}
