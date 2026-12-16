///|
test "spring physics: damping ratio, step response, and settle time" {
  // bouncy (157.9, 17.6, 1): ratio 0.70, overshoots then settles at 1.
  let ratio = @TailwindTokens.spring_damping_ratio(157.9, 17.6, 1.0)
  assert_true((ratio - 0.70).abs() < 0.01)
  assert_eq(@TailwindTokens.spring_position(157.9, 17.6, 1.0, 0.0), 0.0)
  let mut peak = 0.0
  for i in 0..<200 {
    let x = @TailwindTokens.spring_position(
      157.9,
      17.6,
      1.0,
      i.to_double() * 0.005,
    )
    if x > peak {
      peak = x
    }
  }
  assert_true(peak > 1.02 && peak < 1.08)
  let settle = @TailwindTokens.spring_settle_ms(157.9, 17.6, 1.0)
  assert_true(settle > 600.0 && settle < 1000.0)
  assert_true(
    (@TailwindTokens.spring_position(157.9, 17.6, 1.0, settle / 1000.0) - 1.0).abs() <
    0.002,
  )
  // Critically damped and overdamped springs never overshoot.
  for spring in [(157.9, 25.1, 1.0), (100.0, 60.0, 1.0)] {
    let (k, c, m) = spring
    for i in 0..<300 {
      let x = @TailwindTokens.spring_position(k, c, m, i.to_double() * 0.01)
      assert_true(x >= 0.0 && x <= 1.0005)
    }
    let end = @TailwindTokens.spring_settle_ms(k, c, m) / 1000.0
    assert_true(
      (@TailwindTokens.spring_position(k, c, m, end) - 1.0).abs() < 0.01,
    )
  }
  // Degenerate input does not divide by zero.
  assert_eq(@TailwindTokens.spring_position(0.0, 10.0, 1.0, 0.1), 1.0)
  assert_eq(@TailwindTokens.spring_settle_ms(100.0, 0.0, 1.0), 10000.0)
}

///|
test "spring_linear_easing_css samples the step response" {
  let css = @TailwindTokens.spring_linear_easing_css(157.9, 17.6, 1.0)
  assert_true(css.has_prefix("linear(0, "))
  assert_true(css.has_suffix(", 1)"))
  // An underdamped spring's easing overshoots 1.
  assert_true(css.contains("1.0"))
  let stops = css.split(",").collect().length()
  assert_eq(stops, 41)
  assert_eq(
    @TailwindTokens.spring_linear_easing_css(157.9, 25.1, 1.0, samples=8)
    .split(",")
    .collect()
    .length(),
    9,
  )
}

///|
test "DesignSystemSpec JSON round-trips springs" {
  let spec = @TailwindTokens.default_design_system().extend_spec(
    name="springy",
    tokens_patch={
      ..@TailwindTokens.DesignTokensPatch::empty(),
      springs: Some(
        Map([("bouncy", (210.5, 14.0, 1.5)), ("wobble", (90.0, 6.0, 1.0))]),
      ),
    },
  )
  let json = spec.to_json_str()
  assert_true(json.contains("\"springs\""))
  let back = @TailwindTokens.DesignSystemSpec::from_json_str(json).unwrap()
  assert_eq(back.tokens.springs["bouncy"], (210.5, 14.0, 1.5))
  assert_eq(back.tokens.springs["wobble"], (90.0, 6.0, 1.0))
  assert_eq(back.tokens.springs["snappy"], (438.6, 35.6, 1.0))
  assert_eq(back.tokens, spec.tokens)
  // Array form and invalid entries.
  let arr = @TailwindTokens.DesignSystemSpec::from_json_str(
    "{\"tokens\":{\"springs\":{\"a\":[120,10],\"b\":[120,10,2],\"bad\":{\"damping\":3}}}}",
  ).unwrap()
  assert_eq(arr.tokens.springs["a"], (120.0, 10.0, 1.0))
  assert_eq(arr.tokens.springs["b"], (120.0, 10.0, 2.0))
  assert_false(arr.tokens.springs.contains("bad"))
}

