///|
test "generate_tailwind_theme produces full shadcn + oklch CSS variables" {
  let indigo = @Colors.Color::rgb(r=99, g=91, b=255)
  let spec = @TailwindTokens.generate_tailwind_theme(
    light_seed=@ColorsDesign.ThemeSeed::light(accent=indigo),
    dark_seed=@ColorsDesign.ThemeSeed::dark(accent=indigo),
    name="stripe-codex",
  )
  assert_eq(spec.name, "stripe-codex")
  assert_true(spec.tokens.light.contains("background"))
  assert_true(spec.tokens.light.contains("primary"))
  assert_true(spec.tokens.light.contains("sidebar-ring"))
  assert_true(spec.tokens.light.contains("chart-5"))
  assert_true(spec.tokens.dark.contains("destructive-foreground"))

  let css = spec.to_oklch_css_variables_stylesheet()
  assert_true(css.contains(":root {"))
  assert_true(css.contains(".dark, [data-theme=\"dark\"] {"))
  assert_true(css.contains("oklch("))
  assert_true(css.contains("--primary:"))
}

///|
test "scheme_to_codex_css_vars emits Codex desktop tokens" {
  let scheme = @ColorsDesign.generate_surface_scheme(
    @ColorsDesign.ThemeSeed::dark(accent=@Colors.Color::rgb(r=99, g=91, b=255)),
  )
  let vars = @TailwindTokens.scheme_to_codex_css_vars(scheme)
  assert_true(vars.contains("--color-background-surface"))
  assert_true(vars.contains("--color-background-surface-under"))
  assert_true(vars.contains("--color-text-foreground"))
  assert_true(vars.contains("--color-border-focus"))
}

///|
test "ContrastTarget parses keywords and exposes thresholds" {
  assert_eq(
    @TailwindTokens.ContrastTarget::parse("AAA"),
    @TailwindTokens.ContrastTarget::High,
  )
  assert_eq(
    @TailwindTokens.ContrastTarget::parse(" soft "),
    @TailwindTokens.ContrastTarget::Soft,
  )
  assert_eq(
    @TailwindTokens.ContrastTarget::parse("bogus"),
    @TailwindTokens.ContrastTarget::Standard,
  )
  assert_eq(@TailwindTokens.ContrastTarget::High.name(), "aaa")
  let std = @TailwindTokens.ContrastTarget::Standard.thresholds()
  assert_eq(std.body, 7.0)
  assert_eq(std.secondary, 4.5)
  assert_eq(std.ui, 3.0)
  assert_eq(@TailwindTokens.ContrastTarget::High.thresholds().on_fill, 7.0)
}

///|
test "apply_contrast_target passes every audited pair for every target" {
  let accents = [
    @Colors.Color::rgb(r=99, g=91, b=255),
    @Colors.Color::rgb(r=245, g=158, b=11),
    @Colors.Color::rgb(r=5, g=150, b=105),
  ]
  let targets = [
    @TailwindTokens.ContrastTarget::Soft,
    @TailwindTokens.ContrastTarget::Standard,
    @TailwindTokens.ContrastTarget::High,
  ]
  for accent in accents {
    for dark in [false, true] {
      let seed = if dark {
        @ColorsDesign.ThemeSeed::dark(accent~)
      } else {
        @ColorsDesign.ThemeSeed::light(
          accent~,
          warning=@Colors.Color::rgb(r=250, g=204, b=21),
        )
      }
      let scheme = @ColorsDesign.generate_surface_scheme(seed)
      for target in targets {
        let solved = @TailwindTokens.apply_contrast_target(scheme, target)
        for e in @TailwindTokens.audit_for_target(solved, target) {
          if !e.passed {
            fail(
              "\{target.name()} dark=\{dark}: \{e.pair} \{e.wcag} < \{e.required}",
            )
          }
        }
      }
    }
  }
}

///|
test "apply_contrast_target leaves raw (non-enforced) schemes untouched" {
  let seed = @ColorsDesign.ThemeSeed::light(
    accent=@Colors.Color::rgb(r=245, g=158, b=11),
    enforce_wcag=false,
  )
  let scheme = @ColorsDesign.generate_surface_scheme(seed)
  let high = @TailwindTokens.apply_contrast_target(
    scheme,
    @TailwindTokens.ContrastTarget::High,
  )
  assert_eq(high.text_accent, scheme.text_accent)
  assert_eq(high.accent, scheme.accent)
}

