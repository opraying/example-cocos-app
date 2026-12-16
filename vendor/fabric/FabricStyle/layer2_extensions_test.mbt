///|
test "FabricStyle 0.5.2 CSS gradients, dark theme stops, and color-only theme pass" {
  let design = @TailwindTokens.default_design_system()
  let engine = @FabricStyle.StyleEngine::new(design~)
  let light_inh = @FabricStyle.InheritedContext::default()
  let dark_inh : @FabricStyle.InheritedContext = { ..light_inh, dark: true, }

  // 1. Static CSS linear-gradient(...) has zero dynamic deps and populates view.gradient + rare
  let static_cls = "bg-[linear-gradient(180deg,#ffffff_0%,#e4e4e7_100%)]"
  assert_false(engine.has_dynamic_deps(static_cls))
  let r_static = engine.resolve(class_str=static_cls, inherited=light_inh)
  match r_static.visuals.view.gradient {
    Some(g) => {
      assert_eq(g.kind, @TailwindTokens.GradientKindSpec::Linear(180.0))
      assert_eq(g.stops.length(), 2)
      assert_eq(g.stops[0].color, 0xFFFFFFFFU)
      assert_eq(g.stops[1].color, 0xE4E4E7FFU)
    }
    None => fail("expected CSS linear-gradient on ViewVisuals")
  }
  assert_eq(
    r_static.visuals.rare.unwrap().gradient,
    r_static.visuals.view.gradient,
  )

  // 2. Dynamic var(--...) gradient + theme stops (from-surface via-accent/20 to-elevated)
  let var_cls = "bg-[linear-gradient(180deg,var(--color-surface)_0%,var(--color-elevated)_100%)]"
  assert_true(engine.has_dynamic_deps(var_cls))
  assert_true(
    (engine.theme_bits_for(var_cls) & @FabricStyle.THEME_BIT_GRADIENT) != 0U,
  )
  let r_var_l = engine.resolve(class_str=var_cls, inherited=light_inh)
  let r_var_d = engine.resolve(class_str=var_cls, inherited=dark_inh)
  assert_true(
    r_var_l.visuals.view.gradient.unwrap().stops[0].color !=
    r_var_d.visuals.view.gradient.unwrap().stops[0].color,
  )

  let stops_cls = "bg-linear-to-b from-surface via-accent/20 to-elevated"
  assert_true(engine.has_dynamic_deps(stops_cls))
  let bits = engine.theme_bits_for(stops_cls)
  assert_true((bits & @FabricStyle.THEME_BIT_GRADIENT) != 0U)
  let r_stops_l = engine.resolve(class_str=stops_cls, inherited=light_inh)
  let r_stops_d = engine.resolve(class_str=stops_cls, inherited=dark_inh)
  assert_eq(
    r_stops_d.visuals.view.gradient.unwrap().stops[0].color,
    design.resolve_color("surface", dark=true).unwrap(),
  )
  assert_eq(
    r_stops_d.visuals.view.gradient.unwrap().stops[2].color,
    design.resolve_color("elevated", dark=true).unwrap(),
  )
  let theme_patches = engine.resolve_color_only_theme_pass(
    [@FabricStyle.ThemeBinding::new(1, stops_cls, bits, r_stops_l.visuals)],
    dark_inh,
  )
  assert_eq(theme_patches.length(), 1)
  assert_eq(
    theme_patches[0].visuals.view.gradient,
    r_stops_d.visuals.view.gradient,
  )
}

