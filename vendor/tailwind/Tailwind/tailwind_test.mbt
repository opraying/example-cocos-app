///|
test "Tailwind v4 paired text-xs/text-5xl and leading override order" {
  let xs = @Tailwind.compile_tw_classes("text-xs").resolve(
    @Tailwind.TwContext::default(),
  )
  assert_eq(xs.font_size, Some(12.0))
  assert_eq(xs.resolved_line_height_points(), Some(16.0))

  let xl5 = @Tailwind.compile_tw_classes("text-5xl").resolve(
    @Tailwind.TwContext::default(),
  )
  assert_eq(xl5.font_size, Some(48.0))
  assert_eq(xl5.resolved_line_height_points(), Some(48.0))

  // leading-* wins regardless of token order
  let s1 = @Tailwind.compile_tw_classes("text-xs leading-loose").resolve(
    @Tailwind.TwContext::default(),
  )
  assert_eq(s1.resolved_line_height_points(), Some(24.0))
  let s2 = @Tailwind.compile_tw_classes("leading-loose text-xs").resolve(
    @Tailwind.TwContext::default(),
  )
  assert_eq(s2.resolved_line_height_points(), Some(24.0))
}

///|
test "flex axis rule: flex -> Row, flex-col flex -> Column, unstyled -> None" {
  let bare = @Tailwind.compile_tw_classes("p-4")
  let s_bare = bare.resolve(@Tailwind.TwContext::default())
  assert_eq(bare.has_display_flex, false)
  assert_eq(s_bare.display, None)
  assert_eq(s_bare.flex_direction, None)

  let flex_only = @Tailwind.compile_tw_classes("flex gap-2")
  let s_flex = flex_only.resolve(@Tailwind.TwContext::default())
  assert_eq(flex_only.has_display_flex, true)
  assert_eq(s_flex.display, Some(@Tailwind.Display::Flex))
  assert_eq(s_flex.flex_direction, Some(@Tailwind.FlexDirection::Row))

  let col_flex = @Tailwind.compile_tw_classes("flex-col flex")
  let s_col = col_flex.resolve(@Tailwind.TwContext::default())
  assert_eq(col_flex.has_display_flex, true)
  assert_eq(s_col.flex_direction, Some(@Tailwind.FlexDirection::Column))
}

///|
test "gap, sizing, flex-1, overflow, grid, negative utilities, and arbitrary values" {
  let c = @Tailwind.compile_tw_classes(
    "gap-x-4 gap-y-2 w-1/2 max-w-md flex-1 overflow-x-hidden overflow-y-auto grid-cols-3 col-span-2 -mt-2 -translate-x-1/2 -z-10 -rotate-45 -tracking-wide aspect-video",
  )
  assert_eq(c.unknown.length(), 0)
  let s = c.resolve(@Tailwind.TwContext::default())
  assert_eq(s.column_gap, Some(@Tailwind.CssLength::Points(16.0)))
  assert_eq(s.row_gap, Some(@Tailwind.CssLength::Points(8.0)))
  assert_eq(s.width, Some(@Tailwind.CssLength::Percent(50.0)))
  assert_eq(s.max_width, Some(@Tailwind.CssLength::Points(448.0)))
  assert_eq(s.flex_grow, Some(1.0))
  assert_eq(s.flex_shrink, Some(1.0))
  assert_eq(s.flex_basis, Some(@Tailwind.CssLength::Percent(0.0)))
  assert_eq(s.overflow_x, Some(@Tailwind.OverflowMode::Hidden))
  assert_eq(s.overflow_y, Some(@Tailwind.OverflowMode::Auto))
  assert_eq(s.grid_cols, Some(3))
  assert_eq(s.col_span, Some(2))
  assert_eq(s.margin_top, Some(@Tailwind.CssLength::Points(-8.0)))
  assert_eq(s.z_index, -10)
  assert_eq(s.transforms, [
    @Tailwind.TransformOp::TranslateXPercent(-50.0),
    @Tailwind.TransformOp::RotateDeg(-45.0),
  ])
  assert_eq(s.letter_spacing_em, Some(-0.025))
  match s.resolved_letter_spacing_points(fallback_font_size=16.0) {
    Some(ls) => assert_true((ls + 0.4).abs() < 0.001)
    None => fail("expected negative tracking")
  }
  let sheet = @Tailwind.TailwindSheet::new()
  sheet.add_classes("tracking-tight -tracking-wide")
  let tw_css = sheet.to_css()
  assert_true(tw_css.contains("letter-spacing: -0.025em;"))
  match s.aspect_ratio {
    Some(r) => assert_true((r - 16.0 / 9.0).abs() < 0.0001)
    None => fail("expected aspect-video")
  }
}

