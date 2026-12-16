///|
let map_svg : String =
  #|<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 280 200">
  #|  <rect id="ground" width="280" height="200" fill="#F1EDE4"/>
  #|  <path id="river" d="M150 -6 C188 30 236 14 290 46" fill="none" stroke="#C9DCE8" stroke-width="16"/>
  #|  <rect id="park" x="160" y="116" width="62" height="34" rx="6" fill="#D5E4C8"/>
  #|  <g id="streets" fill="none" stroke="#FFFFFF" stroke-linecap="round">
  #|    <path id="minor" stroke-width="6" d="M232 -4 V204 M148 158 H284 M64 104 V204 M-4 50 H148"/>
  #|    <path id="major" stroke-width="10" d="M-4 104 H284 M148 -4 V204"/>
  #|  </g>
  #|</svg>

///|
/// Where the three places sit on the map.
pub let pin_places : Array[(String, (Double, Double))] = [
  ("cafe", (64.0, 162.0)),
  ("studio", (232.0, 58.0)),
  ("park", (196.0, 158.0)),
]

///|
/// Handles of the pin-drop map, for tests.
pub struct PinDrop {
  map : @MotionSvg.Svg
  pin : @Motion.Node
  lift : @Motion.Node
  head : @Motion.Node
  shadow : @Motion.Node
  ring : @Motion.Node
  place : @Motion.ChoiceInput
}

///|
let pin_red : @Motion.Color = @Motion.hex(0xE5484D)

///|
/// A map pin, tip at the origin.
fn pin_shape() -> @Motion.Path {
  let r = 11.0
  let k = r * 0.5523
  let cy = -25.0
  @Motion.Path::new()
  .move_to(0.0, 0.0)
  .cubic_to(-2.0, -5.0, -r, -12.0, -r, cy)
  .cubic_to(-r, cy - k, -k, cy - r, 0.0, cy - r)
  .cubic_to(k, cy - r, r, cy - k, r, cy)
  .cubic_to(r, -12.0, 2.0, -5.0, 0.0, 0.0)
  .close()
}

