///|
/// Full 43-case Tailwind v4.3.2 parity corpus verifying both `ResolvedStyle`
/// evaluation and standard `.to_css_rules()` stylesheet generation.
test "43-case Tailwind v4 corpus compiles cleanly with zero unknown tokens and valid CSS" {
  let corpus : Array[(String, String)] = [
    ("bare-pad", "p-4"),
    ("flex-row-default", "flex p-4"),
    ("flex-col-gap", "flex flex-col gap-3"),
    ("flex-between-gaps", "flex items-center justify-between gap-x-4 gap-y-2"),
    ("flex-order-independent", "flex-col flex"),
    ("flex-wrap-center", "flex flex-row flex-wrap justify-center items-start"),
    ("self-start-shrink", "self-start shrink-0"),
    ("size-pad-margin", "w-64 h-12 px-4 py-2.5 m-2"),
    ("flex-item-bounds", "min-w-0 max-w-md flex-1 shrink-0"),
    ("fraction-and-bounds", "w-1/2 h-full min-h-10 max-h-96"),
    ("neg-margin-x", "-mt-2 ml-4 mr-2"),
    ("size-square", "size-8"),
    ("arbitrary-px", "w-[180px] h-[32px]"),
    ("inset-zero", "inset-0"),
    ("text-xs-pair", "text-xs"),
    ("text-sm-medium", "text-sm font-medium"),
    ("text-base-leading", "text-base leading-6"),
    ("text-lg-bold-tight", "text-lg font-bold tracking-tight"),
    ("text-xl-semibold", "text-xl font-semibold"),
    ("text-2xl-mono-deco", "text-2xl leading-8 font-mono italic underline"),
    ("text-align-transform", "text-center uppercase truncate"),
    ("text-5xl-pair", "text-5xl"),
    (
      "btn-blue-border", "bg-blue-600 text-white border border-slate-200 rounded-lg",
    ),
    ("border-sides-dashed", "border-t-2 border-b border-dashed rounded-t-xl"),
    (
      "alpha-pill", "bg-red-500/50 text-slate-900 border-2 border-blue-500 rounded-full",
    ),
    ("hex-arbitrary", "bg-[#1e293b] text-[#f8fafc] rounded-[10px]"),
    (
      "surface-border", "bg-white text-slate-700 border border-slate-300 rounded-md",
    ),
    ("grid-2-cols", "grid grid-cols-2 gap-3"),
    ("shadow-sm", "shadow-sm"),
    ("shadow-lg", "shadow-lg"),
    ("shadow-arbitrary", "shadow-[4px_4px_0px_0px_#000000]"),
    ("ring-offset", "ring-2 ring-blue-500 ring-offset-2"),
    ("gradient-linear-r", "bg-linear-to-r from-indigo-500 to-cyan-500"),
    ("opacity-blur-cursor", "opacity-80 backdrop-blur-md cursor-pointer"),
    ("gradient-radial", "bg-radial from-blue-500 to-transparent"),
    ("shadow-md-opacity", "shadow-md opacity-50"),
    ("var-hover", "hover:bg-blue-700"),
    ("var-focus-visible", "focus-visible:ring-2"),
    ("var-dark", "dark:bg-slate-900"),
    ("var-md-width", "md:w-96"),
    ("var-disabled", "disabled:opacity-50"),
    ("var-checked", "checked:bg-blue-600"),
    (
      "var-combined", "hover:bg-blue-700 focus-visible:ring-2 dark:bg-slate-900 md:w-96",
    ),
  ]
  assert_eq(corpus.length(), 43)
  let compiler = @Tailwind.TailwindCompiler::new()
  let active_ctx : @Tailwind.TwContext = {
    ..@Tailwind.TwContext::default(),
    dark: true,
    window_width: 1024.0,
    states: @Tailwind.TW_STATE_HOVERED |
    @Tailwind.TW_STATE_FOCUS_VISIBLE |
    @Tailwind.TW_STATE_CHECKED,
  }
  let sheet = @Tailwind.TailwindSheet::new()
  for entry in corpus {
    let (name, classes) = entry
    let compiled = compiler.compile(classes)
    if compiled.unknown.length() > 0 {
      let joined = compiled.unknown.join(",")
      fail("corpus case \{name} had unknown tokens: \{joined}")
    }
    let css_rules = compiled.to_css_rules()
    assert_true(css_rules.length() >= compiled.rules.length())
    sheet.add_compiled(compiled)
    let _ = compiled.resolve(active_ctx)
  }

  // Spot-check resolved values and CSS outputs across key corpus categories
  let btn = compiler.resolve(
    "bg-blue-600 text-white border border-slate-200 rounded-lg",
    @Tailwind.TwContext::default(),
  )
  assert_eq(btn.background_color, @Tailwind.RgbaColor::rgba(21, 93, 252))
  assert_eq(btn.text_color, Some(@Tailwind.RgbaColor::white()))
  assert_eq(btn.border_width, 1.0)
  assert_eq(btn.border_radius, 8.0)

  let grad = compiler.resolve(
    "bg-linear-to-r from-indigo-500 to-cyan-500",
    @Tailwind.TwContext::default(),
  )
  assert_true(
    grad.background_image.unwrap_or("").contains("linear-gradient(90deg"),
  )

  let combined = compiler.resolve(
    "hover:bg-blue-700 focus-visible:ring-2 dark:bg-slate-900 md:w-96", active_ctx,
  )
  // dark: has higher rank (64) than hover: (34)
  assert_eq(combined.background_color, @Tailwind.RgbaColor::rgba(15, 23, 43))
  assert_eq(combined.width, Some(@Tailwind.CssLength::Points(384.0)))
  assert_eq(combined.box_shadows.length(), 1)
  assert_eq(combined.box_shadows[0].spread, 2.0)

  // Verify disabled: opacity on disabled context
  let dis_ctx : @Tailwind.TwContext = {
    ..@Tailwind.TwContext::default(),
    states: @Tailwind.TW_STATE_DISABLED,
  }
  let dis_s = compiler.resolve("disabled:opacity-50", dis_ctx)
  assert_eq(dis_s.opacity, 0.5)

  // Verify deduplicated stylesheet emission
  assert_true(sheet.rule_count() >= 55)
  let full_css = sheet.to_css()
  assert_true(full_css.contains(".p-4 {"))
  assert_true(full_css.contains(".dark .dark\\:bg-slate-900 {"))
  assert_true(full_css.contains("@media (min-width: 768px) { .md\\:w-96 {"))
}
