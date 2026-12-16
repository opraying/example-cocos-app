///|
test "arbitrary box-shadow keeps function commas (rgba / multi-layer)" {
  let design = @Tailwind.default_design_system()
  let ctx = @Tailwind.TwContext::default()
  let one = @Tailwind.compile_tw_classes(
    "shadow-[0_4px_8px_rgba(0,0,0,0.2)]",
    design~,
  )
  assert_eq(one.unknown.length(), 0)
  let s1 = one.resolve(ctx, design~)
  assert_eq(s1.box_shadows.length(), 1)
  assert_eq(s1.box_shadows[0].dy, 4.0)
  assert_eq(s1.box_shadows[0].blur, 8.0)
  assert_eq(s1.box_shadows[0].color, 0x00000033U)
  let two = @Tailwind.compile_tw_classes(
    "shadow-[inset_0_1px_0_rgba(255,255,255,0.6),0_1px_2px_rgba(0,0,0,0.3)]",
    design~,
  )
  assert_eq(two.unknown.length(), 0)
  let s2 = two.resolve(ctx, design~)
  assert_eq(s2.box_shadows.length(), 2)
  assert_true(s2.box_shadows[0].inset)
  assert_eq(s2.box_shadows[0].color, 0xFFFFFF99U)
  assert_true(!s2.box_shadows[1].inset)
  assert_eq(s2.box_shadows[1].blur, 2.0)
  assert_eq(s2.box_shadows[1].color, 0x0000004DU)
}
