///|
test "BoxShadowSpec token paints with a color variable and survives JSON" {
  let layer = @TailwindTokens.BoxShadowSpec::new(
    dy=4.0,
    color=0x11223344U,
    token="primary-edge; }",
  )
  assert_eq(layer.token, "primary-edge")
  assert_eq(layer.to_css(), "0px 4px 0px 0px var(--color-primary-edge)")
  let spec = @TailwindTokens.joyful_tactile_design_system()
  let back = @TailwindTokens.DesignSystemSpec::from_json_str(
    spec.to_json().stringify(),
  ).unwrap()
  assert_eq(
    back.tokens.shadows.get("control"),
    spec.tokens.shadows.get("control"),
  )
  assert_eq(back.tokens.vars, spec.tokens.vars)
  assert_eq(back.tokens.numbers.get("press-y"), Some(4.0))
  let control = spec.tokens.shadows.get("control").unwrap()
  let light = spec.resolve_shadow_layers(control)
  let dark = spec.resolve_shadow_layers(control, dark=true)
  assert_eq(light[0].token, "")
  assert_eq(Some(light[0].color), spec.resolve_color("edge"))
  assert_eq(Some(dark[0].color), spec.resolve_color("edge", dark=true))
  assert_true(light[0].color != dark[0].color)
}

///|
test "ThemeShape surface styles generate hard-edge shadows and press offsets" {
  let tactile = @TailwindTokens.ThemeShape::new(surface=Tactile, depth=4.0)
  let ts = tactile.shadows()
  assert_eq(
    ts.get("control"),
    Some([
      @TailwindTokens.BoxShadowSpec::new(
        dy=4.0,
        color=0x1B1B1F66U,
        token="edge",
      ),
    ]),
  )
  assert_eq(ts.get("control-hover").unwrap()[0].dy, 6.0)
  assert_eq(ts.get("control-pressed"), Some([]))
  assert_eq(tactile.press_numbers().get("press-y"), Some(4.0))
  assert_eq(tactile.press_numbers().get("lift-y"), Some(-2.0))
  let pixel = @TailwindTokens.ThemeShape::new(surface=Pixel, depth=3.0)
  let card = pixel.shadows().get("card").unwrap()
  assert_eq(card.length(), 2)
  for l in card {
    assert_eq(l.blur, 0.0)
    assert_eq(l.dx, l.dy)
  }
  assert_eq(card[0].token, "edge")
  assert_eq(card[1].token, "edge-accent")
  assert_eq(pixel.press_numbers().get("press-x"), Some(3.0))
  assert_eq(pixel.style_vars().get("label-case"), Some("uppercase"))
  // Soft keeps the blurred ladder and adds the hover / pressed role tokens.
  let soft = @TailwindTokens.ThemeShape::new().shadows()
  assert_true(soft.get("card").unwrap()[0].blur > 0.0)
  assert_true(soft.contains("control-hover") && soft.contains("card-hover"))
  assert_eq(@TailwindTokens.SurfaceStyle::parse(" Pixel "), Pixel)
  assert_eq(@TailwindTokens.SurfaceTexture::parse("crt").name(), "scanlines")
}

///|
test "style vars are sanitized and exported to CSS, JSON, and MoonBit source" {
  let spec = @TailwindTokens.vaporwave_pixel_design_system()
  assert_eq(spec.name, "vaporwave-pixel")
  assert_eq(spec.resolve_var("--label-case"), Some("uppercase"))
  let css = spec.to_css_variables_stylesheet()
  assert_true(css.contains("--texture-image: repeating-linear-gradient("))
  assert_true(css.contains("--press-x: 3px;"))
  assert_true(css.contains("var(--color-edge-accent)"))
  let v4 = spec.to_tailwind_v4_theme_css()
  assert_true(v4.contains("--ease-stage: steps(6, end);"))
  assert_true(v4.contains("--duration-curtain: 300ms;"))
  let src = spec.to_moonbit_source()
  assert_true(src.contains("token=\"edge-accent\""))
  assert_true(src.contains("vars: Some(vars)"))
  let hostile = spec.extend_spec(tokens_patch={
    ..@TailwindTokens.DesignTokensPatch::empty(),
    vars: Some(Map([("x; } body { color", "red; } html { display: none }")])),
  })
  let out = StringBuilder()
  hostile.write_vars_css(out)
  let text = out.to_string()
  assert_true(text.contains("--xbodycolor: red  html  display: none;"))
  assert_true(!text.contains("}") && !text.contains("{"))
}

