///|
/// Native shimmer / thinking skeleton: light bands loop as Core Animation
/// Plan channels (no shader). Use for stall benches that prove forever
/// loops keep moving off the main thread.
pub fn shimmer() -> @Motion.Scene {
  let s = @Motion.scene(width=320, height=220, background=@Motion.hex(0x0B0B0F))
  let card = s.rect(
    name="card",
    size=(280, 168),
    radius=16,
    at=(160, 118),
    fill=@Motion.solid(0x16161A),
    shadow=@Motion.shadow(opacity=0.35, radius=18, y=8),
  )
  ignore(
    s.text(
      "Updating…",
      name="title",
      parent=card,
      size=15,
      weight=600,
      color=@Motion.hex(0xEBEBF5, alpha=0.7),
      at=(24, 22),
      box=(200, 20),
      align=Left,
    ),
  )
  // Three skeleton rows; same duration => shared phase on the scene clock.
  ignore(
    s.shimmer_bar(
      name="row0",
      parent=card,
      size=(232, 14),
      radius=7,
      at=(140, 58),
      duration=1.6,
    ),
  )
  ignore(
    s.shimmer_bar(
      name="row1",
      parent=card,
      size=(200, 14),
      radius=7,
      at=(124, 86),
      duration=1.6,
    ),
  )
  ignore(
    s.shimmer_bar(
      name="row2",
      parent=card,
      size=(160, 14),
      radius=7,
      at=(104, 114),
      duration=1.6,
    ),
  )
  // Thinking capsule: same native sweep, Loom-style "thinking" chrome.
  let think = s.group(name="think", at=(160, 28))
  ignore(
    s.shimmer_bar(
      name="think.bar",
      parent=think,
      size=(132, 28),
      radius=14,
      at=(0, 0),
      fill=@Motion.solid(0x2A2A32),
      highlight=@Motion.hex(0xFFFFFF, alpha=0.4),
      duration=1.6,
      band=56,
    ),
  )
  ignore(
    s.text(
      "Thinking",
      name="think.label",
      parent=think,
      size=13,
      weight=600,
      color=@Motion.hex(0xFFFFFF, alpha=0.85),
      at=(0, 0),
      box=(100, 18),
    ),
  )
  s.build()
}

///|
fn shimmer_example() -> Example {
  {
    name: "shimmer",
    about: "native skeleton + thinking light bands (clipped gradient position loops; CA Plan)",
    scene: shimmer(),
    script: [],
    cycle: 3.2,
  }
}