///|
test "compound variants, leading/trailing ! important, and Tailwind v4 cascade" {
  let c = @Tailwind.compile_tw_classes(
    "bg-surface hover:bg-red-500 sm:hover:bg-accent/50 focus-visible:ring-4 checked:focus-visible:ring-2 !p-2 p-8 mt-4! mt-8",
  )
  assert_eq(c.unknown.length(), 0)
  let desktop_hover : @Tailwind.TwContext = {
    ..@Tailwind.TwContext::default(),
    window_width: 800.0,
    states: @Tailwind.TW_STATE_HOVERED,
  }
  let s1 = c.resolve(desktop_hover)
  assert_eq(s1.background_color.r(), 37)
  assert_eq(s1.background_color.g(), 99)
  assert_eq(s1.background_color.b(), 235)
  assert_eq(s1.background_color.a(), 128)
  assert_eq(s1.padding_top, Some(@Tailwind.CssLength::Points(8.0)))
  assert_eq(s1.margin_top, Some(@Tailwind.CssLength::Points(16.0)))

  let mobile_hover : @Tailwind.TwContext = {
    ..@Tailwind.TwContext::default(),
    window_width: 390.0,
    states: @Tailwind.TW_STATE_HOVERED,
  }
  let s2 = c.resolve(mobile_hover)
  assert_eq(s2.background_color.r(), 251)
  assert_eq(s2.background_color.g(), 44)
  assert_eq(s2.background_color.b(), 54)

  let checked_fv : @Tailwind.TwContext = {
    ..@Tailwind.TwContext::default(),
    states: @Tailwind.TW_STATE_CHECKED | @Tailwind.TW_STATE_FOCUS_VISIBLE,
  }
  let s3 = c.resolve(checked_fv)
  assert_eq(s3.box_shadows.length(), 1)
  assert_eq(s3.box_shadows[0].spread, 2.0)
}

///|
test "CSS-vars, /alpha on hex, named group/card, peer, @container, open, data, aria" {
  let c = @Tailwind.compile_tw_classes(
    "@container/card group/card peer/input rounded-(--radius-card) p-[var(--card-pad)] bg-[#1e293b]/80 border border-white/10 data-[state=open]:opacity-100 aria-[expanded=true]:z-50 group-hover/card:underline group-[data-active=true]/card:italic peer-checked/input:bg-blue-600 peer-[data-error=yes]/input:border-red-500 @md/card:w-96 open:shadow-lg",
  )
  assert_eq(c.unknown.length(), 0)
  assert_eq(c.groups, ["card"])
  assert_eq(c.peers, ["input"])
  assert_eq(c.containers, ["card"])

  let ctx : @Tailwind.TwContext = {
    ..@Tailwind.TwContext::default(),
    states: @Tailwind.TW_STATE_OPEN,
    container_widths: Map([("card", 500.0)]),
    data_attrs: Map([("state", "open")]),
    aria_attrs: Map([("expanded", "true")]),
    group_states: Map([("card", @Tailwind.TW_STATE_HOVERED)]),
    group_attrs: Map([("card", Map([("active", "true")]))]),
    peer_states: Map([("input", @Tailwind.TW_STATE_CHECKED)]),
    peer_attrs: Map([("input", Map([("error", "yes")]))]),
  }
  let s = c.resolve(ctx)
  assert_eq(s.is_container, true)
  assert_eq(s.container_name, Some("card"))
  assert_eq(s.border_radius, 12.0)
  assert_eq(s.padding_top, Some(@Tailwind.CssLength::Points(16.0)))
  assert_eq(s.background_color, @Tailwind.RgbaColor::rgba(21, 93, 252))
  assert_eq(s.border_color, @Tailwind.RgbaColor::rgba(251, 44, 54))
  assert_eq(s.z_index, 50)
  assert_eq(s.text_decoration, Some(@Tailwind.TextDecoration::underline()))
  assert_eq(s.italic, Some(true))
  assert_eq(s.width, Some(@Tailwind.CssLength::Points(384.0)))
  assert_eq(s.box_shadows.length(), 2)

  // Verify arbitrary hex /alpha without peer override
  let base_hex = @Tailwind.compile_tw_classes("bg-[#1e293b]/80").resolve(
    @Tailwind.TwContext::default(),
  )
  assert_eq(base_hex.background_color.r(), 0x1E)
  assert_eq(base_hex.background_color.g(), 0x29)
  assert_eq(base_hex.background_color.b(), 0x3B)
  assert_eq(base_hex.background_color.a(), 204)
}

