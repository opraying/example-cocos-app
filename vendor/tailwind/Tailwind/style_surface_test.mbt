///|
test "token-painted shadows compile to per-appearance CSS and resolve natively" {
  let spec = @tokens.joyful_tactile_design_system()
  let sheet = @Tailwind.TailwindSheet::new(design=spec)
  let compiled = @Tailwind.compile_tw_classes(
    "shadow-(--shadow-control) hover:shadow-(--shadow-control-hover) active:shadow-(--shadow-control-pressed) [--tw-shadow-color:var(--color-primary-edge)] active:[translate:var(--press-x)_var(--press-y)] duration-curtain",
    design=spec,
  )
  assert_eq(compiled.unknown, [])
  sheet.add_compiled(compiled)
  let css = sheet.to_css()
  assert_true(
    css.contains("0px 4px 0px 0px var(--tw-shadow-color, var(--color-edge))"),
  )
  assert_true(
    css.contains("0px 6px 0px 0px var(--tw-shadow-color, var(--color-edge))"),
  )
  assert_true(css.contains("520ms"))
}

///|
test "inset token layers keep their color when a utility recolors the shadow" {
  let spec = @tokens.fluent_mica_design_system()
  let sheet = @Tailwind.TailwindSheet::new(design=spec)
  let compiled = @Tailwind.compile_tw_classes(
    "shadow-(--shadow-control) [--tw-shadow-color:var(--color-primary-edge)] shadow-(--shadow-field) focus:shadow-(--shadow-field-focus) focus:border-field-active bg-window [backdrop-filter:var(--surface-backdrop)] enabled:hover:[background-image:var(--state-hover)]",
    design=spec,
  )
  assert_eq(compiled.unknown, [])
  sheet.add_compiled(compiled)
  let css = sheet.to_css()
  // The top highlight is fixed; the bottom edge follows the fill's edge color.
  assert_true(
    css.contains(
      "--tw-shadow: inset 0px 1px 0px 0px var(--color-highlight), 0px 1px 0px 0px var(--tw-shadow-color, var(--color-edge));",
    ),
  )
  assert_true(css.contains("inset 0px -1px 0px 0px var(--color-field-edge)"))
  assert_true(css.contains("inset 0px -2px 0px 0px var(--color-primary)"))
  // Dedicated inset-shadow utilities still take their own color variable.
  let inset = @Tailwind.TailwindSheet::new(design=spec)
  inset.add_compiled(
    @Tailwind.compile_tw_classes("inset-shadow-sm", design=spec),
  )
  assert_true(inset.to_css().contains("var(--tw-inset-shadow-color, "))
}
