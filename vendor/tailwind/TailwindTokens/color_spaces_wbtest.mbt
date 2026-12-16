///|
test "CSS Color 4 parsers via opraying/colors" {
  assert_true(parse_css_color("oklch(0.5 0.2 120)") is Some(_))
  assert_true(parse_css_color("oklch(0.5 0.2 120 / 50%)") is Some(_))
  assert_eq(parse_css_color("oklch(0.5 0.2 120 / bad)"), None)
  assert_eq(parse_css_color("oklch(0.5 0.2 120"), None)
  assert_eq(parse_css_color("oklch(0.5 0.2)"), None)
  assert_eq(parse_css_color("oklch(0.5 0.2 120 0.5 1)"), None)
  assert_true(parse_css_color("oklch(62.8% 0.258 29.23)") is Some(_))
  assert_true(parse_css_color("oklab(0.6 -0.1 0.1 / 0.5)") is Some(_))
  assert_true(parse_css_color("lab(50% 40 30)") is Some(_))
  assert_true(parse_css_color("lch(50% 40 120deg / 50%)") is Some(_))
  assert_true(parse_css_color("hwb(120 10% 20% / 0.8)") is Some(_))
  assert_eq(parse_css_color("hwb(120 60% 60%)"), Some(0x808080FFU))
  assert_true(parse_css_color("color(display-p3 1 0.5 0)") is Some(_))
}

///|
test "cache_key is independent of Map insertion order" {
  let m1 : Map[String, UInt32] = Map([])
  m1["alpha"] = 0x112233FFU
  m1["beta"] = 0x445566FFU
  m1["gamma"] = 0x778899FFU
  let m2 : Map[String, UInt32] = Map([])
  m2["gamma"] = 0x778899FFU
  m2["alpha"] = 0x112233FFU
  m2["beta"] = 0x445566FFU
  let d1 = default_design_system().extend_spec(name="ord", tokens_patch={
    ..DesignTokensPatch::empty(),
    light: Some(m1),
  })
  let d2 = default_design_system().extend_spec(name="ord", tokens_patch={
    ..DesignTokensPatch::empty(),
    light: Some(m2),
  })
  assert_eq(d1.cache_key(), d2.cache_key())
  let m3 : Map[String, UInt32] = Map([])
  m3["alpha"] = 0x112233FFU
  m3["beta"] = 0x445566FEU
  m3["gamma"] = 0x778899FFU
  let d3 = default_design_system().extend_spec(name="ord", tokens_patch={
    ..DesignTokensPatch::empty(),
    light: Some(m3),
  })
  assert_not_eq(d1.cache_key(), d3.cache_key())
}