///|
test "TwContext::diff_deps computes minimal incremental dirty masks" {
  let base = @Tailwind.TwContext::default()
  assert_eq(@Tailwind.TwContext::diff_deps(base, base), 0U)

  let dark_ctx : @Tailwind.TwContext = { ..base, dark: true, }
  assert_eq(
    @Tailwind.TwContext::diff_deps(base, dark_ctx),
    @Tailwind.TW_DEP_DARK,
  )

  let resized : @Tailwind.TwContext = {
    ..base,
    window_width: 640.0,
    container_widths: Map([("card", 320.0)]),
    rtl: true,
    reduce_motion: true,
  }
  assert_eq(
    @Tailwind.TwContext::diff_deps(base, resized),
    @Tailwind.TW_DEP_WIDTH |
    @Tailwind.TW_DEP_CONTAINER |
    @Tailwind.TW_DEP_RTL |
    @Tailwind.TW_DEP_MOTION,
  )

  let interactive : @Tailwind.TwContext = {
    ..base,
    states: @Tailwind.TW_STATE_HOVERED,
    position: @Tailwind.TW_POS_FIRST,
    group_states: Map([("", @Tailwind.TW_STATE_HOVERED)]),
    peer_states: Map([("", @Tailwind.TW_STATE_CHECKED)]),
    data_attrs: Map([("open", "true")]),
    current_color: 0xFF0000FFU,
  }
  assert_eq(
    @Tailwind.TwContext::diff_deps(base, interactive),
    @Tailwind.TW_DEP_STATE |
    @Tailwind.TW_DEP_POSITION |
    @Tailwind.TW_DEP_GROUP |
    @Tailwind.TW_DEP_PEER |
    @Tailwind.TW_DEP_DATA |
    @Tailwind.TW_DEP_CURRENT_COLOR,
  )
}

///|
test "TailwindCompiler bounded LRU eviction, hit/miss tracking, and presets" {
  let compiler = @Tailwind.TailwindCompiler::new(max_entries=2)
  let _ = compiler.compile("p-2")
  let _ = compiler.compile("p-4")
  assert_eq(compiler.cache_len(), 2)
  assert_eq(compiler.misses(), 2L)
  // Touch "p-2" so "p-4" becomes LRU
  let _ = compiler.compile("p-2")
  assert_eq(compiler.hits(), 1L)
  // Insert "p-6" -> evicts "p-4", keeps "p-2" and "p-6"
  let _ = compiler.compile("p-6")
  assert_eq(compiler.cache_len(), 2)
  assert_eq(compiler.misses(), 3L)
  let _ = compiler.compile("p-2")
  assert_eq(compiler.hits(), 2L)

  // Design switch clears cache
  let eightbit = @Tailwind.eightbit_design_system()
  compiler.set_design(eightbit)
  assert_eq(compiler.cache_len(), 0)
  let card = compiler.resolve(
    eightbit.part_class("card.root"),
    @Tailwind.TwContext::default(),
  )
  assert_eq(card.border_radius, 0.0)
  assert_eq(card.border_width, 2.0)
  assert_eq(card.box_shadows.length(), 1)
  assert_eq(card.box_shadows[0].dx, 4.0)
  assert_eq(card.font_family, Some("mono"))
}

///|
test "TailwindSheet deduplicates and emits deterministic cascade CSS" {
  let sheet = @Tailwind.TailwindSheet::new()
  sheet.add_classes("md:w-96 p-4 hover:bg-blue-700 p-4 @md/card:p-6")
  sheet.add_classes("p-4 hover:bg-blue-700 p-2!")
  assert_eq(sheet.rule_count(), 5)
  let css = sheet.to_css(include_theme_vars=true)
  assert_true(css.contains("--spacing: 4px;"))
  assert_true(css.contains(".p-4 { padding-top: 16px;"))
  assert_true(
    css.contains(
      ".hover\\:bg-blue-700:hover { background-color: rgb(20, 71, 230); }",
    ),
  )
  assert_true(
    css.contains("@media (min-width: 768px) { .md\\:w-96 { width: 384px; } }"),
  )
  assert_true(
    css.contains("@container card (min-width: 448px) { .\\@md\\/card\\:p-6 {"),
  )
  assert_true(css.contains(".p-2\\! { padding-top: 8px !important;"))
}

