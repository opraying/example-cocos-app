///|
test "Tailwind 0.3.7 arbitrary CSS gradients and dark-mode theme gradient stops" {
  let design = @Tailwind.default_design_system()
  let light_ctx = @Tailwind.TwContext::default()
  let dark_ctx : @Tailwind.TwContext = { ..light_ctx, dark: true, }

  // 1. Static arbitrary CSS linear-gradient(...) has zero dynamic deps
  let c_static = @Tailwind.compile_tw_classes(
    "bg-[linear-gradient(180deg,#ffffff_0%,#e4e4e7_100%)]",
    design~,
  )
  assert_eq(c_static.unknown.length(), 0)
  assert_eq(c_static.deps, 0U)
  let s_static = c_static.resolve(light_ctx, design~)
  match s_static.gradient {
    Some(g) => {
      assert_eq(g.kind, @Tailwind.GradientKindSpec::Linear(180.0))
      assert_eq(g.stops.length(), 2)
      assert_eq(g.stops[0].color, 0xFFFFFFFFU)
      assert_eq(g.stops[1].color, 0xE4E4E7FFU)
    }
    None => fail("expected static CSS linear-gradient")
  }
  assert_true(
    s_static.background_image.unwrap_or("").contains("linear-gradient(180deg"),
  )

  // 2. Dynamic var(--...) arbitrary CSS gradient respects light/dark mode
  let c_var = @Tailwind.compile_tw_classes(
    "bg-[linear-gradient(180deg,var(--color-surface)_0%,var(--color-elevated)_100%)]",
    design~,
  )
  assert_eq(c_var.unknown.length(), 0)
  assert_true(c_var.uses_theme_color())
  assert_true((c_var.deps & @Tailwind.TW_DEP_DARK) != 0U)
  let s_var_l = c_var.resolve(light_ctx, design~)
  let s_var_d = c_var.resolve(dark_ctx, design~)
  match (s_var_l.gradient, s_var_d.gradient) {
    (Some(gl), Some(gd)) => {
      assert_true(gl.stops[0].color != gd.stops[0].color)
      assert_eq(
        gd.stops[0].color,
        design.resolve_color("surface", dark=true).unwrap(),
      )
      assert_eq(
        gd.stops[1].color,
        design.resolve_color("elevated", dark=true).unwrap(),
      )
    }
    _ => fail("expected dynamic var() gradient in light and dark mode")
  }

  // 3. Radial & conic arbitrary gradients + bg-none clearing
  let s_rad = @Tailwind.compile_tw_classes(
    "bg-[radial-gradient(circle,#ffffff_0%,#000000_100%)]",
    design~,
  ).resolve(light_ctx, design~)
  assert_eq(s_rad.gradient.unwrap().kind, @Tailwind.GradientKindSpec::Radial)
  let s_con = @Tailwind.compile_tw_classes(
    "bg-[conic-gradient(from_90deg,#ff0000,#0000ff)]",
    design~,
  ).resolve(light_ctx, design~)
  assert_eq(
    s_con.gradient.unwrap().kind,
    @Tailwind.GradientKindSpec::ConicFrom(90.0, ""),
  )
  let s_clr = @Tailwind.compile_tw_classes(
    "bg-[linear-gradient(180deg,#ffffff,#000000)] bg-none",
    design~,
  ).resolve(light_ctx, design~)
  assert_eq(s_clr.gradient, None)

  // 4. Theme-token gradient stops (from-surface via-accent/20 to-elevated) respect dark mode
  let c_theme = @Tailwind.compile_tw_classes(
    "bg-linear-to-b from-surface via-accent/20 to-elevated",
    design~,
  )
  assert_eq(c_theme.unknown.length(), 0)
  assert_true(c_theme.uses_theme_color())
  assert_true((c_theme.deps & @Tailwind.TW_DEP_DARK) != 0U)
  let gt_l = c_theme.resolve(light_ctx, design~)
  let gt_d = c_theme.resolve(dark_ctx, design~)
  match (gt_l.gradient, gt_d.gradient) {
    (Some(gl), Some(gd)) => {
      assert_eq(gl.stops.length(), 3)
      assert_eq(gd.stops.length(), 3)
      assert_true(gl.stops[0].color != gd.stops[0].color)
      assert_eq(
        gd.stops[0].color,
        design.resolve_color("surface", dark=true).unwrap(),
      )
      assert_eq(
        gd.stops[1].color,
        @Tailwind.RgbaColor::from_u32(
          design.resolve_color("accent", dark=true).unwrap(),
        )
        .with_alpha(0.2)
        .to_u32(),
      )
      assert_eq(
        gd.stops[2].color,
        design.resolve_color("elevated", dark=true).unwrap(),
      )
    }
    _ => fail("expected 3-stop theme gradient in light and dark mode")
  }
}