///|
test "built-in style recipes are readable in both appearances" {
  let recipes = @TailwindTokens.style_recipes()
  assert_eq(recipes.map(fn(r) { r.id }), [
    "joyful-tactile", "vaporwave-pixel", "material-tonal", "cupertino-glass", "fluent-mica",
  ])
  for r in recipes {
    let floor = r.target.thresholds().on_fill
    for dark in [false, true] {
      let scheme = r.scheme(dark~)
      for e in @TailwindTokens.audit_for_target(scheme, r.target) {
        if !e.passed {
          fail("\{r.id} dark=\{dark}: \{e.pair} misses the target (\{e.wcag})")
        }
      }
      // Body text clears AA on the canvas and on cards in every style.
      for bg in [scheme.surface, scheme.panel] {
        assert_true(
          @ColorsDesign.wcag_contrast(
            scheme.text_primary.to_rgba(),
            bg.to_rgba(),
          ) >=
          7.0,
        )
        assert_true(
          @ColorsDesign.wcag_contrast(
            scheme.text_secondary.to_rgba(),
            bg.to_rgba(),
          ) >=
          4.5,
        )
      }
      // Every solid fill keeps its target's floor with its on-color.
      for
        pair in [
          (scheme.accent, scheme.on_accent),
          (scheme.success, scheme.on_success),
          (scheme.warning, scheme.on_warning),
          (scheme.danger, scheme.on_danger),
          (scheme.info, scheme.on_info),
        ] {
        assert_true(
          @ColorsDesign.wcag_contrast(pair.1.to_rgba(), pair.0.to_rgba()) >=
          floor,
        )
      }
    }
    let spec = r.design_system()
    for k in ["edge", "edge-accent", "primary-edge", "secondary-edge"] {
      assert_true(spec.resolve_color(k) is Some(_))
      assert_true(spec.resolve_color(k, dark=true) is Some(_))
    }
    assert_eq(spec.tokens.durations.get("curtain"), r.durations.get("curtain"))
    // The app-shell variant carries the same shape, press, and edge tokens.
    let shell = r.semantic_design_system()
    assert_eq(shell.tokens.shadows.get("card"), spec.tokens.shadows.get("card"))
    assert_eq(shell.tokens.vars, spec.tokens.vars)
    assert_eq(shell.resolve_color("edge"), spec.resolve_color("edge"))
    assert_true(shell.resolve_color("accent") is Some(_))
  }
  let joyful = @TailwindTokens.joyful_tactile_design_system()
  assert_eq(joyful.tokens.corner_curve, Continuous)
  assert_true(joyful.tokens.radii.get("control").unwrap() >= 12.0)
  assert_eq(joyful.tokens.border_widths.get("default"), Some(2.0))
  let pixel = @TailwindTokens.vaporwave_pixel_design_system()
  assert_eq(pixel.tokens.corner_curve, Square)
  assert_eq(pixel.tokens.radii.get("card"), Some(0.0))
  // Dark neon clash: the accent casts cyan, the info fill casts magenta.
  assert_eq(
    pixel.resolve_color("primary-edge", dark=true),
    pixel.resolve_color("info", dark=true),
  )
  // Bouncy toy springs are underdamped; arcade springs are critically damped.
  let (k, c, m) = joyful.tokens.springs.get("bouncy").unwrap()
  assert_true(@TailwindTokens.spring_damping_ratio(k, c, m) < 0.7)
  let (k2, c2, m2) = pixel.tokens.springs.get("snappy").unwrap()
  assert_true(@TailwindTokens.spring_damping_ratio(k2, c2, m2) >= 0.99)
}

///|
fn tone_of(rgba : UInt32) -> Double {
  @ColorsDesign.Hct::from_color(@Colors.Color::from_packed(rgba)).tone
}

///|
fn hue_gap(a : Double, b : Double) -> Double {
  let d = (a - b).abs()
  if d > 180.0 {
    360.0 - d
  } else {
    d
  }
}