///|
test "ThemeShape radii follow radius style and scale" {
  let sharp = @TailwindTokens.ThemeShape::new(
    radius_style=@TailwindTokens.RadiusStyle::Sharp,
  )
  assert_eq(sharp.radii()["card"], 0.0)
  assert_eq(sharp.radii()["full"], 9999.0)
  let def = @TailwindTokens.ThemeShape::new()
  assert_eq(def.radii()["lg"], 8.0)
  let pill = @TailwindTokens.ThemeShape::new(
    radius_style=@TailwindTokens.RadiusStyle::Pill,
  )
  assert_eq(pill.radii()["control"], 9999.0)
  assert_eq(pill.radii()["card"], 20.0)
  let half = @TailwindTokens.ThemeShape::new(radius_scale=0.5)
  assert_eq(half.radii()["xl"], 6.0)
  assert_eq(
    @TailwindTokens.RadiusStyle::parse("PILL"),
    @TailwindTokens.RadiusStyle::Pill,
  )
}

///|
test "ThemeShape clamps inputs, sanitizes fonts, and scales shadows" {
  let s = @TailwindTokens.ThemeShape::new(
    spacing_unit=100.0,
    border_width=-3.0,
    shadow_strength=0.0,
    font_sans="x; } body { display:none",
  )
  assert_eq(s.spacing_unit, 12.0)
  assert_eq(s.border_width, 0.0)
  assert_false(s.font_sans.contains(";"))
  assert_false(s.font_sans.contains("{"))
  assert_eq(s.shadows()["md"].length(), 0)
  let strong = @TailwindTokens.ThemeShape::new(shadow_strength=2.0).shadows()
  assert_eq(strong["md"][0].color & 0xFFU, 0x34U)
  assert_eq(
    @TailwindTokens.ThemeShape::new(font_mono="  ").font_mono,
    @TailwindTokens.default_font_mono,
  )
}

///|
test "generate_tailwind_theme applies shape tokens and emits Tailwind v4 CSS" {
  let indigo = @Colors.Color::rgb(r=99, g=91, b=255)
  let plain = @TailwindTokens.generate_tailwind_theme(
    light_seed=@ColorsDesign.ThemeSeed::light(accent=indigo),
    dark_seed=@ColorsDesign.ThemeSeed::dark(accent=indigo),
  )
  // Without a shape the shadcn base tokens are kept.
  assert_eq(plain.tokens.spacing_unit, 4.0)
  assert_eq(plain.tokens.radii["card"], 8.0)
  let spec = @TailwindTokens.generate_tailwind_theme(
    light_seed=@ColorsDesign.ThemeSeed::light(accent=indigo),
    dark_seed=@ColorsDesign.ThemeSeed::dark(accent=indigo),
    name="shaped",
    target=@TailwindTokens.ContrastTarget::High,
    shape=@TailwindTokens.ThemeShape::new(
      spacing_unit=5.0,
      radius_style=@TailwindTokens.RadiusStyle::Rounded,
      corner_curve=@TailwindTokens.CornerCurve::Continuous,
      border_width=2.0,
      font_sans="Georgia, serif",
    ),
  )
  assert_eq(spec.tokens.spacing_unit, 5.0)
  assert_eq(spec.tokens.radii["lg"], 14.0)
  assert_eq(spec.tokens.border_widths["default"], 2.0)
  assert_eq(spec.tokens.fonts["sans"], "Georgia, serif")
  assert_eq(spec.tokens.corner_curve, @TailwindTokens.CornerCurve::Continuous)
  let css = spec.to_tailwind_v4_theme_css()
  assert_true(css.contains("@import \"tailwindcss\";"))
  assert_true(css.contains("@theme {"))
  assert_true(css.contains("--spacing: 5px;"))
  assert_true(css.contains("--radius-lg: 14px;"))
  assert_true(css.contains("--font-sans: Georgia, serif;"))
  assert_true(css.contains("--color-primary: oklch("))
  assert_true(css.contains("\n.dark {\n"))
  assert_false(css.contains("--radius-full"))
}

///|
fn seed_hex(hex : String) -> @Colors.Color {
  @Colors.Color::parse(hex).unwrap()
}

///|
let pure_white : @Colors.Color = @Colors.Color::rgb(r=255, g=255, b=255)

