///|
/// Handles of the weather glyph, for tests and for driving it from an app.
pub struct Weather {
  body : @Motion.Node
  ray : @Motion.Node
  rays : @Motion.Node
  drop : @Motion.Node
  rain : @Motion.Node
  temp : @Motion.Node
  next : @Motion.TriggerInput
}

///|
let sun_amber : @Motion.Color = @Motion.hex(0xFFB547)

///|
let cloud_light : @Motion.Color = @Motion.hex(0xE4E9F0)

///|
let cloud_rain : @Motion.Color = @Motion.hex(0x8D99AA)

///|
let rain_blue : @Motion.Color = @Motion.hex(0x6FB6FF)

///|
/// The cloud's on-curve points, in drawing order.
let cloud_anchors : Array[(Double, Double)] = [
  (-28.0, 16.0),
  (28.0, 16.0),
  (40.0, 2.0),
  (21.0, -13.0),
  (-16.0, -10.0),
  (-38.0, 7.0),
]

///|
/// The sun's disc drawn as one cubic arc per cloud segment, each arc
/// spanning the same angles as its cloud segment, so the morph carries
/// every part of the outline to the nearest part of the cloud.
fn sun_disc() -> @Motion.Path {
  let r = 22.0
  let angles = cloud_anchors.map(p => @math.atan2(p.1, p.0))
  let mut p = @Motion.Path::new().move_to(
    r * @math.cos(angles[0]),
    r * @math.sin(angles[0]),
  )
  let n = angles.length()
  for i in 0..<n {
    let a = angles[i]
    let mut b = angles[(i + 1) % n]
    // Angles decrease around the outline; unwrap past -pi.
    while b > a {
      b = b - 2.0 * @math.PI
    }
    let k = 4.0 / 3.0 * @math.tan((b - a) / 4.0) * r
    let (ca, sa) = (@math.cos(a), @math.sin(a))
    let (cb, sb) = (@math.cos(b), @math.sin(b))
    p = p.cubic_to(
      r * ca - k * sa,
      r * sa + k * ca,
      r * cb + k * sb,
      r * sb - k * cb,
      r * cb,
      r * sb,
    )
  }
  p.close()
}

///|
fn cloud_shape() -> @Motion.Path {
  @Motion.Path::new()
  .move_to(-28.0, 16.0)
  .cubic_to(-10.0, 16.0, 10.0, 16.0, 28.0, 16.0)
  .cubic_to(36.0, 16.0, 41.0, 10.0, 40.0, 2.0)
  .cubic_to(39.0, -8.0, 30.0, -15.0, 21.0, -13.0)
  .cubic_to(17.0, -32.0, -12.0, -33.0, -16.0, -10.0)
  .cubic_to(-30.0, -14.0, -40.0, -4.0, -38.0, 7.0)
  .cubic_to(-37.0, 13.0, -33.0, 16.0, -28.0, 16.0)
  .close()
}