///|
test "tonal roles sit on their specified HCT tones for any seed" {
  let light : Array[(String, Double)] = [
    ("surface", 98.0),
    ("surface-container-lowest", 100.0),
    ("surface-container-low", 96.0),
    ("surface-container", 94.0),
    ("surface-container-high", 92.0),
    ("surface-container-highest", 90.0),
    ("on-surface", 10.0),
    ("on-surface-variant", 30.0),
    ("primary", 40.0),
    ("on-primary", 100.0),
    ("primary-container", 90.0),
    ("on-primary-container", 10.0),
    ("secondary", 40.0),
    ("tertiary", 40.0),
    ("outline", 50.0),
    ("outline-variant", 80.0),
  ]
  let night : Array[(String, Double)] = [
    ("surface", 6.0),
    ("surface-container-lowest", 4.0),
    ("surface-container-low", 10.0),
    ("surface-container", 12.0),
    ("surface-container-high", 17.0),
    ("surface-container-highest", 22.0),
    ("on-surface", 90.0),
    ("on-surface-variant", 80.0),
    ("primary", 80.0),
    ("on-primary", 20.0),
    ("primary-container", 30.0),
    ("on-primary-container", 90.0),
    ("outline", 60.0),
    ("outline-variant", 30.0),
  ]
  for hex in [0x6750A4U, 0x00A86BU, 0xFF5500U, 0x1E90FFU, 0xE60012U, 0x808080U] {
    let seed = @Colors.Color::from_rgb_hex(hex)
    let hct = @ColorsDesign.Hct::from_color(seed)
    for mode in [(false, light), (true, night)] {
      let (dark, expected) = mode
      let roles = @TailwindTokens.tonal_role_tokens(seed, dark~)
      for pair in expected {
        let got = tone_of(roles.get(pair.0).unwrap())
        if (got - pair.1).abs() > 0.75 {
          fail(
            "#\{hex.to_string(radix=16)} dark=\{dark} \{pair.0}: tone \{got}",
          )
        }
      }
      // Tone distance alone guarantees contrast, whatever the hue.
      for pair in [("on-primary", "primary"), ("on-surface", "surface")] {
        let fg = @Colors.Color::from_packed(roles.get(pair.0).unwrap())
        let bg = @Colors.Color::from_packed(roles.get(pair.1).unwrap())
        assert_true(
          @ColorsDesign.wcag_contrast(fg.to_rgba(), bg.to_rgba()) >= 4.5,
        )
      }
    }
    // Palettes keep the measured hue; the tertiary one turns 60 degrees.
    let p = @TailwindTokens.TonalPalettes::from_seed(seed)
    assert_true(p.primary.chroma >= 48.0)
    assert_eq(p.secondary.chroma, 16.0)
    assert_true(hue_gap(p.primary.hue, hct.hue) < 0.001)
    assert_true(hue_gap(p.tertiary.hue, hct.hue + 60.0) < 0.001)
    let primary = @ColorsDesign.Hct::from_color(p.primary.tone(40.0))
    assert_true(hue_gap(primary.hue, hct.hue) < 4.0)
  }
}

///|
test "the tonal recipe re-derives every surface from its accent" {
  let violet = @TailwindTokens.material_tonal_design_system()
  let green = @TailwindTokens.material_tonal_recipe(
    accent=@Colors.Color::from_rgb_hex(0x00A86B),
  ).design_system()
  assert_eq(violet.name, "material-tonal")
  for dark in [false, true] {
    for
      mapped in [
        ("background", "surface"),
        ("card", "surface-container"),
        ("popover", "surface-container-high"),
        ("field", "surface-container-highest"),
        ("secondary", "secondary-container"),
        ("secondary-foreground", "on-secondary-container"),
        ("foreground", "on-surface"),
        ("muted-foreground", "on-surface-variant"),
        ("primary-foreground", "on-primary"),
        ("input", "outline"),
      ] {
      for spec in [violet, green] {
        assert_eq(
          spec.resolve_color(mapped.0, dark~),
          spec.resolve_color(mapped.1, dark~),
        )
      }
    }
    for k in ["background", "card", "primary", "border", "secondary"] {
      assert_true(
        violet.resolve_color(k, dark~) != green.resolve_color(k, dark~),
      )
    }
    // Same tones, different hue.
    assert_true(
      (tone_of(violet.resolve_color("card", dark~).unwrap()) -
      tone_of(green.resolve_color("card", dark~).unwrap())).abs() <
      1.0,
    )
  }
  assert_eq(tone_of(violet.resolve_color("primary").unwrap()).round(), 40.0)
  assert_eq(
    tone_of(violet.resolve_color("primary", dark=true).unwrap()).round(),
    80.0,
  )
  // The scheme ignores the seed's surface and ink.
  let recipe = @TailwindTokens.material_tonal_recipe()
  let odd = {
    ..recipe.light_seed,
    surface: @Colors.Color::from_rgb_hex(0xFF00FF),
    ink: @Colors.Color::from_rgb_hex(0x00FF00),
  }
  let solved = @TailwindTokens.solve_surface_scheme(odd, surface=Tonal)
  assert_eq(solved.surface, recipe.scheme().surface)
  assert_eq(solved.seed.ink, recipe.light_seed.ink)
  // A high-contrast target widens the tone distance of fills.
  let high = @TailwindTokens.tonal_surface_scheme(
    recipe.light_seed,
    target=High,
  )
  assert_true(
    @ColorsDesign.wcag_contrast(high.on_accent.to_rgba(), high.accent.to_rgba()) >=
    7.0,
  )
  // Shape: pill controls, 16px cards, flat controls that lift on hover.
  assert_eq(violet.tokens.radii.get("control"), Some(9999.0))
  assert_eq(violet.tokens.radii.get("card"), Some(16.0))
  assert_eq(violet.tokens.shadows.get("control"), Some([]))
  assert_eq(violet.tokens.shadows.get("control-hover").unwrap().length(), 2)
  assert_true(
    violet.resolve_var("state-hover").unwrap().contains("currentColor 8%"),
  )
  let (k, c, m) = violet.tokens.springs.get("bouncy").unwrap()
  assert_true(@TailwindTokens.spring_damping_ratio(k, c, m) < 0.7)
}