///|
test "Tailwind 0.3.7 arbitrary/signed tracking and em letter-spacing" {
  let design = @Tailwind.default_design_system().extend_spec(tokens_patch={
    ..@Tailwind.DesignTokensPatch::empty(),
    numbers: Some(Map([("track-tight", 0.35)])),
  })
  let ctx = @Tailwind.TwContext::default()

  let s_px = @Tailwind.compile_tw_classes(
    "text-base tracking-[-0.2px]",
    design~,
  ).resolve(ctx, design~)
  assert_true((s_px.letter_spacing.unwrap_or(0.0) - -0.2).abs() < 1.0e-6)
  assert_eq(s_px.letter_spacing_em, None)

  // Order-independent em resolution against font-size
  let s_em1 = @Tailwind.compile_tw_classes(
    "text-[20px] tracking-[-0.02em]",
    design~,
  ).resolve(ctx, design~)
  assert_true((s_em1.letter_spacing.unwrap_or(0.0) - -0.4).abs() < 1.0e-6)
  assert_eq(s_em1.letter_spacing_em, Some(-0.02))

  let s_em2 = @Tailwind.compile_tw_classes(
    "tracking-[-0.02em] text-[20px]",
    design~,
  ).resolve(ctx, design~)
  assert_true((s_em2.letter_spacing.unwrap_or(0.0) - -0.4).abs() < 1.0e-6)

  // Inherited font-size override via resolved_letter_spacing_points
  let s_em_only = @Tailwind.compile_tw_classes("tracking-[-0.02em]", design~).resolve(
    ctx,
    design~,
  )
  assert_true(
    (s_em_only
    .resolved_letter_spacing_points(fallback_font_size=24.0)
    .unwrap_or(0.0) -
    -0.48).abs() <
    1.0e-6,
  )

  // Signed negative arbitrary and CSS variable token tracking
  let s_neg = @Tailwind.compile_tw_classes("-tracking-[0.5px]", design~).resolve(
    ctx,
    design~,
  )
  assert_true((s_neg.letter_spacing.unwrap_or(0.0) - -0.5).abs() < 1.0e-6)

  let s_tok = @Tailwind.compile_tw_classes("tracking-(--track-tight)", design~).resolve(
    ctx,
    design~,
  )
  assert_true((s_tok.letter_spacing.unwrap_or(0.0) - 0.35).abs() < 1.0e-6)

  let s_neg_tok = @Tailwind.compile_tw_classes(
    "-tracking-(--track-tight)",
    design~,
  ).resolve(ctx, design~)
  assert_true((s_neg_tok.letter_spacing.unwrap_or(0.0) - -0.35).abs() < 1.0e-6)
}