///|
test "position, direction, motion, breakpoint, and accessibility variants" {
  let c = @Tailwind.compile_tw_classes(
    "first:mt-0 last:mb-0 only:p-6 odd:bg-slate-50 even:bg-slate-100 rtl:border-s-4 ltr:border-e-2 motion-safe:duration-300 motion-reduce:transition-none min-[500px]:w-40 max-md:p-2 busy:opacity-50 invalid:border-red-500 expanded:rotate-90 aria-pressed:scale-95 indeterminate:opacity-75",
  )
  assert_eq(c.unknown.length(), 0)

  let ctx_rtl : @Tailwind.TwContext = {
    ..@Tailwind.TwContext::default(),
    rtl: true,
    reduce_motion: false,
    window_width: 600.0,
    position: @Tailwind.TW_POS_FIRST | @Tailwind.TW_POS_ODD,
    states: @Tailwind.TW_STATE_BUSY |
    @Tailwind.TW_STATE_INVALID |
    @Tailwind.TW_STATE_EXPANDED |
    @Tailwind.TW_STATE_ARIA_PRESSED,
  }
  let s = c.resolve(ctx_rtl)
  assert_eq(s.margin_top, Some(@Tailwind.CssLength::Points(0.0)))
  assert_eq(s.background_color, @Tailwind.RgbaColor::rgba(248, 250, 252))
  assert_eq(s.width, Some(@Tailwind.CssLength::Points(160.0)))
  assert_eq(s.padding_top, Some(@Tailwind.CssLength::Points(8.0)))
  assert_eq(s.opacity, 0.5)
  match s.border_sides {
    Some(bs) => {
      // border-s-4 in RTL maps to right_width
      assert_eq(bs.right_width, 4.0)
      assert_eq(bs.left_width, 0.0)
    }
    None => fail("expected border_sides")
  }
  assert_eq(s.transforms, [
    @Tailwind.TransformOp::RotateDeg(90.0),
    @Tailwind.TransformOp::ScaleX(0.95),
    @Tailwind.TransformOp::ScaleY(0.95),
  ])
  match s.transition {
    Some(tr) => assert_eq(tr.duration_ms, 300.0)
    None => fail("expected transition")
  }

  let ctx_reduce : @Tailwind.TwContext = {
    ..@Tailwind.TwContext::default(),
    reduce_motion: true,
  }
  let s_red = c.resolve(ctx_reduce)
  assert_eq(s_red.transition, None)
}

///|
test "filters, outlines, transforms, transitions, grid tracks, dividers, and shadcn preset" {
  let c = @Tailwind.compile_tw_classes(
    "blur-sm brightness-125 contrast-150 grayscale saturate-50 sepia invert -hue-rotate-30 outline-2 outline-offset-4 outline-dashed outline-blue-500 origin-top-left perspective-near skew-x-12 ease-spring-snappy select-none pointer-events-none invisible",
  )
  assert_eq(c.unknown.length(), 0)
  let s = c.resolve(@Tailwind.TwContext::default())
  match s.filter {
    Some(f) => {
      assert_eq(f.blur_px, Some(8.0))
      assert_eq(f.brightness, Some(1.25))
      assert_eq(f.contrast, Some(1.5))
      assert_eq(f.grayscale, Some(1.0))
      assert_eq(f.saturate, Some(0.5))
      assert_eq(f.sepia, Some(1.0))
      assert_eq(f.invert, Some(1.0))
      assert_eq(f.hue_rotate_deg, Some(-30.0))
    }
    None => fail("expected filter spec")
  }
  match s.outline {
    Some(o) => {
      assert_eq(o.width, 2.0)
      assert_eq(o.offset, 4.0)
      assert_eq(o.style, @Tailwind.BorderLineStyle::Dashed)
    }
    None => fail("expected outline")
  }
  assert_eq(s.transform_origin, Some("top left"))
  assert_eq(s.user_select, Some(false))
  assert_eq(s.pointer_events, Some(@Tailwind.PointerEvents::None_))
  assert_eq(s.hidden, true)
  match s.transition {
    Some(tr) => assert_eq(tr.spring, Some((438.6, 35.6, 1.0)))
    None => fail("expected spring transition")
  }

  // Grid tracks, space-y, divide-y, shadcn preset, custom selector CSS
  let c_grid = @Tailwind.compile_tw_classes(
    "grid grid-cols-[200px_1fr_auto_25%] grid-flow-row-dense col-end-4 row-end-auto space-y-2 divide-y-2 divide-slate-300 shadow-(--shadow-card) font-mono",
  )
  assert_eq(c_grid.unknown.length(), 0)
  let st_g = @Tailwind.ResolvedStyle::default()
  let props_g = @Tailwind.ClassProps::default()
  c_grid.apply_with_props(
    @Tailwind.TwContext::default(),
    @Tailwind.default_design_system(),
    st_g,
    props_g,
  )
  assert_eq(st_g.display, Some(@Tailwind.Display::Grid))
  assert_eq(st_g.grid_col_end, Some(4))
  assert_eq(st_g.grid_row_end, Some(0))
  assert_eq(st_g.grid_auto_flow, Some(@Tailwind.GridAutoFlowSpec::RowDense))
  assert_eq(st_g.row_gap, Some(@Tailwind.CssLength::Points(8.0)))
  assert_eq(props_g.divide_y, Some(2.0))
  assert_eq(st_g.font_family, Some("mono"))
  assert_eq(
    st_g.grid_col_tracks,
    Some([
      @Tailwind.GridTrackSpec::Px(200.0),
      @Tailwind.GridTrackSpec::Fr(1.0),
      @Tailwind.GridTrackSpec::Auto,
      @Tailwind.GridTrackSpec::Percent(0.25),
    ]),
  )
  let custom_css = c_grid.to_css_for_selector("my-grid")
  assert_true(custom_css.contains(".my-grid { display: grid; }"))
  assert_true(
    custom_css.contains(
      ".my-grid { grid-template-columns: 200px 1fr auto 25%; }",
    ),
  )

  let shadcn = @Tailwind.shadcn_design_system()
  let sh_btn = @Tailwind.compile_tw_classes(
    shadcn.part_class("button.root.secondary.md"),
    design=shadcn,
  ).resolve(@Tailwind.TwContext::default(), design=shadcn)
  assert_eq(sh_btn.height, Some(@Tailwind.CssLength::Points(32.0)))
  assert_eq(sh_btn.border_radius, 6.0)
  assert_eq(sh_btn.border_width, 1.0)
}

