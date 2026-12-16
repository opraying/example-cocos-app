///|
test "cascade priority: base_patch < class < inline_patch and Unset restores class" {
  let engine = @FabricStyle.StyleEngine::new()
  let base : @FabricStyle.StylePatch = {
    ..@FabricStyle.StylePatch::empty(),
    width: Override(@TailwindTokens.CssLength::Points(100.0)),
    background: Override(@TailwindTokens.RgbaColor::rgba(10, 20, 30)),
  }
  let r1 = engine.resolve(
    class_str="w-64 bg-red-500 flex-row-reverse",
    base_patch=base,
  )
  assert_eq(r1.layout.width, @Taffy.Dimension::length(256.0))
  assert_eq(r1.layout.flex_direction, @Taffy.FlexDirection::RowReverse)
  assert_true(r1.visuals.view.background.r() > 200)

  let inline_set : @FabricStyle.StylePatch = {
    ..@FabricStyle.StylePatch::empty(),
    width: Override(@TailwindTokens.CssLength::Points(320.0)),
    background: Override(@TailwindTokens.RgbaColor::rgba(0, 128, 255)),
  }
  let r2 = engine.resolve(
    class_str="w-64 bg-red-500",
    base_patch=base,
    inline_patch=inline_set,
  )
  assert_eq(r2.layout.width, @Taffy.Dimension::length(320.0))
  assert_eq(
    r2.visuals.view.background,
    @TailwindTokens.RgbaColor::rgba(0, 128, 255),
  )

  let inline_unset : @FabricStyle.StylePatch = {
    ..@FabricStyle.StylePatch::empty(),
    width: Unset,
    background: Unset,
  }
  let r3 = engine.resolve(
    class_str="w-64 bg-red-500",
    base_patch=base,
    inline_patch=inline_unset,
  )
  assert_eq(r3.layout.width, @Taffy.Dimension::length(256.0))
  assert_true(r3.visuals.view.background.r() > 200)

  // Unset without Tailwind class must also clear base_patch defaults!
  let r4 = engine.resolve(base_patch=base, inline_patch=inline_unset)
  assert_eq(r4.layout.width, @Taffy.Dimension::auto())
  assert_eq(
    r4.visuals.view.background,
    @TailwindTokens.RgbaColor::transparent(),
  )
}

///|
test "deps-masked cache and static class zero-restyle filtering" {
  let engine = @FabricStyle.StyleEngine::new()
  assert_false(engine.has_dynamic_deps("flex items-center p-4 bg-blue-500"))
  assert_true(engine.has_dynamic_deps("bg-blue-500 hover:bg-blue-600"))
  assert_true(engine.has_dynamic_deps("opacity-100 window-inactive:opacity-50"))

  let ctx1 = @Tailwind.TwContext::default()
  let ctx2 : @Tailwind.TwContext = {
    ..ctx1,
    states: @Tailwind.TW_STATE_HOVERED,
  }
  assert_false(
    engine.should_restyle("flex items-center p-4 bg-blue-500", ctx1, ctx2),
  )
  assert_true(
    engine.should_restyle("bg-blue-500 hover:bg-blue-600", ctx1, ctx2),
  )

  ignore(
    engine.resolve(class_str="flex items-center p-4 bg-blue-500", states=0U),
  )
  let misses_after_first = engine.cache_misses()
  ignore(
    engine.resolve(
      class_str="flex items-center p-4 bg-blue-500",
      states=@Tailwind.TW_STATE_HOVERED,
    ),
  )
  assert_eq(engine.cache_misses(), misses_after_first)
  assert_true(engine.cache_hits() >= 1L)
}