///|
/// A weather glyph that is one object the whole time. Each tap moves the
/// forecast on: the sun's rays retract one after another as its disc morphs
/// into a cloud; the cloud darkens and rain falls from under it (a looping
/// replicator); then the cloud clears back into the sun. The temperature
/// below follows. Every change is a spring, so a tap mid-morph just turns
/// the shape around.
pub fn weather_glyph(
  s : @Motion.Builder,
  at~ : (Double, Double),
  name~ : String = "weather",
) -> Weather {
  let (x, y) = at
  let sun = sun_disc()
  let cloud = cloud_shape()
  let drop = s.rect(
    name="\{name}.drop",
    size=(3.0, 11.0),
    radius=1.5,
    rotation=14.0,
    fill=Solid(rain_blue),
    opacity=0.0,
  )
  let rain = s.replicator(
    name="\{name}.rain",
    count=4,
    at=(x - 20.0, y + 22.0),
    offset=(13.0, 0.0),
    delay=0.29,
    opacity=0.0,
    children=[drop],
  )
  let ray = s.rect(
    name="\{name}.ray",
    size=(4.0, 10.0),
    radius=2.0,
    at=(0.0, -36.0),
    fill=Solid(sun_amber),
  )
  let rays = s.replicator(
    name="\{name}.rays",
    count=8,
    at~,
    step_rotation=45.0,
    delay=0.035,
    children=[ray],
  )
  let body = s.path(sun, name="\{name}.body", at~, fill=Solid(sun_amber))
  let temp = s.text(
    "21°",
    name="\{name}.temp",
    size=30.0,
    weight=500.0,
    color=@Motion.hex(0xE9EDF2),
    at=(x, y + 80.0),
    box=(100.0, 36.0),
  )
  // Rain: each drop falls and fades on a loop; the replicator offsets the
  // drops in time so they never fall together.
  s.play(
    @Motion.par([
      drop.position.to((-5.0, 24.0), from=(0.0, 0.0), dur=0.84, ease=InQuad),
      @Motion.seq([
        drop.opacity.to(1.0, from=0.0, dur=0.14, ease=Linear),
        drop.opacity.to(0.0, dur=0.7, ease=InQuad),
      ]),
    ]).repeat(),
  )
  // The temperature slides out, changes, and slides back in.
  let ty = y + 80.0
  let temp_roll = (from : String, v : String) => {
    @Motion.seq([
      temp.content.jump(from),
      @Motion.par([
        temp.opacity.to(0.0, dur=0.14, ease=In),
        temp.position.to((x, ty - 8.0), dur=0.14, ease=In),
      ]),
      temp.content.jump(v),
      temp.position.jump((x, ty + 8.0)),
      @Motion.par([
        temp.opacity.to(1.0, dur=0.3, ease=Out),
        temp.position.to((x, ty), dur=0.3, ease=Out),
      ]),
    ])
  }
  let next = s.trigger("\{name}.next")
  let sky = s.layer("\{name}.sky")
  let clear_set = [
    body.shape.set(sun),
    ray.scale.set(1.0),
    ray.opacity.set(1.0),
    ray.position.set((0.0, -36.0)),
    rain.opacity.set(0.0),
    rain.position.set((x - 20.0, y + 10.0)),
  ]
  // At rest on load: the clear sky without the temperature roll.
  let start = sky.state("start", set=clear_set)
  let clear = sky.state("clear", set=clear_set, play=temp_roll("14°", "21°"))
  let cloudy = sky.state(
    "cloudy",
    set=[
      body.shape.set(cloud),
      ray.scale.set(0.3),
      ray.opacity.set(0.0),
      ray.position.set((0.0, -26.0)),
      rain.opacity.set(0.0),
      rain.position.set((x - 20.0, y + 10.0)),
    ],
    play=temp_roll("21°", "17°"),
  )
  let rainy = sky.state(
    "rain",
    set=[
      body.shape.set(cloud),
      ray.scale.set(0.3),
      ray.opacity.set(0.0),
      ray.position.set((0.0, -26.0)),
      rain.opacity.set(1.0),
      rain.position.set((x - 20.0, y + 22.0)),
    ],
    play=temp_roll("17°", "14°"),
  )
  // Colour changes faster than the shape, so the mid-morph never mixes
  // grey and amber into mud.
  let tint = s.layer("\{name}.tint")
  let t_sun = tint.state("sun", set=[body.color.set(sun_amber)])
  let t_light = tint.state("light", set=[body.color.set(cloud_light)])
  let t_dark = tint.state("dark", set=[body.color.set(cloud_rain)])
  tint.transition(
    t_sun,
    t_light,
    when=[next.fired()],
    after=0.05,
    dur=0.22,
    ease=Out,
  )
  tint.transition(
    t_light,
    t_dark,
    when=[next.fired()],
    after=0.05,
    dur=0.22,
    ease=Out,
  )
  tint.transition(
    t_dark,
    t_sun,
    when=[next.fired()],
    after=0.05,
    dur=0.22,
    ease=Out,
  )
  let morph = @Motion.spring(duration=0.6, bounce=0.18)
  sky.transition(start, cloudy, when=[next.fired()], after=0.05, ease=morph)
  sky.transition(clear, cloudy, when=[next.fired()], after=0.05, ease=morph)
  sky.transition(cloudy, rainy, when=[next.fired()], after=0.05, ease=morph)
  sky.transition(rainy, clear, when=[next.fired()], after=0.05, ease=morph)
  let hit = s.circle(name="\{name}.hit", radius=60.0, at~, fill=hit_fill)
  s.listen(hit, Click, [next.fire()])
  { body, ray, rays, drop, rain, temp, next, }
}

///|
pub fn weather() -> (@Motion.Scene, Weather) {
  let s = @Motion.scene(width=240, height=240, background=@Motion.hex(0x12161D))
  let w = weather_glyph(s, at=(120.0, 96.0))
  (s.build(), w)
}

///|
/// Clear to cloudy, cloudy to rain, then back to clear.
pub let weather_script : Array[@Motion.Event] = [
  @Motion.hover(0.3, 120, 96),
  ..@Motion.click(0.6, 120, 96, hold=0.1),
  ..@Motion.click(2.2, 120, 96, hold=0.1),
  ..@Motion.click(4.4, 120, 96, hold=0.1),
  @Motion.hover(5.2, 210, 220),
]

///|
fn weather_example() -> Example {
  {
    name: "weather",
    about: "one glyph: rays retract as the sun morphs into a cloud, rain falls from a looping replicator",
    scene: weather().0,
    script: weather_script,
    cycle: 6.2,
  }
}
