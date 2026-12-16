///|
test "apply_with_props_typed matches apply_with_props on all structured fields and omits CSS strings" {
  let design = @Tailwind.default_design_system()
  let classes = [
    "flex flex-col gap-2 p-4 rounded-xl border border-slate-500/50 shadow-lg inset-shadow-sm ring-2 ring-offset-2 ring-blue-500",
    "bg-linear-to-r from-red-500 via-green-500 to-blue-500 blur-md brightness-110 contrast-125 grayscale invert saturate-150 sepia",
    "backdrop-blur-md backdrop-brightness-90 translate-x-2 rotate-6 scale-105 transition duration-200 delay-75",
    "dark:bg-slate-900 hover:shadow-xl hover:bg-none",
  ]
  let ctx_light = @Tailwind.TwContext::default()
  let ctx_dark : @Tailwind.TwContext = {
    ..@Tailwind.TwContext::default(),
    dark: true,
    states: @Tailwind.TW_STATE_HOVERED,
  }
  for cls in classes {
    let compiled = @Tailwind.compile_tw_classes(cls, design~)
    for ctx in [ctx_light, ctx_dark] {
      let s_full = @Tailwind.ResolvedStyle::default()
      let p_full = @Tailwind.ClassProps::default()
      compiled.apply_with_props(ctx, design, s_full, p_full)

      let s_typed = @Tailwind.ResolvedStyle::default()
      let p_typed = @Tailwind.ClassProps::default()
      compiled.apply_with_props_typed(ctx, design, s_typed, p_typed)

      assert_eq(s_typed.box_shadow, None)
      assert_eq(s_typed.filter_css, None)
      assert_eq(s_typed.backdrop_filter_css, None)
      assert_eq(s_typed.background_image, None)

      s_full.box_shadow = None
      s_full.background_image = None
      s_full.filter_css = None
      s_full.backdrop_filter_css = None
      assert_eq(Show::to_string(s_typed), Show::to_string(s_full))
    }
  }
  // Verify full path still populates CSS strings when effects/shadows/gradients are present
  let s_fx = @Tailwind.ResolvedStyle::default()
  let p_fx = @Tailwind.ClassProps::default()
  @Tailwind.compile_tw_classes(
    "shadow-md blur-sm backdrop-blur-sm bg-linear-to-r from-red-500 to-blue-500",
    design~,
  ).apply_with_props(ctx_light, design, s_fx, p_fx)
  assert_true(s_fx.box_shadow is Some(_))
  assert_true(s_fx.filter_css is Some(_))
  assert_true(s_fx.backdrop_filter_css is Some(_))
  assert_true(s_fx.background_image is Some(_))
}

///|
test "table-driven keyword migrations, negative prefixes, and boundary utilities" {
  let ctx = @Tailwind.TwContext::default()
  // Migrated exact keywords in keyword_utility_table and v4_css_prop_table
  let valid_moved = "place-content-between place-items-center place-self-end justify-items-stretch justify-self-start mix-blend-multiply perspective-near break-before-page break-after-avoid break-inside-avoid-column list-decimal list-inside list-[upper-roman]"
  let c_moved = @Tailwind.compile_tw_classes(valid_moved)
  assert_eq(c_moved.unknown.length(), 0)
  let s_moved = c_moved.resolve(ctx)
  assert_eq(s_moved.place_content, Some("space-between"))
  assert_eq(s_moved.place_items, Some("center"))
  assert_eq(s_moved.place_self, Some("end"))
  assert_eq(s_moved.justify_items, Some("stretch"))
  assert_eq(s_moved.justify_self, Some("flex-start"))
  assert_eq(s_moved.mix_blend_mode, Some("multiply"))
  assert_eq(s_moved.custom_props.get("break-before"), Some("page"))
  assert_eq(s_moved.custom_props.get("break-after"), Some("avoid"))
  assert_eq(s_moved.custom_props.get("break-inside"), Some("avoid-column"))
  assert_eq(s_moved.custom_props.get("list-style-type"), Some("upper-roman"))
  assert_eq(s_moved.custom_props.get("list-style-position"), Some("inside"))

  // Negative prefixes must be rejected on non-negative utilities and accepted on signed ones
  let neg_invalid = @Tailwind.compile_tw_classes(
    "-place-self-end -mix-blend-multiply -perspective-near -list-disc -break-all -p-4 -scroll-px-4 size-screen",
  )
  assert_eq(neg_invalid.unknown.length(), 8)

  let neg_valid = @Tailwind.compile_tw_classes(
    "-m-4 -inset-x-2 -translate-x-4 -rotate-45 -z-10 -order-2 -hue-rotate-90 -scroll-mx-4",
  )
  assert_eq(neg_valid.unknown.length(), 0)
  let s_neg = neg_valid.resolve(ctx)
  assert_eq(s_neg.z_index, -10)
  assert_eq(s_neg.order, Some(-2))

  // Prefix-shadowing and boundary utilities
  let boundary = @Tailwind.compile_tw_classes(
    "inset-ring-2 inset-shadow-sm inset-4 inset-x-2 border-spacing-2 border-spacing-x-4 border-spacing-y-2 max-w-none max-h-none align-middle align-[4px] object-cover object-left-top origin-top-right perspective-origin-bottom-left columns-3xs columns-3 font-stretch-condensed font-stretch-75%",
  )
  assert_eq(boundary.unknown.length(), 0)
  let s_b = boundary.resolve(ctx)
  assert_eq(s_b.max_width, Some(@Tailwind.CssLength::None_))
  assert_eq(s_b.max_height, Some(@Tailwind.CssLength::None_))
  assert_eq(s_b.transform_origin, Some("top right"))
  assert_eq(s_b.object_fit, Some("cover"))
  assert_eq(s_b.object_position, Some("left top"))
  assert_eq(s_b.custom_props.get("perspective-origin"), Some("bottom left"))
  assert_eq(s_b.custom_props.get("columns"), Some("3"))
  assert_eq(s_b.custom_props.get("font-stretch"), Some("75%"))
}