///|
test "pseudo-state exit emits explicit reset in VisualPatch (fixes stale hover text/underline)" {
  let engine = @FabricStyle.StyleEngine::new()
  let inh = @FabricStyle.InheritedContext::default()
  let hovered = engine.resolve(
    class_str="hover:text-red-500 hover:underline hover:italic",
    inherited=inh,
    states=@Tailwind.TW_STATE_HOVERED,
  )
  assert_true(hovered.visuals.text.color.r() > 200)
  assert_eq(hovered.visuals.text.text_decoration, 1)
  assert_true(hovered.visuals.text.italic)

  let unhovered = engine.resolve(
    class_str="hover:text-red-500 hover:underline hover:italic",
    inherited=inh,
    states=0U,
  )
  let (patch, changed) = @FabricStyle.diff_visuals(
    Some(hovered.visuals),
    unhovered.visuals,
  )
  assert_true(changed)
  assert_eq(patch.text_color, Set(inh.text_color))
  assert_eq(patch.text_decoration, Set(0))
  assert_eq(patch.italic, Set(false))
}

///|
test "dual-mode chrome: Styled multi-theme vs System native control bezel & window-inactive" {
  let engine = @FabricStyle.StyleEngine::new(
    design=@TailwindTokens.shadcn_design_system(),
  )
  let sys_default = @FabricStyle.ChromeMode::System(
    @FabricStyle.SystemChromeSpec::new(Button(AccentPush)),
  )

  let sys_res = engine.resolve(
    class_str="h-[22] px-3 bg-blue-600 border border-blue-700 shadow-sm",
    default_chrome=sys_default,
  )
  assert_eq(sys_res.visuals.chrome_mode, sys_default)
  assert_true(sys_res.visuals.uses_intrinsic_measure)
  assert_eq(
    sys_res.visuals.view.background,
    @TailwindTokens.RgbaColor::transparent(),
  )
  assert_eq(sys_res.visuals.view.border_sides, None)
  match sys_res.visuals.system {
    Some(sw) => {
      assert_eq(sw.control_size, Small)
      assert_true(sw.tint_color is Some(_))
      assert_true(sw.window_active)
    }
    None => fail("expected SystemWidgetVisuals")
  }

  let inactive_inh : @FabricStyle.InheritedContext = {
    ..@FabricStyle.InheritedContext::default(),
    window_active: false,
  }
  let inactive_res = engine.resolve(
    class_str="opacity-100 window-inactive:opacity-50 bg-blue-600",
    inherited=inactive_inh,
    default_chrome=sys_default,
  )
  assert_eq(inactive_res.visuals.view.opacity, 0.5)
  match (sys_res.visuals.system, inactive_res.visuals.system) {
    (Some(s1), Some(s2)) => assert_true(s1.tint_color != s2.tint_color)
    _ => fail("expected both SystemWidgetVisuals")
  }

  let styled_res = engine.resolve(
    class_str="appearance-none bg-blue-600 border border-blue-700 rounded-lg",
    default_chrome=sys_default,
  )
  assert_eq(styled_res.visuals.chrome_mode, Styled)
  assert_false(styled_res.visuals.uses_intrinsic_measure)
  assert_true(styled_res.visuals.view.background.b() > 200)
  assert_true(styled_res.visuals.view.border_sides is Some(_))
}

///|
test "TransitionTracker interpolates Tailwind transition-colors and transition-transform" {
  let engine = @FabricStyle.StyleEngine::new()
  let tracker = @FabricStyle.TransitionTracker::new()
  let base = engine.resolve(
    class_str="bg-blue-500 hover:bg-red-500 transition-colors duration-200",
    states=0U,
  )
  let hovered = engine.resolve(
    class_str="bg-blue-500 hover:bg-red-500 transition-colors duration-200",
    states=@Tailwind.TW_STATE_HOVERED,
  )
  let start = tracker.sync_target(1, Some(base.visuals), hovered.visuals)
  assert_eq(start.view.background, base.visuals.view.background)
  assert_true(tracker.has_active())

  let mid_updates = tracker.step(100.0)
  assert_eq(mid_updates.length(), 1)
  let mid_bg = mid_updates[0].1.view.background
  assert_true(mid_bg != base.visuals.view.background)
  assert_true(mid_bg != hovered.visuals.view.background)

  let end_updates = tracker.step(150.0)
  assert_eq(end_updates.length(), 1)
  assert_eq(end_updates[0].1.view.background, hovered.visuals.view.background)
  assert_false(tracker.has_active())
}

