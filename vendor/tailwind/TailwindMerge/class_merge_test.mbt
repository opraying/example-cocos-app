///|
test "later utility drops the same group and a narrower spacing group" {
  assert_eq(@TailwindMerge.cn_merge("px-2 py-1 px-4"), "py-1 px-4")
  assert_eq(@TailwindMerge.cn_merge("px-4 p-2"), "p-2")
  assert_eq(@TailwindMerge.cn_merge("p-2 px-4"), "p-2 px-4")
  assert_eq(
    @TailwindMerge.cn_merge("bg-red-500 hover:bg-blue-500 bg-white"),
    "hover:bg-blue-500 bg-white",
  )
  assert_eq(@TailwindMerge.cn_merge("p-2 sm:p-4 p-3"), "sm:p-4 p-3")
  assert_eq(@TailwindMerge.cn_merge("sm:px-4 sm:p-2"), "sm:p-2")
}

///|
test "leading and trailing important tokens block later plain utilities" {
  assert_eq(@TailwindMerge.cn_merge("!p-2 p-4"), "!p-2")
  assert_eq(@TailwindMerge.cn_merge("p-2 !p-4"), "!p-4")
  assert_eq(@TailwindMerge.cn_merge("p-2! p-4"), "p-2!")
  assert_eq(@TailwindMerge.cn_merge("p-2 p-4!"), "p-4!")
  assert_eq(@TailwindMerge.cn_merge("!p-2 p-4!"), "p-4!")
}

///|
test "empty, whitespace, and cn_merge_all" {
  assert_eq(@TailwindMerge.cn_merge(""), "")
  assert_eq(@TailwindMerge.cn_merge("   "), "")
  assert_eq(@TailwindMerge.cn_merge("  p-2   px-4 "), "p-2 px-4")
  assert_eq(
    @TailwindMerge.cn_merge_all(["px-2 py-1 bg-red-500", "px-4", "bg-blue-600"]),
    "py-1 px-4 bg-blue-600",
  )
  assert_eq(@TailwindMerge.cn_merge_all([]), "")
}

///|
test "corner and side radii stay apart; a wider one supersedes" {
  assert_eq(
    @TailwindMerge.cn_merge("rounded-tl-3xl rounded-br-3xl"),
    "rounded-tl-3xl rounded-br-3xl",
  )
  assert_eq(
    @TailwindMerge.cn_merge("rounded-tl-lg rounded-tl-xl"),
    "rounded-tl-xl",
  )
  assert_eq(
    @TailwindMerge.cn_merge("rounded-tl-lg rounded-t-xl"),
    "rounded-t-xl",
  )
  assert_eq(@TailwindMerge.cn_merge("rounded-tl-lg rounded-xl"), "rounded-xl")
  assert_eq(
    @TailwindMerge.cn_merge("rounded-xl rounded-tl-lg"),
    "rounded-xl rounded-tl-lg",
  )
}

///|
test "border width, style, and side colors are separate groups" {
  assert_eq(
    @TailwindMerge.cn_merge("border-4 border-dashed border-indigo-500"),
    "border-4 border-dashed border-indigo-500",
  )
  assert_eq(
    @TailwindMerge.cn_merge("border-dashed border-dotted"),
    "border-dotted",
  )
  assert_eq(
    @TailwindMerge.cn_merge(
      "border-t-8 border-l-2 border-t-rose-500 border-l-emerald-500",
    ),
    "border-t-8 border-l-2 border-t-rose-500 border-l-emerald-500",
  )
  assert_eq(
    @TailwindMerge.cn_merge("border-t-rose-500 border-red-500"),
    "border-red-500",
  )
  assert_eq(@TailwindMerge.cn_merge("border-t border-t-4"), "border-t-4")
}

