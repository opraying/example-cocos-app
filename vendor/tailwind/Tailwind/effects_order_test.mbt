///|
test "valid Tailwind shadow classes pass and invalid arbitrary shadows are rejected" {
  let design = @Tailwind.default_design_system()
  let ctx = @Tailwind.TwContext::default()

  // All built-in shadow presets, inset shadows, rings, and valid arbitrary multi-shadows
  let valid_classes = [
    "shadow-2xs", "shadow-xs", "shadow-sm", "shadow-md", "shadow-lg", "shadow-xl",
    "shadow-2xl", "shadow-none", "inset-shadow-2xs", "inset-shadow-xs", "inset-shadow-sm",
    "inset-shadow-none", "ring", "ring-2 ring-blue-500 ring-offset-2", "inset-ring-2 inset-ring-blue-500",
    "shadow-[0_4px_8px_rgba(0,0,0,0.2)]", "shadow-[inset_0_1px_0_rgba(255,255,255,0.6),0_1px_2px_rgba(0,0,0,0.3)]",
    "shadow-[-2px_-4px_6px_-1px_#00000040]",
  ]
  for cls in valid_classes {
    let compiled = @Tailwind.compile_tw_classes(cls, design~)
    assert_eq(compiled.unknown.length(), 0)
    let resolved = compiled.resolve(ctx, design~)
    if cls != "shadow-none" && cls != "inset-shadow-none" {
      assert_true(resolved.box_shadows.length() >= 1)
    }
  }

  // Invalid arbitrary box-shadow declarations are rejected (B-P2-01)
  let invalid_classes = [
    "shadow-[2px_4px_6px_bogus_invalid_token]", "shadow-[1px_2px_3px_4px_5px]", "shadow-[0px_4px_-5px_#000000]",
    "shadow-[inset_inset_0_2px_4px_#000]", "shadow-[0_2px_4px_#000_#fff]", "shadow-[1px_#000_2px]",
  ]
  for cls in invalid_classes {
    let compiled = @Tailwind.compile_tw_classes(cls, design~)
    assert_eq(compiled.unknown.length(), 1)
    let resolved = compiled.resolve(ctx, design~)
    assert_eq(resolved.box_shadows.length(), 0)
  }
}