///|
test "measure_system_control returns platform HIG/Material metrics with ControlSize scaling & max_width clamp" {
  let mac_sw = @FabricStyle.measure_system_control(MacOS, Switch)
  assert_eq(mac_sw, @Taffy.Size::new(width=38.0, height=22.0))
  let ios_sw = @FabricStyle.measure_system_control(IOS, Switch)
  assert_eq(ios_sw, @Taffy.Size::new(width=51.0, height=31.0))
  let mini_btn = @FabricStyle.measure_system_control(
    MacOS,
    Button(Push),
    control_size=Mini,
    text="Save",
  )
  let large_btn = @FabricStyle.measure_system_control(
    MacOS,
    Button(Push),
    control_size=Large,
    text="Save",
  )
  assert_true(large_btn.height > mini_btn.height)
  assert_true(large_btn.width > mini_btn.width)
  let clamped = @FabricStyle.measure_system_control(
    Android,
    PopUp,
    options=["Very Long Option Label For Clamping Test"],
    max_width=100.0,
  )
  assert_eq(clamped.width, 100.0)
  assert_eq(clamped.height, 40.0)
}

///|
test "can_elide_view detects pure layout containers vs painted/interactive/system views" {
  let engine = @FabricStyle.StyleEngine::new()
  let pure_layout = engine.resolve(class_str="flex flex-col p-4 gap-2")
  assert_true(@FabricStyle.can_elide_view(pure_layout.visuals))
  assert_false(
    @FabricStyle.can_elide_view(pure_layout.visuals, has_events=true),
  )
  assert_false(
    @FabricStyle.can_elide_view(
      pure_layout.visuals,
      tracked_states=@Tailwind.TW_STATE_HOVERED,
    ),
  )
  let painted = engine.resolve(class_str="flex p-4 bg-blue-500")
  assert_false(@FabricStyle.can_elide_view(painted.visuals))
  let sys = engine.resolve(
    default_chrome=@FabricStyle.ChromeMode::System(
      @FabricStyle.SystemChromeSpec::new(Switch),
    ),
  )
  assert_false(@FabricStyle.can_elide_view(sys.visuals))
  let no_select = engine.resolve(class_str="select-none")
  assert_false(@FabricStyle.can_elide_view(no_select.visuals))
  let snap_item = engine.resolve(class_str="snap-center")
  assert_false(@FabricStyle.can_elide_view(snap_item.visuals))
}