///|
test "shadow, ring, gap, size, text, font, bg, and bracketed variants" {
  assert_eq(
    @TailwindMerge.cn_merge("shadow-lg shadow-indigo-500"),
    "shadow-lg shadow-indigo-500",
  )
  assert_eq(@TailwindMerge.cn_merge("shadow-lg shadow-sm"), "shadow-sm")
  assert_eq(
    @TailwindMerge.cn_merge("inset-0 inset-shadow-sm"),
    "inset-0 inset-shadow-sm",
  )
  assert_eq(
    @TailwindMerge.cn_merge("bg-white bg-linear-to-r"),
    "bg-white bg-linear-to-r",
  )
  assert_eq(@TailwindMerge.cn_merge("gap-x-2 gap-y-4 gap-3"), "gap-3")
  assert_eq(@TailwindMerge.cn_merge("w-4 h-8 size-10"), "size-10")
  assert_eq(@TailwindMerge.cn_merge("size-10 w-4"), "size-10 w-4")
  assert_eq(
    @TailwindMerge.cn_merge("text-sm text-center text-red-500 text-lg"),
    "text-center text-red-500 text-lg",
  )
  assert_eq(
    @TailwindMerge.cn_merge("font-bold font-mono font-medium"),
    "font-mono font-medium",
  )
  assert_eq(
    @TailwindMerge.cn_merge("ring-2 ring-blue-500 ring-inset ring-4"),
    "ring-blue-500 ring-inset ring-4",
  )
  assert_eq(@TailwindMerge.cn_merge("dark:md:p-2 dark:md:p-4"), "dark:md:p-4")
  assert_eq(
    @TailwindMerge.cn_merge(
      "data-[state:open]:bg-red-500 data-[state:open]:bg-blue-500",
    ),
    "data-[state:open]:bg-blue-500",
  )
  assert_eq(
    @TailwindMerge.cn_merge(
      "group-hover/card:bg-red-500 group-hover/card:bg-blue-500",
    ),
    "group-hover/card:bg-blue-500",
  )
  assert_eq(
    @TailwindMerge.cn_merge("animate-spin p-2 animate-pulse"),
    "p-2 animate-pulse",
  )
  assert_eq(@TailwindMerge.cn_merge("glass glass-clear"), "glass-clear")
  assert_eq(@TailwindMerge.cn_merge("flex hidden"), "hidden")
}