///|
test "filled buttons keep white text on green, teal, cyan, orange, and blue-violet accents for every target" {
  let accents = [
    "#16a34a", "#059669", "#22c55e", "#10b981", "#0d9488", "#06b6d4", "#f97316",
    "#ea580c", "#2563eb", "#635bff", "#7c3aed", "#a78bfa",
  ]
  let targets = [
    @TailwindTokens.ContrastTarget::Soft,
    @TailwindTokens.ContrastTarget::Standard,
    @TailwindTokens.ContrastTarget::High,
  ]
  for hex in accents {
    let accent = seed_hex(hex)
    for dark in [false, true] {
      let seed = if dark {
        @ColorsDesign.ThemeSeed::dark(accent~)
      } else {
        @ColorsDesign.ThemeSeed::light(accent~)
      }
      let scheme = @ColorsDesign.generate_surface_scheme(seed)
      for target in targets {
        let solved = @TailwindTokens.apply_contrast_target(scheme, target)
        let th = target.thresholds()
        if solved.on_accent != pure_white {
          fail("\{hex} \{target.name()} dark=\{dark}: on_accent is not white")
        }
        assert_eq(solved.on_button_primary, pure_white)
        assert_eq(solved.button_primary, solved.accent)
        let fill = solved.accent.to_rgba()
        assert_true(
          @ColorsDesign.wcag_contrast(pure_white.to_rgba(), fill) >= th.on_fill,
        )
        assert_true(
          @ColorsDesign.contrast_apca(text=pure_white.to_rgba(), bg=fill).abs() >=
          th.on_fill_apca,
        )
        // Same hue family as the seed: only lightness moved.
        let a = accent.to_rgba().to_oklch()
        let b = fill.to_oklch()
        let dh = (a.h - b.h).abs()
        assert_true(dh < 14.0 || dh > 346.0)
        for e in @TailwindTokens.audit_for_target(solved, target) {
          if !e.passed {
            fail(
              "\{hex} \{target.name()} dark=\{dark}: \{e.pair} \{e.wcag} < \{e.required}",
            )
          }
        }
        let tokens = @TailwindTokens.surface_scheme_to_token_map(solved)
        assert_eq(tokens["primary-foreground"], 0xFFFFFFFFU)
        assert_eq(tokens["on-accent"], 0xFFFFFFFFU)
      }
    }
  }
}

///|
test "bright yellow, amber, and lime accents use dark ink on an untouched fill" {
  for hex in ["#facc15", "#fde047", "#f59e0b", "#84cc16"] {
    let accent = seed_hex(hex)
    let scheme = @TailwindTokens.apply_contrast_target(
      @ColorsDesign.generate_surface_scheme(
        @ColorsDesign.ThemeSeed::light(accent~),
      ),
      @TailwindTokens.ContrastTarget::Standard,
    )
    assert_true(scheme.on_accent != pure_white)
    assert_eq(scheme.accent, accent)
    assert_true(
      @ColorsDesign.wcag_contrast(
        scheme.on_accent.to_rgba(),
        scheme.accent.to_rgba(),
      ) >=
      4.5,
    )
  }
}

///|
test "soft target darkens a green fill less than AA and never swaps to black" {
  let accent = seed_hex("#22c55e")
  let scheme = @ColorsDesign.generate_surface_scheme(
    @ColorsDesign.ThemeSeed::light(accent~),
  )
  let l = fn(t : @TailwindTokens.ContrastTarget) -> Double raise {
    let s = @TailwindTokens.apply_contrast_target(scheme, t)
    assert_eq(s.on_accent, pure_white)
    assert_eq(s.on_success, pure_white)
    s.accent.to_rgba().to_oklch().l
  }
  let soft = l(@TailwindTokens.ContrastTarget::Soft)
  let aa = l(@TailwindTokens.ContrastTarget::Standard)
  let aaa = l(@TailwindTokens.ContrastTarget::High)
  assert_true(soft > aa && aa > aaa)
  assert_true(soft < accent.to_rgba().to_oklch().l)
}

///|
test "generate_tailwind_theme applies a trailing tokens_patch and scaled_text_scale" {
  let accent = seed_hex("#16a34a")
  let scale = @TailwindTokens.scaled_text_scale(scale=1.25, leading=1.1)
  assert_eq(scale["base"].font_size, 20.0)
  assert_eq(scale["base"].line_height, 33.0)
  let spec = @TailwindTokens.generate_tailwind_theme(
    light_seed=@ColorsDesign.ThemeSeed::light(accent~),
    dark_seed=@ColorsDesign.ThemeSeed::dark(accent~),
    shape=@TailwindTokens.ThemeShape::new(),
    tokens_patch={
      ..@TailwindTokens.DesignTokensPatch::empty(),
      text_scale: Some(scale),
      durations: Some(Map([("fast", 80.0)])),
      springs: Some(Map([("bouncy", (200.0, 12.0, 1.0))])),
      radii: Some(Map([("card", 20.0)])),
    },
  )
  assert_eq(spec.tokens.text_scale["base"].font_size, 20.0)
  assert_eq(spec.tokens.durations["fast"], 80.0)
  assert_eq(spec.tokens.durations["slow"], 300.0)
  assert_eq(spec.tokens.springs["bouncy"], (200.0, 12.0, 1.0))
  assert_eq(spec.tokens.radii["card"], 20.0)
  assert_eq(spec.tokens.light["primary-foreground"], 0xFFFFFFFFU)
  assert_true(spec.tokens.light.contains("raised"))
  assert_true(spec.tokens.dark.contains("inactive-accent"))
}
