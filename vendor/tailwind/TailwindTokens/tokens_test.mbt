///|
test "font slots 0..22 round-trip" {
  let mut slot = 0
  while slot <= 22 {
    match @TailwindTokens.font_slot_info(slot) {
      None => fail("missing face for \{slot}")
      Some(face) => {
        let px = face.px.to_int()
        match @TailwindTokens.font_slot_for_weight(px, face.weight, face.mono) {
          None => fail("no slot for \{px}px weight \{face.weight}")
          Some(got) => assert_eq(got, slot)
        }
      }
    }
    slot = slot + 1
  }
}

///|
test "font slot table matches expected slots" {
  assert_eq(
    @TailwindTokens.font_slot_for(16, false, false),
    Some(@TailwindTokens.DEFAULT_FONT_SLOT),
  )
  assert_eq(@TailwindTokens.font_slot_for(14, false, false), Some(1))
  assert_eq(@TailwindTokens.font_slot_for(12, true, false), Some(7))
  assert_eq(@TailwindTokens.font_slot_for(16, true, false), Some(9))
  assert_eq(@TailwindTokens.font_slot_for(20, true, false), Some(11))
  assert_eq(@TailwindTokens.font_slot_for(54, false, false), Some(14))
  assert_eq(@TailwindTokens.font_slot_for(12, false, true), Some(16))
  assert_eq(@TailwindTokens.font_slot_for_weight(14, 500, false), Some(21))
  assert_eq(@TailwindTokens.font_slot_for_weight(14, 600, false), Some(22))
  assert_eq(@TailwindTokens.font_slot_for(13, false, false), None)
  assert_eq(@TailwindTokens.font_slot_info(23), None)
  assert_eq(
    @TailwindTokens.font_slot_info(2),
    Some({ px: 16.0, bold: false, mono: false, weight: 400, }),
  )
  assert_eq(
    @TailwindTokens.font_slot_info(18),
    Some({ px: 16.0, bold: false, mono: true, weight: 400, }),
  )
}

///|
test "spacing, text scale, and static v4 tables" {
  assert_eq(@TailwindTokens.spacing_px("0"), Some(0.0))
  assert_eq(@TailwindTokens.spacing_px("px"), Some(1.0))
  assert_eq(@TailwindTokens.spacing_px("4"), Some(16.0))
  assert_eq(@TailwindTokens.spacing_px("96"), Some(384.0))
  assert_eq(@TailwindTokens.spacing_px("7.5"), None)
  let defs = @TailwindTokens.spacing_defaults()
  assert_eq(defs.length(), 35)
  assert_eq(defs[9], ("4", 16.0))
  assert_eq(@TailwindTokens.text_size_px("xs"), Some(12.0))
  assert_eq(@TailwindTokens.text_size_px("3xl"), Some(30.0))
  assert_eq(@TailwindTokens.text_size_px("5xl"), Some(54.0))
  assert_eq(@TailwindTokens.text_size_px("9xl"), Some(128.0))
  assert_eq(@TailwindTokens.text_size_px("huge"), None)
  assert_eq(@TailwindTokens.text_scale_entry("xs"), Some((12.0, 16.0)))
  assert_eq(@TailwindTokens.text_scale_entry("5xl"), Some((48.0, 48.0)))
  assert_eq(@TailwindTokens.breakpoint_px("sm"), Some(640.0))
  assert_eq(@TailwindTokens.container_px("xl"), Some(576.0))
  assert_eq(@TailwindTokens.font_weight_value("semibold"), Some(600))
  assert_eq(@TailwindTokens.leading_multiple("loose"), Some(2.0))
  assert_eq(@TailwindTokens.tracking_em("tight"), Some(-0.025))
  assert_eq(@TailwindTokens.blur_px("md"), Some(12.0))
  assert_eq(@TailwindTokens.aspect_ratio_value("square"), Some(1.0))
  assert_eq(@TailwindTokens.radius_defaults().length(), 10)
}