///|
test "Tailwind v4 cn_merge rules: text/leading, inset-ring/shadow, logical, space/divide, wrap/break, arbitrary" {
  // text-sm/6 overrides leading-*, while leading-* preserves text-sm
  assert_eq(@TailwindMerge.cn_merge("leading-6 text-sm/8"), "text-sm/8")
  assert_eq(
    @TailwindMerge.cn_merge("text-sm/8 leading-6"),
    "text-sm/8 leading-6",
  )
  assert_eq(@TailwindMerge.cn_merge("text-sm leading-6"), "text-sm leading-6")
  assert_eq(@TailwindMerge.cn_merge("text-sm text-lg/7"), "text-lg/7")

  // inset-ring vs ring and inset-shadow vs shadow stay independent
  assert_eq(
    @TailwindMerge.cn_merge(
      "ring-2 inset-ring inset-ring-2 inset-ring-blue-500",
    ),
    "ring-2 inset-ring-2 inset-ring-blue-500",
  )
  assert_eq(
    @TailwindMerge.cn_merge("shadow-md inset-shadow-xs inset-shadow-sm"),
    "shadow-md inset-shadow-sm",
  )

  // Logical spacing, inset, border, and rounded corners
  assert_eq(@TailwindMerge.cn_merge("ps-4 pe-2 p-6"), "p-6")
  assert_eq(@TailwindMerge.cn_merge("ms-4 me-2 m-0"), "m-0")
  assert_eq(@TailwindMerge.cn_merge("start-4 inset-s-2"), "inset-s-2")
  assert_eq(@TailwindMerge.cn_merge("start-4 end-2 inset-0"), "inset-0")
  assert_eq(
    @TailwindMerge.cn_merge("border-s-2 border-e-4 border-2"),
    "border-2",
  )
  assert_eq(
    @TailwindMerge.cn_merge("rounded-ss-md rounded-s-lg"),
    "rounded-s-lg",
  )
  assert_eq(@TailwindMerge.cn_merge("rounded-s-lg rounded-xl"), "rounded-xl")

  // space-x is distinct from gap-x; divide width/style/color stay separate
  assert_eq(
    @TailwindMerge.cn_merge("gap-x-4 space-x-2 space-x-6"),
    "gap-x-4 space-x-6",
  )
  assert_eq(
    @TailwindMerge.cn_merge("divide-x divide-x-2 divide-dashed divide-blue-500"),
    "divide-x-2 divide-dashed divide-blue-500",
  )

  // wrap-* / break-* / box-* / order-* / decoration-* / object-* / arbitrary [prop:val]
  assert_eq(
    @TailwindMerge.cn_merge("wrap-break-word wrap-anywhere"),
    "wrap-anywhere",
  )
  assert_eq(
    @TailwindMerge.cn_merge("break-words break-all break-normal"),
    "break-normal",
  )
  assert_eq(@TailwindMerge.cn_merge("box-border box-content"), "box-content")
  assert_eq(@TailwindMerge.cn_merge("order-first -order-2"), "-order-2")
  assert_eq(
    @TailwindMerge.cn_merge(
      "decoration-solid decoration-wavy decoration-2 decoration-blue-500",
    ),
    "decoration-wavy decoration-2 decoration-blue-500",
  )
  assert_eq(
    @TailwindMerge.cn_merge("object-cover object-top object-contain"),
    "object-top object-contain",
  )
  assert_eq(
    @TailwindMerge.cn_merge("tabular-nums lining-nums normal-nums"),
    "normal-nums",
  )
  assert_eq(
    @TailwindMerge.cn_merge(
      "[mask-type:luminance] [mask-type:alpha] [--card-pad:12px] [--card-pad:16px]",
    ),
    "[mask-type:alpha] [--card-pad:16px]",
  )
  // text-decoration-line group: `line-through` conflicts with the
  // `underline`/`overline`/`no-underline` family (last wins, both orders).
  assert_eq(@TailwindMerge.cn_merge("underline line-through"), "line-through")
  assert_eq(
    @TailwindMerge.cn_merge("line-through no-underline"),
    "no-underline",
  )
  assert_eq(
    @TailwindMerge.cn_merge("no-underline line-through"),
    "line-through",
  )
  assert_eq(
    @TailwindMerge.cn_merge("overline line-through decoration-wavy"),
    "line-through decoration-wavy",
  )
  // font-smoothing group: `antialiased` conflicts with `subpixel-antialiased`.
  assert_eq(
    @TailwindMerge.cn_merge("antialiased subpixel-antialiased"),
    "subpixel-antialiased",
  )
  assert_eq(
    @TailwindMerge.cn_merge("subpixel-antialiased antialiased"),
    "antialiased",
  )
}