///|
test "Tailwind filter and backdrop-filter utilities preserve non-commutative FilterOp order" {
  let ctx = @Tailwind.TwContext::default()

  let s_bright_blur = @Tailwind.compile_tw_classes("brightness-110 blur-sm").resolve(
    ctx,
  )
  let s_blur_bright = @Tailwind.compile_tw_classes("blur-sm brightness-110").resolve(
    ctx,
  )

  let f_bb = s_bright_blur.filter.unwrap()
  let f_blb = s_blur_bright.filter.unwrap()

  // Legacy flat fields match on both
  assert_eq(f_bb.brightness, Some(1.1))
  assert_eq(f_bb.blur_px, Some(8.0))
  assert_eq(f_blb.brightness, Some(1.1))
  assert_eq(f_blb.blur_px, Some(8.0))

  // Ordered ops & formatted CSS preserve exact source order
  assert_eq(f_bb.ops, [
    @Tailwind.FilterOp::Brightness(1.1),
    @Tailwind.FilterOp::Blur(8.0),
  ])
  assert_eq(f_blb.ops, [
    @Tailwind.FilterOp::Blur(8.0),
    @Tailwind.FilterOp::Brightness(1.1),
  ])
  assert_not_eq(f_bb, f_blb)
  assert_eq(s_bright_blur.filter_css, Some("brightness(1.1) blur(8px)"))
  assert_eq(s_blur_bright.filter_css, Some("blur(8px) brightness(1.1)"))

  // Backdrop filters preserve order too
  let s_bd1 = @Tailwind.compile_tw_classes(
    "backdrop-brightness-90 backdrop-blur-md backdrop-saturate-150",
  ).resolve(ctx)
  let s_bd2 = @Tailwind.compile_tw_classes(
    "backdrop-saturate-150 backdrop-blur-md backdrop-brightness-90",
  ).resolve(ctx)
  assert_eq(s_bd1.backdrop_filter.unwrap().ops, [
    @Tailwind.FilterOp::Brightness(0.9),
    @Tailwind.FilterOp::Blur(12.0),
    @Tailwind.FilterOp::Saturate(1.5),
  ])
  assert_eq(s_bd2.backdrop_filter.unwrap().ops, [
    @Tailwind.FilterOp::Saturate(1.5),
    @Tailwind.FilterOp::Blur(12.0),
    @Tailwind.FilterOp::Brightness(0.9),
  ])
  assert_eq(
    s_bd1.backdrop_filter_css,
    Some("brightness(0.9) blur(12px) saturate(1.5)"),
  )
  assert_eq(
    s_bd2.backdrop_filter_css,
    Some("saturate(1.5) blur(12px) brightness(0.9)"),
  )

  // Structured DropShadow preserves order and resolves --tw-drop-shadow-color in either order
  let s_ds_first = @Tailwind.compile_tw_classes(
    "drop-shadow-lg drop-shadow-blue-500 blur-sm",
  ).resolve(ctx)
  let s_ds_last = @Tailwind.compile_tw_classes(
    "drop-shadow-blue-500 blur-sm drop-shadow-lg",
  ).resolve(ctx)
  assert_eq(s_ds_first.filter.unwrap().ops, [
    @Tailwind.FilterOp::DropShadow(dx=0.0, dy=4.0, blur=4.0, color=0x2B7FFFFFU),
    @Tailwind.FilterOp::Blur(8.0),
  ])
  assert_eq(s_ds_last.filter.unwrap().ops, [
    @Tailwind.FilterOp::Blur(8.0),
    @Tailwind.FilterOp::DropShadow(dx=0.0, dy=4.0, blur=4.0, color=0x2B7FFFFFU),
  ])

  // Arbitrary drop-shadow-[...] produces structured DropShadow
  let s_ds_arb = @Tailwind.compile_tw_classes(
    "contrast-125 drop-shadow-[0_4px_4px_red]",
  ).resolve(ctx)
  assert_eq(s_ds_arb.filter.unwrap().ops, [
    @Tailwind.FilterOp::Contrast(1.25),
    @Tailwind.FilterOp::DropShadow(dx=0.0, dy=4.0, blur=4.0, color=0xFF0000FFU),
  ])

  // Cascade override preserves pipeline slot and *-none removes the op cleanly
  let ctx_hover : @Tailwind.TwContext = {
    ..ctx,
    states: @Tailwind.TW_STATE_HOVERED,
  }
  let s_hover = @Tailwind.compile_tw_classes(
    "blur-sm brightness-110 hover:blur-lg",
  ).resolve(ctx_hover)
  assert_eq(s_hover.filter.unwrap().ops, [
    @Tailwind.FilterOp::Blur(16.0),
    @Tailwind.FilterOp::Brightness(1.1),
  ])

  let s_clear_one = @Tailwind.compile_tw_classes(
    "brightness-110 blur-sm blur-none",
  ).resolve(ctx)
  assert_eq(s_clear_one.filter.unwrap().blur_px, None)
  assert_eq(s_clear_one.filter.unwrap().ops, [
    @Tailwind.FilterOp::Brightness(1.1),
  ])

  let s_clear_all = @Tailwind.compile_tw_classes("blur-sm blur-none").resolve(
    ctx,
  )
  assert_eq(s_clear_all.filter, None)

  let s_ds_clear = @Tailwind.compile_tw_classes(
    "drop-shadow-lg drop-shadow-none",
  ).resolve(ctx)
  assert_eq(s_ds_clear.filter, None)

  // Arbitrary CSS [filter:...] preserves exact pipeline including repeated ops
  let s_arb_css = @Tailwind.compile_tw_classes(
    "[filter:brightness(1.2)_blur(4px)_hue-rotate(90deg)_drop-shadow(2px_4px_6px_#0000ff)_blur(2px)]",
  ).resolve(ctx)
  assert_eq(s_arb_css.filter.unwrap().ops, [
    @Tailwind.FilterOp::Brightness(1.2),
    @Tailwind.FilterOp::Blur(4.0),
    @Tailwind.FilterOp::HueRotate(90.0),
    @Tailwind.FilterOp::DropShadow(dx=2.0, dy=4.0, blur=6.0, color=0x0000FFFFU),
    @Tailwind.FilterOp::Blur(2.0),
  ])
}