///|
test "palette v3 vs v4 RGB lookup and RgbaColor CSS parser" {
  assert_eq(@TailwindTokens.palette_rgb("white"), Some(0xFFFFFFU))
  assert_eq(@TailwindTokens.palette_rgb("black"), Some(0x000000U))
  assert_eq(@TailwindTokens.palette_rgb("transparent"), None)
  assert_eq(@TailwindTokens.palette_rgb("slate-900"), Some(0x0F172AU))
  assert_eq(@TailwindTokens.palette_rgb("blue-500"), Some(0x3B82F6U))
  assert_eq(@TailwindTokens.palette_rgb("lime-500"), None)
  // Official Tailwind v4.3.2 OKLCH gamut-mapped sRGB values
  assert_eq(@TailwindTokens.palette_v4_rgb("lime-500"), Some(0x7CCF00U))
  assert_eq(@TailwindTokens.palette_v4_rgb("neutral-900"), Some(0x171717U))
  assert_eq(@TailwindTokens.palette_v4_rgb("stone-500"), Some(0x79716BU))
  assert_eq(@TailwindTokens.palette_v4_rgb("blue-600"), Some(0x155DFCU))
  assert_eq(@TailwindTokens.palette_v4_rgb("red-500"), Some(0xFB2C36U))
  assert_eq(@TailwindTokens.palette_v4_rgb("slate-900"), Some(0x0F172BU))
  assert_eq(@TailwindTokens.inset_shadow_spec("sm").unwrap().length(), 1)
  assert_eq(
    @TailwindTokens.ease_timing_css("in-out"),
    Some("cubic-bezier(0.4, 0, 0.2, 1)"),
  )
  assert_eq(
    @TailwindTokens.animate_css("spin"),
    Some("spin 1s linear infinite"),
  )

  // Verify all 242 official Tailwind v4.3.2 palette colors (22 families x 11 stops) are populated
  let families = [
    "slate", "gray", "zinc", "neutral", "stone", "red", "orange", "amber", "yellow",
    "lime", "green", "emerald", "teal", "cyan", "sky", "blue", "indigo", "violet",
    "purple", "fuchsia", "pink", "rose",
  ]
  let shades = [
    "50", "100", "200", "300", "400", "500", "600", "700", "800", "900", "950",
  ]
  let mut count = 0
  for fam in families {
    for sh in shades {
      if @TailwindTokens.palette_v4_rgb("\{fam}-\{sh}") is None {
        fail("missing v4 palette entry: \{fam}-\{sh}")
      }
      count = count + 1
    }
  }
  assert_eq(count, 242)

  assert_eq(
    @TailwindTokens.RgbaColor::parse("#f0a"),
    Some(@TailwindTokens.RgbaColor::rgba(255, 0, 170)),
  )
  assert_eq(
    @TailwindTokens.RgbaColor::parse("#1e293b80"),
    Some(@TailwindTokens.RgbaColor::rgba(0x1E, 0x29, 0x3B, a=0x80)),
  )
  assert_eq(
    @TailwindTokens.RgbaColor::parse("rgb(37, 99, 235)"),
    Some(@TailwindTokens.RgbaColor::rgba(37, 99, 235)),
  )
  assert_eq(
    @TailwindTokens.RgbaColor::parse("rgba(255, 0, 0, 0.5)"),
    Some(@TailwindTokens.RgbaColor::rgba(255, 0, 0, a=128)),
  )
  assert_eq(
    @TailwindTokens.RgbaColor::parse("hsl(0, 100%, 50%)"),
    Some(@TailwindTokens.RgbaColor::rgba(255, 0, 0)),
  )
  assert_eq(@TailwindTokens.RgbaColor::rgba(37, 99, 235).to_hex(), "#2563eb")
}

