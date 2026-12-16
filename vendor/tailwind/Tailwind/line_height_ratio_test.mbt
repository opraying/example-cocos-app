///|
test "text-* line-height is a length; unitless arbitrary leading is a ratio" {
  let design = @Tailwind.default_design_system()
  let ctx = @Tailwind.TwContext::default()
  // The emitted CSS is `line-height: var(--tw-leading, 16px)`: a length, which
  // descendants inherit as the computed 16px.
  let xs = @Tailwind.compile_tw_classes("text-xs", design~).resolve(
    ctx,
    design~,
  )
  assert_eq(xs.font_size, Some(12.0))
  assert_eq(xs.line_height_points, Some(16.0))
  assert_eq(xs.line_height, None)
  let arb = @Tailwind.compile_tw_classes("text-[11px]", design~).resolve(
    ctx,
    design~,
  )
  assert_eq(arb.resolved_line_height_points(), None)
  let unitless = @Tailwind.compile_tw_classes(
    "text-[12px] leading-[1.5]",
    design~,
  ).resolve(ctx, design~)
  assert_eq(unitless.line_height, Some(1.5))
  assert_eq(unitless.line_height_points, None)
  assert_eq(unitless.resolved_line_height_points(), Some(18.0))
  let px = @Tailwind.compile_tw_classes("leading-[18px]", design~).resolve(
    ctx,
    design~,
  )
  assert_eq(px.line_height_points, Some(18.0))
}
