///|
/// Orbit Defender pure wave/pixel helpers: the escalation tables
/// and the procedural texture buffer must stay sane without a GPU.
#cfg(target="native")
test "defender wave tables escalate monotonically" {
  assert_eq(defender_wave_budget(1), 8)
  assert_eq(defender_wave_budget(2), 11)
  assert_eq(defender_wave_budget(5), 20)
  assert_true(defender_spawn_interval(1) > defender_spawn_interval(5))
  assert_true(defender_wave_speed(3) > defender_wave_speed(1))
  assert_true(defender_spawn_interval(20) >= 0.55)
}

///|
#cfg(target="native")
test "defender pixel buffer stamps rects circles and clamps" {
  let buf = pix_new(10, 10)
  pix_rect(buf, 2, 2, 3, 2, @math.Color::rgb8(255, 0, 0))
  pix_circle(buf, 7, 7, 2, @math.white)
  pix_set(buf, -5, 99, @math.white) // out of bounds: ignored
  let bytes = pix_bytes(buf)
  assert_eq(bytes.length(), 400)
  let at = (x : Int32, y : Int32) => bytes[(y * 10 + x) * 4]
  assert_eq(at(2, 2).to_int(), 255) // red rect corner
  assert_eq(at(7, 2).to_int(), 0) // untouched stays transparent
  assert_eq(at(7, 7 + 2).to_int(), 255) // circle edge row (alpha of white)
}

///|
#cfg(target="native")
test "defender sprite textures have expected sizes and opaque bodies" {
  assert_eq(ship_pixels().length(), 48 * 36 * 4)
  assert_eq(drone_pixels().length(), 36 * 36 * 4)
  assert_eq(weaver_pixels().length(), 36 * 36 * 4)
  assert_eq(brute_pixels().length(), 52 * 52 * 4)
  assert_eq(bullet_pixels().length(), 18 * 8 * 4)
  // Ship nose (right-middle) is hull-opaque; corners transparent.
  let ship = ship_pixels()
  let alpha = (x : Int32, y : Int32) => ship[(y * 48 + x) * 4 + 3].to_int()
  assert_eq(alpha(46, 18), 255)
  assert_eq(alpha(47, 2), 0)
  // Brute center is opaque.
  let brute = brute_pixels()
  assert_eq(brute[(26 * 52 + 26) * 4 + 3].to_int(), 255)
}
