///|
/// Package-local helpers for the native demo builders, mirroring
/// the private `v`/`wv` Vec2 constructors in `Game` (private to
/// that package) and re-exporting the portable video fixture from
/// `Game` so `three_demo.mbt`/`video_demo.mbt` keep their original
/// contents after the move (see `moon.pkg` in `../Game`).

///|
fn v(x : Double, y : Double) -> @math.Vec2 {
  @math.Vec2(x, y)
}

///|
fn wv(x : Double, y : Double) -> @math.Vec2 {
  @math.Vec2(x, y)
}

///|
fn video_fixture_mp4() -> Bytes {
  @game.video_fixture_mp4()
}
