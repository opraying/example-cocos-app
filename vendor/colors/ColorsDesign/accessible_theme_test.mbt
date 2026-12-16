///|
test "solve_for_contrast hits WCAG targets across wildly different hues (yellow vs blue)" {
  let white = @Colors.Color::rgb(r=255, g=255, b=255).to_rgba()
  let yellow = @Colors.Color::rgb(r=250, g=204, b=21).to_rgba()
  let indigo = @Colors.Color::rgb(r=99, g=91, b=255).to_rgba()
  let emerald = @Colors.Color::rgb(r=16, g=185, b=129).to_rgba()

  for seed in [yellow, indigo, emerald] {
    let aa = @ColorsDesign.solve_for_contrast(seed, white, 4.5)
    let aaa = @ColorsDesign.solve_for_contrast(seed, white, 7.0)
    assert_true(@ColorsDesign.wcag_contrast(aa, white) >= 4.45)
    assert_true(@ColorsDesign.wcag_contrast(aaa, white) >= 6.95)
  }
}

///|
test "generate_accessible_scale produces uniform perceptual lightness across hues" {
  let white = @Colors.Color::rgb(r=255, g=255, b=255).to_rgba()
  let yellow_scale = @ColorsDesign.generate_accessible_scale(
    @Colors.Color::rgb(r=234, g=179, b=8).to_rgba(),
    white,
    name="yellow",
  )
  let blue_scale = @ColorsDesign.generate_accessible_scale(
    @Colors.Color::rgb(r=59, g=130, b=246).to_rgba(),
    white,
    name="blue",
  )
  assert_eq(yellow_scale.steps.length(), 10)
  // Step 500 (index 5) targets 4.55:1 AA on both yellow and blue!
  assert_true(yellow_scale.steps[5].wcag_vs_bg >= 4.5)
  assert_true(blue_scale.steps[5].wcag_vs_bg >= 4.5)
  // Perceptual CIELAB L* at step 500 should be very close across yellow and blue
  assert_true(
    (yellow_scale.steps[5].lab_l - blue_scale.steps[5].lab_l).abs() < 6.0,
  )
}

///|
test "generate_surface_scheme passes all WCAG audits in both light and dark modes" {
  let stripe_indigo = @Colors.Color::rgb(r=99, g=91, b=255)
  let light_scheme = @ColorsDesign.generate_surface_scheme(
    @ColorsDesign.ThemeSeed::light(accent=stripe_indigo),
  )
  let dark_scheme = @ColorsDesign.generate_surface_scheme(
    @ColorsDesign.ThemeSeed::dark(accent=stripe_indigo),
  )

  for entry in light_scheme.audit() {
    assert_true(entry.passed)
  }
  for entry in dark_scheme.audit() {
    assert_true(entry.passed)
  }
}

///|
test "hsl_naive_scale and contrast_matrix dimensions" {
  let seed = @Colors.Color::rgb(r=99, g=91, b=255).to_rgba()
  let naive = @ColorsDesign.hsl_naive_scale(seed, steps=10)
  assert_eq(naive.length(), 10)
  let mat = @ColorsDesign.contrast_matrix(naive)
  assert_eq(mat.length(), 10)
  assert_eq(mat[0].length(), 10)
  assert_true((mat[0][0] - 1.0).abs() < 1.0e-6)
}

///|
fn fill_hex(hex : String) -> @Colors.Color {
  @Colors.Color::parse(hex).unwrap()
}

///|
let fill_white : @Colors.Color = @Colors.Color::rgb(r=255, g=255, b=255)

///|
test "pick_on_fill keeps white text on saturated green, teal, and cyan fills" {
  // WCAG 2.1 alone rates black higher on every one of these (white is below
  // 4.5:1), which is the black-on-green button bug.
  for
    hex in [
      "#16a34a", "#059669", "#22c55e", "#10b981", "#0d9488", "#06b6d4", "#15803d",
    ] {
    let c = fill_hex(hex)
    assert_false(@ColorsDesign.prefers_dark_on_fill(c.to_rgba()))
    assert_eq(@ColorsDesign.pick_on_fill(c), fill_white)
  }
}

///|
test "pick_on_fill keeps white text on blue, violet, red, and deep orange fills" {
  for
    hex in [
      "#2563eb", "#635bff", "#7c3aed", "#a78bfa", "#e11d48", "#dc2626", "#ea580c",
      "#d97706", "#f97316", "#3d63d1",
    ] {
    assert_eq(@ColorsDesign.pick_on_fill(fill_hex(hex)), fill_white)
  }
}

///|
test "pick_on_fill uses dark ink only on genuinely light fills" {
  for
    hex in [
      "#facc15", "#fde047", "#f59e0b", "#84cc16", "#4ade80", "#22d3ee", "#ffffff",
      "#e2e8f0",
    ] {
    let c = fill_hex(hex)
    assert_true(
      c.to_rgba().to_oklch().l >= @ColorsDesign.on_fill_dark_text_min_oklch_l,
    )
    assert_true(@ColorsDesign.prefers_dark_on_fill(c.to_rgba()))
    assert_true(@ColorsDesign.pick_on_fill(c) != fill_white)
  }
}

