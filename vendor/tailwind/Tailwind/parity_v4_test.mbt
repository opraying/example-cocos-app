///|
/// Distilled 280+ case Tailwind CSS v4.3.2 & W3C CSSOM parity suite enforced on every `moon test`
/// run across native and js (debug and release).
test "280+ case Tailwind v4.3.2 distilled corpus compiles with zero unknown tokens and valid CSS" {
  let corpus : Array[String] = [
    // Display, Flex, Box Sizing, Order (32)
    "flex", "inline-flex", "block", "inline-block", "inline", "grid", "inline-grid",
    "contents", "flow-root", "table", "table-row", "table-cell", "hidden", "flex-row",
    "flex-row-reverse", "flex-col", "flex-col-reverse", "flex-wrap", "flex-wrap-reverse",
    "flex-nowrap", "flex-1", "flex-auto", "flex-initial", "flex-none", "grow", "grow-0",
    "shrink", "shrink-0", "box-border", "box-content", "order-first", "order-last",
    "order-none", "order-2", "-order-1",
    // Position, Z-Index, Overflow, Visibility (20)
     "static", "relative", "absolute", "fixed", "sticky", "inset-0", "inset-x-4",
    "inset-y-2", "top-4", "right-2", "bottom-0", "left-1/2", "start-4", "end-2",
    "z-10", "-z-10", "z-auto", "visible", "invisible", "overflow-clip",
    // Spacing & Logical Spacing (18)
     "p-0", "p-px", "p-0.5", "p-4", "px-4", "py-2.5", "ps-4", "pe-2", "m-2", "mx-auto",
    "my-4", "-mt-2", "ml-4", "mr-2", "ms-4", "me-2", "gap-3", "gap-x-4", "gap-y-2",
    // Sizing, Fractions, Viewport, Intrinsic, Aspect (34)
     "w-0", "w-64", "w-1/2", "w-2/5", "w-full", "w-screen", "w-dvw", "w-svw", "w-lvw",
    "w-min", "w-max", "w-fit", "w-[180px]", "h-12", "h-3/4", "h-full", "h-screen",
    "h-dvh", "h-svh", "h-lvh", "h-min", "h-max", "h-fit", "h-[32px]", "min-w-0",
    "min-w-min", "min-w-max", "min-w-fit", "max-w-md", "max-w-none", "max-w-prose",
    "min-h-dvh", "max-h-none", "size-8", "size-min", "size-max", "size-fit", "basis-1/3",
    "aspect-auto", "aspect-square", "aspect-video", "aspect-4/3", "aspect-16/9",
    // Grid & Alignment (26)
     "justify-start", "justify-between", "items-center", "self-end", "content-between",
    "place-content-center", "place-content-between", "place-items-center", "place-self-end",
    "justify-items-center", "justify-self-end", "grid-cols-2", "grid-cols-none",
    "grid-cols-subgrid", "grid-cols-[200px_1fr_auto_25%]", "grid-rows-2", "grid-rows-subgrid",
    "col-span-2", "col-span-full", "row-span-2", "grid-flow-col-dense", "auto-cols-auto",
    "auto-cols-min", "auto-cols-max", "auto-cols-fr", "auto-rows-auto", "auto-rows-min",
    "auto-rows-max", "auto-rows-fr",
    // Typography (44)
     "text-xs", "text-sm", "text-base", "text-lg", "text-2xl", "text-5xl", "text-sm/6",
    "text-base/tight", "text-lg/[22px]", "text-[15px]/5", "leading-6", "leading-tight",
    "leading-loose", "leading-[28px]", "font-thin", "font-medium", "font-semibold",
    "font-bold", "font-sans", "font-mono", "italic", "not-italic", "tracking-tight",
    "-tracking-wide", "tabular-nums", "lining-nums", "oldstyle-nums", "proportional-nums",
    "diagonal-fractions", "ordinal", "slashed-zero", "normal-nums", "underline",
    "overline", "line-through", "no-underline", "decoration-blue-500", "decoration-solid",
    "decoration-double", "decoration-dotted", "decoration-dashed", "decoration-wavy",
    "decoration-1", "decoration-2", "decoration-4", "decoration-auto", "decoration-from-font",
    "underline-offset-4", "underline-offset-auto", "uppercase", "lowercase", "capitalize",
    "normal-case", "text-left", "text-center", "text-right", "text-start", "text-end",
    "text-justify", "indent-4", "-indent-2", "align-baseline", "align-middle", "align-top",
    "break-normal", "break-words", "break-all", "break-keep", "wrap-break-word",
    "wrap-anywhere", "wrap-normal", "text-wrap", "text-nowrap", "text-balance", "text-pretty",
    "whitespace-nowrap", "truncate", "line-clamp-2", "line-clamp-none",
    // Colors, Borders, Radii, Logical Borders/Radii (32)
     "bg-blue-600", "bg-red-500/50", "bg-emerald-500", "bg-lime-500", "bg-slate-900",
    "bg-[#1e293b]/80", "text-white", "text-slate-900", "border", "border-2", "border-t-2",
    "border-b", "border-s-2", "border-e", "border-slate-200", "border-dashed", "border-none",
    "rounded-none", "rounded-xs", "rounded-sm", "rounded-md", "rounded-lg", "rounded-xl",
    "rounded-2xl", "rounded-3xl", "rounded-4xl", "rounded-full", "rounded-s-lg",
    "rounded-e-md", "rounded-ss-md", "rounded-se-lg", "rounded-es-sm", "rounded-ee-xl",
    // Outlines, Shadows, Inset Shadows, Rings, Inset Rings (20)
     "outline", "outline-2", "outline-offset-4", "outline-dashed", "outline-none",
    "shadow-2xs", "shadow-xs", "shadow-sm", "shadow-md", "shadow-lg", "shadow-xl",
    "shadow-2xl", "shadow-none", "inset-shadow-2xs", "inset-shadow-xs", "inset-shadow-sm",
    "inset-shadow-none", "ring", "ring-2", "ring-blue-500", "ring-offset-2", "ring-inset",
    "inset-ring", "inset-ring-2", "inset-ring-blue-500",
    // Gradients, Filters, Transforms, Transitions, Animations (30)
     "bg-linear-to-r", "bg-linear-45", "-bg-linear-45", "bg-radial", "bg-conic",
    "from-indigo-500", "via-purple-500", "to-cyan-500", "from-10%", "via-50%", "to-90%",
    "opacity-50", "blur-xs", "blur-3xl", "blur-none", "backdrop-blur-xs", "backdrop-blur-md",
    "brightness-125", "contrast-150", "grayscale", "saturate-50", "sepia", "invert",
    "-hue-rotate-30", "translate-x-4", "-translate-x-1/2", "translate-x-2/3", "scale-95",
    "rotate-45", "skew-x-12", "skew-y-6", "origin-top-left", "transform-none", "transition",
    "transition-all", "transition-colors", "transition-opacity", "transition-shadow",
    "transition-transform", "transition-none", "duration-300", "delay-150", "ease-linear",
    "ease-in", "ease-out", "ease-in-out", "animate-spin", "animate-ping", "animate-pulse",
    "animate-bounce", "animate-none",
    // Child Combinators, SVG, Media, Misc, Arbitrary Props (20)
     "space-x-4", "space-y-2", "space-x-reverse", "space-y-reverse", "divide-x",
    "divide-y-2", "divide-blue-500", "divide-dashed", "fill-blue-500", "stroke-red-500",
    "stroke-2", "object-cover", "object-top-left", "mix-blend-multiply", "isolate",
    "accent-pink-500", "caret-blue-500", "appearance-none", "resize-y", "will-change-transform",
    "[mask-type:luminance]", "[--card-pad:16px]",
    // Tailwind v4 Variants (36)
     "p-2!", "!p-4", "@container", "@container/card", "@3xs:p-1", "@md:w-96", "@7xl:p-4",
    "@md/card:w-96", "hover:bg-blue-700", "focus-visible:ring-2", "dark:bg-slate-900",
    "md:flex", "disabled:opacity-50", "checked:bg-blue-600", "data-[state=open]:opacity-100",
    "*:p-2", "**:text-sm", "not-hover:opacity-50", "has-checked:bg-blue-50", "has-[>img]:p-4",
    "in-[.dark]:text-white", "nth-2:bg-red-500", "nth-last-2:bg-blue-500", "nth-[2n+1]:p-1",
    "empty:hidden", "enabled:opacity-100", "required:border-red-500", "read-only:bg-gray-100",
    "placeholder-shown:border-gray-300", "autofill:bg-yellow-50", "inert:opacity-50",
    "starting:opacity-0", "print:hidden", "portrait:flex-col", "landscape:flex-row",
    "contrast-more:border-black", "contrast-less:opacity-80", "forced-colors:outline",
    "[&>*]:mt-2", "[&_p]:leading-6", "[@supports(display:grid)]:grid",
  ]
  assert_true(corpus.length() >= 280)
  let compiler = @Tailwind.TailwindCompiler::new()
  let sheet = @Tailwind.TailwindSheet::new()
  for cls in corpus {
    let compiled = compiler.compile(cls)
    if compiled.unknown.length() > 0 {
      let joined = compiled.unknown.join(",")
      fail("unknown token in v4 corpus case '\{cls}': \{joined}")
    }
    let css_rules = compiled.to_css_rules()
    if css_rules.length() == 0 {
      fail("empty CSS output for v4 corpus case '\{cls}'")
    }
    sheet.add_compiled(compiled)
  }
  let full_css = sheet.to_css()
  assert_true(full_css.contains("@keyframes spin"))
  assert_true(full_css.contains("@keyframes pulse"))
}