///|
test "user-select cascade: 4 states, later-wins, variant gating, and inline Unset" {
  let engine = @FabricStyle.StyleEngine::new()
  assert_eq(engine.resolve_user_select(""), Default)
  assert_eq(engine.resolve_user_select("w-full overflow-y-auto"), Default)
  assert_eq(@FabricStyle.UserSelectMode::Default.to_css(), "")
  assert_true(@FabricStyle.UserSelectMode::Default.is_selectable())

  assert_eq(engine.resolve_user_select("select-none"), None_)
  assert_eq(@FabricStyle.UserSelectMode::None_.to_css(), "none")
  assert_false(@FabricStyle.UserSelectMode::None_.is_selectable())

  assert_eq(engine.resolve_user_select("select-text"), Text)
  assert_eq(@FabricStyle.UserSelectMode::Text.to_css(), "text")
  assert_true(@FabricStyle.UserSelectMode::Text.is_selectable())

  assert_eq(engine.resolve_user_select("select-auto"), Auto)
  assert_eq(@FabricStyle.UserSelectMode::Auto.to_css(), "auto")

  assert_eq(engine.resolve_user_select("select-all"), All)
  assert_eq(@FabricStyle.UserSelectMode::All.to_css(), "all")

  // Later token wins across all 4 modes
  assert_eq(engine.resolve_user_select("select-text select-none"), None_)
  assert_eq(engine.resolve_user_select("select-none select-all"), All)
  assert_eq(engine.resolve_user_select("select-all select-auto"), Auto)

  // Prefixed variants are inactive without matching state/breakpoint
  assert_eq(engine.resolve_user_select("hover:select-none"), Default)
  assert_eq(engine.resolve_user_select("focus:select-text"), Default)
  assert_eq(engine.resolve_user_select("md:select-all"), Default)

  // Live hover state activates and exits cleanly via StyleEngine::resolve
  let hovered = engine.resolve(
    class_str="hover:select-none",
    states=@Tailwind.TW_STATE_HOVERED,
  )
  assert_eq(hovered.visuals.view.user_select, None_)
  let unhovered = engine.resolve(class_str="hover:select-none", states=0U)
  assert_eq(unhovered.visuals.view.user_select, Default)
  let (vp, changed) = @FabricStyle.diff_visuals(
    Some(hovered.visuals),
    unhovered.visuals,
  )
  assert_true(changed)
  assert_eq(vp.user_select, Set(Default))

  // Inline StylePatch override & Unset fallback to class
  let inline_over : @FabricStyle.StylePatch = {
    ..@FabricStyle.StylePatch::empty(),
    user_select: Override(None_),
  }
  let r_over = engine.resolve(class_str="select-text", inline_patch=inline_over)
  assert_eq(r_over.visuals.view.user_select, None_)
  let inline_unset : @FabricStyle.StylePatch = {
    ..@FabricStyle.StylePatch::empty(),
    user_select: Unset,
  }
  let r_unset = engine.resolve(
    class_str="select-text",
    inline_patch=inline_unset,
  )
  assert_eq(r_unset.visuals.view.user_select, Text)

  // Native SetUserSelectMode: hover:select-all, !important rank, and window-inactive:select-all
  let hover_all_off = engine.resolve(class_str="hover:select-all", states=0U)
  assert_eq(hover_all_off.visuals.view.user_select, Default)
  let hover_all_on = engine.resolve(
    class_str="hover:select-all",
    states=@Tailwind.TW_STATE_HOVERED,
  )
  assert_eq(hover_all_on.visuals.view.user_select, All)
  assert_eq(engine.resolve_user_select("!select-none select-all"), None_)
  let win_inactive_inh : @FabricStyle.InheritedContext = {
    ..@FabricStyle.InheritedContext::default(),
    window_active: false,
  }
  let win_inactive_all = engine.resolve(
    class_str="window-inactive:select-all",
    inherited=win_inactive_inh,
  )
  assert_eq(win_inactive_all.visuals.view.user_select, All)
}