///|
test "FabricStyle 0.5.2 arbitrary/signed/em tracking with node and inherited font_size" {
  let design = @TailwindTokens.default_design_system().extend_spec(tokens_patch={
    ..@TailwindTokens.DesignTokensPatch::empty(),
    numbers: Some(Map([("track-ui", 0.25)])),
  })
  let engine = @FabricStyle.StyleEngine::new(design~)
  let base_inh = @FabricStyle.InheritedContext::default()

  let r_px = engine.resolve(
    class_str="text-base tracking-[-0.2px]",
    inherited=base_inh,
  )
  assert_true((r_px.visuals.text.letter_spacing - -0.2).abs() < 1.0e-6)
  assert_true((r_px.child_inherited.letter_spacing - -0.2).abs() < 1.0e-6)
  assert_true((r_px.own_text_mask & @FabricStyle.OWN_TEXT_LETTER_SPACING) != 0)

  // Node font_size = 20px -> -0.02em = -0.4px
  let r_em_self = engine.resolve(
    class_str="text-[20px] tracking-[-0.02em]",
    inherited=base_inh,
  )
  assert_true((r_em_self.visuals.text.letter_spacing - -0.4).abs() < 1.0e-6)

  // Inherited font_size = 24px -> -0.02em = -0.48px
  let big_inh : @FabricStyle.InheritedContext = { ..base_inh, font_size: 24.0, }
  let r_em_inh = engine.resolve(
    class_str="tracking-[-0.02em]",
    inherited=big_inh,
  )
  assert_true((r_em_inh.visuals.text.letter_spacing - -0.48).abs() < 1.0e-6)

  // Negative arbitrary and design-token tracking
  let r_neg = engine.resolve(class_str="-tracking-[0.5px]", inherited=base_inh)
  assert_true((r_neg.visuals.text.letter_spacing - -0.5).abs() < 1.0e-6)
  let r_tok = engine.resolve(
    class_str="tracking-(--track-ui)",
    inherited=base_inh,
  )
  assert_true((r_tok.visuals.text.letter_spacing - 0.25).abs() < 1.0e-6)
}

///|
test "FabricStyle 0.5.2 order-independent outline, negative offset, dark theme color, and focus states" {
  let design = @TailwindTokens.default_design_system()
  let engine = @FabricStyle.StyleEngine::new(design~)
  let light_inh = @FabricStyle.InheritedContext::default()
  let dark_inh : @FabricStyle.InheritedContext = { ..light_inh, dark: true, }

  let cls_a = "outline-2 -outline-offset-1 outline-accent"
  let cls_b = "outline-accent -outline-offset-1 outline-2"
  assert_true(engine.has_dynamic_deps(cls_a))
  assert_true(
    (engine.theme_bits_for(cls_a) & @FabricStyle.THEME_BIT_OUTLINE) != 0U,
  )

  let ra = engine.resolve(class_str=cls_a, inherited=light_inh)
  let rb = engine.resolve(class_str=cls_b, inherited=light_inh)
  assert_eq(ra.visuals.view.outline, rb.visuals.view.outline)
  match ra.visuals.view.outline {
    Some(o) => {
      assert_eq(o.width, 2.0)
      assert_eq(o.offset, -1.0)
      assert_eq(o.color, design.resolve_color("accent", dark=false).unwrap())
    }
    None => fail("expected light outline")
  }
  let rd = engine.resolve(class_str=cls_a, inherited=dark_inh)
  assert_eq(
    rd.visuals.view.outline.unwrap().color,
    design.resolve_color("accent", dark=true).unwrap(),
  )

  // Focus-gated outline activates on focus and clears on blur
  let focus_cls = "border border-line focus:outline-2 focus:-outline-offset-1 focus:outline-accent"
  let r_idle = engine.resolve(class_str=focus_cls, inherited=light_inh)
  assert_eq(r_idle.visuals.view.outline, None)
  let r_focus = engine.resolve(
    class_str=focus_cls,
    inherited=light_inh,
    states=@Tailwind.TW_STATE_FOCUSED,
  )
  match r_focus.visuals.view.outline {
    Some(o) => {
      assert_eq(o.width, 2.0)
      assert_eq(o.offset, -1.0)
    }
    None => fail("expected focused outline")
  }
}