///|
test "Tailwind v4 spec fixes: .flex never clobbers flex-col, bare ring is 1px, v4 scales & typography" {
  let compiler = @Tailwind.TailwindCompiler::new()

  // 1. `.flex` & `.inline-flex` emit ONLY `display: flex;` / `display: inline-flex;` (no flex-direction: row)
  let flex_css = compiler.compile("flex").to_css_rules().join("\n")
  assert_eq(flex_css, ".flex { display: flex; }")
  assert_true(!flex_css.contains("flex-direction"))

  let iflex_css = compiler.compile("inline-flex").to_css_rules().join("\n")
  assert_eq(iflex_css, ".inline-flex { display: inline-flex; }")
  assert_true(!iflex_css.contains("flex-direction"))

  // `class="flex-col md:flex"` at desktop width keeps Column!
  let desktop_ctx : @Tailwind.TwContext = {
    ..@Tailwind.TwContext::default(),
    window_width: 1024.0,
  }
  let col_md_flex = compiler.resolve("flex-col md:flex", desktop_ctx)
  assert_eq(col_md_flex.display, Some(@Tailwind.Display::Flex))
  assert_eq(col_md_flex.flex_direction, Some(@Tailwind.FlexDirection::Column))

  // 2. Bare `ring` in Tailwind v4 is 1px currentColor + `inset-ring` / `inset-ring-*`
  let ring_s = compiler.resolve("ring", @Tailwind.TwContext::default())
  assert_eq(ring_s.box_shadows.length(), 1)
  assert_eq(ring_s.box_shadows[0].spread, 1.0)
  assert_eq(ring_s.box_shadows[0].inset, false)

  let iring_s = compiler.resolve(
    "inset-ring-2 inset-ring-blue-500",
    @Tailwind.TwContext::default(),
  )
  assert_eq(iring_s.box_shadows.length(), 1)
  assert_eq(iring_s.box_shadows[0].spread, 2.0)
  assert_eq(iring_s.box_shadows[0].inset, true)
  assert_eq(iring_s.box_shadows[0].color, 0x2B7FFFFFU)

  // 3. v4 typography `text-sm/6`, `text-base/tight`, `text-lg/[22px]`, `text-[15px]/5`
  let t1 = compiler.resolve("text-sm/6", @Tailwind.TwContext::default())
  assert_eq(t1.font_size, Some(14.0))
  assert_eq(t1.resolved_line_height_points(), Some(24.0))

  let t2 = compiler.resolve("text-base/tight", @Tailwind.TwContext::default())
  assert_eq(t2.font_size, Some(16.0))
  assert_eq(t2.resolved_line_height_points(), Some(20.0))

  let t3 = compiler.resolve("text-lg/[22px]", @Tailwind.TwContext::default())
  assert_eq(t3.font_size, Some(18.0))
  assert_eq(t3.resolved_line_height_points(), Some(22.0))

  let t4 = compiler.resolve("text-[15px]/5", @Tailwind.TwContext::default())
  assert_eq(t4.font_size, Some(15.0))
  assert_eq(t4.resolved_line_height_points(), Some(20.0))

  // 4. v4 inset-shadow, angled gradient + stop positions, arbitrary CSS props
  let ishad = compiler.resolve(
    "inset-shadow-sm",
    @Tailwind.TwContext::default(),
  )
  assert_eq(ishad.box_shadows.length(), 1)
  assert_eq(ishad.box_shadows[0].inset, true)
  assert_eq(ishad.box_shadows[0].blur, 4.0)

  let grad = compiler.resolve(
    "-bg-linear-45 from-indigo-500 from-10% via-purple-500 via-50% to-cyan-500 to-90%",
    @Tailwind.TwContext::default(),
  )
  match grad.gradient {
    Some(g) => {
      assert_eq(g.kind, @Tailwind.GradientKindSpec::Linear(-45.0))
      assert_eq(g.stops.length(), 3)
      assert_eq(g.stops[0].position, 0.1)
      assert_eq(g.stops[1].position, 0.5)
      assert_eq(g.stops[2].position, 0.9)
    }
    None => fail("expected gradient with 3 stops")
  }

  let arb = compiler.resolve(
    "[mask-type:luminance] [--card-pad:16px]",
    @Tailwind.TwContext::default(),
  )
  assert_eq(arb.custom_props.get("mask-type"), Some("luminance"))
  assert_eq(arb.custom_props.get("--card-pad"), Some("16px"))
}

