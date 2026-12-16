///|
test "cascaded transform utilities upsert same-slot TransformOps instead of compounding" {
  let base = @Tailwind.TwContext::default()
  let hover : @Tailwind.TwContext = {
    ..base,
    states: @Tailwind.TW_STATE_HOVERED,
  }
  let hover_active : @Tailwind.TwContext = {
    ..base,
    states: @Tailwind.TW_STATE_HOVERED | @Tailwind.TW_STATE_PRESSED,
  }
  let open_ctx : @Tailwind.TwContext = {
    ..base,
    states: @Tailwind.TW_STATE_OPEN,
  }

  // Arbitrary [translate:...] cascade: hover + active replaces X/Y slots instead of compounding
  let s_arb_tr = @Tailwind.compile_tw_classes(
    "hover:[translate:-2px_-2px] active:[translate:3px_3px]",
  ).resolve(hover_active)
  assert_eq(s_arb_tr.transforms, [
    @Tailwind.TransformOp::TranslateX(3.0),
    @Tailwind.TransformOp::TranslateY(3.0),
  ])

  // Design-system var(--...) lift + press + scale (Signature Style pointer feedback)
  let pixel = @Tailwind.vaporwave_pixel_design_system()
  let s_sig = @Tailwind.compile_tw_classes(
    "hover:[translate:var(--lift-x)_var(--lift-y)] active:[translate:var(--press-x)_var(--press-y)] active:[scale:var(--press-scale)]",
    design=pixel,
  ).resolve(hover_active, design=pixel)
  assert_eq(s_sig.transforms, [
    @Tailwind.TransformOp::TranslateX(3.0),
    @Tailwind.TransformOp::TranslateY(3.0),
    @Tailwind.TransformOp::ScaleX(1.0),
    @Tailwind.TransformOp::ScaleY(1.0),
  ])

  // translate-x-4 hover:translate-x-0 -> single TranslateX(0)
  let s_tx = @Tailwind.compile_tw_classes("translate-x-4 hover:translate-x-0").resolve(
    hover,
  )
  assert_eq(s_tx.transforms, [@Tailwind.TransformOp::TranslateX(0.0)])

  // Cross-unit replacement: translate-x-1/2 hover:translate-x-0 -> TranslateX(0)
  let s_tx_unit = @Tailwind.compile_tw_classes(
    "translate-x-1/2 hover:translate-x-0",
  ).resolve(hover)
  assert_eq(s_tx_unit.transforms, [@Tailwind.TransformOp::TranslateX(0.0)])

  // Cross-unit replacement reverse: translate-y-4 hover:translate-y-1/2 -> TranslateYPercent(50)
  let s_ty_unit = @Tailwind.compile_tw_classes(
    "translate-y-4 hover:translate-y-1/2",
  ).resolve(hover)
  assert_eq(s_ty_unit.transforms, [
    @Tailwind.TransformOp::TranslateYPercent(50.0),
  ])

  // Uniform scale cascade: scale-95 hover:scale-100 -> ScaleX(1.0), ScaleY(1.0)
  let s_scale = @Tailwind.compile_tw_classes("scale-95 hover:scale-100").resolve(
    hover,
  )
  assert_eq(s_scale.transforms, [
    @Tailwind.TransformOp::ScaleX(1.0),
    @Tailwind.TransformOp::ScaleY(1.0),
  ])

  // Uniform + single-axis scale override: scale-95 hover:scale-x-100 -> ScaleX(1.0), ScaleY(0.95)
  let s_scale_x = @Tailwind.compile_tw_classes("scale-95 hover:scale-x-100").resolve(
    hover,
  )
  assert_eq(s_scale_x.transforms, [
    @Tailwind.TransformOp::ScaleX(1.0),
    @Tailwind.TransformOp::ScaleY(0.95),
  ])

  // Arbitrary [scale:...] override: scale-95 hover:[scale:1.1] -> ScaleX(1.1), ScaleY(1.1)
  let s_arb_scale = @Tailwind.compile_tw_classes("scale-95 hover:[scale:1.1]").resolve(
    hover,
  )
  assert_eq(s_arb_scale.transforms, [
    @Tailwind.TransformOp::ScaleX(1.1),
    @Tailwind.TransformOp::ScaleY(1.1),
  ])

  // Rotation cascade: rotate-90 open:rotate-180 -> RotateDeg(180)
  let s_rot = @Tailwind.compile_tw_classes("rotate-90 open:rotate-180").resolve(
    open_ctx,
  )
  assert_eq(s_rot.transforms, [@Tailwind.TransformOp::RotateDeg(180.0)])

  // Cross-slot RotateDeg <-> RotateZ and arbitrary [rotate:...]
  let s_rot_z = @Tailwind.compile_tw_classes("rotate-90 hover:rotate-z-180").resolve(
    hover,
  )
  assert_eq(s_rot_z.transforms, [@Tailwind.TransformOp::RotateZ(180.0)])

  let s_rot_arb = @Tailwind.compile_tw_classes(
    "rotate-z-45 hover:[rotate:180deg]",
  ).resolve(hover)
  assert_eq(s_rot_arb.transforms, [@Tailwind.TransformOp::RotateDeg(180.0)])

  // Skew, 3D rotate/scale/translate, and perspective slots upsert independently
  let s_3d = @Tailwind.compile_tw_classes(
    "skew-x-6 hover:skew-x-12 rotate-x-45 hover:rotate-x-90 scale-z-50 hover:scale-z-100 perspective-near hover:perspective-distant",
  ).resolve(hover)
  assert_eq(s_3d.transforms, [
    @Tailwind.TransformOp::SkewX(12.0),
    @Tailwind.TransformOp::RotateX(90.0),
    @Tailwind.TransformOp::ScaleZ(1.0),
    @Tailwind.TransformOp::Perspective(1200.0),
  ])
}

