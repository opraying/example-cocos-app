///|
let illustration : String =
  #|<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 320 340">
  #|  <defs>
  #|    <linearGradient id="sky-g" x1="0" y1="0" x2="0" y2="1">
  #|      <stop offset="0" stop-color="#BFE3FF"/>
  #|      <stop offset="1" stop-color="#FFF1D6"/>
  #|    </linearGradient>
  #|    <radialGradient id="sun-g">
  #|      <stop offset="0" stop-color="#FFF6B0"/>
  #|      <stop offset="1" stop-color="#FFC857"/>
  #|    </radialGradient>
  #|    <linearGradient id="hill-g" x1="0" y1="0" x2="0" y2="1">
  #|      <stop offset="0" stop-color="#7CCB86"/>
  #|      <stop offset="1" stop-color="#4FA867"/>
  #|    </linearGradient>
  #|    <linearGradient id="screen-g" x1="0" y1="0" x2="1" y2="1">
  #|      <stop offset="0" stop-color="#6C63FF"/>
  #|      <stop offset="1" stop-color="#3FA7FF"/>
  #|    </linearGradient>
  #|  </defs>
  #|  <g id="layer-sky">
  #|    <rect id="sky" width="320" height="340" fill="url(#sky-g)"/>
  #|  </g>
  #|  <g id="layer-sun">
  #|    <circle id="sun" cx="244" cy="84" r="32" fill="url(#sun-g)"/>
  #|  </g>
  #|  <g id="layer-clouds" fill="#FFFFFF">
  #|    <path id="cloud-1" opacity="0.95" d="M52 96 a14 14 0 0 1 4 -27 a20 20 0 0 1 38 -4 a15 15 0 0 1 8 31 z"/>
  #|    <path id="cloud-2" opacity="0.85" d="M196 62 a10 10 0 0 1 3 -19 a14 14 0 0 1 27 -3 a11 11 0 0 1 5 22 z"/>
  #|    <path id="bird" fill="none" stroke="#2B2D42" stroke-width="2.5" stroke-linecap="round" stroke-linejoin="round" d="M130 142 q8 -9 16 0 q8 -9 16 0"/>
  #|  </g>
  #|  <g id="layer-hills-back">
  #|    <path id="hill-back" fill="#A8D5A2" d="M0 236 C50 196 110 190 170 222 S280 214 320 192 V400 H0 Z"/>
  #|  </g>
  #|  <g id="layer-hills-front">
  #|    <path id="hill-front" fill="url(#hill-g)" d="M0 276 C60 246 140 248 200 276 S290 266 320 254 V400 H0 Z"/>
  #|  </g>
  #|  <g id="layer-phone">
  #|    <g id="phone" transform="rotate(-6 66 245)">
  #|      <rect id="phone-body" x="36" y="190" width="60" height="110" rx="12" fill="#2B2D42"/>
  #|      <rect id="screen" x="41" y="198" width="50" height="94" rx="7" fill="url(#screen-g)"/>
  #|      <rect id="bar-1" x="48" y="208" width="28" height="5" rx="2.5" fill="#FFFFFF" fill-opacity="0.85"/>
  #|      <rect id="bar-2" x="48" y="218" width="18" height="5" rx="2.5" fill="#FFFFFF" fill-opacity="0.5"/>
  #|      <polyline id="chart" points="48,274 58,260 68,266 82,242" fill="none" stroke="#FFFFFF" stroke-width="3" stroke-linecap="round" stroke-linejoin="round"/>
  #|      <circle id="ping" cx="82" cy="242" r="4" fill="#FFC857"/>
  #|    </g>
  #|  </g>
  #|  <g id="layer-plant">
  #|    <path id="stem" fill="none" stroke="#2E8B57" stroke-width="5" stroke-linecap="round" d="M160 300 C158 264 166 236 160 204"/>
  #|    <path id="leaf-1" fill="#3FA46A" d="M160 252 q-36 -4 -46 -36 q34 -4 46 36 z"/>
  #|    <path id="leaf-2" fill="#56B97C" d="M160 232 q36 -4 46 -36 q-34 -4 -46 36 z"/>
  #|    <path id="leaf-3" fill="#3FA46A" d="M160 204 q-16 -22 0 -46 q16 24 0 46 z"/>
  #|    <path id="pot" fill="#E07A5F" d="M139 304 h42 l-6 30 h-30 z"/>
  #|    <rect id="pot-rim" x="134" y="296" width="52" height="10" rx="4" fill="#C8553D"/>
  #|    <polygon id="spark-1" fill="#FFFFFF" points="270,150 273,159 282,162 273,165 270,174 267,165 258,162 267,159"/>
  #|    <polygon id="spark-2" fill="#FFFFFF" fill-opacity="0.8" points="104,150 106,156 112,158 106,160 104,166 102,160 96,158 102,156"/>
  #|  </g>
  #|</svg>