///|
test "the glass recipe keeps system fills exact and its surfaces translucent" {
  let spec = @TailwindTokens.cupertino_glass_design_system()
  assert_eq(spec.name, "cupertino-glass")
  assert_eq(spec.resolve_color("primary"), Some(0x007AFFFFU))
  assert_eq(spec.resolve_color("primary", dark=true), Some(0x0A84FFFFU))
  assert_eq(spec.resolve_color("primary-foreground"), Some(0xFFFFFFFFU))
  assert_eq(spec.resolve_color("background"), Some(0xF2F2F7FFU))
  for dark in [false, true] {
    for k in ["card", "popover", "window", "sidebar", "border", "secondary"] {
      let alpha = spec.resolve_color(k, dark~).unwrap() & 0xFFU
      assert_true(alpha > 0U && alpha < 255U)
    }
    assert_eq(spec.resolve_color("background", dark~).unwrap() & 0xFFU, 0xFFU)
    assert_true(
      spec.resolve_color("highlight", dark~).unwrap() >> 8 == 0xFFFFFFU,
    )
  }
  assert_eq(spec.tokens.corner_curve, Continuous)
  assert_eq(spec.tokens.border_widths.get("default"), Some(1.0))
  let control = spec.tokens.shadows.get("control").unwrap()
  assert_eq(control.length(), 3)
  assert_true(control[0].inset && control[0].token == "highlight")
  assert_eq(control[0].dy, 1.0)
  assert_true(control[1].blur < control[2].blur)
  assert_eq(
    spec.tokens.shadows.get("field-focus").unwrap()[0].token,
    "focus-halo",
  )
  assert_true(spec.resolve_var("surface-backdrop").unwrap().contains("blur("))
  assert_true(spec.resolve_var("inactive-filter").unwrap().contains("saturate"))
  assert_true(spec.resolve_var("canvas-image").unwrap().contains("gradient"))
  assert_true(spec.tokens.fonts.get("sans").unwrap().contains("SF Pro"))
  assert_true(spec.tokens.fonts.get("mono").unwrap().contains("SF Mono"))
}

///|
test "the mica recipe lands on its layer, corner, and edge specification" {
  let spec = @TailwindTokens.fluent_mica_design_system()
  assert_eq(spec.name, "fluent-mica")
  assert_eq(spec.resolve_color("background"), Some(0xF3F3F3FFU))
  assert_eq(spec.resolve_color("card"), Some(0xFBFBFBFFU))
  assert_eq(spec.resolve_color("elevated"), spec.resolve_color("muted"))
  assert_eq(spec.resolve_color("popover").unwrap() >> 8, 0xFFFFFFU)
  assert_eq(spec.resolve_color("background", dark=true), Some(0x202020FFU))
  assert_eq(spec.resolve_color("card", dark=true), Some(0x2C2C2CFFU))
  assert_eq(spec.resolve_color("popover", dark=true).unwrap() >> 8, 0x323232U)
  assert_eq(spec.resolve_color("primary"), Some(0x0067C0FFU))
  assert_eq(spec.resolve_color("primary", dark=true), Some(0x60CDFFFFU))
  assert_eq(spec.tokens.radii.get("control"), Some(4.0))
  assert_eq(spec.tokens.radii.get("card"), Some(8.0))
  // Controls: 1px top highlight inside, 1px darker edge below; flat when pressed.
  let control = spec.tokens.shadows.get("control").unwrap()
  assert_eq(control.length(), 2)
  assert_true(control[0].inset && control[0].token == "highlight")
  assert_true(!control[1].inset && control[1].token == "edge")
  assert_eq((control[1].dy, control[1].blur), (1.0, 0.0))
  assert_eq(spec.tokens.shadows.get("control-pressed"), Some([]))
  // Fields: a 1px strong bottom edge that becomes a 2px accent indicator.
  let rest = spec.tokens.shadows.get("field").unwrap()[0]
  let focus = spec.tokens.shadows.get("field-focus").unwrap()[0]
  assert_true(rest.inset && rest.dy == -1.0 && rest.token == "field-edge")
  assert_true(focus.inset && focus.dy == -2.0 && focus.token == "primary")
  assert_eq(spec.resolve_color("field-active"), spec.resolve_color("border"))
  assert_true(spec.tokens.fonts.get("sans").unwrap().contains("Segoe UI"))
  assert_true(spec.tokens.fonts.get("mono").unwrap().contains("Cascadia Code"))
  assert_eq(spec.tokens.durations.get("fast"), Some(83.0))
  let (k, c, m) = spec.tokens.springs.get("snappy").unwrap()
  assert_true(@TailwindTokens.spring_damping_ratio(k, c, m) >= 0.99)
}