///|
test "deduplicated variant parsers handle valid compounds and reject malformed empty suffixes" {
  let valid_variants = @Tailwind.compile_tw_classes(
    "group-hover:p-2 group-hover/card:p-3 group-has-[.x]:p-4 peer-focus/inp:ring-2 peer-has-checked:opacity-50 nth-2:p-1 nth-last-odd:p-2 nth-[2n+1]:p-3 supports-[display:grid]:grid not-supports-[gap]:p-1 aria-[expanded=true]:flex data-[state=open]:block @md/card:p-4 @max-lg:hidden min-[400px]:p-2 max-sm:p-1",
  )
  assert_eq(valid_variants.unknown.length(), 0)
  assert_eq(valid_variants.rules.length(), 16)

  let invalid_variants = @Tailwind.compile_tw_classes(
    "nth-:p-1 nth-[]:p-1 group-:p-1 group-/x:p-1 peer-:p-1 @:p-1 data-:p-1 aria-[]:p-1 supports-[]:p-1 min-:p-1 group-hover/a:group-focus/b:p-1",
  )
  assert_eq(invalid_variants.rules.length(), 0)
  assert_eq(invalid_variants.unknown.length(), 11)
}

///|
test "color-only design updates preserve compiler LRU except baked parse colors" {
  let base = @Tailwind.default_design_system()
  let ds1 = base.extend_spec(tokens_patch={
    ..@Tailwind.DesignTokensPatch::empty(),
    light: Some(Map([("primary", 0x112233FFU)])),
  })
  let ds2 = base.extend_spec(tokens_patch={
    ..@Tailwind.DesignTokensPatch::empty(),
    light: Some(Map([("primary", 0x445566FFU)])),
  })
  assert_eq(ds1.structure_fingerprint(), ds2.structure_fingerprint())
  assert_true(ds1.cache_key() != ds2.cache_key())
  let comp = @Tailwind.TailwindCompiler::new(design=ds1)
  ignore(comp.compile("flex p-4 bg-primary"))
  ignore(comp.compile("fill-primary caret-primary shadow-sm shadow-primary"))
  assert_eq(comp.cache_len(), 2)
  comp.set_design(ds2)
  // Zero-bake Wave 6A: both bg-primary and fill/caret/shadow-primary survive color-only update.
  assert_eq(comp.cache_len(), 2)
  let r_deferred = comp.resolve(
    "flex p-4 bg-primary",
    @Tailwind.TwContext::default(),
  )
  assert_eq(r_deferred.background_color.to_u32(), 0x445566FFU)
  assert_eq(comp.hits(), 1L)
  let r_baked = comp.resolve(
    "fill-primary caret-primary shadow-sm shadow-primary",
    @Tailwind.TwContext::default(),
  )
  assert_eq(comp.hits(), 2L)
  assert_eq(r_baked.fill, Some("rgb(68, 85, 102)"))
  assert_eq(r_baked.caret_color, Some("rgb(68, 85, 102)"))
  assert_true(r_baked.box_shadows.length() > 0)
  assert_eq(r_baked.box_shadows[0].color, 0x445566FFU)
  // Structural change (new color key) invalidates structure_fingerprint and clears LRU.
  let ds3 = base.extend_spec(tokens_patch={
    ..@Tailwind.DesignTokensPatch::empty(),
    light: Some(Map([("brand-new", 0x778899FFU)])),
  })
  assert_true(ds2.structure_fingerprint() != ds3.structure_fingerprint())
  comp.set_design(ds3)
  assert_eq(comp.cache_len(), 0)
}

