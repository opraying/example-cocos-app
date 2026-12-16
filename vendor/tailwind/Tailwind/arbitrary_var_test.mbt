///|
test "DesignSystemSpec var(--...) arbitrary CSS properties resolve into typed ResolvedStyle" {
  let ctx = @Tailwind.TwContext::default()

  let pixel = @Tailwind.vaporwave_pixel_design_system()
  let pixel_cls = "[text-transform:var(--label-case)] [letter-spacing:var(--label-tracking)] [font-weight:var(--label-weight)] [text-shadow:var(--display-shadow)]"
  let compiled_px = @Tailwind.parse_tw_classes(pixel_cls, design=pixel)
  assert_true(
    (compiled_px.deps & (@Tailwind.TW_DEP_THEME | @Tailwind.TW_DEP_DARK)) != 0U,
  )
  assert_true(
    (compiled_px.own_text_mask(ctx) & @Tailwind.OWN_TEXT_FONT_WEIGHT) != 0,
  )
  assert_true(
    (compiled_px.own_text_mask(ctx) & @Tailwind.OWN_TEXT_LETTER_SPACING) != 0,
  )
  let s_px = compiled_px.resolve(ctx, design=pixel)
  assert_eq(s_px.text_transform, Some(@Tailwind.TextTransform::Uppercase))
  assert_eq(s_px.font_weight, Some(600))
  assert_eq(s_px.letter_spacing_em, Some(0.08))
  assert_true(s_px.text_shadow is Some(_))

  let m3 = @Tailwind.material_tonal_design_system()
  let s_m3 = @Tailwind.parse_tw_classes(
    "[font-weight:var(--label-weight)] [scale:var(--press-scale)] [text-transform:var(--label-case)]",
    design=m3,
  ).resolve(ctx, design=m3)
  assert_eq(s_m3.font_weight, Some(500))
  assert_eq(s_m3.text_transform, Some(@Tailwind.TextTransform::None_))
  assert_eq(s_m3.transforms, [
    @Tailwind.TransformOp::ScaleX(0.96),
    @Tailwind.TransformOp::ScaleY(0.96),
  ])

  let glass = @Tailwind.cupertino_glass_design_system()
  let s_glass = @Tailwind.parse_tw_classes(
    "[backdrop-filter:var(--surface-backdrop)]",
    design=glass,
  ).resolve(ctx, design=glass)
  let glass_bf = s_glass.backdrop_filter.unwrap()
  assert_eq(glass_bf.blur_px, Some(28.0))
  assert_eq(glass_bf.saturate, Some(1.8))

  let mica = @Tailwind.fluent_mica_design_system()
  let s_mica = @Tailwind.parse_tw_classes(
    "[font-weight:var(--label-weight)] [letter-spacing:var(--label-tracking)] [backdrop-filter:var(--surface-backdrop)]",
    design=mica,
  ).resolve(ctx, design=mica)
  assert_eq(s_mica.font_weight, Some(400))
  assert_eq(s_mica.letter_spacing, Some(0.0))
  let mica_bf = s_mica.backdrop_filter.unwrap()
  assert_eq(mica_bf.blur_px, Some(30.0))
  assert_eq(mica_bf.saturate, Some(1.25))

  // Numeric token var(--...) fallback (`--lift-x`, `--lift-y`, `--press-x`, `--press-y`).
  let s_px_lift = @Tailwind.parse_tw_classes(
    "[translate:var(--lift-x)_var(--lift-y)]",
    design=pixel,
  ).resolve(ctx, design=pixel)
  assert_eq(s_px_lift.transforms, [
    @Tailwind.TransformOp::TranslateX(-2.0),
    @Tailwind.TransformOp::TranslateY(-2.0),
  ])
  let s_px_press = @Tailwind.parse_tw_classes(
    "[translate:var(--press-x)_var(--press-y)]",
    design=pixel,
  ).resolve(ctx, design=pixel)
  assert_eq(s_px_press.transforms, [
    @Tailwind.TransformOp::TranslateX(3.0),
    @Tailwind.TransformOp::TranslateY(3.0),
  ])
  let cart = @Tailwind.joyful_tactile_design_system()
  let s_cart_lift = @Tailwind.parse_tw_classes(
    "[translate:var(--lift-x)_var(--lift-y)]",
    design=cart,
  ).resolve(ctx, design=cart)
  assert_eq(s_cart_lift.transforms, [
    @Tailwind.TransformOp::TranslateX(0.0),
    @Tailwind.TransformOp::TranslateY(-2.0),
  ])
  let s_cart_press = @Tailwind.parse_tw_classes(
    "[translate:var(--press-x)_var(--press-y)]",
    design=cart,
  ).resolve(ctx, design=cart)
  assert_eq(s_cart_press.transforms, [
    @Tailwind.TransformOp::TranslateX(0.0),
    @Tailwind.TransformOp::TranslateY(4.0),
  ])

  // CSS sheet output stays unchanged (`text-transform: var(--label-case);`).
  let sheet = @Tailwind.TailwindSheet::new()
  sheet.add_classes("[text-transform:var(--label-case)]")
  let css = sheet.to_css()
  assert_true(css.contains("text-transform: var(--label-case);"))
}