///|
test "neutral effect types and DesignSystemSpec presets and JSON round-trip" {
  let lin = @TailwindTokens.LinearGradientSpec::new(90.0, [
    @TailwindTokens.GradientStop::new(0xFF0000FFU, 0.0),
    @TailwindTokens.GradientStop::new(0x0000FFFFU, 1.0),
  ])
  assert_true(lin.to_css().contains("linear-gradient(90deg"))
  let rad = @TailwindTokens.RadialGradientSpec::new([
    @TailwindTokens.GradientStop::new(0xFF0000FFU, 0.0),
    @TailwindTokens.GradientStop::new(0x00000000U, 1.0),
  ])
  assert_true(rad.to_css().contains("radial-gradient("))

  let f = @TailwindTokens.FilterSpec::default()
  assert_true(f.is_empty())
  f.blur_px = Some(8.0)
  f.brightness = Some(1.1)
  assert_eq(f.to_css(), "blur(8px) brightness(1.1)")

  let tr = @TailwindTokens.TransitionSpec::new(duration_ms=200.0, delay_ms=50.0)
  assert_eq(tr.total_seconds(), 0.25)

  let ds = @TailwindTokens.default_design_system()
  let sh = @TailwindTokens.shadcn_design_system()
  let eb = @TailwindTokens.eightbit_design_system()
  assert_eq(ds.name, "default")
  assert_eq(sh.name, "shadcn")
  assert_eq(eb.name, "8bit")

  let json_str = "{\"name\":\"custom-ds\",\"tokens\":{\"spacingUnit\":6,\"cornerCurve\":\"square\",\"light\":{\"accent\":\"#ff3366\"}},\"parts\":{\"card.title\":\"text-2xl\"}}"
  let parsed = match @TailwindTokens.DesignSystemSpec::from_json_str(json_str) {
    Some(s) => s
    None => fail("expected valid DesignSystemSpec JSON")
  }
  assert_eq(parsed.name, "custom-ds")
  assert_eq(parsed.tokens.spacing_unit, 6.0)
  assert_eq(parsed.tokens.corner_curve, @TailwindTokens.CornerCurve::Square)
  assert_eq(parsed.resolve_color("accent", dark=false), Some(0xFF3366FFU))
  let rt = @TailwindTokens.DesignSystemSpec::from_json_str(parsed.to_json_str())
  assert_true(rt is Some(_))
  assert_eq(rt.unwrap().name, "custom-ds")
  assert_eq(rt.unwrap().tokens.spacing_unit, 6.0)
  assert_eq(parsed.cache_key(), rt.unwrap().cache_key())
  assert_true(
    eb.to_css_variables_stylesheet().contains("--corner-curve: square;"),
  )
}

///|
test "Show implementations format core value types cleanly" {
  let c = @TailwindTokens.RgbaColor::rgba(37, 99, 235)
  assert_eq("\{c}", "rgb(37, 99, 235)")
  let l = @TailwindTokens.CssLength::Points(16.0)
  assert_eq("\{l}", "16px")
  let sh = @TailwindTokens.BoxShadowSpec::new(dx=2.0, dy=2.0, color=0x000000FFU)
  assert_true("\{sh}".contains("2px 2px"))
  let cr = @TailwindTokens.CornerRadiiSpec::all(8.0)
  assert_eq("\{cr}", "8px")
  let g = @TailwindTokens.GradientSpec::new(
    @TailwindTokens.GradientKindSpec::Linear(90.0),
    [@TailwindTokens.GradientStop::new(0xFF0000FFU, 0.0)],
  )
  assert_true("\{g}".contains("linear-gradient("))
  let f = @TailwindTokens.FilterSpec::default()
  assert_eq("\{f}", "none")
  let op = @TailwindTokens.TransformOp::RotateDeg(45.0)
  assert_eq("\{op}", "rotate(45deg)")
  let ts = @TailwindTokens.TransformSpec::default()
  assert_eq("\{ts}", "none")
  let tr = @TailwindTokens.TransitionSpec::new(duration_ms=150.0)
  assert_true("\{tr}".contains("150ms"))
  let ds = @TailwindTokens.default_design_system()
  assert_true("\{ds}".contains("default"))
}