///|
test "semantic_family_palette mirrors the app shell's stock palettes" {
  let apple = @TailwindTokens.semantic_family_palette(
    @TailwindTokens.SemanticFamily::Apple,
    dark=false,
  )
  assert_eq(apple.canvas, 0xF8FAFCFFU)
  assert_eq(apple.accent, 0x2563EBFFU)
  assert_eq(apple.inactive_accent, 0x94A3B8FFU)
  let terminal = @TailwindTokens.semantic_family_palette(
    @TailwindTokens.SemanticFamily::Terminal,
    dark=false,
  )
  assert_eq(
    terminal,
    @TailwindTokens.semantic_family_palette(
      @TailwindTokens.SemanticFamily::Terminal,
      dark=true,
    ),
  )
  assert_eq(terminal.accent, 0x34D399FFU)
  assert_eq(terminal.on_accent, 0x09110DFFU)
  assert_eq(
    @TailwindTokens.SemanticFamily::parse(" Synth "),
    Some(@TailwindTokens.SemanticFamily::Synth),
  )
  assert_eq(@TailwindTokens.SemanticFamily::parse("nope"), None)
  assert_eq(
    @TailwindTokens.SemanticFamily::Synth.corner_curve(),
    @TailwindTokens.CornerCurve::Bevel,
  )
  let map = apple.to_token_map()
  // App-shell semantics: accent / primary are the fill, muted is text.
  assert_eq(map["accent"], 0x2563EBFFU)
  assert_eq(map["primary"], 0x2563EBFFU)
  assert_eq(map["muted"], 0x64748BFFU)
  assert_eq(map["elevated"], 0xE2E8F0FFU)
  assert_eq(map["secondary"], 0xF1F5F9FFU)
  assert_eq(map["inactive-accent"], 0x94A3B8FFU)
  assert_eq(
    apple.slots().length(),
    @TailwindTokens.semantic_slot_names().length(),
  )
  assert_eq(apple.with_slot("on-accent", 0x000000FFU).on_accent, 0x000000FFU)
  assert_eq(apple.with_slot("bogus", 0x000000FFU), apple)
}

///|
test "semantic_design_system: derived palette, JSON loads over a base, MoonBit source is complete" {
  let accent = @Colors.Color::parse("#16a34a").unwrap()
  let light = @ColorsDesign.generate_surface_scheme(
    @ColorsDesign.ThemeSeed::light(accent~),
  )
  let dark = @ColorsDesign.generate_surface_scheme(
    @ColorsDesign.ThemeSeed::dark(accent~),
  )
  let pal = @TailwindTokens.SemanticPalette::from_scheme(light)
  assert_eq(pal.on_accent, 0xFFFFFFFFU)
  let spec = @TailwindTokens.semantic_design_system(
    light_scheme=light,
    dark_scheme=dark,
    dark=@TailwindTokens.semantic_family_palette(
      @TailwindTokens.SemanticFamily::Terminal,
      dark=true,
    ),
    name="studio-green",
    tokens_patch={
      ..@TailwindTokens.DesignTokensPatch::empty(),
      spacing_unit: Some(5.0),
      corner_curve: Some(@TailwindTokens.CornerCurve::Bevel),
      springs: Some(Map([("bouncy", (200.0, 12.0, 1.0))])),
    },
  )
  assert_eq(spec.tokens.light["accent"], pal.accent)
  assert_eq(spec.tokens.light["on-accent"], 0xFFFFFFFFU)
  assert_eq(spec.tokens.light["muted"], pal.muted)
  assert_eq(spec.tokens.dark["accent"], 0x34D399FFU)
  assert_true(spec.tokens.light.contains("warning"))
  assert_true(spec.tokens.dark.contains("sidebar"))

  // JSON export carries no parts, so a consumer's base recipes survive.
  let json = spec.to_tokens_json_str()
  let base = @TailwindTokens.shadcn_design_system()
  let loaded = @TailwindTokens.DesignSystemSpec::from_json_str(json, base~).unwrap()
  assert_eq(loaded.name, "studio-green")
  assert_eq(loaded.parts, base.parts)
  assert_eq(loaded.tokens.light["accent"], pal.accent)
  assert_eq(loaded.tokens.spacing_unit, 5.0)
  assert_eq(loaded.tokens.corner_curve, @TailwindTokens.CornerCurve::Bevel)
  assert_eq(loaded.tokens.springs["bouncy"], (200.0, 12.0, 1.0))
  assert_eq(loaded.tokens.shadows, spec.tokens.shadows)
  assert_eq(loaded.tokens.text_scale, spec.tokens.text_scale)

  let src = spec.to_moonbit_source(fn_name="studio_green")
  assert_true(
    src.contains("pub fn studio_green() -> @style.DesignSystemSpec {"),
  )
  assert_true(src.contains("(\"on-accent\", 0xFFFFFFFFU),"))
  assert_true(src.contains("spacing_unit: Some(5.0),"))
  assert_true(src.contains("corner_curve: Some(@style.CornerCurve::Bevel),"))
  assert_true(src.contains("(\"bouncy\", (200.0, 12.0, 1.0)),"))
  assert_true(src.contains("@style.TextScaleEntry::new(12.0, 16.0)"))
  assert_true(
    src.contains(
      "@style.BoxShadowSpec::new(\n          dx=0.0,\n          dy=1.0,\n          blur=2.0,",
    ),
  )
  assert_false(src.contains("DesignTokensPatch::empty()"))
  assert_true(src.contains("name=\"studio-green\""))
  let direct = spec.to_moonbit_source(style_pkg="@TailwindTokens")
  assert_true(
    direct.contains("@TailwindTokens.default_design_system().extend_spec("),
  )
}