///|
test "solve_fill_pair darkens a bright fill instead of swapping to black text" {
  for
    hex in [
      "#16a34a", "#059669", "#22c55e", "#10b981", "#06b6d4", "#38bdf8", "#f97316",
      "#d97706", "#a78bfa", "#7ea8ff",
    ] {
    let seed = fill_hex(hex)
    let p = @ColorsDesign.solve_fill_pair(seed)
    assert_eq(p.on, fill_white)
    assert_true(p.adjusted)
    let fill = p.fill.to_rgba()
    assert_true(@ColorsDesign.wcag_contrast(p.on.to_rgba(), fill) >= 4.5)
    assert_true(
      @ColorsDesign.contrast_apca(text=p.on.to_rgba(), bg=fill).abs() >= 60.0,
    )
    // Smallest sufficient move: still the same hue family, only a little darker.
    let a = seed.to_rgba().to_oklch()
    let b = fill.to_oklch()
    assert_true(b.l < a.l)
    assert_true(a.l - b.l < 22.0)
    assert_true(b.l > 50.0)
    let dh = (a.h - b.h).abs()
    assert_true(dh < 12.0 || dh > 348.0)
    assert_true(@ColorsDesign.wcag_contrast(p.on.to_rgba(), fill) < 4.7)
  }
}

///|
test "solve_fill_pair leaves already-readable fills untouched" {
  for hex in ["#2563eb", "#635bff", "#7c3aed", "#e11d48", "#15803d", "#facc15"] {
    let seed = fill_hex(hex)
    let p = @ColorsDesign.solve_fill_pair(seed)
    assert_false(p.adjusted)
    assert_eq(p.fill, seed)
  }
}

///|
test "solve_fill_pair honors stricter and softer floors" {
  let green = fill_hex("#22c55e")
  let soft = @ColorsDesign.solve_fill_pair(green, min_ratio=3.0, min_apca=45.0)
  let aa = @ColorsDesign.solve_fill_pair(green)
  let aaa = @ColorsDesign.solve_fill_pair(green, min_ratio=7.0, min_apca=75.0)
  for p in [soft, aa, aaa] {
    assert_eq(p.on, fill_white)
  }
  let l = fn(p : @ColorsDesign.FillPair) { p.fill.to_rgba().to_oklch().l }
  assert_true(l(soft) > l(aa) && l(aa) > l(aaa))
  assert_true(
    @ColorsDesign.wcag_contrast(fill_white.to_rgba(), aaa.fill.to_rgba()) >= 7.0,
  )
  // Dark text on a light fill moves the fill lighter, never the text.
  let amber = @ColorsDesign.solve_fill_pair(
    fill_hex("#f59e0b"),
    min_ratio=7.0,
    min_apca=75.0,
  )
  assert_true(amber.on != fill_white)
  assert_true(amber.adjusted)
  assert_true(
    amber.fill.to_rgba().to_oklch().l >
    fill_hex("#f59e0b").to_rgba().to_oklch().l,
  )
}

///|
test "generate_surface_scheme gives green, teal, orange, and violet accents white button text" {
  for
    hex in [
      "#16a34a", "#059669", "#22c55e", "#0d9488", "#06b6d4", "#f97316", "#7c3aed",
      "#635bff",
    ] {
    let accent = fill_hex(hex)
    for
      seed in [
        @ColorsDesign.ThemeSeed::light(accent~),
        @ColorsDesign.ThemeSeed::dark(accent~),
      ] {
      let s = @ColorsDesign.generate_surface_scheme(seed)
      assert_eq(s.on_accent, fill_white)
      assert_eq(s.on_button_primary, fill_white)
      assert_eq(s.button_primary, s.accent)
      // The raw hue survives in the seed; the fill is what buttons paint.
      assert_eq(s.seed.accent, accent)
      for e in s.audit() {
        assert_true(e.passed)
      }
      assert_true(
        @ColorsDesign.contrast_apca(
          text=s.on_accent.to_rgba(),
          bg=s.accent.to_rgba(),
        ).abs() >=
        60.0,
      )
    }
  }
}

///|
test "generate_surface_scheme solves the default semantic fills with white text" {
  let accent = fill_hex("#635bff")
  for
    seed in [
      @ColorsDesign.ThemeSeed::light(accent~),
      @ColorsDesign.ThemeSeed::dark(accent~),
    ] {
    let s = @ColorsDesign.generate_surface_scheme(seed)
    // success #16a34a / #22c55e, danger, info: white text in both modes.
    assert_eq(s.on_success, fill_white)
    assert_eq(s.on_danger, fill_white)
    for
      pair in [
        (s.on_success, s.success),
        (s.on_warning, s.warning),
        (s.on_danger, s.danger),
        (s.on_info, s.info),
      ] {
      let (on, fill) = pair
      assert_true(
        @ColorsDesign.wcag_contrast(on.to_rgba(), fill.to_rgba()) >= 4.5,
      )
    }
  }
  // Light warning (#d97706, deep orange) keeps white text; dark warning
  // (#f59e0b, bright amber) is light enough for dark ink.
  let light = @ColorsDesign.generate_surface_scheme(
    @ColorsDesign.ThemeSeed::light(accent~),
  )
  let dark = @ColorsDesign.generate_surface_scheme(
    @ColorsDesign.ThemeSeed::dark(accent~),
  )
  assert_eq(light.on_warning, fill_white)
  assert_true(dark.on_warning != fill_white)
  assert_eq(dark.warning, fill_hex("#f59e0b"))
}

///|
test "generate_surface_scheme without enforce_wcag keeps the raw fill and still prefers white" {
  let accent = fill_hex("#22c55e")
  let s = @ColorsDesign.generate_surface_scheme(
    @ColorsDesign.ThemeSeed::light(accent~, enforce_wcag=false),
  )
  assert_eq(s.accent, accent)
  assert_eq(s.on_accent, fill_white)
  let yellow = @ColorsDesign.generate_surface_scheme(
    @ColorsDesign.ThemeSeed::light(accent=fill_hex("#facc15")),
  )
  assert_true(yellow.on_accent != fill_white)
  assert_eq(yellow.accent, fill_hex("#facc15"))
}