///|
test "scroll CSS cascade: behavior, snap, padding/margin, overscroll, ordering, and spacing_unit" {
  let engine = @FabricStyle.StyleEngine::new()

  let smooth = engine.resolve_scroll_style("overflow-auto scroll-smooth")
  assert_eq(smooth.behavior, Smooth)
  assert_eq(smooth.behavior_css(), "smooth")

  let auto = engine.resolve_scroll_style("scroll-auto")
  assert_eq(auto.behavior_css(), "auto")

  let snap = engine.resolve_scroll_style("snap-x snap-mandatory")
  assert_eq(snap.snap_type_css(), "x mandatory")
  let snap_rev = engine.resolve_scroll_style("snap-mandatory snap-x")
  assert_eq(snap_rev.snap_type_css(), "x mandatory")
  let prox = engine.resolve_scroll_style("snap-y")
  assert_eq(prox.snap_type_css(), "y proximity")
  let align = engine.resolve_scroll_style("snap-center snap-always")
  assert_eq(align.snap_align_css(), "center")
  assert_eq(align.snap_stop_css(), "always")
  let none = engine.resolve_scroll_style("snap-none")
  assert_eq(none.snap_type_css(), "none")
  let none_after = engine.resolve_scroll_style(
    "snap-x snap-mandatory snap-none",
  )
  assert_eq(none_after.snap_type_css(), "none")

  let pad = engine.resolve_scroll_style("scroll-px-6")
  assert_true(pad.has_padding())
  assert_eq(pad.pad_left, Some(24.0))
  assert_eq(pad.pad_right, Some(24.0))
  assert_eq(pad.pad_top, None)
  assert_eq(pad.padding_left_css(), "24px")
  assert_eq(pad.padding_right_css(), "24px")
  assert_eq(pad.padding_top_css(), "")
  assert_eq(pad.padding_insets(), (0.0, 24.0, 0.0, 24.0))

  // Shorthand before longhand vs longhand before shorthand
  let all = engine.resolve_scroll_style("scroll-p-4 scroll-pt-2")
  assert_eq(all.pad_top, Some(8.0))
  assert_eq(all.pad_left, Some(16.0))
  let all_rev = engine.resolve_scroll_style("scroll-pt-2 scroll-p-4")
  assert_eq(all_rev.pad_top, Some(16.0))
  assert_eq(all_rev.pad_left, Some(16.0))

  // Arbitrary length & negative scroll-margin
  let arb = engine.resolve_scroll_style("scroll-p-[12px] -scroll-mt-2")
  assert_eq(arb.pad_top, Some(12.0))
  assert_eq(arb.pad_right, Some(12.0))
  assert_eq(arb.margin_top, Some(-8.0))
  assert_eq(arb.margin_top_css(), "-8px")

  // Logical scroll-ps-4 respects RTL
  let rtl_inh : @FabricStyle.InheritedContext = {
    ..@FabricStyle.InheritedContext::default(),
    rtl: true,
    viewport_w: 0.0,
  }
  let rtl_pad = engine.resolve_scroll_style("scroll-ps-4", inherited=rtl_inh)
  assert_eq(rtl_pad.pad_right, Some(16.0))
  assert_eq(rtl_pad.pad_left, None)

  // Overscroll shorthand + axis longhand ordering
  let ov = engine.resolve_scroll_style("overscroll-contain overscroll-y-none")
  assert_eq(ov.overscroll_css(), "contain")
  assert_eq(ov.overscroll_x_css(), "")
  assert_eq(ov.overscroll_y_css(), "none")
  assert_eq(ov.effective_overscroll(vertical=true), None_)
  assert_eq(ov.effective_overscroll(vertical=false), Contain)
  let ov_rev = engine.resolve_scroll_style(
    "overscroll-y-none overscroll-contain",
  )
  assert_eq(ov_rev.overscroll_css(), "contain")
  assert_eq(ov_rev.overscroll_y_css(), "")
  assert_eq(ov_rev.effective_overscroll(vertical=true), Contain)

  // Prefixed variants ignored in static resolution
  let ignored = engine.resolve_scroll_style("hover:scroll-smooth md:snap-x")
  assert_false(ignored.is_specified())

  // Custom design spacing_unit propagates through Tailwind compiler
  let ds = @TailwindTokens.default_design_system().extend_spec(tokens_patch={
    ..@TailwindTokens.DesignTokensPatch::empty(),
    spacing_unit: Some(8.0),
  })
  let custom_engine = @FabricStyle.StyleEngine::new(design=ds)
  let scaled = custom_engine.resolve_scroll_style("scroll-px-6")
  assert_eq(scaled.pad_left, Some(48.0))
  assert_eq(scaled.padding_left_css(), "48px")
}