///|
test "Wave6A: all 10 deferred Set*Theme utilities resolve dynamically without cache eviction" {
  let base = @Tailwind.default_design_system()
  let ds1 = base.extend_spec(tokens_patch={
    ..@Tailwind.DesignTokensPatch::empty(),
    light: Some(Map([("primary", 0x112233FFU)])),
    dark: Some(Map([("primary", 0x445566FFU)])),
  })
  let ds2 = base.extend_spec(tokens_patch={
    ..@Tailwind.DesignTokensPatch::empty(),
    light: Some(Map([("primary", 0xEE5522FFU)])),
    dark: Some(Map([("primary", 0x2288EEFFU)])),
  })
  let comp = @Tailwind.TailwindCompiler::new(design=ds1)
  let c_ts = comp.compile("text-shadow-primary")
  let c_ds = comp.compile("drop-shadow-primary")
  assert_false(c_ts.has_baked_parse_color())
  assert_false(c_ds.has_baked_parse_color())
  assert_true(c_ts.uses_theme_color())
  assert_true(c_ds.uses_theme_color())
  let utilities = [
    "fill-primary", "stroke-primary", "caret-primary", "accent-primary", "ring-offset-primary",
    "shadow-primary", "text-shadow-primary", "drop-shadow-primary", "inset-shadow-primary",
    "divide-primary", "fill-primary/50", "shadow-primary/50",
  ]
  for u in utilities {
    let compiled = comp.compile(u)
    assert_false(compiled.has_baked_parse_color())
    assert_true(compiled.uses_theme_color())
    assert_true(compiled.rules[0].decls[0].is_theme_color())
  }
  let lit_fill = comp.compile("fill-red-500")
  assert_false(lit_fill.uses_theme_color())
  assert_false(lit_fill.has_baked_parse_color())
  let before_len = comp.cache_len()

  // Color-only palette update must keep ALL 10 *Theme entries cached (0 evictions).
  comp.set_design(ds2)
  assert_eq(comp.cache_len(), before_len)

  let light_ctx = @Tailwind.TwContext::default()
  let dark_ctx = { ..@Tailwind.TwContext::default(), dark: true, }
  let r_ts = comp.resolve("text-shadow-primary", light_ctx)
  assert_eq(r_ts.custom_props["--tw-text-shadow-color"], "rgb(238, 85, 34)")
  let r_ds_dark = comp.resolve("drop-shadow-primary", dark_ctx)
  assert_eq(
    r_ds_dark.custom_props["--tw-drop-shadow-color"],
    "rgb(34, 136, 238)",
  )
  let r_fill = comp.resolve("fill-primary", light_ctx)
  assert_eq(r_fill.fill, Some("rgb(238, 85, 34)"))
  let r_stroke_dark = comp.resolve("stroke-primary", dark_ctx)
  assert_eq(r_stroke_dark.stroke, Some("rgb(34, 136, 238)"))
  let r_caret = comp.resolve("caret-primary", light_ctx)
  assert_eq(r_caret.caret_color, Some("rgb(238, 85, 34)"))
  let r_accent = comp.resolve("accent-primary", dark_ctx)
  assert_eq(r_accent.accent_color, Some("rgb(34, 136, 238)"))

  let st_shadow = comp.resolve("shadow-sm shadow-primary", light_ctx)
  assert_true(st_shadow.box_shadows.length() >= 1)
  assert_eq(st_shadow.box_shadows[0].color, 0xEE5522FFU)
  let st_inset = comp.resolve("inset-shadow-sm inset-shadow-primary", light_ctx)
  assert_true(st_inset.box_shadows.length() >= 1)
  assert_eq(st_inset.box_shadows[0].color, 0xEE5522FFU)
  let st_ring = comp.resolve(
    "ring-2 ring-primary ring-offset-2 ring-offset-primary", light_ctx,
  )
  assert_true(st_ring.box_shadows.length() >= 2)
  for s in st_ring.box_shadows {
    assert_eq(s.color, 0xEE5522FFU)
  }

  let cp_light = @Tailwind.ClassProps::default()
  comp
  .compile("divide-primary")
  .apply_with_props(
    light_ctx,
    ds2,
    @Tailwind.ResolvedStyle::default(),
    cp_light,
  )
  assert_eq(cp_light.divide_color, Some(0xEE5522FFU))

  let cp_dark = @Tailwind.ClassProps::default()
  comp
  .compile("divide-primary")
  .apply_with_props(dark_ctx, ds2, @Tailwind.ResolvedStyle::default(), cp_dark)
  assert_eq(cp_dark.divide_color, Some(0x2288EEFFU))

  let sheet = @Tailwind.TailwindSheet::new(design=ds2)
  sheet.add_classes(
    "fill-primary stroke-primary caret-primary accent-primary shadow-primary divide-primary",
  )
  let css = sheet.to_css()
  assert_true(css.contains("fill:"))
  assert_true(css.contains("--tw-shadow-color:"))
}