///|
test "distinct-kind transform order and arbitrary [transform:...] sequence are preserved" {
  let base = @Tailwind.TwContext::default()
  let hover : @Tailwind.TwContext = {
    ..base,
    states: @Tailwind.TW_STATE_HOVERED,
  }

  // Non-commutative distinct-kind order preserved
  let s_tr = @Tailwind.compile_tw_classes("translate-x-4 rotate-45").resolve(
    base,
  )
  let s_rt = @Tailwind.compile_tw_classes("rotate-45 translate-x-4").resolve(
    base,
  )
  assert_eq(s_tr.transforms, [
    @Tailwind.TransformOp::TranslateX(16.0),
    @Tailwind.TransformOp::RotateDeg(45.0),
  ])
  assert_eq(s_rt.transforms, [
    @Tailwind.TransformOp::RotateDeg(45.0),
    @Tailwind.TransformOp::TranslateX(16.0),
  ])
  assert_not_eq(s_tr.transforms, s_rt.transforms)

  // In-place slot replacement preserves original distinct-kind order
  let s_tr_hover = @Tailwind.compile_tw_classes(
    "translate-x-4 rotate-45 hover:translate-x-0",
  ).resolve(hover)
  assert_eq(s_tr_hover.transforms, [
    @Tailwind.TransformOp::TranslateX(0.0),
    @Tailwind.TransformOp::RotateDeg(45.0),
  ])

  // Arbitrary [transform:...] preserves explicit multi-op sequence (including repeated ops)
  // and overrides prior transform utilities
  let s_arb_tf = @Tailwind.compile_tw_classes(
    "scale-95 [transform:translateX(10px)_rotate(45deg)_translateX(-10px)]",
  ).resolve(base)
  assert_eq(s_arb_tf.transforms, [
    @Tailwind.TransformOp::TranslateX(10.0),
    @Tailwind.TransformOp::RotateDeg(45.0),
    @Tailwind.TransformOp::TranslateX(-10.0),
  ])

  // transform-none / [transform:none] clear transforms; later arbitrary utilities re-enable
  let s_cleared = @Tailwind.compile_tw_classes(
    "[transform:translateX(10px)_rotate(45deg)] hover:[transform:none]",
  ).resolve(hover)
  assert_eq(s_cleared.transforms, [])

  let s_reenabled = @Tailwind.compile_tw_classes(
    "transform-none hover:[scale:0.96] hover:[translate:2px_4px]",
  ).resolve(hover)
  assert_eq(s_reenabled.transforms, [
    @Tailwind.TransformOp::ScaleX(0.96),
    @Tailwind.TransformOp::ScaleY(0.96),
    @Tailwind.TransformOp::TranslateX(2.0),
    @Tailwind.TransformOp::TranslateY(4.0),
  ])

  // Standalone [rotate:...] and [transform:...] allocate parts and resolve typed transforms
  let s_standalone_rot = @Tailwind.compile_tw_classes("[rotate:45deg]").resolve(
    base,
  )
  assert_eq(s_standalone_rot.transforms, [
    @Tailwind.TransformOp::RotateDeg(45.0),
  ])
  let s_standalone_rot_y = @Tailwind.compile_tw_classes("[rotate:y_30deg]").resolve(
    base,
  )
  assert_eq(s_standalone_rot_y.transforms, [
    @Tailwind.TransformOp::RotateY(30.0),
  ])
  let s_standalone_tf = @Tailwind.compile_tw_classes(
    "[transform:translateX(10px)_rotate(45deg)_translateX(-10px)]",
  ).resolve(base)
  assert_eq(s_standalone_tf.transforms, [
    @Tailwind.TransformOp::TranslateX(10.0),
    @Tailwind.TransformOp::RotateDeg(45.0),
    @Tailwind.TransformOp::TranslateX(-10.0),
  ])

  // Individual [translate:none] / [scale:none] / [rotate:none] clear only their slots
  let s_tr_none = @Tailwind.compile_tw_classes(
    "rotate-45 translate-x-4 translate-y-2 hover:[translate:none]",
  ).resolve(hover)
  assert_eq(s_tr_none.transforms, [@Tailwind.TransformOp::RotateDeg(45.0)])

  let s_sc_none = @Tailwind.compile_tw_classes(
    "translate-x-4 scale-95 hover:[scale:none]",
  ).resolve(hover)
  assert_eq(s_sc_none.transforms, [@Tailwind.TransformOp::TranslateX(16.0)])

  let s_rt_none = @Tailwind.compile_tw_classes(
    "translate-x-4 rotate-90 hover:[rotate:none]",
  ).resolve(hover)
  assert_eq(s_rt_none.transforms, [@Tailwind.TransformOp::TranslateX(16.0)])

  // 1-value [translate:10px] resets previously set Y translate
  let s_tr_1val = @Tailwind.compile_tw_classes(
    "hover:[translate:-2px_-2px] active:[translate:10px]",
  ).resolve({
    ..base,
    states: @Tailwind.TW_STATE_HOVERED | @Tailwind.TW_STATE_PRESSED,
  })
  assert_eq(s_tr_1val.transforms, [@Tailwind.TransformOp::TranslateX(10.0)])
}