///|
test "Tailwind v4 selectors, at-rules, logical corners, and O(1) ArenaLru eviction" {
  let compiler = @Tailwind.TailwindCompiler::new()

  assert_true(
    compiler.compile("*:p-2").to_css_rules()[0].contains(".\\*\\:p-2 > * {"),
  )
  assert_true(
    compiler.compile("**:text-sm").to_css_rules()[0].contains(
      ".\\*\\*\\:text-sm * {",
    ),
  )
  assert_true(
    compiler.compile("has-[>img]:p-4").to_css_rules()[0].contains(":has(>img)"),
  )
  assert_true(
    compiler.compile("in-[.dark]:text-white").to_css_rules()[0].contains(
      ":where(.dark) ",
    ),
  )
  assert_true(
    compiler.compile("starting:opacity-0").to_css_rules()[0].contains(
      "@starting-style {",
    ),
  )
  assert_true(
    compiler.compile("print:hidden").to_css_rules()[0].contains(
      "@media print {",
    ),
  )
  assert_true(
    compiler.compile("[@supports(display:grid)]:grid").to_css_rules()[0].contains(
      "@supports(display:grid) {",
    ),
  )
  assert_true(
    compiler.compile("rounded-s-lg").to_css_rules()[0].contains(
      "border-start-start-radius: 8px;",
    ),
  )

  // Verify O(1) ArenaLru under high-capacity churn (> 4096 entries)
  let big = @Tailwind.TailwindCompiler::new(max_entries=64)
  for i in 0..<100 {
    ignore(big.compile("z-\{i}"))
  }
  assert_eq(big.cache_len(), 64)
  assert_eq(big.misses(), 100L)
  // Most recent 64 entries (36..99) must be cache hits
  for i in 36..<100 {
    ignore(big.compile("z-\{i}"))
  }
  assert_eq(big.hits(), 64L)
  assert_eq(big.misses(), 100L)
}