///|
test "Show implementations format Tailwind compiler and style types" {
  let ctx = @Tailwind.TwContext::default()
  assert_true("\{ctx}".contains("window_width"))
  let compiled = @Tailwind.compile_tw_classes("hover:bg-blue-600 p-4")
  assert_true("\{compiled}".contains("rules"))
  assert_true("\{compiled.rules[0]}".contains("raw_token"))
  assert_true("\{compiled.rules[0].cond}".contains("states"))
  assert_true("\{compiled.rules[0].rank}".contains("keys"))
  assert_true("\{compiled.rules[0].decls[0]}".contains("SetPadding"))
  let resolved = compiled.resolve(ctx)
  assert_true("\{resolved}".contains("padding_top"))
}

///|
test "0.3.1 default and custom design LRU cache paths, math/url brackets, and streamed CSS nesting" {
  // Default design fast-path returns cached CompiledClassList on StringView hit
  let c1 = @Tailwind.compile_tw_classes("p-4 bg-surface")
  let c2 = @Tailwind.compile_tw_classes("p-4 bg-surface")
  assert_true(physical_equal(c1, c2))

  // Preset & custom design caches stay isolated from default and hit by StringView
  let sh = @Tailwind.shadcn_design_system()
  let eb = @Tailwind.eightbit_design_system()
  let c_sh1 = @Tailwind.compile_tw_classes("p-4 rounded-md", design=sh)
  let c_sh2 = @Tailwind.compile_tw_classes("p-4 rounded-md", design=sh)
  assert_true(physical_equal(c_sh1, c_sh2))
  let c_eb = @Tailwind.compile_tw_classes("p-4 rounded-md", design=eb)
  assert_eq(
    c_sh1.resolve(@Tailwind.TwContext::default(), design=sh).border_radius,
    6.0,
  )
  assert_eq(
    c_eb.resolve(@Tailwind.TwContext::default(), design=eb).border_radius,
    0.0,
  )

  // Bounded custom design cache handles > 32 distinct designs cleanly
  for i = 0; i < 40; i = i + 1 {
    let custom = @Tailwind.default_design_system().extend_spec(
      name="custom-\{i}",
      tokens_patch={
        ..@Tailwind.DesignTokensPatch::empty(),
        spacing_unit: Some((i + 1).to_double()),
      },
    )
    let compiled = @Tailwind.compile_tw_classes("p-1", design=custom)
    let st = compiled.resolve(@Tailwind.TwContext::default(), design=custom)
    assert_eq(
      st.padding_top,
      Some(@Tailwind.CssLength::Points((i + 1).to_double())),
    )
  }

  // UTF-16 unwrap_bracket & normalize_css_math_spaces parity
  let math_c = @Tailwind.compile_tw_classes(
    "w-[calc(100%-2rem)] h-[calc(var(--nav-h)-10px)] content-['a\\_b_c'] mask-[url(my_mask_1.png)]",
  )
  assert_eq(math_c.unknown.length(), 0)
  let math_css = math_c.to_css_rules().join("\n")
  assert_true(math_css.contains("width: calc(100% - 2rem);"))
  assert_true(math_css.contains("height: calc(var(--nav-h) - 10px);"))
  assert_true(math_css.contains("content: 'a_b c';"))
  assert_true(math_css.contains("mask-image: url(my_mask_1.png);"))

  // Streamed render_rule_css preserves exact outermost-to-innermost at-rule nesting
  let sheet = @Tailwind.TailwindSheet::new()
  sheet.add_classes("print:md:@md/card:dark:starting:hover:p-4 p-2 pt-4")
  let css = sheet.to_css_with_options({
    ..@Tailwind.TailwindSheetOptions::tailwind_v4(),
    dark_strategy: @Tailwind.DarkStrategy::Media,
  })
  assert_true(
    css.contains(
      "@media print { @media (min-width: 768px) { @container card (min-width: 448px) { @media (prefers-color-scheme: dark) { @starting-style { @media (hover: hover) {",
    ),
  )
  // Shorthand p-2 emits before longhand pt-4
  let p2_idx = css.find(".p-2 {").unwrap()
  let pt4_idx = css.find(".pt-4 {").unwrap()
  assert_true(p2_idx < pt4_idx)
}