///|
test "CSS Color 4 spaces, named colors, and DesignSystemSpec cache_key with durations and springs" {
  // CSS named colors
  assert_eq(@TailwindTokens.parse_css_color("rebeccapurple"), Some(0x663399FFU))
  assert_eq(
    @TailwindTokens.parse_css_color("cornflowerblue"),
    Some(0x6495EDFFU),
  )
  assert_eq(@TailwindTokens.parse_css_color("crimson"), Some(0xDC143CFFU))
  assert_eq(@TailwindTokens.parse_css_color("gold"), Some(0xFFD700FFU))
  assert_eq(@TailwindTokens.parse_css_color("navy"), Some(0x000080FFU))
  assert_eq(@TailwindTokens.parse_css_color("teal"), Some(0x008080FFU))
  assert_eq(@TailwindTokens.parse_css_color("coral"), Some(0xFF7F50FFU))
  assert_eq(@TailwindTokens.parse_css_color("indigo"), Some(0x4B0082FFU))

  // oklch / oklab / lab / lch / hwb / color-mix
  assert_true(
    @TailwindTokens.parse_css_color("oklch(0.623 0.214 259.815)") is Some(_),
  )
  assert_true(
    @TailwindTokens.parse_css_color("oklch(70% 0.15 180 / 50%)") is Some(_),
  )
  assert_true(@TailwindTokens.parse_css_color("oklab(0.6 -0.1 0.1)") is Some(_))
  assert_true(@TailwindTokens.parse_css_color("lab(50% 40 59.5)") is Some(_))
  assert_true(@TailwindTokens.parse_css_color("lch(52.2% 72.2 50)") is Some(_))
  assert_true(@TailwindTokens.parse_css_color("hwb(120 10% 20%)") is Some(_))
  assert_true(
    @TailwindTokens.parse_css_color("color-mix(in oklab, red 50%, blue)")
    is Some(_),
  )
  assert_true(
    @TailwindTokens.parse_css_color("color-mix(in srgb, #ff0000 50%, #0000ff)")
    is Some(_),
  )

  // DesignSystemSpec::cache_key memoization + sensitivity to durations & springs
  let base = @TailwindTokens.default_design_system()
  let k1 = base.cache_key()
  let k2 = base.cache_key()
  assert_eq(k1, k2)
  let with_dur = base.extend_spec(tokens_patch={
    ..@TailwindTokens.DesignTokensPatch::empty(),
    durations: Some(Map([("normal", 300.0)])),
  })
  assert_not_eq(base.cache_key(), with_dur.cache_key())
  let with_spring = base.extend_spec(tokens_patch={
    ..@TailwindTokens.DesignTokensPatch::empty(),
    springs: Some(Map([("bouncy", (420.0, 18.0, 1.0))])),
  })
  assert_not_eq(base.cache_key(), with_spring.cache_key())
  assert_not_eq(with_dur.cache_key(), with_spring.cache_key())
}