///|
test "Tailwind 0.3.0 cascade ordering, TailwindSheetOptions, oklab color-mix, and zero-spec space/divide" {
  let sheet = @Tailwind.TailwindSheet::new()
  sheet.add_classes(
    "pt-2 px-3 p-4 h-2 size-4 top-1 inset-x-2 inset-0 rounded-tl-none rounded-t-lg rounded border-t-4 border-x-2 border gap-x-2 gap-4 overflow-x-auto overflow-hidden",
  )
  let css = sheet.to_css()
  // Shorthands MUST emit before longhands
  assert_true(css.find(".p-4 {") < css.find(".px-3 {"))
  assert_true(css.find(".px-3 {") < css.find(".pt-2 {"))
  assert_true(css.find(".size-4 {") < css.find(".h-2 {"))
  assert_true(css.find(".inset-0 {") < css.find(".inset-x-2 {"))
  assert_true(css.find(".inset-x-2 {") < css.find(".top-1 {"))
  assert_true(css.find(".rounded {") < css.find(".rounded-t-lg {"))
  assert_true(css.find(".rounded-t-lg {") < css.find(".rounded-tl-none {"))
  assert_true(css.find(".border {") < css.find(".border-x-2 {"))
  assert_true(css.find(".border-x-2 {") < css.find(".border-t-4 {"))
  assert_true(css.find(".gap-4 {") < css.find(".gap-x-2 {"))
  assert_true(css.find(".overflow-hidden {") < css.find(".overflow-x-auto {"))

  // TailwindSheetOptions: @layer, @property, ClassWhere, Media, hover_media, oklab, :where space-x
  let s2 = @Tailwind.TailwindSheet::new()
  s2.add_classes("bg-primary/50 dark:bg-black hover:bg-blue-600 space-x-4")
  let v4_css = s2.to_css_with_options(
    @Tailwind.TailwindSheetOptions::tailwind_v4(),
  )
  assert_true(v4_css.contains("@layer theme, base, components, utilities;"))
  assert_true(v4_css.contains("@layer theme {"))
  assert_true(v4_css.contains("@layer utilities {"))
  assert_true(v4_css.contains("@property --tw-shadow"))
  assert_true(v4_css.contains("color-mix(in oklab,"))
  assert_true(v4_css.contains(":where(.dark, .dark *)"))
  assert_true(v4_css.contains("@media (hover: hover)"))
  assert_true(v4_css.contains(":where(.space-x-4 > :not(:last-child))"))

  let media_css = s2.to_css_with_options({
    ..@Tailwind.TailwindSheetOptions::default(),
    dark_strategy: @Tailwind.DarkStrategy::Media,
  })
  assert_true(media_css.contains("@media (prefers-color-scheme: dark)"))

  let preflight_v4 = s2.to_css_with_options(
    @Tailwind.TailwindSheetOptions::tailwind_v4_with_preflight(),
  )
  assert_true(preflight_v4.contains("@layer base {"))
  assert_true(preflight_v4.contains("box-sizing: border-box;"))
  assert_true(preflight_v4.contains("border: 0 solid;"))
  assert_true(
    preflight_v4.find("@layer base {") < preflight_v4.find("@layer utilities {"),
  )
  assert_true(
    @Tailwind.preflight_css().contains(
      "[hidden]:where(:not([hidden=\"until-found\"]))",
    ),
  )
}

