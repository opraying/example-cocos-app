///|
test "parse_css_gradient_spec supports linear, radial, conic, var(), theme tokens, and alpha" {
  let design = @TailwindTokens.default_design_system()

  // Linear gradient with angle and % stops
  match
    @TailwindTokens.parse_css_gradient_spec(
      "linear-gradient(180deg, #ffffff 0%, #e4e4e7 100%)",
      design~,
    ) {
    Some(g) => {
      assert_eq(g.kind, @TailwindTokens.GradientKindSpec::Linear(180.0))
      assert_eq(g.stops.length(), 2)
      assert_eq(g.stops[0].color, 0xFFFFFFFFU)
      assert_eq(g.stops[0].position, 0.0)
      assert_eq(g.stops[1].color, 0xE4E4E7FFU)
      assert_eq(g.stops[1].position, 1.0)
    }
    None => fail("expected linear-gradient")
  }

  // Direction keywords, turns, rads, image: prefix, and nested rgba()
  match
    @TailwindTokens.parse_css_gradient_spec(
      "image:linear-gradient(to bottom right, rgba(255, 0, 0, 0.5), rgba(0, 0, 255, 1))",
      design~,
    ) {
    Some(g) => {
      assert_eq(g.kind, @TailwindTokens.GradientKindSpec::Linear(135.0))
      assert_eq(g.stops.length(), 2)
      assert_eq(g.stops[0].color, 0xFF000080U)
      assert_eq(g.stops[1].color, 0x0000FFFFU)
    }
    None => fail("expected image:linear-gradient")
  }

  match
    @TailwindTokens.parse_css_gradient_spec(
      "linear-gradient(0.25turn, #ff0000, #0000ff)",
      design~,
    ) {
    Some(g) => assert_eq(g.kind, @TailwindTokens.GradientKindSpec::Linear(90.0))
    None => fail("expected turn angle gradient")
  }

  // Radial with shape/position prelude
  match
    @TailwindTokens.parse_css_gradient_spec(
      "radial-gradient(circle at center, #ffffff 0%, #000000 100%)",
      design~,
    ) {
    Some(g) => {
      assert_eq(g.kind, @TailwindTokens.GradientKindSpec::Radial)
      assert_eq(g.stops.length(), 2)
    }
    None => fail("expected radial-gradient")
  }

  // Conic with and without from angle
  match
    @TailwindTokens.parse_css_gradient_spec(
      "conic-gradient(from 90deg, #ff0000, #00ff00, #0000ff)",
      design~,
    ) {
    Some(g) => {
      assert_eq(g.kind, @TailwindTokens.GradientKindSpec::ConicFrom(90.0, ""))
      assert_eq(g.stops.length(), 3)
      assert_eq(g.stops[1].position, 0.5)
    }
    None => fail("expected conic-gradient from 90deg")
  }

  match
    @TailwindTokens.parse_css_gradient_spec(
      "conic-gradient(#ff0000, #0000ff)",
      design~,
    ) {
    Some(g) => assert_eq(g.kind, @TailwindTokens.GradientKindSpec::Conic)
    None => fail("expected bare conic-gradient")
  }

  // var(--token) and theme stop colors track theme/current deps and dark mode
  match
    @TailwindTokens.parse_css_gradient_with_deps(
      "linear-gradient(180deg, var(--color-surface) 0%, var(--color-elevated) 100%)",
      design~,
      dark=false,
    ) {
    Some((gl, uses_theme, uses_current)) => {
      assert_true(uses_theme)
      assert_false(uses_current)
      assert_eq(
        gl.stops[0].color,
        design.resolve_color("surface", dark=false).unwrap(),
      )
      match
        @TailwindTokens.parse_css_gradient_spec(
          "linear-gradient(180deg, var(--color-surface) 0%, var(--color-elevated) 100%)",
          design~,
          dark=true,
        ) {
        Some(gd) => {
          assert_eq(
            gd.stops[0].color,
            design.resolve_color("surface", dark=true).unwrap(),
          )
          assert_true(gl.stops[0].color != gd.stops[0].color)
        }
        None => fail("expected dark var() gradient")
      }
    }
    None => fail("expected light var() gradient")
  }

  match
    @TailwindTokens.parse_css_gradient_with_deps(
      "linear-gradient(90deg, current 0%, transparent 100%)",
      design~,
      current_color=0x112233FFU,
    ) {
    Some((g, uses_theme, uses_current)) => {
      assert_false(uses_theme)
      assert_true(uses_current)
      assert_eq(g.stops[0].color, 0x112233FFU)
      assert_eq(g.stops[1].color, 0x00000000U)
    }
    None => fail("expected currentColor gradient")
  }

  // Fallback inside var(--unknown, #112233)
  match
    @TailwindTokens.parse_css_gradient_spec(
      "linear-gradient(var(--nonexistent-tok, #112233), #445566)",
      design~,
    ) {
    Some(g) => {
      assert_eq(g.stops[0].color, 0x112233FFU)
      assert_eq(g.stops[1].color, 0x445566FFU)
    }
    None => fail("expected var() fallback gradient")
  }

  // Invalid inputs return None
  assert_eq(@TailwindTokens.parse_css_gradient_spec("not-a-gradient"), None)
  assert_eq(
    @TailwindTokens.parse_css_gradient_spec("linear-gradient(#ffffff)"),
    None,
  )
}
