///|
/// The default for any state change: 0.2 s ease-out.
pub fn Curve::standard() -> Curve {
  Timing(duration=0.2, ease=Out, delay=0.0)
}

///|
/// 0.2 s ease-in-out, for containers whose size and position move together.
pub fn Curve::in_out() -> Curve {
  Timing(duration=0.2, ease=InOut, delay=0.0)
}

///|
/// 0.25 s ease-out, for larger blocks.
pub fn Curve::relaxed() -> Curve {
  Timing(duration=0.25, ease=Out, delay=0.0)
}

///|
/// Critically damped, response 0.5 s. The general-purpose spring.
pub fn Curve::smooth() -> Curve {
  Curve::bounce(response=0.5, bounce=0.0)
}

///|
/// Response 0.3 s, damping ratio 0.85. Small elements.
pub fn Curve::snappy() -> Curve {
  Curve::bounce(response=0.3, bounce=0.15)
}

///|
/// Response 0.5 s, damping ratio 0.7. Emphasis; the only preset with a
/// clearly visible overshoot.
pub fn Curve::bouncy() -> Curve {
  Curve::bounce(response=0.5, bounce=0.3)
}

///|
/// Critically damped, response 0.6 s.
pub fn Curve::gentle() -> Curve {
  Curve::bounce(response=0.6, bounce=0.0)
}

///|
/// Critically damped, response 0.15 s: settles a value a gesture was just
/// driving.
pub fn Curve::interactive() -> Curve {
  Curve::bounce(response=0.15, bounce=0.0)
}

///|
/// A critically damped spring (natural frequency 18.26 rad/s) compressed
/// into `seconds`: navigation, modals, reveals, soft enter and exit.
pub fn Curve::soft(seconds~ : Double = 0.3) -> Curve {
  Spring(
    spring=@MotionCore.Spring::new(stiffness=333.333, damping=36.515, mass=1.0),
    play_in=Some(seconds),
    delay=0.0,
  )
}

///|
/// A springy pop (damping ratio 0.66) compressed into `seconds`: menus,
/// press scale, selection ticks. Open with this, close with `soft` or
/// `standard`.
pub fn Curve::pop(seconds~ : Double = 0.3) -> Curve {
  Spring(
    spring=@MotionCore.Spring::new(stiffness=900.0, damping=88.0, mass=5.0),
    play_in=Some(seconds),
    delay=0.0,
  )
}

///|
/// Presets by name; the spring names match Tailwind's `ease-spring-*` tokens.
pub fn Curve::named(name : String) -> Curve? {
  match name {
    "none" | "instant" => Some(Instant)
    "standard" => Some(Curve::standard())
    "in-out" => Some(Curve::in_out())
    "relaxed" => Some(Curve::relaxed())
    "smooth" => Some(Curve::smooth())
    "snappy" => Some(Curve::snappy())
    "bouncy" => Some(Curve::bouncy())
    "gentle" => Some(Curve::gentle())
    "interactive" => Some(Curve::interactive())
    "soft" => Some(Curve::soft())
    "pop" => Some(Curve::pop())
    _ => None
  }
}