///|
test "4-state user-select utilities (select-none/text/auto/all) and variant gating" {
  let compiler = @Tailwind.TailwindCompiler::new()
  let base_ctx = @Tailwind.TwContext::default()

  let unset = compiler.resolve("w-full overflow-y-auto", base_ctx)
  assert_eq(unset.user_select_mode, None)
  assert_eq(unset.custom_props.get("user-select"), None)

  let s_none = compiler.resolve("select-none", base_ctx)
  assert_eq(s_none.user_select_mode, Some(@Tailwind.UserSelect::None_))
  assert_eq(s_none.user_select, Some(false))
  assert_eq(s_none.custom_props.get("user-select"), Some("none"))

  let s_text = compiler.resolve("select-text", base_ctx)
  assert_eq(s_text.user_select_mode, Some(@Tailwind.UserSelect::Text))
  assert_eq(s_text.user_select, Some(true))
  assert_eq(s_text.custom_props.get("user-select"), Some("text"))

  let s_auto = compiler.resolve("select-auto", base_ctx)
  assert_eq(s_auto.user_select_mode, Some(@Tailwind.UserSelect::Auto))
  assert_eq(s_auto.user_select, None)
  assert_eq(s_auto.custom_props.get("user-select"), Some("auto"))

  let s_all = compiler.resolve("select-all", base_ctx)
  assert_eq(s_all.user_select_mode, Some(@Tailwind.UserSelect::All))
  assert_eq(s_all.user_select, None)
  assert_eq(s_all.custom_props.get("user-select"), Some("all"))

  // Later token wins
  let s_override = compiler.resolve(
    "select-text select-none select-all", base_ctx,
  )
  assert_eq(s_override.user_select_mode, Some(@Tailwind.UserSelect::All))

  // Variant gating (hover:select-all inactive at default states, active on hover)
  let c_hover = @Tailwind.compile_tw_classes("hover:select-all")
  assert_eq(c_hover.unknown.length(), 0)
  assert_eq(c_hover.resolve(base_ctx).user_select_mode, None)
  let hover_ctx : @Tailwind.TwContext = {
    ..base_ctx,
    states: @Tailwind.TW_STATE_HOVERED,
  }
  assert_eq(
    c_hover.resolve(hover_ctx).user_select_mode,
    Some(@Tailwind.UserSelect::All),
  )

  // CSS rule emission
  let c_all = @Tailwind.compile_tw_classes("select-all")
  assert_eq(c_all.unknown.length(), 0)
  assert_true(c_all.to_css_rules().join("\n").contains("user-select: all;"))
}

