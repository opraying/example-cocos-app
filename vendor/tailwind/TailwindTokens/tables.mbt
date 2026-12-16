/// - **Overlay**: builder-values — Tailwind v4 default radius, weight, tracking, leading, breakpoint, container, blur, and aspect-ratio tables.

///|
/// Return the default Tailwind v4 border-radius scale in pixels (`1rem = 16px`).
pub fn radius_defaults() -> Array[(String, Double)] {
  [
    ("none", 0.0),
    ("xs", 2.0),
    ("sm", 4.0),
    ("md", 6.0),
    ("lg", 8.0),
    ("xl", 12.0),
    ("2xl", 16.0),
    ("3xl", 24.0),
    ("4xl", 32.0),
    ("full", 9999.0),
  ]
}

///|
/// Resolve a named font weight (`thin`..`black`) to its numeric CSS weight (`100`..`900`).
pub fn font_weight_value(name : StringView) -> Int32? {
  match name {
    "thin" => Some(100)
    "extralight" => Some(200)
    "light" => Some(300)
    "normal" => Some(400)
    "medium" => Some(500)
    "semibold" => Some(600)
    "bold" => Some(700)
    "extrabold" => Some(800)
    "black" => Some(900)
    _ => None
  }
}

///|
/// Resolve a named letter-spacing token (`tighter`..`widest`) to `em` units.
pub fn tracking_em(name : StringView) -> Double? {
  match name {
    "tighter" => Some(-0.05)
    "tight" => Some(-0.025)
    "normal" => Some(0.0)
    "wide" => Some(0.025)
    "wider" => Some(0.05)
    "widest" => Some(0.1)
    _ => None
  }
}

///|
/// Resolve a named line-height token (`none`..`loose`) to a unitless multiplier.
pub fn leading_multiple(name : StringView) -> Double? {
  match name {
    "none" => Some(1.0)
    "tight" => Some(1.25)
    "snug" => Some(1.375)
    "normal" => Some(1.5)
    "relaxed" => Some(1.625)
    "loose" => Some(2.0)
    _ => None
  }
}

///|
/// Resolve a responsive breakpoint name (`sm`..`2xl`) to its minimum width in pixels via the formally verified `TailwindKernel.breakpoint_milli` scale.
pub fn breakpoint_px(name : StringView) -> Double? {
  let code : Int32 = match name {
    "sm" => 1
    "md" => 2
    "lg" => 3
    "xl" => 4
    "2xl" => 5
    _ => return None
  }
  Some(@TailwindKernel.breakpoint_milli(code).to_double() / 1000.0)
}

///|
/// Resolve a Tailwind v4 container query breakpoint (`3xs`..`7xl`) to its minimum width in pixels via the formally verified `TailwindKernel.container_milli` scale.
pub fn container_px(name : StringView) -> Double? {
  let code : Int32 = match name {
    "3xs" => 1
    "2xs" => 2
    "xs" => 3
    "sm" => 4
    "md" => 5
    "lg" => 6
    "xl" => 7
    "2xl" => 8
    "3xl" => 9
    "4xl" => 10
    "5xl" => 11
    "6xl" => 12
    "7xl" => 13
    _ => return None
  }
  Some(@TailwindKernel.container_milli(code).to_double() / 1000.0)
}

///|
/// Resolve a blur scale token (`none`, `xs`..`3xl`, or `""` for bare `blur`) to pixels.
pub fn blur_px(name : StringView) -> Double? {
  match name {
    "none" => Some(0.0)
    "xs" => Some(4.0)
    "sm" => Some(8.0)
    "" => Some(8.0)
    "md" => Some(12.0)
    "lg" => Some(16.0)
    "xl" => Some(24.0)
    "2xl" => Some(40.0)
    "3xl" => Some(64.0)
    _ => None
  }
}

///|
/// Resolve a named aspect-ratio token (`square`, `video`) to its width/height ratio.
pub fn aspect_ratio_value(name : StringView) -> Double? {
  match name {
    "square" => Some(1.0)
    "video" => Some(16.0 / 9.0)
    _ => None
  }
}

///|
/// Resolve a Tailwind v4 `inset-shadow-*` scale token (`none`, `2xs`, `xs`, `sm`) to inset box-shadow layers.
pub fn inset_shadow_spec(name : StringView) -> Array[BoxShadowSpec]? {
  let c05 = 0x0000000DU
  match name {
    "none" => Some([])
    "2xs" =>
      Some([
        BoxShadowSpec::new(
          dx=0.0,
          dy=1.0,
          blur=0.0,
          spread=0.0,
          color=c05,
          inset=true,
        ),
      ])
    "xs" =>
      Some([
        BoxShadowSpec::new(
          dx=0.0,
          dy=1.0,
          blur=1.0,
          spread=0.0,
          color=c05,
          inset=true,
        ),
      ])
    "sm" =>
      Some([
        BoxShadowSpec::new(
          dx=0.0,
          dy=2.0,
          blur=4.0,
          spread=0.0,
          color=c05,
          inset=true,
        ),
      ])
    _ => None
  }
}

///|
/// Resolve a Tailwind v4 `ease-*` timing-function token to its CSS timing-function expression.
pub fn ease_timing_css(name : StringView) -> String? {
  match name {
    "linear" => Some("linear")
    "in" => Some("cubic-bezier(0.4, 0, 1, 1)")
    "out" => Some("cubic-bezier(0, 0, 0.2, 1)")
    "in-out" => Some("cubic-bezier(0.4, 0, 0.2, 1)")
    "initial" => Some("initial")
    _ => None
  }
}

///|
/// Resolve a Tailwind v4 `animate-*` token (`spin`, `ping`, `pulse`, `bounce`, `none`) to its CSS animation value.
pub fn animate_css(name : StringView) -> String? {
  match name {
    "spin" => Some("spin 1s linear infinite")
    "ping" => Some("ping 1s cubic-bezier(0, 0, 0.2, 1) infinite")
    "pulse" => Some("pulse 2s cubic-bezier(0.4, 0, 0.6, 1) infinite")
    "bounce" => Some("bounce 1s infinite")
    "none" => Some("none")
    _ => None
  }
}