///|
test "TailwindMerge 0.3.0 variant canonicalization, v4 families, color-vs-width, and arbitrary prop conflicts" {
  // Variant prefix canonicalization
  assert_eq(
    @TailwindMerge.cn_merge("hover:md:p-2 md:hover:p-4"),
    "md:hover:p-4",
  )
  assert_eq(
    @TailwindMerge.cn_merge("dark:focus:hover:text-sm hover:dark:focus:text-lg"),
    "hover:dark:focus:text-lg",
  )

  // CSS Color 4 arbitrary values recognized as colors, not widths/sizes
  assert_eq(
    @TailwindMerge.cn_merge("ring-2 ring-[oklch(0.6_0.2_250)]"),
    "ring-2 ring-[oklch(0.6_0.2_250)]",
  )
  assert_eq(
    @TailwindMerge.cn_merge(
      "border-2 border-[oklab(0.5_0.1_-0.1)] border-[hsl(200_50%_50%)]",
    ),
    "border-2 border-[hsl(200_50%_50%)]",
  )
  assert_eq(
    @TailwindMerge.cn_merge(
      "shadow-md shadow-[color:var(--brand)] inset-shadow-sm inset-shadow-[lch(50_40_200)]",
    ),
    "shadow-md shadow-[color:var(--brand)] inset-shadow-sm inset-shadow-[lch(50_40_200)]",
  )

  // Arbitrary property vs standard utility conflicts
  assert_eq(@TailwindMerge.cn_merge("[padding:8px] p-4"), "p-4")
  assert_eq(@TailwindMerge.cn_merge("p-4 [padding:8px]"), "[padding:8px]")
  assert_eq(
    @TailwindMerge.cn_merge("[color:red] text-blue-500"),
    "text-blue-500",
  )
  assert_eq(
    @TailwindMerge.cn_merge("[background-color:red] bg-blue-500"),
    "bg-blue-500",
  )

  // New v4.3.2 conflict families
  assert_eq(
    @TailwindMerge.cn_merge("text-shadow-sm text-shadow-lg text-shadow-red-500"),
    "text-shadow-lg text-shadow-red-500",
  )
  assert_eq(
    @TailwindMerge.cn_merge(
      "drop-shadow-sm drop-shadow-xl drop-shadow-blue-500",
    ),
    "drop-shadow-xl drop-shadow-blue-500",
  )
  assert_eq(
    @TailwindMerge.cn_merge(
      "bg-blue-500 bg-cover bg-contain bg-center bg-top bg-no-repeat bg-clip-text",
    ),
    "bg-blue-500 bg-contain bg-top bg-no-repeat bg-clip-text",
  )
  assert_eq(
    @TailwindMerge.cn_merge(
      "backdrop-blur-md backdrop-brightness-90 backdrop-brightness-110 backdrop-saturate-150",
    ),
    "backdrop-blur-md backdrop-brightness-110 backdrop-saturate-150",
  )
  assert_eq(
    @TailwindMerge.cn_merge(
      "mask-cover mask-contain mask-center mask-no-repeat mask-alpha",
    ),
    "mask-contain mask-center mask-no-repeat mask-alpha",
  )
  assert_eq(
    @TailwindMerge.cn_merge(
      "scroll-mt-4 scroll-m-2 snap-x snap-y list-disc list-decimal list-inside",
    ),
    "scroll-m-2 snap-y list-decimal list-inside",
  )
  assert_eq(
    @TailwindMerge.cn_merge(
      "sr-only not-sr-only table-auto table-fixed float-left float-right",
    ),
    "not-sr-only table-fixed float-right",
  )
}