///|
test "safe-area padding utilities (p-safe/px-safe/py-safe/pt-safe/pr-safe/pb-safe/pl-safe), deps mask, and additive padding" {
  let compiler = @Tailwind.TailwindCompiler::new()
  let portrait : @Tailwind.TwContext = {
    ..@Tailwind.TwContext::default(),
    safe_area: (59.0, 0.0, 34.0, 0.0),
  }
  let landscape_left : @Tailwind.TwContext = {
    ..@Tailwind.TwContext::default(),
    safe_area: (0.0, 0.0, 21.0, 59.0),
  }
  let landscape_right : @Tailwind.TwContext = {
    ..@Tailwind.TwContext::default(),
    safe_area: (0.0, 59.0, 21.0, 0.0),
  }

  // All 7 physical safe-area classes parse with zero unknown tokens and set TW_DEP_SAFE_AREA
  let all_safe = compiler.compile(
    "p-safe px-safe py-safe pt-safe pr-safe pb-safe pl-safe",
  )
  assert_eq(all_safe.unknown.length(), 0)
  assert_true((all_safe.deps & @Tailwind.TW_DEP_SAFE_AREA) != 0U)

  // Negative safe-area padding is rejected
  let neg_safe = compiler.compile("-p-safe -pt-safe")
  assert_eq(neg_safe.unknown, ["-p-safe", "-pt-safe"])

  // Plain padding does NOT carry TW_DEP_SAFE_AREA
  let plain_pad = compiler.compile("p-4 px-2 pt-3")
  assert_eq(plain_pad.deps & @Tailwind.TW_DEP_SAFE_AREA, 0U)

  // TwContext::diff_deps reports ONLY TW_DEP_SAFE_AREA when only safe_area changes
  assert_eq(portrait.diff_deps(landscape_left), @Tailwind.TW_DEP_SAFE_AREA)
  assert_eq(
    landscape_left.diff_deps(landscape_right),
    @Tailwind.TW_DEP_SAFE_AREA,
  )
  assert_eq(portrait.diff_deps(portrait), 0U)

  // Standalone p-safe / px-safe / py-safe / pt-safe / pr-safe / pb-safe / pl-safe
  let s_all = compiler.resolve("p-safe", portrait)
  assert_true(s_all.has_safe_area_padding())
  assert_eq(s_all.padding_top, Some(@Tailwind.CssLength::Points(59.0)))
  assert_eq(s_all.padding_right, None)
  assert_eq(s_all.padding_bottom, Some(@Tailwind.CssLength::Points(34.0)))
  assert_eq(s_all.padding_left, None)

  let s_px = compiler.resolve("px-safe", landscape_left)
  assert_eq(s_px.padding_left, Some(@Tailwind.CssLength::Points(59.0)))
  assert_eq(s_px.padding_top, None)
  assert_eq(s_px.padding_bottom, None)

  let s_pr = compiler.resolve("pr-safe", landscape_right)
  assert_eq(s_pr.padding_right, Some(@Tailwind.CssLength::Points(59.0)))
  assert_eq(s_pr.padding_left, None)

  let s_py = compiler.resolve("py-safe", portrait)
  assert_eq(s_py.padding_top, Some(@Tailwind.CssLength::Points(59.0)))
  assert_eq(s_py.padding_bottom, Some(@Tailwind.CssLength::Points(34.0)))

  let s_pl = compiler.resolve("pl-safe", landscape_left)
  assert_eq(s_pl.padding_left, Some(@Tailwind.CssLength::Points(59.0)))

  // Additive composition with regular p-*/px-*/py-*/pt-* is order-independent
  let s_add_a = compiler.resolve("px-4 py-3 pt-safe", portrait)
  let s_add_b = compiler.resolve("pt-safe px-4 py-3", portrait)
  assert_eq(s_add_a.padding_top, Some(@Tailwind.CssLength::Points(71.0)))
  assert_eq(s_add_a.padding_bottom, Some(@Tailwind.CssLength::Points(12.0)))
  assert_eq(s_add_a.padding_left, Some(@Tailwind.CssLength::Points(16.0)))
  assert_eq(s_add_a.padding_right, Some(@Tailwind.CssLength::Points(16.0)))
  assert_eq(s_add_b.padding_top, s_add_a.padding_top)
  assert_eq(s_add_b.padding_bottom, s_add_a.padding_bottom)
  assert_eq(s_add_b.padding_left, s_add_a.padding_left)
  assert_eq(s_add_b.padding_right, s_add_a.padding_right)

  // p-safe + p-4 adds safe-area on all 4 sides
  let s_both = compiler.resolve("p-4 p-safe", portrait)
  assert_eq(s_both.padding_top, Some(@Tailwind.CssLength::Points(75.0)))
  assert_eq(s_both.padding_right, Some(@Tailwind.CssLength::Points(16.0)))
  assert_eq(s_both.padding_bottom, Some(@Tailwind.CssLength::Points(50.0)))
  assert_eq(s_both.padding_left, Some(@Tailwind.CssLength::Points(16.0)))

  // Logical ps-safe / pe-safe respect RTL and carry TW_DEP_SAFE_AREA | TW_DEP_RTL
  let c_ps = compiler.compile("ps-safe")
  assert_eq(c_ps.deps, @Tailwind.TW_DEP_SAFE_AREA | @Tailwind.TW_DEP_RTL)
  let ltr_ctx : @Tailwind.TwContext = {
    ..@Tailwind.TwContext::default(),
    safe_area: (0.0, 20.0, 0.0, 44.0),
    rtl: false,
  }
  let rtl_ctx : @Tailwind.TwContext = { ..ltr_ctx, rtl: true, }
  assert_eq(
    c_ps.resolve(ltr_ctx).padding_left,
    Some(@Tailwind.CssLength::Points(44.0)),
  )
  assert_eq(
    c_ps.resolve(rtl_ctx).padding_right,
    Some(@Tailwind.CssLength::Points(20.0)),
  )

  // Reset via *-safe-0 (e.g. p-safe pt-safe-0)
  let s_reset = compiler.resolve("p-safe pt-safe-0", portrait)
  assert_eq(s_reset.safe_area_top, false)
  assert_eq(s_reset.safe_area_bottom, true)
  assert_eq(s_reset.padding_top, None)
  assert_eq(s_reset.padding_bottom, Some(@Tailwind.CssLength::Points(34.0)))

  // CSS emission uses env(safe-area-inset-*, 0px)
  let css_pt = compiler.compile("pt-safe").to_css_rules().join("\n")
  assert_true(css_pt.contains("padding-top: env(safe-area-inset-top, 0px);"))
  let css_px = compiler.compile("px-safe").to_css_rules().join("\n")
  assert_true(css_px.contains("padding-left: env(safe-area-inset-left, 0px);"))
  assert_true(
    css_px.contains("padding-right: env(safe-area-inset-right, 0px);"),
  )
}