///|
/// A map with three places and one pin. Picking a place sends the pin
/// there on a spring: it lifts off the map (its shadow shrinks), travels,
/// drops with a small squash and leaves one ripple where it landed.
/// Picking another place mid-flight bends the path towards it; position
/// and velocity carry over, so there is no seam.
pub fn pin_drop(
  s : @Motion.Builder,
  at~ : (Double, Double),
  name~ : String = "pin",
) -> PinDrop {
  let (ox, oy) = at
  let map = @MotionSvg.import_svg(s, map_svg, name="\{name}.map", at=(ox, oy))
  let spot = (i : Int32) => {
    let (px, py) = pin_places[i].1
    (ox + px, oy + py)
  }
  for i, entry in pin_places {
    s.circle(
      name="\{name}.place.\{entry.0}",
      radius=4.5,
      at=spot(i),
      fill=Solid(@Motion.hex(0x3A3631)),
      stroke=@Motion.hex(0xFFFFFF),
      stroke_width=2.0,
    )
    |> ignore
  }
  let pin = s.group(name="\{name}.pin", at=spot(0))
  let shadow = s.ellipse(
    name="\{name}.shadow",
    parent=pin,
    size=(16.0, 6.0),
    fill=Solid(@Motion.hex(0x2A2118, alpha=0.28)),
  )
  let ring = s.ellipse(
    name="\{name}.ring",
    size=(18.0, 7.0),
    stroke=pin_red,
    stroke_width=1.5,
    opacity=0.0,
  )
  s.replicator(name="\{name}.ripple", parent=pin, count=2, delay=0.16, children=[
    ring,
  ])
  |> ignore
  let lift = s.group(name="\{name}.lift", parent=pin)
  let head = s.path(
    pin_shape(),
    name="\{name}.head",
    parent=lift,
    fill=Solid(pin_red),
    shadow=@Motion.shadow(opacity=0.18, radius=3.0, y=1.0),
  )
  s.circle(
    name="\{name}.eye",
    parent=lift,
    radius=4.0,
    at=(0.0, -25.0),
    fill=Solid(@Motion.hex(0xFFFFFF)),
  )
  |> ignore
  let names = pin_places.map(p => p.0)
  // "start" until the first pick, so nothing hops on load.
  let place = s.choice("\{name}.place", ["start", ..names], init="start")
  // Travel: one spring per place, entered from wherever the pin is.
  let travel = s.layer("\{name}.travel")
  let glide = @Motion.spring(duration=0.75, bounce=0.12)
  for i, nm in names {
    let st = travel.state(nm, set=[pin.position.set(spot(i))])
    travel.from_any(st, when=[place.equals(nm)], ease=glide)
  }
  // Hop: lift off, carry, drop, squash, ripple. Restarted on every pick.
  let hop = s.layer("\{name}.hop")
  let rest = hop.state("rest")
  hop.initial(rest)
  for nm in names {
    let st = hop.state(
      nm,
      play=@Motion.par([
        @Motion.seq([
          lift.position.to((0.0, -14.0), dur=0.22, ease=OutCubic),
          @Motion.wait(0.16),
          lift.position.to((0.0, 0.0), dur=0.24, ease=InQuad),
          lift.scale_y.to(0.84, dur=0.06, ease=Out),
          lift.scale_y.to(1.0, ease=@Motion.spring(duration=0.4, bounce=0.5)),
        ]),
        @Motion.seq([
          @Motion.par([
            shadow.scale.to(0.55, dur=0.22, ease=OutCubic),
            shadow.opacity.to(0.5, dur=0.22, ease=OutCubic),
          ]),
          @Motion.wait(0.16),
          @Motion.par([
            shadow.scale.to(1.0, dur=0.24, ease=InQuad),
            shadow.opacity.to(1.0, dur=0.24, ease=InQuad),
          ]),
        ]),
        @Motion.par([
          ring.scale.to(2.6, from=0.6, dur=0.7, ease=OutCubic),
          @Motion.seq([
            ring.opacity.to(0.7, from=0.0, dur=0.05, ease=Linear),
            ring.opacity.to(0.0, dur=0.65, ease=OutQuad),
          ]),
        ]).delay(0.62),
      ]),
    )
    // A short blend rather than a cut: a re-pick mid-flight restarts the
    // hop from wherever the head is.
    hop.from_any(st, when=[place.equals(nm)], dur=0.12, ease=Out)
  }
  for i, nm in names {
    let hit = s.circle(
      name="\{name}.hit.\{nm}",
      radius=20.0,
      at=spot(i),
      fill=hit_fill,
    )
    s.listen(hit, Click, [place.set(nm)])
  }
  { map, pin, lift, head, shadow, ring, place, }
}

///|
pub fn pin_map() -> (@Motion.Scene, PinDrop) {
  let s = @Motion.scene(width=280, height=200, background=@Motion.hex(0xF1EDE4))
  let p = pin_drop(s, at=(0.0, 0.0))
  (s.build(), p)
}

///|
/// To the studio; to the park; back to the cafe, then the park instead
/// while still in the air.
pub let pin_script : Array[@Motion.Event] = [
  @Motion.hover(0.2, 150, 120),
  ..@Motion.click(0.6, 232, 58, hold=0.1),
  ..@Motion.click(2.2, 196, 158, hold=0.1),
  ..@Motion.click(3.6, 64, 162, hold=0.1),
  ..@Motion.click(3.9, 196, 158, hold=0.1),
  @Motion.hover(5.4, 260, 190),
]

///|
fn pin_example() -> Example {
  {
    name: "pin-drop",
    about: "imported SVG map; the pin lifts, flies on a spring, lands with a squash and a ripple; retargets mid-flight",
    scene: pin_map().0,
    script: pin_script,
    cycle: 6.0,
  }
}