///|
test "TailwindMerge 0.3.1 important shorthand/longhand and arbitrary value classification" {
  // Important longhand preserved without blocking later non-important shorthand
  assert_eq(@TailwindMerge.cn_merge("!pl-4 p-2"), "!pl-4 p-2")
  assert_eq(@TailwindMerge.cn_merge("py-1 !pl-4 p-2"), "!pl-4 p-2")
  assert_eq(@TailwindMerge.cn_merge("py-1 pl-4! p-2"), "pl-4! p-2")
  assert_eq(@TailwindMerge.cn_merge("py-1 !pl-4 !p-2"), "!p-2")

  // Arbitrary CSS variables classify as colors; lengths & calc() classify as size/width
  assert_eq(
    @TailwindMerge.cn_merge("text-lg text-[var(--fg)]"),
    "text-lg text-[var(--fg)]",
  )
  assert_eq(
    @TailwindMerge.cn_merge("text-red-500 text-[var(--fg)]"),
    "text-[var(--fg)]",
  )
  assert_eq(
    @TailwindMerge.cn_merge("text-sm text-[calc(100%/2)]"),
    "text-[calc(100%/2)]",
  )
  assert_eq(@TailwindMerge.cn_merge("text-sm text-[18px]"), "text-[18px]")
  assert_eq(
    @TailwindMerge.cn_merge("leading-6 text-[calc(100%/2)]/7"),
    "text-[calc(100%/2)]/7",
  )
  assert_eq(
    @TailwindMerge.cn_merge("border-2 border-[var(--c)]"),
    "border-2 border-[var(--c)]",
  )
  assert_eq(
    @TailwindMerge.cn_merge("border-red-500 border-[var(--c)]"),
    "border-[var(--c)]",
  )
  assert_eq(@TailwindMerge.cn_merge("border-2 border-[4px]"), "border-[4px]")
  assert_eq(
    @TailwindMerge.cn_merge("ring-2 ring-[var(--c)]"),
    "ring-2 ring-[var(--c)]",
  )
  assert_eq(
    @TailwindMerge.cn_merge("ring-red-500 ring-[var(--c)]"),
    "ring-[var(--c)]",
  )
  assert_eq(@TailwindMerge.cn_merge("outline-2 outline-[4px]"), "outline-[4px]")
  assert_eq(
    @TailwindMerge.cn_merge("outline-2 outline-[var(--c)]"),
    "outline-2 outline-[var(--c)]",
  )

  // Background images & gradients stay separate from background color
  assert_eq(
    @TailwindMerge.cn_merge("bg-slate-900 bg-[url(a.png)]"),
    "bg-slate-900 bg-[url(a.png)]",
  )
  assert_eq(
    @TailwindMerge.cn_merge("bg-slate-900 bg-[image:var(--hero)]"),
    "bg-slate-900 bg-[image:var(--hero)]",
  )
  assert_eq(
    @TailwindMerge.cn_merge("bg-slate-900 bg-[linear-gradient(90deg,red,blue)]"),
    "bg-slate-900 bg-[linear-gradient(90deg,red,blue)]",
  )
  assert_eq(
    @TailwindMerge.cn_merge("bg-slate-900 bg-[radial-gradient(red,blue)]"),
    "bg-slate-900 bg-[radial-gradient(red,blue)]",
  )
  assert_eq(
    @TailwindMerge.cn_merge("bg-slate-900 bg-[conic-gradient(red,blue)]"),
    "bg-slate-900 bg-[conic-gradient(red,blue)]",
  )
  assert_eq(
    @TailwindMerge.cn_merge("bg-linear-to-r bg-[url(a.png)]"),
    "bg-[url(a.png)]",
  )
}

///|
test "TailwindMerge 0.3.2 size shorthand is not superseded by single-axis w or h" {
  assert_eq(@TailwindMerge.cn_merge("size-4 w-8"), "size-4 w-8")
  assert_eq(@TailwindMerge.cn_merge("size-4 h-8"), "size-4 h-8")
  assert_eq(@TailwindMerge.cn_merge("w-8 h-6 size-4"), "size-4")
}

///|
test "TailwindMerge safe-area padding composes with p-* and supersedes narrower *-safe" {
  // Additive preservation with regular padding in either order
  assert_eq(@TailwindMerge.cn_merge("p-4 pt-safe"), "p-4 pt-safe")
  assert_eq(@TailwindMerge.cn_merge("pt-safe p-4"), "pt-safe p-4")
  assert_eq(@TailwindMerge.cn_merge("pt-4 pt-safe pt-6"), "pt-safe pt-6")
  assert_eq(
    @TailwindMerge.cn_merge("px-4 py-3 pb-safe py-2"),
    "px-4 pb-safe py-2",
  )

  // Deduplication and shorthand-supersedes-longhand within safe-area group
  assert_eq(@TailwindMerge.cn_merge("pt-safe pt-safe"), "pt-safe")
  assert_eq(@TailwindMerge.cn_merge("pt-safe pb-safe py-safe"), "py-safe")
  assert_eq(@TailwindMerge.cn_merge("pl-safe pr-safe px-safe"), "px-safe")
  assert_eq(
    @TailwindMerge.cn_merge("pt-safe pb-safe pl-safe pr-safe p-safe"),
    "p-safe",
  )
  assert_eq(@TailwindMerge.cn_merge("p-safe pt-safe-0"), "p-safe pt-safe-0")
  assert_eq(@TailwindMerge.cn_merge("pt-safe pt-safe-0"), "pt-safe-0")
  assert_eq(@TailwindMerge.cn_merge("md:pt-safe md:py-safe"), "md:py-safe")
}