///|
/// Handles of the onboarding screen, for tests and for driving it from an
/// app.
pub struct Onboarding {
  svg : @MotionSvg.Svg
  headline : @Motion.Node
  subtitle : @Motion.Node
  scroll : @Motion.NumberInput
}

///|
/// Each parallax layer's id and how far it travels when `scroll` goes 0 to
/// 1: farther layers move less.
pub let parallax : Array[(String, (Double, Double))] = [
  ("layer-sun", (0.0, -6.0)),
  ("layer-clouds", (-26.0, -12.0)),
  ("layer-hills-back", (0.0, -22.0)),
  ("layer-hills-front", (0.0, -40.0)),
  ("layer-phone", (0.0, -52.0)),
  ("layer-plant", (0.0, -64.0)),
]

///|
/// An onboarding screen: an inline SVG illustration (sky, sun, clouds,
/// hills, a phone and a plant) whose parts spring in one after another, a
/// headline that fades and slides up, and a `scroll` input that parallaxes
/// the layers.
pub fn onboarding() -> (@Motion.Scene, Onboarding) {
  let s = @Motion.scene(width=320, height=520, background=@Motion.hex(0xFFF8EE))
  let svg = @MotionSvg.import_svg(
    s,
    illustration,
    name="illustration",
    clip=true,
  )
  let pop = @Motion.spring(duration=0.5, bounce=0.4)
  let soft = @Motion.spring(duration=0.7, bounce=0.12)
  let grow = (id : String) => svg.node(id).scale.to(1.0, from=0.0, ease=pop)
  let rise = (id : String, dy : Double) => {
    let (x, y) = svg.home(id)
    svg.node(id).position.to((x, y), from=(x, y + dy), ease=soft)
  }
  let glide = (id : String, dx : Double) => {
    let (x, y) = svg.home(id)
    svg.node(id).position.to((x, y), from=(x + dx, y), ease=soft)
  }
  let fade = (id : String) => svg.node(id).opacity.to(1.0, from=0.0, dur=0.35)
  let headline = s.text(
    "Grow at your own pace",
    name="headline",
    size=25,
    weight=700,
    color=@Motion.hex(0x2B2D42),
    at=(160, 388),
    opacity=0,
  )
  let subtitle = s.text(
    "Tiny habits, gently tracked.",
    name="subtitle",
    size=15,
    color=@Motion.hex(0x6B6F80),
    at=(160, 424),
    opacity=0,
  )
  let dots = [0, 1, 2].map(i => {
    s.circle(
      name="dot-\{i}",
      radius=4,
      at=(148.0 + 12.0 * i.to_double(), 470),
      fill=Solid(
        if i == 0 {
          @Motion.hex(0x3FA46A)
        } else {
          @Motion.hex(0xD9D3C7)
        },
      ),
    )
  })
  s.play(
    @Motion.stagger(
      [
        grow("sun"),
        glide("cloud-1", -90.0),
        glide("cloud-2", 90.0),
        glide("bird", -120.0),
        rise("hill-back", 70.0),
        rise("hill-front", 90.0),
        @Motion.par([rise("phone", 90.0), fade("phone")]),
        grow("pot"),
        grow("pot-rim"),
        svg.node("stem").trim_end.to(1.0, from=0.0, dur=0.6, ease=Out),
        grow("leaf-1"),
        grow("leaf-2"),
        grow("leaf-3"),
        grow("spark-1"),
        grow("spark-2"),
      ],
      each=0.09,
    ),
  )
  s.play(
    @Motion.par([
      headline.opacity.to(1.0, from=0.0, dur=0.45),
      headline.position.to((160.0, 388.0), from=(160.0, 416.0), ease=soft),
    ]).delay(0.9),
  )
  s.play(
    @Motion.par([
      subtitle.opacity.to(1.0, from=0.0, dur=0.45),
      subtitle.position.to((160.0, 424.0), from=(160.0, 446.0), ease=soft),
    ]).delay(1.05),
  )
  s.play(
    @Motion.stagger(
      dots.map(d => d.scale.to(1.0, from=0.0, ease=pop)),
      each=0.08,
    ).delay(1.2),
  )
  let scroll = s.number(
    "scroll",
    smooth=@Motion.spring(duration=0.5, bounce=0.1),
  )
  for entry in parallax {
    let (id, (dx, dy)) = entry
    let (x, y) = svg.home(id)
    s.drive(scroll, svg.node(id).position, (x, y), (x + dx, y + dy))
  }
  (s.build(), { svg, headline, subtitle, scroll, })
}

///|
/// Scrolls down and back up after the entrance has played.
pub fn onboarding_script(scroll : @Motion.NumberInput) -> Array[@Motion.Event] {
  [@Motion.at(2.6, scroll.set(1.0)), @Motion.at(4.4, scroll.set(0.0))]
}

///|
fn onboarding_example() -> Example {
  let (scene, handles) = onboarding()
  {
    name: "onboarding",
    about: "svg illustration springs in, a scroll input parallaxes its layers",
    scene,
    script: onboarding_script(handles.scroll),
    cycle: 6.2,
  }
}