///|
test "tailwind 0.5.0 signature styles: token-painted shadows & ring theme pass" {
  let design = @TailwindTokens.joyful_tactile_design_system()
  let engine = @FabricStyle.StyleEngine::new(design~)
  let cls = "bg-card shadow-(--shadow-card) ring-2 ring-focus-halo"
  let bits = engine.theme_bits_for(cls)
  assert_true((bits & @FabricStyle.THEME_BIT_BG) != 0U)
  assert_true((bits & @FabricStyle.THEME_BIT_SHADOW) != 0U)
  assert_true(
    (engine.theme_bits_for("ring-focus-halo") & @FabricStyle.THEME_BIT_SHADOW) !=
    0U,
  )
  assert_true(
    (
      engine.theme_bits_for("dark:inset-shadow-sm") &
      @FabricStyle.THEME_BIT_SHADOW
    ) !=
    0U,
  )
  assert_eq(
    engine.theme_bits_for("inset-shadow-sm"),
    @FabricStyle.THEME_BIT_NONE,
  )

  let light_ctx = @FabricStyle.InheritedContext::default()
  let dark_ctx : @FabricStyle.InheritedContext = { ..light_ctx, dark: true, }
  let r_light = engine.resolve(class_str=cls, inherited=light_ctx)
  let light_shadows = r_light.visuals.view.shadows
  assert_true(light_shadows.length() > 0)
  let light_edge = design.resolve_color("edge", dark=false)
  let dark_edge = design.resolve_color("edge", dark=true)
  let light_halo = design.resolve_color("focus-halo", dark=false)
  let dark_halo = design.resolve_color("focus-halo", dark=true)
  assert_true(light_edge != dark_edge)
  assert_true(light_shadows.iter().any(fn(s) { Some(s.color) == light_edge }))
  assert_true(light_shadows.iter().any(fn(s) { Some(s.color) == light_halo }))

  let patches = engine.resolve_color_only_theme_pass(
    [
      {
        node_id: 1,
        class_str: cls,
        states: 0U,
        bits,
        prev_visuals: r_light.visuals,
      },
    ],
    dark_ctx,
  )
  assert_eq(patches.length(), 1)
  let dark_shadows = patches[0].visuals.view.shadows
  assert_true(dark_shadows.length() > 0)
  assert_true(dark_shadows.iter().any(fn(s) { Some(s.color) == dark_edge }))
  assert_true(dark_shadows.iter().any(fn(s) { Some(s.color) == dark_halo }))
}

///|
test "[--tw-shadow-color:var(--color-*)] recolors the shadow per appearance" {
  let design = @TailwindTokens.vaporwave_pixel_design_system()
  let engine = @FabricStyle.StyleEngine::new(design~)
  let cls = "bg-primary shadow-(--shadow-control) [--tw-shadow-color:var(--color-primary-edge)]"
  let light_ctx = @FabricStyle.InheritedContext::default()
  let dark_ctx : @FabricStyle.InheritedContext = { ..light_ctx, dark: true, }
  let want_light = design.resolve_color("primary-edge", dark=false)
  let want_dark = design.resolve_color("primary-edge", dark=true)
  assert_true(want_light is Some(_) && want_dark is Some(_))
  assert_true(want_light != want_dark)
  let light = engine.resolve(class_str=cls, inherited=light_ctx).visuals.view.shadows
  let dark = engine.resolve(class_str=cls, inherited=dark_ctx).visuals.view.shadows
  assert_true(light.length() > 0 && dark.length() > 0)
  assert_true(
    light.iter().all(fn(s) { s.inset || Some(s.color) == want_light }),
  )
  assert_true(dark.iter().all(fn(s) { s.inset || Some(s.color) == want_dark }))
  // Without the override the shadow keeps its own edge token.
  let plain = engine.resolve(
      class_str="bg-primary shadow-(--shadow-control)",
      inherited=dark_ctx,
    ).visuals.view.shadows
  assert_true(plain.iter().all(fn(s) { Some(s.color) != want_dark }))
}