///|
test "platform presets export to JSON, MoonBit source, and Tailwind v4 CSS" {
  for
    spec in [
      @TailwindTokens.material_tonal_design_system(),
      @TailwindTokens.cupertino_glass_design_system(),
      @TailwindTokens.fluent_mica_design_system(),
    ] {
    let back = @TailwindTokens.DesignSystemSpec::from_json_str(
      spec.to_json().stringify(),
    ).unwrap()
    assert_eq(back.tokens.light, spec.tokens.light)
    assert_eq(back.tokens.dark, spec.tokens.dark)
    assert_eq(back.tokens.shadows, spec.tokens.shadows)
    assert_eq(back.tokens.vars, spec.tokens.vars)
    assert_eq(back.tokens.radii, spec.tokens.radii)
    let v4 = spec.to_tailwind_v4_theme_css()
    assert_true(v4.contains("--shadow-field-focus: "))
    assert_true(v4.contains("--color-window: "))
    assert_true(v4.contains("--state-hover: "))
    assert_true(v4.contains("\n.dark {"))
    let src = spec.to_moonbit_source()
    assert_true(
      src.contains("token=\"highlight\"") || spec.name == "material-tonal",
    )
    assert_true(src.contains("\"field-focus\""))
    // The app-shell variant shares the scheme, shape, and edge tokens.
    for
      k in ["highlight", "lowlight", "field-edge", "field-active", "focus-halo"] {
      assert_true(spec.resolve_color(k) is Some(_))
      assert_true(spec.resolve_color(k, dark=true) is Some(_))
    }
  }
  let v4 = @TailwindTokens.material_tonal_design_system().to_tailwind_v4_theme_css()
  assert_true(v4.contains("--color-surface-container-highest: oklch("))
  assert_true(v4.contains("--color-on-primary-container: oklch("))
  let glass = @TailwindTokens.cupertino_glass_design_system().to_tailwind_v4_theme_css()
  assert_true(glass.contains("--surface-backdrop: blur(28px) saturate(180%);"))
  for r in @TailwindTokens.style_recipes() {
    let shell = r.semantic_design_system()
    let spec = r.design_system()
    assert_eq(shell.resolve_color("accent"), spec.resolve_color("primary"))
    assert_eq(
      shell.resolve_color("accent", dark=true),
      spec.resolve_color("primary", dark=true),
    )
    assert_eq(shell.tokens.radii.get("card"), spec.tokens.radii.get("card"))
    for
      k in ["highlight", "lowlight", "field-edge", "field-active", "focus-halo"] {
      assert_true(shell.resolve_color(k) is Some(_))
      assert_true(shell.resolve_color(k, dark=true) is Some(_))
    }
    match r.shape.surface {
      Tonal => {
        assert_true(shell.resolve_color("surface-container-highest") is Some(_))
        assert_true(
          shell.resolve_color("surface-container-highest", dark=true) is Some(_),
        )
      }
      Glass | Mica => {
        assert_true(shell.resolve_color("window") is Some(_))
        assert_true(shell.resolve_color("window", dark=true) is Some(_))
      }
      _ => ()
    }
    // HOLT app-shell `muted` stays readable secondary text even on Glass.
    assert_eq(
      shell.resolve_color("muted"),
      Some(
        @TailwindTokens.SemanticPalette::from_scheme(r.scheme(dark=false)).muted,
      ),
    )
  }
  assert_eq(@TailwindTokens.SurfaceStyle::parse(" Glass ").name(), "glass")
  assert_eq(@TailwindTokens.SurfaceStyle::parse("hct"), Tonal)
  assert_eq(@TailwindTokens.SurfaceStyle::parse("acrylic"), Mica)
}
