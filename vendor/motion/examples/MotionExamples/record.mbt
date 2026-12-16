///|
/// Handles of the record button, for tests.
pub struct RecordButton {
  ring : @Motion.Node
  core : @Motion.Node
  bar : @Motion.Node
  wave : @Motion.Node
  timer : @Motion.Node
  recording : @Motion.BoolInput
  pressed : @Motion.BoolInput
}

///|
let record_red : @Motion.Color = @Motion.hex(0xFF453A)

///|
/// Bar heights of the scrolling waveform, one per sample, as fractions of
/// the full bar.
let wave_samples : Array[Double] = [
  0.32, 0.58, 0.44, 0.9, 0.62, 0.28, 0.46, 0.74, 1.0, 0.55, 0.22, 0.38, 0.66, 0.5,
  0.84, 0.4, 0.26, 0.7, 0.48, 0.34,
]

///|
/// Seconds per waveform sample; the bars scroll one bar per sample.
let wave_step : Double = 0.11

///|
fn clock(seconds : Int32) -> String {
  let m = seconds / 60
  let s = seconds % 60
  if s < 10 {
    "\{m}:0\{s}"
  } else {
    "\{m}:\{s}"
  }
}

///|
/// A voice-memo record button. Tapping it morphs the red disc into a stop
/// square, wakes the waveform from a flat line and starts the timer; the
/// waveform scrolls left one sample at a time, newest on the right and
/// fading with age. Tapping again morphs back and flattens the line. The
/// waveform is a replicator whose instances read the same looping clip at
/// increasing delays, so it keeps scrolling natively when the app's main
/// thread stalls, and so does the timer (a glyph-layer label).
pub fn record_button(
  s : @Motion.Builder,
  at~ : (Double, Double),
  name~ : String = "record",
) -> RecordButton {
  let (x, y) = at
  let bars = 24
  let gap = 6.0
  let wave_y = y - 92.0
  // Newest bar on the right; older ones to its left, fading.
  let right = x + gap * (bars - 1).to_double() / 2.0
  let bar = s.rect(
    name="\{name}.bar",
    size=(3.0, 34.0),
    radius=1.5,
    fill=Solid(@Motion.hex(0xFFFFFF)),
  )
  let wave = s.replicator(
    name="\{name}.wave",
    count=bars,
    at=(right, wave_y),
    offset=(-gap, 0.0),
    delay=wave_step,
    color=@Motion.hex(0xFFFFFF, alpha=0.95),
    color_step=(0.0, 0.0, 0.0, -0.036),
    children=[bar],
  )
  // Before a bar has heard anything it is a dot on the flat line.
  s.init(bar.scale_y, 0.1)
  // Each bar eases from sample to sample (played while recording, below).
  // Bar i lags bar 0 by i samples, so peaks travel left one bar per sample:
  // a scrolling waveform with no seam to snap back over.
  // The loop's first tween names its start, so the end of one pass (the
  // first sample again) flows into the next.
  let n = wave_samples.length()
  let ease : @Motion.Ease = InOutSine
  let listen = @Motion.seq([
    bar.scale_y.to(wave_samples[0], dur=wave_step, ease~),
    @Motion.seq(
      Array::makei(n, i => {
        let v = wave_samples[(i + 1) % n]
        if i == 0 {
          bar.scale_y.to(v, from=wave_samples[0], dur=wave_step, ease~)
        } else {
          bar.scale_y.to(v, dur=wave_step, ease~)
        }
      }),
    ).repeat(),
  ])
  let timer = s.text(
    "0:00",
    name="\{name}.timer",
    font="Menlo",
    size=17.0,
    color=@Motion.hex(0x8A8A8E),
    at=(x, y - 50.0),
    box=(90.0, 22.0),
  )
  let ring = s.circle(
    name="\{name}.ring",
    radius=34.0,
    at~,
    stroke=@Motion.hex(0xE8E8E6),
    stroke_width=3.0,
  )
  let core = s.rect(
    name="\{name}.core",
    size=(54.0, 54.0),
    radius=27.0,
    at~,
    fill=Solid(record_red),
  )
  let recording = s.bool("\{name}.recording")
  let pressed = s.bool("\{name}.pressed")
  let mode = s.layer("\{name}.mode")
  let idle = mode.state("idle", set=[
    core.size.set((54.0, 54.0)),
    core.radius.set(27.0),
    wave.scale_y.set(0.08),
    bar.scale_y.set(0.1),
    timer.color.set(@Motion.hex(0x8A8A8E)),
    timer.content.set("0:00"),
  ])
  let live = mode.state(
    "recording",
    set=[
      core.size.set((26.0, 26.0)),
      core.radius.set(6.0),
      wave.scale_y.set(1.0),
      timer.color.set(@Motion.hex(0xF2F2F0)),
    ],
    play=@Motion.par(
      [
        listen,
        ..Array::makei(59, i => {
          timer.content.jump(clock(i + 1), delay=(i + 1).to_double())
        }),
      ],
    ),
  )
  let morph = @Motion.spring(duration=0.45, bounce=0.2)
  mode.transition(idle, live, when=[recording.is_true()], ease=morph)
  mode.transition(live, idle, when=[recording.is_false()], ease=morph)
  // The core sinks a little under the finger.
  let press = s.layer("\{name}.press")
  let up = press.state("up", set=[core.scale.set(1.0)])
  let down = press.state("down", set=[core.scale.set(0.88)])
  press.transition(up, down, when=[pressed.is_true()], dur=0.1, ease=Out)
  press.transition(
    down,
    up,
    when=[pressed.is_false()],
    ease=@Motion.spring(duration=0.35, bounce=0.4),
  )
  let hit = s.circle(name="\{name}.hit", radius=40.0, at~, fill=hit_fill)
  s.listen(hit, Down, [pressed.set(true)])
  s.listen(hit, Up, [pressed.set(false)])
  s.listen(hit, Leave, [pressed.set(false)])
  s.listen(hit, Click, [recording.toggle()])
  { ring, core, bar, wave, timer, recording, pressed, }
}

///|
pub fn record() -> (@Motion.Scene, RecordButton) {
  let s = @Motion.scene(width=240, height=240, background=@Motion.hex(0x111214))
  let r = record_button(s, at=(120.0, 160.0))
  (s.build(), r)
}

///|
/// Records for a little over three seconds, then stops.
pub let record_script : Array[@Motion.Event] = [
  @Motion.hover(0.3, 120, 160),
  ..@Motion.click(0.6, 120, 160, hold=0.1),
  ..@Motion.click(4.3, 120, 160, hold=0.1),
  @Motion.hover(5.2, 220, 228),
]

///|
fn record_example() -> Example {
  {
    name: "record-button",
    about: "voice memo: disc morphs to stop square; a replicated waveform scrolls and a timer ticks, natively",
    scene: record().0,
    script: record_script,
    cycle: 5.8,
  }
}
