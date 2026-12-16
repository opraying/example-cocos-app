///|
test "flex-shrink defaults to the CSS initial value 1 and honours shrink-0" {
  let engine = @FabricStyle.StyleEngine::new()
  let inh = @FabricStyle.InheritedContext::default()
  let plain = engine.resolve(class_str="w-24 h-16", inherited=inh, states=0U)
  assert_eq(plain.layout.flex_shrink, 1.0)
  let fixed = engine.resolve(
    class_str="w-24 h-16 shrink-0",
    inherited=inh,
    states=0U,
  )
  assert_eq(fixed.layout.flex_shrink, 0.0)
}

///|
test "text-transform resolves, inherits, and resets with normal-case" {
  let engine = @FabricStyle.StyleEngine::new()
  let inh = @FabricStyle.InheritedContext::default()
  let parent = engine.resolve(class_str="uppercase", inherited=inh, states=0U)
  assert_eq(parent.visuals.text.text_transform, 1)
  let child = engine.resolve(
    class_str="text-sm",
    inherited=parent.child_inherited,
    states=0U,
  )
  assert_eq(child.visuals.text.text_transform, 1)
  let reset = engine.resolve(
    class_str="normal-case",
    inherited=parent.child_inherited,
    states=0U,
  )
  assert_eq(reset.visuals.text.text_transform, 0)
  let (patch, changed) = @FabricStyle.diff_visuals(
    Some(child.visuals),
    reset.visuals,
  )
  assert_true(changed)
  assert_eq(patch.text_transform, Set(0))
  assert_eq(
    engine.resolve(class_str="capitalize", inherited=inh, states=0U).visuals.text.text_transform,
    3,
  )
}

///|
test "unitless line-height inherits as a ratio, lengths as computed values" {
  let engine = @FabricStyle.StyleEngine::new()
  let inh = @FabricStyle.InheritedContext::default()
  // No line-height anywhere: CSS `normal` (0.0 = natural font metrics).
  let bare = engine.resolve(class_str="text-[11px]", inherited=inh, states=0U)
  assert_eq(bare.visuals.text.line_height, 0.0)
  // text-xs emits `line-height: 16px` (a length): a text-[10.5px] child keeps 16px.
  let xs = engine.resolve(class_str="text-xs", inherited=inh, states=0U)
  assert_eq(xs.visuals.text.line_height, 16.0)
  let small = engine.resolve(
    class_str="text-[10.5px]",
    inherited=xs.child_inherited,
    states=0U,
  )
  assert_eq(small.visuals.text.line_height, 16.0)
  // leading-snug is unitless: an 11px child gets 11 * 1.375.
  let snug = engine.resolve(
    class_str="text-sm leading-snug",
    inherited=inh,
    states=0U,
  )
  let snug_child = engine.resolve(
    class_str="text-[11px]",
    inherited=snug.child_inherited,
    states=0U,
  )
  assert_true((snug_child.visuals.text.line_height - 15.125).abs() < 1.0e-6)
  // A length line-height is inherited as is.
  let fixed = engine.resolve(
    class_str="text-xs leading-6",
    inherited=inh,
    states=0U,
  )
  let child = engine.resolve(
    class_str="text-[10.5px]",
    inherited=fixed.child_inherited,
    states=0U,
  )
  assert_eq(child.visuals.text.line_height, 24.0)
}

///|
test "DesignSystemSpec var(--...) arbitrary CSS properties resolve and stay cache-safe across set_design" {
  let cls = "[text-transform:var(--label-case)] [font-weight:var(--label-weight)] [letter-spacing:var(--label-tracking)] [backdrop-filter:var(--surface-backdrop)] [scale:var(--press-scale)]"
  let inh = @FabricStyle.InheritedContext::default()

  let pixel = @TailwindTokens.vaporwave_pixel_design_system()
  let engine = @FabricStyle.StyleEngine::new(design=pixel)
  assert_true(engine.has_dynamic_deps(cls))
  let r_px = engine.resolve(class_str=cls, inherited=inh, states=0U)
  assert_eq(r_px.visuals.text.text_transform, 1)
  assert_eq(r_px.visuals.text.font_weight, 600)
  assert_true(r_px.visuals.text.letter_spacing > 0.0)
  assert_true((r_px.visuals.view.transform.sx - 1.0).abs() < 1.0e-6)

  let m3 = @TailwindTokens.material_tonal_design_system()
  engine.set_design(m3)
  let r_m3 = engine.resolve(class_str=cls, inherited=inh, states=0U)
  assert_eq(r_m3.visuals.text.text_transform, 0)
  assert_eq(r_m3.visuals.text.font_weight, 500)
  assert_true((r_m3.visuals.view.transform.sx - 0.96).abs() < 1.0e-6)
  assert_true((r_m3.visuals.view.transform.sy - 0.96).abs() < 1.0e-6)

  let glass = @TailwindTokens.cupertino_glass_design_system()
  engine.set_design(glass)
  let r_glass = engine.resolve(class_str=cls, inherited=inh, states=0U)
  assert_eq(r_glass.visuals.view.backdrop_filter.unwrap().blur_px, Some(28.0))

  // Numeric token fallback: `--lift-x` / `--lift-y` resolve across designs.
  let lift_cls = "[translate:var(--lift-x)_var(--lift-y)]"
  engine.set_design(pixel)
  let t_px = engine.resolve(class_str=lift_cls, inherited=inh, states=0U).visuals.view.transform
  assert_true((t_px.tx - -2.0).abs() < 1.0e-6)
  assert_true((t_px.ty - -2.0).abs() < 1.0e-6)

  let cart = @TailwindTokens.joyful_tactile_design_system()
  engine.set_design(cart)
  let t_cart = engine.resolve(class_str=lift_cls, inherited=inh, states=0U).visuals.view.transform
  assert_true(t_cart.tx.abs() < 1.0e-6)
  assert_true((t_cart.ty - -2.0).abs() < 1.0e-6)
}