///|
test "TwDecl::is_literal_color, is_theme_color, and CompiledClassList::is_fully_static" {
  let compiler = @Tailwind.TailwindCompiler::new()

  // Literal color utilities: arbitrary hex and static palette colors
  let lit = compiler.compile(
    "bg-[#123456] text-[#abcdef] border-red-500 ring-white",
  )
  assert_true(lit.is_fully_static())
  assert_false(lit.uses_theme_color())
  assert_eq(lit.rules.length(), 4)
  for r in lit.rules {
    for d in r.decls {
      assert_true(d.is_literal_color())
      assert_false(d.is_theme_color())
    }
  }

  // Theme-token color utilities: depend on theme palette, not literal colors
  let themed = compiler.compile("bg-surface text-label border-line ring-accent")
  assert_false(themed.is_fully_static())
  assert_true(themed.uses_theme_color())
  assert_eq(themed.rules.length(), 4)
  for r in themed.rules {
    for d in r.decls {
      assert_false(d.is_literal_color())
      assert_true(d.is_theme_color())
    }
  }

  // currentColor utilities are neither literal nor theme tokens, and not static
  let curr = compiler.compile("bg-current text-current border-current")
  assert_false(curr.is_fully_static())
  assert_false(curr.uses_theme_color())
  for r in curr.rules {
    for d in r.decls {
      assert_false(d.is_literal_color())
      assert_false(d.is_theme_color())
    }
  }

  // Non-color static layout utilities are fully static and not literal colors
  let layout_static = compiler.compile("flex flex-row gap-2 p-4 rounded-md")
  assert_true(layout_static.is_fully_static())
  assert_false(layout_static.uses_theme_color())
  for r in layout_static.rules {
    for d in r.decls {
      assert_false(d.is_literal_color())
      assert_false(d.is_theme_color())
    }
  }

  // Interactive variant with literal color is NOT fully static (depends on state)
  let hover_lit = compiler.compile("bg-[#112233] hover:bg-[#445566]")
  assert_false(hover_lit.is_fully_static())
  assert_false(hover_lit.uses_theme_color())

  // Empty class list is fully static
  assert_true(@Tailwind.CompiledClassList::empty().is_fully_static())
  assert_false(@Tailwind.CompiledClassList::empty().uses_theme_color())
}