///|
test "Tailwind 0.3.7 order-independent outline, signed/arbitrary offset, dark theme color, and focus variants" {
  let design = @Tailwind.default_design_system()
  let light_ctx = @Tailwind.TwContext::default()
  let dark_ctx : @Tailwind.TwContext = { ..light_ctx, dark: true, }
  let focus_ctx : @Tailwind.TwContext = {
    ..light_ctx,
    states: @Tailwind.TW_STATE_FOCUSED,
  }

  let c1 = @Tailwind.compile_tw_classes(
    "outline-2 -outline-offset-1 outline-accent",
    design~,
  )
  let c2 = @Tailwind.compile_tw_classes(
    "outline-accent -outline-offset-1 outline-2",
    design~,
  )
  assert_eq(c1.unknown.length(), 0)
  assert_eq(c2.unknown.length(), 0)
  assert_true(c1.uses_theme_color())
  assert_true((c1.deps & @Tailwind.TW_DEP_DARK) != 0U)

  let o1_l = c1.resolve(light_ctx, design~)
  let o2_l = c2.resolve(light_ctx, design~)
  assert_eq(o1_l.outline, o2_l.outline)
  match o1_l.outline {
    Some(o) => {
      assert_eq(o.width, 2.0)
      assert_eq(o.offset, -1.0)
      assert_eq(o.color, design.resolve_color("accent", dark=false).unwrap())
      assert_eq(o.style, @Tailwind.BorderLineStyle::Solid)
    }
    None => fail("expected light outline")
  }
  let o1_d = c1.resolve(dark_ctx, design~)
  match o1_d.outline {
    Some(o) => {
      assert_eq(o.width, 2.0)
      assert_eq(o.offset, -1.0)
      assert_eq(o.color, design.resolve_color("accent", dark=true).unwrap())
    }
    None => fail("expected dark outline")
  }

  // Order-independent outline-dashed + arbitrary width + arbitrary negative offset
  let s_arb = @Tailwind.compile_tw_classes(
    "outline-dashed outline-[3px] outline-offset-[-1.5px] outline-red-500",
    design~,
  ).resolve(light_ctx, design~)
  match s_arb.outline {
    Some(o) => {
      assert_eq(o.width, 3.0)
      assert_eq(o.offset, -1.5)
      assert_eq(o.style, @Tailwind.BorderLineStyle::Dashed)
    }
    None => fail("expected dashed arbitrary outline")
  }

  // State-gated focus outline activates on focus and clears on blur
  let c_focus = @Tailwind.compile_tw_classes(
    "border border-line focus:outline-2 focus:-outline-offset-1 focus:outline-accent",
    design~,
  )
  assert_eq(c_focus.resolve(light_ctx, design~).outline, None)
  match c_focus.resolve(focus_ctx, design~).outline {
    Some(o) => {
      assert_eq(o.width, 2.0)
      assert_eq(o.offset, -1.0)
      assert_eq(o.color, design.resolve_color("accent", dark=false).unwrap())
    }
    None => fail("expected focused outline")
  }

  // outline-none / outline-0 clear active outline
  assert_eq(
    @Tailwind.compile_tw_classes("outline-2 outline-none", design~).resolve(
      light_ctx,
      design~,
    ).outline,
    None,
  )
  assert_eq(
    @Tailwind.compile_tw_classes("outline-2 outline-0", design~).resolve(
      light_ctx,
      design~,
    ).outline,
    None,
  )
}

