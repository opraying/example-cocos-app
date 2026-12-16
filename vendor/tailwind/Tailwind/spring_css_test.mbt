///|
test "ease-spring-* emits the token's physics as a linear() easing and settle duration" {
  let sheet = @Tailwind.TailwindSheet::new()
  let compiled = @Tailwind.compile_tw_classes(
    "transition-transform ease-spring-bouncy",
  )
  assert_eq(compiled.unknown.length(), 0)
  sheet.add_compiled(compiled)
  let css = sheet.to_css_with_options(
    @Tailwind.TailwindSheetOptions::tailwind_v4(),
  )
  let (stiffness, damping, mass) = (157.9, 17.6, 1.0)
  let easing = @tokens.spring_linear_easing_css(stiffness, damping, mass)
  let ms = @tokens.spring_settle_ms(stiffness, damping, mass).round()
  assert_true(css.contains("transition-timing-function: " + easing))
  assert_true(css.contains("transition-duration: \{ms}ms"))
  assert_true(css.contains("--tw-ease: linear(0, "))
}

///|
test "ease-spring-* follows a custom DesignSystemSpec spring" {
  let design = @tokens.default_design_system().extend_spec(name="stiff", tokens_patch={
    ..@tokens.DesignTokensPatch::empty(),
    springs: Some(Map([("bouncy", (900.0, 20.0, 1.0))])),
  })
  let sheet = @Tailwind.TailwindSheet::new(design~)
  sheet.add_compiled(
    @Tailwind.compile_tw_classes("ease-spring-bouncy", design~),
  )
  let css = sheet.to_css_with_options(
    @Tailwind.TailwindSheetOptions::tailwind_v4(),
  )
  assert_true(css.contains(@tokens.spring_linear_easing_css(900.0, 20.0, 1.0)))
  assert_false(css.contains(@tokens.spring_linear_easing_css(157.9, 17.6, 1.0)))
}

///|
test "duration-* and delay-* resolve named DesignSystemSpec duration tokens" {
  let fast = @Tailwind.compile_tw_classes("duration-fast").resolve(
    @Tailwind.TwContext::default(),
  )
  assert_eq(fast.transition.map(fn(t) { t.duration_ms }), Some(100.0))
  let design = @tokens.default_design_system().extend_spec(name="slowmo", tokens_patch={
    ..@tokens.DesignTokensPatch::empty(),
    durations: Some(Map([("slow", 900.0)])),
  })
  let compiled = @Tailwind.compile_tw_classes(
    "transition-opacity duration-slow delay-fast duration-bogus",
    design~,
  )
  assert_eq(compiled.unknown, ["duration-bogus"])
  let sheet = @Tailwind.TailwindSheet::new(design~)
  sheet.add_compiled(compiled)
  let css = sheet.to_css_with_options(
    @Tailwind.TailwindSheetOptions::tailwind_v4(),
  )
  assert_true(css.contains("transition-duration: 900ms"))
  assert_true(css.contains("transition-delay: 100ms"))
  // Numeric durations still win over tokens of the same spelling.
  let numeric = @Tailwind.compile_tw_classes("duration-200").resolve(
    @Tailwind.TwContext::default(),
  )
  assert_eq(numeric.transition.map(fn(t) { t.duration_ms }), Some(200.0))
}
