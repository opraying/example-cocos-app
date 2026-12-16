///|
/// Plays clips one after another.
pub fn seq(clips : Array[Clip]) -> Clip {
  Seq(clips)
}

///|
/// Plays clips together.
pub fn par(clips : Array[Clip]) -> Clip {
  Par(clips)
}

///|
/// Plays clips together, each `each` seconds after the previous.
pub fn stagger(clips : Array[Clip], each~ : Double = 0.05) -> Clip {
  Stagger(clips, each)
}

///|
pub fn wait(seconds : Double) -> Clip {
  Wait(seconds)
}