///|
test "FabricStyle 0.5.2 single-pass window-inactive and OWN_TEXT_* cascade ownership" {
  let engine = @FabricStyle.StyleEngine::new()
  let active_inh = @FabricStyle.InheritedContext::default()
  let inactive_inh : @FabricStyle.InheritedContext = {
    ..active_inh,
    window_active: false,
  }
  let dark_inactive_inh : @FabricStyle.InheritedContext = {
    ..inactive_inh,
    dark: true,
  }

  let cls = "opacity-100 window-inactive:opacity-50 dark:window-inactive:text-muted"
  assert_true(engine.has_dynamic_deps(cls))
  assert_true(
    (engine.tracked_states(cls) & @FabricStyle.STATE_WINDOW_INACTIVE) != 0U,
  )
  assert_true(
    (engine.class_deps(cls) & @FabricStyle.TW_DEP_WINDOW_ACTIVE) != 0U,
  )
  assert_eq(engine.class_deps(cls) & @Tailwind.TW_DEP_STATE, 0U)

  // Hovering does NOT trigger restyle; toggling window_active DOES
  let base_ctx = @Tailwind.TwContext::default()
  let hover_ctx : @Tailwind.TwContext = {
    ..base_ctx,
    states: @Tailwind.TW_STATE_HOVERED,
  }
  assert_false(engine.should_restyle(cls, base_ctx, hover_ctx))
  assert_true(
    engine.should_restyle(cls, base_ctx, base_ctx, window_active_changed=true),
  )

  let r_act = engine.resolve(class_str=cls, inherited=active_inh)
  assert_true(r_act.has_window_inactive)
  assert_eq(r_act.visuals.view.opacity, 1.0)
  assert_eq(r_act.own_text_mask & @FabricStyle.OWN_TEXT_COLOR, 0)

  let r_inact = engine.resolve(class_str=cls, inherited=inactive_inh)
  assert_eq(r_inact.visuals.view.opacity, 0.5)
  assert_eq(r_inact.own_text_mask & @FabricStyle.OWN_TEXT_COLOR, 0)

  let r_dark_inact = engine.resolve(class_str=cls, inherited=dark_inactive_inh)
  assert_eq(r_dark_inact.visuals.view.opacity, 0.5)
  assert_true((r_dark_inact.own_text_mask & @FabricStyle.OWN_TEXT_COLOR) != 0)
  assert_eq(
    engine.own_text_mask(cls, inherited=dark_inactive_inh),
    @FabricStyle.OWN_TEXT_COLOR,
  )

  // Default-valued tokens + StylePatch Override/Unset ownership tracking
  let def_cls = "text-sm font-normal not-italic tracking-normal text-left no-underline"
  let r_def = engine.resolve(class_str=def_cls, inherited=active_inh)
  let expected_def = @FabricStyle.OWN_TEXT_FONT_SIZE |
    @FabricStyle.OWN_TEXT_LINE_HEIGHT |
    @FabricStyle.OWN_TEXT_FONT_WEIGHT |
    @FabricStyle.OWN_TEXT_ITALIC |
    @FabricStyle.OWN_TEXT_LETTER_SPACING |
    @FabricStyle.OWN_TEXT_ALIGN |
    @FabricStyle.OWN_TEXT_DECORATION
  assert_eq(r_def.own_text_mask, expected_def)

  let inline_patch : @FabricStyle.StylePatch = {
    ..@FabricStyle.StylePatch::empty(),
    text_color: Override(@TailwindTokens.RgbaColor::rgba(255, 0, 0)),
    font_family: Override("JetBrains Mono"),
  }
  let r_patched = engine.resolve(
    class_str="text-sm",
    inline_patch~,
    inherited=active_inh,
  )
  assert_eq(
    r_patched.own_text_mask,
    @FabricStyle.OWN_TEXT_FONT_SIZE |
    @FabricStyle.OWN_TEXT_LINE_HEIGHT |
    @FabricStyle.OWN_TEXT_COLOR |
    @FabricStyle.OWN_TEXT_FONT_FAMILY,
  )

  // Unset clears base_patch ownership when class did not declare the property
  let base_patch : @FabricStyle.StylePatch = {
    ..@FabricStyle.StylePatch::empty(),
    font_weight: Override(700),
  }
  let unset_patch : @FabricStyle.StylePatch = {
    ..@FabricStyle.StylePatch::empty(),
    font_weight: Unset,
  }
  let r_unset = engine.resolve(
    base_patch~,
    inline_patch=unset_patch,
    inherited=active_inh,
  )
  assert_eq(r_unset.own_text_mask & @FabricStyle.OWN_TEXT_FONT_WEIGHT, 0)
}