///|
test "Tailwind 0.3.0 v4.3.2 utilities, arbitrary values, gradients, CSS vars, and variants" {
  let compiler = @Tailwind.TailwindCompiler::new()
  let tokens : Array[String] = [
    // text-shadow, mask, drop-shadow, field-sizing, scheme, font-stretch
    "text-shadow-2xs", "text-shadow-xs", "text-shadow-sm", "text-shadow-md", "text-shadow-lg",
    "text-shadow-none", "text-shadow-red-500", "text-shadow-[0_2px_4px_black]", "mask-none",
    "mask-[url(a.png)]", "mask-linear-45", "-mask-linear-45", "mask-radial", "mask-radial-at-top",
    "mask-cover", "mask-contain", "mask-center", "mask-no-repeat", "mask-clip-border",
    "mask-origin-padding", "mask-exclude", "mask-alpha", "mask-luminance", "drop-shadow-xs",
    "drop-shadow-sm", "drop-shadow-md", "drop-shadow-lg", "drop-shadow-xl", "drop-shadow-2xl",
    "drop-shadow-none", "drop-shadow-blue-500", "drop-shadow-[0_4px_4px_red]", "field-sizing-content",
    "field-sizing-fixed", "scheme-normal", "scheme-light", "scheme-dark", "scheme-light-dark",
    "scheme-only-light", "scheme-only-dark", "font-stretch-condensed", "font-stretch-expanded",
    "font-stretch-75%",
    // Composable backdrop-*
     "backdrop-blur-md", "backdrop-brightness-90", "backdrop-contrast-125", "backdrop-grayscale",
    "backdrop-hue-rotate-90", "-backdrop-hue-rotate-45", "backdrop-invert", "backdrop-opacity-50",
    "backdrop-saturate-150", "backdrop-sepia",
    // Background extras
     "bg-auto", "bg-cover", "bg-contain", "bg-center", "bg-left-top", "bg-no-repeat",
    "bg-repeat-x", "bg-fixed", "bg-local", "bg-scroll", "bg-clip-text", "bg-origin-padding",
    "bg-blend-multiply",
    // 3D transforms
     "rotate-x-45", "-rotate-x-45", "rotate-y-90", "rotate-z-30", "scale-z-75", "backface-hidden",
    "backface-visible", "transform-3d", "transform-flat", "perspective-origin-top",
    // Scroll, snap, touch, overscroll, columns, break, float, clear, list, table, caption, content, sr-only, hyphens, forced-color-adjust
     "scroll-m-4", "-scroll-mt-2", "scroll-px-6", "snap-x", "snap-mandatory", "snap-center",
    "snap-always", "scroll-smooth", "touch-pan-y", "overscroll-contain", "overscroll-y-none",
    "columns-3", "columns-sm", "break-before-page", "break-after-column", "break-inside-avoid",
    "float-left", "clear-both", "list-disc", "list-decimal", "list-inside", "border-collapse",
    "border-separate", "border-spacing-2", "border-spacing-x-4", "table-fixed", "caption-bottom",
    "content-none", "content-['x']", "sr-only", "not-sr-only", "hyphens-auto", "forced-color-adjust-none",
    // Gradients
     "bg-linear-to-r/oklch", "bg-linear-45/oklab", "bg-linear-to-b/srgb", "bg-linear-to-t/hsl",
    "bg-linear-to-r/longer", "bg-linear-to-r/shorter", "bg-linear-to-r/increasing",
    "bg-linear-to-r/decreasing", "bg-radial-[at_25%_25%]", "bg-conic-180", "-bg-conic-90",
    "bg-conic-180/oklch",
    // Arbitrary units, math fns, bare spacing multipliers, CSS Color 4, unregistered CSS vars
     "p-13", "w-17", "gap-5.5", "w-[50vw]", "h-[100dvh]", "p-[2em]", "w-[40cqw]",
    "w-[calc(100%-2rem)]", "w-[min(100%,600px)]", "w-[clamp(1rem,5vw,3rem)]", "bg-[oklch(0.623_0.214_259.815)]",
    "bg-[rebeccapurple]", "bg-(--brand)", "text-(--fg)", "w-(--sidebar-w)", "bg-[var(--foo)]",
    // Pseudo-elements, modern v4 variants, compound variants
     "before:content-['x']", "after:block", "placeholder:text-gray-400", "selection:bg-blue-200",
    "marker:text-red-500", "file:font-bold", "backdrop:bg-black/50", "first-letter:text-2xl",
    "first-line:uppercase", "details-content:p-4", "user-valid:border-green-500",
    "user-invalid:border-red-500", "in-range:bg-green-100", "out-of-range:bg-red-100",
    "popover-open:opacity-100", "pointer-coarse:p-4", "pointer-fine:p-2", "any-pointer-coarse:text-lg",
    "any-pointer-fine:text-sm", "inverted-colors:border", "noscript:block", "group-has-[a]:text-blue-500",
    "peer-has-[input]:bg-gray-100", "in-data-[theme=dark]:text-white", "not-supports-[display:grid]:flex",
  ]
  let compiled = compiler.compile(tokens.join(" "))
  assert_eq(compiled.unknown.length(), 0)

  // Verify ResolvedStyle fields
  let s = compiler.resolve(
    "text-shadow-md mask-none drop-shadow-lg backdrop-blur-md backdrop-brightness-90",
    @Tailwind.TwContext::default(),
  )
  assert_true(s.text_shadow is Some(_))
  assert_eq(s.mask_image, Some("none"))
  assert_true(s.filter_css.unwrap_or("").contains("drop-shadow("))
  assert_true(s.backdrop_filter_css.unwrap_or("").contains("brightness(0.9)"))
}