///|
test "TailwindTokens 0.3.1 flat palette tables and memoized preset singletons" {
  // All 19 v3 families x 11 shades = 209 entries
  let v3_families = [
    "slate", "gray", "zinc", "red", "orange", "amber", "yellow", "green", "emerald",
    "teal", "cyan", "sky", "blue", "indigo", "violet", "purple", "fuchsia", "pink",
    "rose",
  ]
  let shades = [
    "50", "100", "200", "300", "400", "500", "600", "700", "800", "900", "950",
  ]
  let mut v3_count = 0
  for fam in v3_families {
    for sh in shades {
      if @TailwindTokens.palette_rgb("\{fam}-\{sh}") is None {
        fail("missing v3 palette entry: \{fam}-\{sh}")
      }
      v3_count = v3_count + 1
    }
  }
  assert_eq(v3_count, 209)
  assert_eq(@TailwindTokens.palette_rgb("slate-50"), Some(0xF8FAFCU))
  assert_eq(@TailwindTokens.palette_rgb("rose-950"), Some(0x4C0519U))
  assert_eq(@TailwindTokens.palette_rgb("neutral-500"), None)
  assert_eq(@TailwindTokens.palette_rgb("-500"), None)
  assert_eq(@TailwindTokens.palette_rgb("slate-999"), None)
  assert_eq(@TailwindTokens.palette_v4_rgb("slate-50"), Some(0xF8FAFCU))
  assert_eq(@TailwindTokens.palette_v4_rgb("rose-950"), Some(0x4D0218U))
  assert_eq(@TailwindTokens.palette_v4_rgb("unknown-500"), None)

  // Memoized preset singletons return identical instances and pre-populated cache keys
  let d1 = @TailwindTokens.default_design_system()
  let d2 = @TailwindTokens.default_design_system()
  assert_true(physical_equal(d1, d2))
  assert_eq(d1.cache_key(), d2.cache_key())

  let s1 = @TailwindTokens.shadcn_design_system()
  let s2 = @TailwindTokens.shadcn_design_system()
  assert_true(physical_equal(s1, s2))
  assert_eq(s1.cache_key(), s2.cache_key())

  let e1 = @TailwindTokens.eightbit_design_system()
  let e2 = @TailwindTokens.eightbit_design_system()
  assert_true(physical_equal(e1, e2))
  assert_eq(e1.cache_key(), e2.cache_key())

  assert_not_eq(d1.cache_key(), s1.cache_key())
  assert_not_eq(d1.cache_key(), e1.cache_key())
  assert_not_eq(s1.cache_key(), e1.cache_key())
}

///|
test "DesignSystemSpec palette_fingerprint and fonts_fingerprint isolate color-only theme switches" {
  let base = @TailwindTokens.default_design_system()
  let p0 = base.palette_fingerprint()
  let f0 = base.fonts_fingerprint()
  assert_eq(p0.length(), 32)
  assert_eq(f0.length(), 32)
  // Memoized O(1) repeatability
  assert_eq(base.palette_fingerprint(), p0)
  assert_eq(base.fonts_fingerprint(), f0)

  // Color-only light/dark palette switch: palette changes, fonts stay identical
  let recolored = base.extend_spec(tokens_patch={
    ..@TailwindTokens.DesignTokensPatch::empty(),
    light: Some(Map([("accent", 0xFF3366FFU)])),
  })
  assert_not_eq(recolored.palette_fingerprint(), p0)
  assert_eq(recolored.fonts_fingerprint(), f0)

  let dark_recolored = base.extend_spec(tokens_patch={
    ..@TailwindTokens.DesignTokensPatch::empty(),
    dark: Some(Map([("surface", 0x101218FFU)])),
  })
  assert_not_eq(dark_recolored.palette_fingerprint(), p0)
  assert_eq(dark_recolored.fonts_fingerprint(), f0)

  // Font family change: fonts change, palette stays identical
  let custom_font = base.extend_spec(tokens_patch={
    ..@TailwindTokens.DesignTokensPatch::empty(),
    fonts: Some(Map([("sans", "Inter, system-ui, sans-serif")])),
  })
  assert_eq(custom_font.palette_fingerprint(), p0)
  assert_not_eq(custom_font.fonts_fingerprint(), f0)

  // Text scale change: fonts change, palette stays identical
  let custom_scale = base.extend_spec(tokens_patch={
    ..@TailwindTokens.DesignTokensPatch::empty(),
    text_scale: Some(
      Map([("base", @TailwindTokens.TextScaleEntry::new(17.0, 25.0))]),
    ),
  })
  assert_eq(custom_scale.palette_fingerprint(), p0)
  assert_not_eq(custom_scale.fonts_fingerprint(), f0)

  // Unrelated spacing/duration patch: neither palette nor fonts change
  let spacing_only = base.extend_spec(tokens_patch={
    ..@TailwindTokens.DesignTokensPatch::empty(),
    spacing_unit: Some(5.0),
    durations: Some(Map([("fast", 90.0)])),
  })
  assert_eq(spacing_only.palette_fingerprint(), p0)
  assert_eq(spacing_only.fonts_fingerprint(), f0)
}