///|
test "Tailwind 0.3.7 window-inactive variant and OWN_TEXT_* cascade ownership bitmask" {
  let design = @Tailwind.default_design_system()
  let active_ctx = @Tailwind.TwContext::default()
  let inactive_ctx : @Tailwind.TwContext = {
    ..active_ctx,
    states: @Tailwind.TW_STATE_WINDOW_INACTIVE,
  }
  let dark_inactive_ctx : @Tailwind.TwContext = { ..inactive_ctx, dark: true, }

  // window-inactive: compiles in one pass, sets TW_DEP_WINDOW_ACTIVE (not TW_DEP_STATE!)
  let c_win = @Tailwind.compile_tw_classes(
    "opacity-100 window-inactive:opacity-50 dark:window-inactive:text-muted",
    design~,
  )
  assert_eq(c_win.unknown.length(), 0)
  assert_true((c_win.deps & @Tailwind.TW_DEP_WINDOW_ACTIVE) != 0U)
  assert_eq(c_win.deps & @Tailwind.TW_DEP_STATE, 0U)
  assert_true((c_win.tracked_states & @Tailwind.TW_STATE_WINDOW_INACTIVE) != 0U)

  let diff_win = active_ctx.diff_deps(inactive_ctx)
  assert_true((diff_win & @Tailwind.TW_DEP_WINDOW_ACTIVE) != 0U)
  assert_eq(diff_win & @Tailwind.TW_DEP_STATE, 0U)

  let s_act = c_win.resolve(active_ctx, design~)
  assert_eq(s_act.opacity, 1.0)
  assert_eq(s_act.own_text_mask & @Tailwind.OWN_TEXT_COLOR, 0)

  let s_inact = c_win.resolve(inactive_ctx, design~)
  assert_eq(s_inact.opacity, 0.5)
  assert_eq(s_inact.own_text_mask & @Tailwind.OWN_TEXT_COLOR, 0)

  let s_dark_inact = c_win.resolve(dark_inactive_ctx, design~)
  assert_eq(s_dark_inact.opacity, 0.5)
  assert_true((s_dark_inact.own_text_mask & @Tailwind.OWN_TEXT_COLOR) != 0)
  assert_eq(s_dark_inact.own_text_mask, c_win.own_text_mask(dark_inactive_ctx))

  // Default-valued typography utilities still set exact OWN_TEXT_* bits
  let c_defs = @Tailwind.compile_tw_classes(
    "text-sm font-normal not-italic tracking-normal text-left no-underline line-clamp-2",
    design~,
  )
  let s_defs = c_defs.resolve(active_ctx, design~)
  let expected_mask = @Tailwind.OWN_TEXT_FONT_SIZE |
    @Tailwind.OWN_TEXT_LINE_HEIGHT |
    @Tailwind.OWN_TEXT_FONT_WEIGHT |
    @Tailwind.OWN_TEXT_ITALIC |
    @Tailwind.OWN_TEXT_LETTER_SPACING |
    @Tailwind.OWN_TEXT_ALIGN |
    @Tailwind.OWN_TEXT_DECORATION |
    @Tailwind.OWN_TEXT_MAX_LINES
  assert_eq(s_defs.own_text_mask, expected_mask)
  assert_eq(c_defs.own_text_mask(active_ctx), expected_mask)
  // Default sans fallback does NOT set OWN_TEXT_FONT_FAMILY
  assert_eq(s_defs.own_text_mask & @Tailwind.OWN_TEXT_FONT_FAMILY, 0)

  // text-current clears OWN_TEXT_COLOR
  let c_cur = @Tailwind.compile_tw_classes("text-red-500 text-current", design~)
  assert_eq(c_cur.resolve(active_ctx, design~).own_text_mask, 0)
  assert_eq(c_cur.own_text_mask(active_ctx), 0)
}

///|
test "TW_DEP_* dependency masks for token shadows, logical props, and border/ring currentColor" {
  let shadow_design = @Tailwind.default_design_system().extend_spec(tokens_patch={
    ..@Tailwind.DesignTokensPatch::empty(),
    shadows: Some(
      Map([
        (
          "card",
          [
            @Tailwind.BoxShadowSpec::new(
              blur=8.0,
              color=0x00000033U,
              token="accent",
            ),
          ],
        ),
      ]),
    ),
  })
  let c_tok_shadow = @Tailwind.compile_tw_classes(
    "shadow-card",
    design=shadow_design,
  )
  assert_eq(
    c_tok_shadow.deps & (@Tailwind.TW_DEP_DARK | @Tailwind.TW_DEP_THEME),
    @Tailwind.TW_DEP_DARK | @Tailwind.TW_DEP_THEME,
  )
  let c_static_shadow = @Tailwind.compile_tw_classes(
    "shadow-[4px_4px_0px_0px_#000000]",
    design=shadow_design,
  )
  assert_eq(
    c_static_shadow.deps & (@Tailwind.TW_DEP_DARK | @Tailwind.TW_DEP_THEME),
    0U,
  )

  for
    cls in [
      "ms-2", "me-2", "ps-2", "pe-2", "start-2", "end-2", "rounded-s-lg", "rounded-ss-md",
      "border-e-red-500",
    ] {
    let c = @Tailwind.compile_tw_classes(cls)
    assert_true((c.deps & @Tailwind.TW_DEP_RTL) != 0U)
  }

  for cls in ["border-2", "border-dashed", "ring-2", "inset-ring-2"] {
    let c = @Tailwind.compile_tw_classes(cls)
    assert_true((c.deps & @Tailwind.TW_DEP_CURRENT_COLOR) != 0U)
  }

  let c_bs = @Tailwind.compile_tw_classes("border-s-2")
  assert_eq(
    c_bs.deps & (@Tailwind.TW_DEP_CURRENT_COLOR | @Tailwind.TW_DEP_RTL),
    @Tailwind.TW_DEP_CURRENT_COLOR | @Tailwind.TW_DEP_RTL,
  )
}
