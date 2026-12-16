///|
pub struct VoiceOrb {
  orb : @Motion.ShaderNode
  rings : Array[@Motion.Node]
  level : @Motion.NumberInput
}

///|
/// A recording orb in the Sendpoint style: a noise-glow shader whose
/// intensity and size follow the microphone `level` (0..1, spring
/// smoothed), over rings that pulse out on a loop.
pub fn voice_orb() -> (@Motion.Scene, VoiceOrb) {
  let s = @Motion.scene(width=240, height=240, background=@Motion.hex(0x0B0B10))
  let accent = @Motion.hex(0x7D7AFF)
  let rings = [0, 1, 2].map(i => {
    s.circle(
      name="ring\{i}",
      radius=62,
      at=(120, 120),
      stroke=accent,
      stroke_width=2,
      opacity=0,
    )
  })
  let pulse = (ring : @Motion.Node) => {
    @Motion.par([
      ring.scale.to(1.75, from=1, dur=1.8, ease=OutCubic),
      @Motion.seq([
        ring.opacity.to(0.55, from=0, dur=0.15, ease=Linear),
        ring.opacity.to(0, dur=1.65, ease=Linear),
      ]),
    ]).repeat()
  }
  s.play(@Motion.stagger(rings.map(pulse), each=0.6))
  let glow = @Motion.noise_glow(color=accent, intensity=0.2)
  let orb = s.shader(
    name="orb",
    size=(200, 200),
    at=(120, 120),
    program=glow.program,
    uniforms=glow.uniforms,
  )
  let mic = s.group(name="mic", at=(120, 120))
  ignore(
    s.rect(
      name="mic.body",
      parent=mic,
      size=(14, 24),
      radius=7,
      at=(0, -6),
      fill=@Motion.solid(0xFFFFFF),
    ),
  )
  let cup = @Motion.Path::new()
    .move_to(-11, 0)
    .cubic_to(-11, 14, 11, 14, 11, 0)
    .move_to(0, 11)
    .line_to(0, 17)
  ignore(
    s.path(
      cup,
      name="mic.stand",
      parent=mic,
      stroke=@Motion.hex(0xFFFFFF),
      stroke_width=2.5,
      cap=Round,
    ),
  )
  let level = s.number(
    "level",
    smooth=@Motion.spring(duration=0.35, bounce=0.25),
  )
  s.drive(level, orb.num("intensity"), 0.2, 1.0)
  s.drive(level, orb.node.scale, 0.86, 1.08, ease=Out)
  (s.build(), { orb, rings, level, })
}

///|
/// A spoken phrase: the level jumps around and falls back to silence.
pub fn voice_orb_script(orb : VoiceOrb) -> Array[@Motion.Event] {
  [
    (0.3, 0.25),
    (0.55, 0.8),
    (0.8, 0.45),
    (1.05, 1.0),
    (1.35, 0.35),
    (1.7, 0.7),
    (2.05, 0.15),
    (2.5, 0.0),
  ].map(e => @Motion.at(e.0, orb.level.set(e.1)))
}

///|
fn voice_orb_example() -> Example {
  let (scene, orb) = voice_orb()
  {
    name: "voice-orb",
    about: "recording orb: GPU noise-glow shader driven by a smoothed level, pulsing rings",
    scene,
    script: voice_orb_script(orb),
    cycle: 3.6,
  }
}
