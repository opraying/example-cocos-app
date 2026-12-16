///|
/// Whitebox parity tests for the allocation-free `cn_merge` rewrite: every
/// optimized helper and both public entry points are compared bit-for-bit
/// against verbatim copies of the previous implementation (`ref_*`).

///|
/// Every string literal of the previous classifier / supersede tables.
let merge_literals : Array[String] = [
  "%", "(", "(length:", "-color", "2xl", "2xs", "3xl", "4xl", "5xl", "6xl", "7xl",
  "8xl", "9xl", "[", "[#", "[color-mix", "[color:", "[hsl", "[hwb", "[lab", "[lch",
  "[number:", "[oklab", "[oklch", "[rgb", "]", "absolute", "accent", "accent-", "align",
  "align-", "animate", "animate-", "appearance", "appearance-auto", "appearance-none",
  "arc-start", "arc-start-", "arc-sweep", "arc-sweep-", "arc-width", "arc-width-",
  "aspect", "aspect-", "auto", "auto-cols", "auto-cols-", "auto-rows", "auto-rows-",
  "backdrop-", "backdrop-blur", "backdrop-blur-", "backdrop-brightness", "backdrop-brightness-",
  "backdrop-contrast", "backdrop-contrast-", "backdrop-grayscale", "backdrop-grayscale-",
  "backdrop-hue-rotate", "backdrop-hue-rotate-", "backdrop-invert", "backdrop-invert-",
  "backdrop-opacity", "backdrop-opacity-", "backdrop-saturate", "backdrop-saturate-",
  "backdrop-sepia", "backdrop-sepia-", "backface", "backface-", "backface-visibility",
  "background-attachment", "background-blend-mode", "background-clip", "background-color",
  "background-origin", "background-position", "background-repeat", "background-size",
  "balance", "base", "basis", "basis-", "bg", "bg-", "bg-(image:", "bg-[conic-gradient(",
  "bg-[image:", "bg-[linear-gradient(", "bg-[radial-gradient(", "bg-[url(", "bg-attachment",
  "bg-auto", "bg-blend", "bg-blend-", "bg-bottom", "bg-bottom-left", "bg-bottom-right",
  "bg-center", "bg-clip", "bg-clip-border", "bg-clip-content", "bg-clip-padding",
  "bg-clip-text", "bg-conic", "bg-contain", "bg-cover", "bg-fixed", "bg-gradient",
  "bg-gradient-to-", "bg-left", "bg-left-bottom", "bg-left-top", "bg-linear-", "bg-local",
  "bg-no-repeat", "bg-none", "bg-origin", "bg-origin-border", "bg-origin-content",
  "bg-origin-padding", "bg-pos", "bg-position-", "bg-radial", "bg-repeat", "bg-repeat-round",
  "bg-repeat-space", "bg-repeat-x", "bg-repeat-y", "bg-right", "bg-right-bottom",
  "bg-right-top", "bg-scroll", "bg-size", "bg-size-", "bg-top", "bg-top-left", "bg-top-right",
  "block", "blur", "blur-", "border", "border-", "border-b", "border-b-color", "border-collapse",
  "border-color", "border-e", "border-e-color", "border-l", "border-l-color", "border-r",
  "border-r-color", "border-radius", "border-s", "border-s-color", "border-separate",
  "border-spacing", "border-spacing-", "border-spacing-x", "border-spacing-x-", "border-spacing-y",
  "border-spacing-y-", "border-style", "border-t", "border-t-color", "border-width",
  "border-x", "border-x-color", "border-y", "border-y-color", "bottom", "bottom-",
  "box-border", "box-content", "box-shadow", "box-sizing", "break-after", "break-after-",
  "break-all", "break-before", "break-before-", "break-inside", "break-inside-",
  "break-keep", "break-normal", "break-words", "brightness", "brightness-", "calc(",
  "cap", "capitalize", "caption-bottom", "caption-side", "caption-top", "caret",
  "caret-", "center", "ch", "clamp(", "clear", "clear-", "clip", "cm", "col-end",
  "col-end-", "col-span", "col-span-", "col-start", "col-start-", "collapse", "color",
  "color-scheme", "column-gap", "columns", "columns-", "contain", "content", "content-",
  "contents", "contrast", "contrast-", "corner-", "corner-curve", "cover", "cqb",
  "cqh", "cqi", "cqmax", "cqmin", "cqw", "cursor", "cursor-", "dashed", "decoration-",
  "decoration-color", "decoration-style", "decoration-thickness", "delay", "delay-",
  "diagonal-fractions", "direction", "display", "divide-", "divide-color", "divide-dashed",
  "divide-dotted", "divide-double", "divide-none", "divide-solid", "divide-style",
  "divide-x", "divide-x-", "divide-x-reverse", "divide-y", "divide-y-", "divide-y-reverse",
  "dotted", "double", "drop-shadow", "drop-shadow-", "drop-shadow-color", "duration",
  "duration-", "dvb", "dvh", "dvi", "dvmax", "dvmin", "dvw", "ease", "ease-", "ellipsis",
  "em", "end", "end-", "ex", "field-sizing", "field-sizing-", "fill", "fill-", "fixed",
  "flex", "flex-1", "flex-auto", "flex-basis", "flex-col", "flex-col-reverse", "flex-dir",
  "flex-initial", "flex-none", "flex-nowrap", "flex-row", "flex-row-reverse", "flex-wrap",
  "flex-wrap-reverse", "float", "float-", "flow-root", "font-", "font-black", "font-bold",
  "font-display", "font-extrabold", "font-extralight", "font-family", "font-light",
  "font-medium", "font-mono", "font-normal", "font-sans", "font-semibold", "font-serif",
  "font-size", "font-stretch", "font-stretch-", "font-style", "font-thin", "font-weight",
  "forced-color-adjust", "forced-color-adjust-", "from", "from-", "from-font", "from-pos",
  "fvn-figure", "fvn-fraction", "fvn-normal", "fvn-ordinal", "fvn-slashed", "fvn-spacing",
  "gap", "gap-", "gap-x", "gap-x-", "gap-y", "gap-y-", "glass", "glass-", "grayscale",
  "grayscale-", "grid", "grid-cols", "grid-cols-", "grid-flow", "grid-flow-", "grid-rows",
  "grid-rows-", "grow", "grow-", "h", "h-", "height", "hidden", "hue-rotate", "hue-rotate-",
  "hyphens", "hyphens-", "ic", "in", "indent", "indent-", "inline", "inline-block",
  "inline-flex", "inline-grid", "inner", "inset", "inset-", "inset-e-", "inset-ring",
  "inset-ring-", "inset-ring-color", "inset-ring-width", "inset-s-", "inset-shadow",
  "inset-shadow-", "inset-shadow-color", "inset-x", "inset-x-", "inset-y", "inset-y-",
  "invert", "invert-", "invisible", "isolate", "isolation", "isolation-auto", "italic",
  "items", "items-", "justify", "justify-", "justify-items", "justify-items-", "justify-self",
  "justify-self-", "leading", "leading-", "left", "left-", "length:", "letter-spacing",
  "lg", "lh", "line-clamp", "line-clamp-", "line-height", "line-through", "lining-nums",
  "list-", "list-inside", "list-outside", "list-pos", "list-style-position", "list-style-type",
  "list-type", "lowercase", "ltr", "lvb", "lvh", "lvi", "lvmax", "lvmin", "lvw",
  "m", "margin", "margin-block", "margin-bottom", "margin-inline", "margin-inline-end",
  "margin-inline-start", "margin-left", "margin-right", "margin-top", "mask-", "mask-add",
  "mask-alpha", "mask-auto", "mask-bottom", "mask-bottom-left", "mask-bottom-right",
  "mask-center", "mask-circle", "mask-clip", "mask-clip-", "mask-composite", "mask-composite-",
  "mask-contain", "mask-cover", "mask-ellipse", "mask-exclude", "mask-image", "mask-intersect",
  "mask-left", "mask-luminance", "mask-match", "mask-match-source", "mask-mode",
  "mask-no-clip", "mask-no-repeat", "mask-origin", "mask-origin-", "mask-pos", "mask-position",
  "mask-position-", "mask-repeat", "mask-repeat-round", "mask-repeat-space", "mask-repeat-x",
  "mask-repeat-y", "mask-right", "mask-shape", "mask-size", "mask-size-", "mask-subtract",
  "mask-top", "mask-top-left", "mask-top-right", "max(", "max-h", "max-h-", "max-height",
  "max-w", "max-w-", "max-width", "mb", "mb-", "md", "me", "me-", "min(", "min-h",
  "min-h-", "min-height", "min-w", "min-w-", "min-width", "mix-blend", "mix-blend-",
  "ml", "ml-", "mm", "mr", "mr-", "ms", "ms-", "mt", "mt-", "mx", "mx-", "my", "my-",
  "no-line-through", "no-underline", "none", "normal-case", "normal-nums", "not-italic",
  "not-sr-only", "nowrap", "object-", "object-fit", "object-position", "oldstyle-nums",
  "opacity", "opacity-", "order", "order-", "ordinal", "origin", "origin-", "outline",
  "outline-", "outline-color", "outline-offset", "outline-offset-", "outline-style",
  "outline-width", "overflow", "overflow-", "overflow-ellipsis", "overflow-wrap",
  "overflow-x", "overflow-x-", "overflow-y", "overflow-y-", "overline", "overscroll",
  "overscroll-", "overscroll-behavior", "overscroll-behavior-x", "overscroll-behavior-y",
  "overscroll-x", "overscroll-x-", "overscroll-y", "overscroll-y-", "p", "p-safe",
  "p-safe-0", "padding", "padding-block", "padding-bottom", "padding-inline", "padding-inline-end",
  "padding-inline-start", "padding-left", "padding-right", "padding-top", "pb", "pb-",
  "pb-safe", "pb-safe-0", "pc", "pe", "pe-", "pe-safe", "pe-safe-0", "perspective",
  "perspective-", "perspective-origin", "perspective-origin-", "pl", "pl-", "pl-safe",
  "pl-safe-0", "place-content", "place-content-", "place-items", "place-items-",
  "place-self", "place-self-", "pointer-events", "pointer-events-", "position", "pr",
  "pr-", "pr-safe", "pr-safe-0", "pretty", "proportional-nums", "ps", "ps-", "ps-safe",
  "ps-safe-0", "pt", "pt-", "pt-safe", "pt-safe-0", "px", "px-", "px-safe", "px-safe-0",
  "py", "py-", "py-safe", "py-safe-0", "q", "relative", "rem", "resize", "resize-none",
  "resize-x", "resize-y", "right", "right-", "ring", "ring-", "ring-color", "ring-inset",
  "ring-offset", "ring-offset-", "ring-offset-color", "ring-width", "rlh", "rotate",
  "rotate-", "rotate-x", "rotate-x-", "rotate-y", "rotate-y-", "rotate-z", "rotate-z-",
  "rounded", "rounded-", "rounded-b", "rounded-bl", "rounded-br", "rounded-e", "rounded-ee",
  "rounded-es", "rounded-l", "rounded-r", "rounded-s", "rounded-se", "rounded-ss",
  "rounded-t", "rounded-tl", "rounded-tr", "row-end", "row-end-", "row-gap", "row-span",
  "row-span-", "row-start", "row-start-", "rtl", "saturate", "saturate-", "scale",
  "scale-", "scale-down", "scale-x", "scale-x-", "scale-y", "scale-y-", "scale-z",
  "scale-z-", "scheme", "scheme-", "scroll-", "scroll-auto", "scroll-behavior", "scroll-m",
  "scroll-m-", "scroll-mb", "scroll-mb-", "scroll-me", "scroll-me-", "scroll-ml",
  "scroll-ml-", "scroll-mr", "scroll-mr-", "scroll-ms", "scroll-ms-", "scroll-mt",
  "scroll-mt-", "scroll-mx", "scroll-mx-", "scroll-my", "scroll-my-", "scroll-p",
  "scroll-p-", "scroll-pb", "scroll-pb-", "scroll-pe", "scroll-pe-", "scroll-pl",
  "scroll-pl-", "scroll-pr", "scroll-pr-", "scroll-ps", "scroll-ps-", "scroll-pt",
  "scroll-pt-", "scroll-px", "scroll-px-", "scroll-py", "scroll-py-", "scroll-smooth",
  "select", "select-all", "select-auto", "select-none", "select-text", "self", "self-",
  "sepia", "sepia-", "shadow", "shadow-", "shadow-color", "shrink", "shrink-", "size",
  "size-", "skew-x", "skew-x-", "skew-y", "skew-y-", "slashed-zero", "sm", "snap-",
  "snap-align", "snap-align-none", "snap-always", "snap-both", "snap-center", "snap-end",
  "snap-mandatory", "snap-none", "snap-normal", "snap-proximity", "snap-start", "snap-stop",
  "snap-strictness", "snap-type", "snap-x", "snap-y", "solid", "space-x", "space-x-",
  "space-x-reverse", "space-y", "space-y-", "space-y-reverse", "sr", "sr-only", "stacked-fractions",
  "start", "start-", "static", "sticky", "stroke-", "stroke-color", "stroke-width",
  "svb", "svh", "svi", "svmax", "svmin", "svw", "table", "table-auto", "table-cell",
  "table-fixed", "table-layout", "table-row", "tabular-nums", "text-", "text-align",
  "text-color", "text-shadow", "text-shadow-", "text-shadow-color", "text-size",
  "text-transform", "text-wrap", "to", "to-", "to-pos", "top", "top-", "touch", "touch-",
  "touch-action", "tracking", "tracking-", "transform-3d", "transform-flat", "transform-style",
  "transition", "transition-all", "transition-colors", "transition-none", "transition-opacity",
  "transition-shadow", "transition-transform", "translate", "translate-", "translate-x",
  "translate-x-", "translate-y", "translate-y-", "translate-z", "translate-z-", "truncate",
  "underline", "underline-offset", "underline-offset-", "uppercase", "user-select",
  "vb", "vh", "vi", "via", "via-", "via-pos", "visibility", "visible", "vmax", "vmin",
  "vw", "w", "w-", "wavy", "whitespace", "whitespace-", "width", "will-change", "will-change-",
  "word-break", "wrap", "wrap-anywhere", "wrap-break-word", "wrap-normal", "xl",
  "xs", "z", "z-", "z-index",
]

///|
/// Utility bodies: each literal alone and as a prefix of assorted values,
/// with negative / important markers and arbitrary-property forms.
fn merge_parity_bodies() -> Array[String] {
  let values = [
    "", "0", "4", "2.5", "px", "[3px]", "[2rem]", "[calc(100%-2px)]", "[#fff]", "[rgb(0,0,0)]",
    "[oklch(50%_0.1_200)]", "[color:red]", "[length:4px]", "[number:2]", "[url(a.png)]",
    "[image:x]", "(--x)", "(length:--x)", "(image:--x)", "red-500", "red-500/50",
    "lg/7", "sm/[20px]", "[12px]/7", "none", "auto", "full", "50%", "xs", "2xl",
    "inner", "solid", "x", "y",
  ]
  let out : Array[String] = []
  for lit in merge_literals {
    out.push(lit)
    out.push("[" + lit + ":1px]")
    if lit.has_suffix("-") {
      for v in values {
        out.push(lit + v)
      }
    } else {
      out.push(lit + "-4")
      out.push(lit + "/7")
    }
  }
  let n = out.length()
  for i in 0..<n {
    let b = out[i]
    if i % 3 == 0 {
      out.push("-" + b)
    }
    if i % 3 == 1 {
      out.push("!" + b)
    }
    if i % 3 == 2 {
      out.push(b + "!")
    }
  }
  for
    odd in [
      "", "!", "-", "!!", "-!", "[", "]", "[]", "[a:b]", "[:x]", "[x:]", "zz-[a:b]",
      "b]", "(", ")", "text-", "text-/7", "text-lg/", "-text-lg/7", "!text-lg/7",
      "text-lg/7!", "rounded-", "border-", "border-x", "border-x-", "ring-", "a",
    ] {
    out.push(odd)
  }
  out
}

///|
let merge_variants : Array[String] = [
  "", "", "", "hover", "focus", "dark", "md", "lg", "sm", "md:hover", "hover:md",
  "dark:md", "md:dark", "dark:md:hover", "hover:dark:md", "group-hover/card", "peer-checked/input",
  "data-[state=open]", "aria-[sort=ascending]", "[&:hover]", "[&>*:not(:first-child)]",
  "supports-[display:grid]", "@md", "@max-lg/card", "*", "not-first", "has-[:checked]",
  "max-md:hover",
]

///|
fn ro_to_array(r : ReadOnlyArray[String]) -> Array[String] {
  Array::makei(r.length(), i => r[i])
}

///|
priv struct MergeRng {
  mut s : UInt32
}

///|
fn MergeRng::next(self : MergeRng, n : Int32) -> Int32 {
  self.s = self.s * 1103515245U + 12345U
  ((self.s >> 8) % n.reinterpret_as_uint()).reinterpret_as_int()
}

///|
fn merge_random_input(rng : MergeRng, bodies : Array[String]) -> String {
  let seps = [" ", " ", " ", "  ", "\t", "\n", "\r\n", " \t "]
  let buf = StringBuilder()
  if rng.next(6) == 0 {
    buf.write_string(seps[rng.next(seps.length())])
  }
  let count = 1 + rng.next(14)
  for t in 0..<count {
    if t > 0 {
      buf.write_string(seps[rng.next(seps.length())])
    }
    let v = merge_variants[rng.next(merge_variants.length())]
    if v.length() > 0 {
      buf.write_string(v)
      buf.write_char(':')
    }
    // Bias towards a small hot set so conflicts actually occur.
    let b = if rng.next(3) == 0 {
      bodies[rng.next(bodies.length())]
    } else {
      bodies[rng.next(64) * 37 % bodies.length()]
    }
    buf.write_string(b)
  }
  if rng.next(6) == 0 {
    buf.write_string(seps[rng.next(seps.length())])
  }
  buf.to_string()
}

///|
/// Split a Tailwind token `StringView` into `(variant_prefix, utility_body)` respecting `[...]` and `(...)`.
fn ref_split_prefix_body_view(token : StringView) -> (StringView, StringView) {
  let len = token.length()
  let mut depth = 0
  let mut last_colon = -1
  let mut i = 0
  while i < len {
    let cu = token.unsafe_get(i)
    if cu == 91 || cu == 40 {
      depth = depth + 1
    } else if cu == 93 || cu == 41 {
      if depth > 0 {
        depth = depth - 1
      }
    } else if cu == 58 && depth == 0 {
      last_colon = i
    }
    i = i + 1
  }
  if last_colon < 0 {
    ("", token)
  } else {
    (
      token.clamped_view(end=last_colon),
      token.clamped_view(start=last_colon + 1),
    )
  }
}

///|
/// Canonicalize compound variant prefixes (`hover:md` and `md:hover` -> `hover:md:`)
/// so differently ordered equivalent variant chains deduplicate properly.
fn ref_canonicalize_prefix_colon(prefix : StringView) -> String {
  let len = prefix.length()
  if len == 0 {
    return ""
  }
  // Fast path: single variant (no top-level colon)
  let mut depth = 0
  let mut has_colon = false
  for i = 0; i < len; i = i + 1 {
    let cu = prefix.unsafe_get(i)
    if cu == 91 || cu == 40 {
      depth = depth + 1
    } else if cu == 93 || cu == 41 {
      if depth > 0 {
        depth = depth - 1
      }
    } else if cu == 58 && depth == 0 {
      has_colon = true
      break
    }
  }
  if !has_colon {
    return prefix.to_owned() + ":"
  }
  let segs : Array[String] = []
  let mut seg_start = 0
  depth = 0
  for i = 0; i < len; i = i + 1 {
    let cu = prefix.unsafe_get(i)
    if cu == 91 || cu == 40 {
      depth = depth + 1
    } else if cu == 93 || cu == 41 {
      if depth > 0 {
        depth = depth - 1
      }
    } else if cu == 58 && depth == 0 {
      segs.push(prefix.clamped_view(start=seg_start, end=i).to_owned())
      seg_start = i + 1
    }
  }
  segs.push(prefix.clamped_view(start=seg_start).to_owned())
  segs.sort_by(fn(a, b) { a.compare(b) })
  segs.join(":") + ":"
}

///|
fn ref_merge_into(
  input : StringView,
  kept : Array[StringView?],
  index : Map[String, (Int32, Bool)],
) -> Unit {
  let len = input.length()
  let mut i = 0
  while i < len {
    while i < len && is_ws_cu(input.unsafe_get(i)) {
      i = i + 1
    }
    if i >= len {
      break
    }
    let start = i
    while i < len && !is_ws_cu(input.unsafe_get(i)) {
      i = i + 1
    }
    let token = input.clamped_view(start~, end=i)
    let (prefix, body) = ref_split_prefix_body_view(token)
    let (_, incoming) = ref_strip_important_view(body)
    let (family, has_text_lh) = ref_body_family_view(body)
    let has_prefix = prefix.length() > 0
    let prefix_colon = if has_prefix {
      ref_canonicalize_prefix_colon(prefix)
    } else {
      ""
    }
    let key = if has_prefix { prefix_colon + family } else { family }
    let mut blocked = false
    match index.get(key) {
      None => ()
      Some((at, important)) =>
        if important && !incoming {
          blocked = true
        } else {
          kept[at] = None
          ignore(index.remove(key))
        }
    }
    if !blocked {
      let sup = ref_supersede(family, has_text_lh)
      if sup.length() > 0 {
        for other in sup {
          let other_key = if has_prefix { prefix_colon + other } else { other }
          match index.get(other_key) {
            None => ()
            Some((at, important)) =>
              if important && !incoming {
                continue
              } else {
                kept[at] = None
                ignore(index.remove(other_key))
              }
          }
        }
      }
    }
    if !blocked {
      index.set(key, (kept.length(), incoming))
      kept.push(Some(token))
    }
  }
}

///|
fn ref_join_kept(kept : Array[StringView?]) -> String {
  let buf = StringBuilder()
  let mut first = true
  for item in kept {
    match item {
      Some(sv) => {
        if !first {
          buf.write_char(' ')
        }
        buf.write_view(sv)
        first = false
      }
      None => ()
    }
  }
  buf.to_string()
}

///|
/// Deduplicate conflicting Tailwind utility classes in a whitespace-separated string.
/// Later tokens win within the same variant prefix and conflict group.
/// An earlier `!utility` or `utility!` important token is preserved over a later plain utility.
fn ref_cn_merge(input : StringView) -> String {
  if input.length() == 0 {
    return ""
  }
  let kept : Array[StringView?] = []
  let index : Map[String, (Int32, Bool)] = Map([])
  ref_merge_into(input, kept, index)
  if kept.length() == 0 {
    return ""
  }
  ref_join_kept(kept)
}

///|
/// Concatenate and deduplicate conflicting Tailwind utility classes across multiple strings.
fn ref_cn_merge_all(inputs : ArrayView[String]) -> String {
  if inputs.length() == 0 {
    return ""
  }
  let kept : Array[StringView?] = []
  let index : Map[String, (Int32, Bool)] = Map([])
  for chunk in inputs {
    if chunk.length() > 0 {
      ref_merge_into(chunk, kept, index)
    }
  }
  if kept.length() == 0 {
    return ""
  }
  ref_join_kept(kept)
}

///|
/// Classify a Tailwind v4 utility body (without variant prefix) into `(conflict_family, has_text_lh_mod)`.
fn ref_body_family_view(body : StringView) -> (String, Bool) {
  let (unmarked, _) = ref_strip_important_view(body)
  let bare = if unmarked.length() > 1 && unmarked.unsafe_get(0) == 45 {
    unmarked.clamped_view(start=1)
  } else {
    unmarked
  }
  let len = bare.length()
  if len == 0 {
    return ("", false)
  }
  let c0 = bare.unsafe_get(0)
  // Arbitrary CSS property `[prop:val]` -> map known properties to standard conflict groups
  if c0 == 91 && bare.unsafe_get(len - 1) == 93 {
    let colon = find_char_cu(bare, 58)
    if colon > 1 {
      let prop = bare.clamped_view(start=1, end=colon)
      return (arbitrary_prop_family(prop), false)
    }
    return (bare.to_owned(), false)
  }
  match classify_v4_family(bare) {
    Some(fam) => return (fam, false)
    None => ()
  }
  match c0 {
    // 'a'
    97 =>
      match bare {
        "absolute" => ("position", false)
        "antialiased" | "subpixel-antialiased" => ("font-smoothing", false)
        "appearance-none" | "appearance-auto" => ("appearance", false)
        _ =>
          if bare.has_prefix("aspect-") {
            ("aspect", false)
          } else if bare.has_prefix("animate-") {
            ("animate", false)
          } else if bare.has_prefix("align-") {
            ("align", false)
          } else if bare.has_prefix("accent-") {
            ("accent", false)
          } else if bare.has_prefix("auto-cols-") {
            ("auto-cols", false)
          } else if bare.has_prefix("auto-rows-") {
            ("auto-rows", false)
          } else if bare.has_prefix("arc-start-") {
            ("arc-start", false)
          } else if bare.has_prefix("arc-sweep-") {
            ("arc-sweep", false)
          } else if bare.has_prefix("arc-width-") {
            ("arc-width", false)
          } else {
            (bare.to_owned(), false)
          }
      }
    // 'b'
    98 =>
      match bare {
        "block" => ("display", false)
        "border" => ("border", false)
        "box-border" | "box-content" => ("box-sizing", false)
        "blur" => ("blur", false)
        "backdrop-blur" => ("backdrop-blur", false)
        "break-normal" => ("break-normal", false)
        "break-words" => ("overflow-wrap", false)
        "break-all" | "break-keep" => ("word-break", false)
        _ =>
          if bare.has_prefix("bg-") {
            if bare.has_prefix("bg-gradient-to-") ||
              bare.has_prefix("bg-linear-") ||
              bare.has_prefix("bg-radial") ||
              bare.has_prefix("bg-conic") ||
              bare == "bg-none" ||
              bare.has_prefix("bg-[url(") ||
              bare.has_prefix("bg-[image:") ||
              bare.has_prefix("bg-(image:") ||
              bare.has_prefix("bg-[linear-gradient(") ||
              bare.has_prefix("bg-[radial-gradient(") ||
              bare.has_prefix("bg-[conic-gradient(") {
              ("bg-gradient", false)
            } else {
              ("bg", false)
            }
          } else if bare.has_prefix("border-") {
            let rest = bare.clamped_view(start=7)
            let rlen = rest.length()
            if rlen >= 1 && (rlen == 1 || rest.unsafe_get(1) == 45) {
              let sc = rest.unsafe_get(0)
              if sc == 120 ||
                sc == 121 ||
                sc == 116 ||
                sc == 114 ||
                sc == 98 ||
                sc == 108 ||
                sc == 115 ||
                sc == 101 {
                let side = rest.clamped_view(end=1).to_owned()
                let part = if rlen > 2 {
                  rest.clamped_view(start=2)
                } else {
                  ""
                }
                return if is_border_width_part(part) {
                  ("border-" + side, false)
                } else {
                  ("border-" + side + "-color", false)
                }
              }
            }
            match rest {
              "solid" | "dashed" | "dotted" | "double" | "hidden" | "none" =>
                ("border-style", false)
              _ =>
                if is_border_width_part(rest) {
                  ("border", false)
                } else {
                  ("border-color", false)
                }
            }
          } else if bare.has_prefix("basis-") {
            ("basis", false)
          } else if bare.has_prefix("bottom-") {
            ("bottom", false)
          } else if bare.has_prefix("blur-") {
            ("blur", false)
          } else if bare.has_prefix("backdrop-blur-") {
            ("backdrop-blur", false)
          } else if bare.has_prefix("brightness-") {
            ("brightness", false)
          } else if bare.has_prefix("backface-") {
            ("backface", false)
          } else {
            (bare.to_owned(), false)
          }
      }
    // 'c'
    99 =>
      match bare {
        "contents" => ("display", false)
        "capitalize" => ("text-transform", false)
        "collapse" => ("visibility", false)
        _ =>
          if bare.has_prefix("col-span-") {
            ("col-span", false)
          } else if bare.has_prefix("col-start-") {
            ("col-start", false)
          } else if bare.has_prefix("col-end-") {
            ("col-end", false)
          } else if bare.has_prefix("content-") {
            ("content", false)
          } else if bare.has_prefix("cursor-") {
            ("cursor", false)
          } else if bare.has_prefix("caret-") {
            ("caret", false)
          } else if bare.has_prefix("contrast-") {
            ("contrast", false)
          } else if bare.has_prefix("corner-") {
            ("corner-curve", false)
          } else {
            (bare.to_owned(), false)
          }
      }
    // 'd'
    100 =>
      match bare {
        "divide-x" => ("divide-x", false)
        "divide-y" => ("divide-y", false)
        "divide-x-reverse" => ("divide-x-reverse", false)
        "divide-y-reverse" => ("divide-y-reverse", false)
        "divide-solid"
        | "divide-dashed"
        | "divide-dotted"
        | "divide-double"
        | "divide-none" => ("divide-style", false)
        "diagonal-fractions" => ("fvn-fraction", false)
        _ =>
          if bare.has_prefix("divide-x-") {
            ("divide-x", false)
          } else if bare.has_prefix("divide-y-") {
            ("divide-y", false)
          } else if bare.has_prefix("divide-") {
            ("divide-color", false)
          } else if bare.has_prefix("decoration-") {
            let rest = bare.clamped_view(start=11)
            match rest {
              "solid" | "double" | "dotted" | "dashed" | "wavy" =>
                ("decoration-style", false)
              "auto" | "from-font" => ("decoration-thickness", false)
              _ =>
                if is_nonneg_num_view(rest) || is_arbitrary_length_view(rest) {
                  ("decoration-thickness", false)
                } else {
                  ("decoration-color", false)
                }
            }
          } else if bare.has_prefix("duration-") {
            ("duration", false)
          } else if bare.has_prefix("delay-") {
            ("delay", false)
          } else {
            (bare.to_owned(), false)
          }
      }
    // 'e'
    101 =>
      if bare.has_prefix("end-") {
        ("end", false)
      } else if bare.has_prefix("ease-") {
        ("ease", false)
      } else {
        (bare.to_owned(), false)
      }
    // 'f'
    102 =>
      match bare {
        "flex" | "flow-root" => ("display", false)
        "fixed" => ("position", false)
        "flex-row" | "flex-col" | "flex-row-reverse" | "flex-col-reverse" =>
          ("flex-dir", false)
        "flex-wrap" | "flex-nowrap" | "flex-wrap-reverse" =>
          ("flex-wrap", false)
        "flex-1" | "flex-auto" | "flex-initial" | "flex-none" =>
          ("flex-basis", false)
        "font-thin"
        | "font-extralight"
        | "font-light"
        | "font-normal"
        | "font-medium"
        | "font-semibold"
        | "font-bold"
        | "font-extrabold"
        | "font-black" => ("font-weight", false)
        "font-sans" | "font-mono" | "font-serif" | "font-display" =>
          ("font-family", false)
        _ =>
          if bare.has_prefix("from-") {
            let rest = bare.clamped_view(start=5)
            if rest.has_suffix("%") {
              ("from-pos", false)
            } else {
              ("from", false)
            }
          } else if bare.has_prefix("fill-") {
            ("fill", false)
          } else if bare.has_prefix("font-") {
            let rest = bare.clamped_view(start=5)
            if rest.has_prefix("[") &&
              is_nonneg_num_view(
                rest.clamped_view(start=1, end=rest.length() - 1),
              ) {
              ("font-weight", false)
            } else {
              ("font-family", false)
            }
          } else {
            (bare.to_owned(), false)
          }
      }
    // 'g'
    103 =>
      match bare {
        "grid" => ("display", false)
        "grow" => ("grow", false)
        "glass" => ("glass", false)
        "grayscale" => ("grayscale", false)
        _ =>
          if bare.has_prefix("gap-x-") {
            ("gap-x", false)
          } else if bare.has_prefix("gap-y-") {
            ("gap-y", false)
          } else if bare.has_prefix("gap-") {
            ("gap", false)
          } else if bare.has_prefix("grow-") {
            ("grow", false)
          } else if bare.has_prefix("grid-cols-") {
            ("grid-cols", false)
          } else if bare.has_prefix("grid-rows-") {
            ("grid-rows", false)
          } else if bare.has_prefix("grid-flow-") {
            ("grid-flow", false)
          } else if bare.has_prefix("grayscale-") {
            ("grayscale", false)
          } else if bare.has_prefix("glass-") {
            ("glass", false)
          } else {
            (bare.to_owned(), false)
          }
      }
    // 'h'
    104 =>
      if bare == "hidden" {
        ("display", false)
      } else if bare.has_prefix("h-") {
        ("h", false)
      } else if bare.has_prefix("hue-rotate-") {
        ("hue-rotate", false)
      } else {
        (bare.to_owned(), false)
      }
    // 'i'
    105 =>
      match bare {
        "inline" | "inline-block" | "inline-flex" | "inline-grid" =>
          ("display", false)
        "italic" => ("font-style", false)
        "invisible" => ("visibility", false)
        "isolate" | "isolation-auto" => ("isolation", false)
        "invert" => ("invert", false)
        "inset-ring" => ("inset-ring-width", false)
        _ =>
          if bare.has_prefix("inset-ring-") {
            let rest = bare.clamped_view(start=11)
            if is_ring_width_rest(rest) {
              ("inset-ring-width", false)
            } else {
              ("inset-ring-color", false)
            }
          } else if bare.has_prefix("inset-shadow-") {
            let rest = bare.clamped_view(start=13)
            if is_inset_shadow_size_rest(rest) {
              ("inset-shadow", false)
            } else {
              ("inset-shadow-color", false)
            }
          } else if bare.has_prefix("inset-x-") {
            ("inset-x", false)
          } else if bare.has_prefix("inset-y-") {
            ("inset-y", false)
          } else if bare.has_prefix("inset-s-") {
            ("start", false)
          } else if bare.has_prefix("inset-e-") {
            ("end", false)
          } else if bare.has_prefix("inset-") {
            ("inset", false)
          } else if bare.has_prefix("items-") {
            ("items", false)
          } else if bare.has_prefix("indent-") {
            ("indent", false)
          } else if bare.has_prefix("invert-") {
            ("invert", false)
          } else {
            (bare.to_owned(), false)
          }
      }
    // 'j'
    106 =>
      if bare.has_prefix("justify-items-") {
        ("justify-items", false)
      } else if bare.has_prefix("justify-self-") {
        ("justify-self", false)
      } else if bare.has_prefix("justify-") {
        ("justify", false)
      } else {
        (bare.to_owned(), false)
      }
    // 'l'
    108 =>
      match bare {
        "lowercase" => ("text-transform", false)
        "ltr" => ("direction", false)
        "line-through" | "no-line-through" => ("underline", false)
        "lining-nums" => ("fvn-figure", false)
        _ =>
          if bare.has_prefix("leading-") {
            ("leading", false)
          } else if bare.has_prefix("left-") {
            ("left", false)
          } else if bare.has_prefix("line-clamp-") {
            ("line-clamp", false)
          } else {
            (bare.to_owned(), false)
          }
      }
    // 'm'
    109 =>
      if len >= 2 && bare.unsafe_get(1) == 45 {
        ("m", false)
      } else if bare.has_prefix("mx-") {
        ("mx", false)
      } else if bare.has_prefix("my-") {
        ("my", false)
      } else if bare.has_prefix("mt-") {
        ("mt", false)
      } else if bare.has_prefix("mr-") {
        ("mr", false)
      } else if bare.has_prefix("mb-") {
        ("mb", false)
      } else if bare.has_prefix("ml-") {
        ("ml", false)
      } else if bare.has_prefix("ms-") {
        ("ms", false)
      } else if bare.has_prefix("me-") {
        ("me", false)
      } else if bare.has_prefix("min-w-") {
        ("min-w", false)
      } else if bare.has_prefix("min-h-") {
        ("min-h", false)
      } else if bare.has_prefix("max-w-") {
        ("max-w", false)
      } else if bare.has_prefix("max-h-") {
        ("max-h", false)
      } else if bare.has_prefix("mix-blend-") {
        ("mix-blend", false)
      } else {
        (bare.to_owned(), false)
      }
    // 'n'
    110 =>
      match bare {
        "no-underline" => ("underline", false)
        "not-italic" => ("font-style", false)
        "normal-case" => ("text-transform", false)
        "normal-nums" => ("fvn-normal", false)
        _ => (bare.to_owned(), false)
      }
    // 'o'
    111 =>
      match bare {
        "overline" => ("underline", false)
        "ordinal" => ("fvn-ordinal", false)
        "oldstyle-nums" => ("fvn-figure", false)
        "outline" => ("outline-width", false)
        "overflow-ellipsis" => ("truncate", false)
        _ =>
          if bare.has_prefix("opacity-") {
            ("opacity", false)
          } else if bare.has_prefix("overflow-x-") {
            ("overflow-x", false)
          } else if bare.has_prefix("overflow-y-") {
            ("overflow-y", false)
          } else if bare.has_prefix("overflow-") {
            ("overflow", false)
          } else if bare.has_prefix("origin-") {
            ("origin", false)
          } else if bare.has_prefix("order-") {
            ("order", false)
          } else if bare.has_prefix("outline-offset-") {
            ("outline-offset", false)
          } else if bare.has_prefix("outline-") {
            let rest = bare.clamped_view(start=8)
            match rest {
              "solid" | "dashed" | "dotted" | "double" | "none" | "hidden" =>
                ("outline-style", false)
              _ =>
                if is_nonneg_num_view(rest) || is_arbitrary_length_view(rest) {
                  ("outline-width", false)
                } else {
                  ("outline-color", false)
                }
            }
          } else if bare.has_prefix("object-") {
            match bare.clamped_view(start=7) {
              "contain" | "cover" | "fill" | "none" | "scale-down" =>
                ("object-fit", false)
              _ => ("object-position", false)
            }
          } else {
            (bare.to_owned(), false)
          }
      }
    // 'p'
    112 =>
      match bare {
        "p-safe" | "p-safe-0" => ("p-safe", false)
        "px-safe" | "px-safe-0" => ("px-safe", false)
        "py-safe" | "py-safe-0" => ("py-safe", false)
        "pt-safe" | "pt-safe-0" => ("pt-safe", false)
        "pr-safe" | "pr-safe-0" => ("pr-safe", false)
        "pb-safe" | "pb-safe-0" => ("pb-safe", false)
        "pl-safe" | "pl-safe-0" => ("pl-safe", false)
        "ps-safe" | "ps-safe-0" => ("ps-safe", false)
        "pe-safe" | "pe-safe-0" => ("pe-safe", false)
        _ =>
          if len >= 2 && bare.unsafe_get(1) == 45 {
            ("p", false)
          } else if bare.has_prefix("px-") {
            ("px", false)
          } else if bare.has_prefix("py-") {
            ("py", false)
          } else if bare.has_prefix("pt-") {
            ("pt", false)
          } else if bare.has_prefix("pr-") {
            ("pr", false)
          } else if bare.has_prefix("pb-") {
            ("pb", false)
          } else if bare.has_prefix("pl-") {
            ("pl", false)
          } else if bare.has_prefix("ps-") {
            ("ps", false)
          } else if bare.has_prefix("pe-") {
            ("pe", false)
          } else if bare.has_prefix("place-content-") {
            ("place-content", false)
          } else if bare.has_prefix("place-items-") {
            ("place-items", false)
          } else if bare.has_prefix("place-self-") {
            ("place-self", false)
          } else if bare.has_prefix("pointer-events-") {
            ("pointer-events", false)
          } else if bare.has_prefix("perspective-") {
            ("perspective", false)
          } else if bare == "proportional-nums" {
            ("fvn-spacing", false)
          } else {
            (bare.to_owned(), false)
          }
      }
    // 'r'
    114 =>
      match bare {
        "relative" => ("position", false)
        "rtl" => ("direction", false)
        "ring" => ("ring-width", false)
        "ring-inset" => ("ring-inset", false)
        "rounded" => ("rounded", false)
        "resize" | "resize-none" | "resize-x" | "resize-y" => ("resize", false)
        _ =>
          if bare.has_prefix("rounded-") {
            (rounded_family_view(bare), false)
          } else if bare.has_prefix("ring-offset-") {
            let rest = bare.clamped_view(start=12)
            if is_nonneg_num_view(rest) || is_arbitrary_length_view(rest) {
              ("ring-offset", false)
            } else {
              ("ring-offset-color", false)
            }
          } else if bare.has_prefix("ring-") {
            let rest = bare.clamped_view(start=5)
            if is_ring_width_rest(rest) {
              ("ring-width", false)
            } else {
              ("ring-color", false)
            }
          } else if bare.has_prefix("right-") {
            ("right", false)
          } else if bare.has_prefix("rotate-x-") {
            ("rotate-x", false)
          } else if bare.has_prefix("rotate-y-") {
            ("rotate-y", false)
          } else if bare.has_prefix("rotate-") {
            ("rotate", false)
          } else if bare.has_prefix("row-span-") {
            ("row-span", false)
          } else if bare.has_prefix("row-start-") {
            ("row-start", false)
          } else if bare.has_prefix("row-end-") {
            ("row-end", false)
          } else {
            (bare.to_owned(), false)
          }
      }
    // 's'
    115 =>
      match bare {
        "static" | "sticky" => ("position", false)
        "subpixel-antialiased" => ("font-smoothing", false)
        "shrink" => ("shrink", false)
        "shadow" => ("shadow", false)
        "sepia" => ("sepia", false)
        "slashed-zero" => ("fvn-slashed", false)
        "stacked-fractions" => ("fvn-fraction", false)
        "space-x-reverse" => ("space-x-reverse", false)
        "space-y-reverse" => ("space-y-reverse", false)
        "select-none" | "select-text" | "select-all" | "select-auto" =>
          ("select", false)
        _ =>
          if bare.has_prefix("shadow-") {
            if is_shadow_size_rest(bare.clamped_view(start=7)) {
              ("shadow", false)
            } else {
              ("shadow-color", false)
            }
          } else if bare.has_prefix("size-") {
            ("size", false)
          } else if bare.has_prefix("space-x-") {
            ("space-x", false)
          } else if bare.has_prefix("space-y-") {
            ("space-y", false)
          } else if bare.has_prefix("self-") {
            ("self", false)
          } else if bare.has_prefix("shrink-") {
            ("shrink", false)
          } else if bare.has_prefix("start-") {
            ("start", false)
          } else if bare.has_prefix("scale-x-") {
            ("scale-x", false)
          } else if bare.has_prefix("scale-y-") {
            ("scale-y", false)
          } else if bare.has_prefix("scale-") {
            ("scale", false)
          } else if bare.has_prefix("skew-x-") {
            ("skew-x", false)
          } else if bare.has_prefix("skew-y-") {
            ("skew-y", false)
          } else if bare.has_prefix("saturate-") {
            ("saturate", false)
          } else if bare.has_prefix("sepia-") {
            ("sepia", false)
          } else if bare.has_prefix("stroke-") {
            let rest = bare.clamped_view(start=7)
            if is_nonneg_num_view(rest) ||
              is_arbitrary_length_view(rest) ||
              rest.has_prefix("[number:") {
              ("stroke-width", false)
            } else {
              ("stroke-color", false)
            }
          } else {
            (bare.to_owned(), false)
          }
      }
    // 't'
    116 =>
      match bare {
        "table" | "table-row" | "table-cell" => ("display", false)
        "truncate" => ("truncate", false)
        "tabular-nums" => ("fvn-spacing", false)
        "transition"
        | "transition-all"
        | "transition-colors"
        | "transition-opacity"
        | "transition-shadow"
        | "transition-transform"
        | "transition-none" => ("transition", false)
        _ =>
          if bare.has_prefix("text-") {
            ref_classify_text_body(bare.clamped_view(start=5))
          } else if bare.has_prefix("top-") {
            ("top", false)
          } else if bare.has_prefix("tracking-") {
            ("tracking", false)
          } else if bare.has_prefix("translate-x-") {
            ("translate-x", false)
          } else if bare.has_prefix("translate-y-") {
            ("translate-y", false)
          } else if bare.has_prefix("translate-z-") {
            ("translate-z", false)
          } else if bare.has_prefix("translate-") {
            ("translate", false)
          } else if bare.has_prefix("to-") {
            let rest = bare.clamped_view(start=3)
            if rest.has_suffix("%") {
              ("to-pos", false)
            } else {
              ("to", false)
            }
          } else {
            (bare.to_owned(), false)
          }
      }
    // 'u'
    117 =>
      match bare {
        "underline" => ("underline", false)
        "uppercase" => ("text-transform", false)
        _ =>
          if bare.has_prefix("underline-offset-") {
            ("underline-offset", false)
          } else {
            (bare.to_owned(), false)
          }
      }
    // 'v'
    118 =>
      if bare == "visible" {
        ("visibility", false)
      } else if bare.has_prefix("via-") {
        let rest = bare.clamped_view(start=4)
        if rest.has_suffix("%") {
          ("via-pos", false)
        } else {
          ("via", false)
        }
      } else {
        (bare.to_owned(), false)
      }
    // 'w'
    119 =>
      match bare {
        "wrap-break-word" | "wrap-anywhere" | "wrap-normal" =>
          ("overflow-wrap", false)
        _ =>
          if bare.has_prefix("w-") {
            ("w", false)
          } else if bare.has_prefix("whitespace-") {
            ("whitespace", false)
          } else if bare.has_prefix("will-change-") {
            ("will-change", false)
          } else {
            (bare.to_owned(), false)
          }
      }
    // 'z'
    122 =>
      if bare.has_prefix("z-") {
        ("z", false)
      } else {
        (bare.to_owned(), false)
      }
    _ => (bare.to_owned(), false)
  }
}

///|
/// Return `(family, has_line_height_modifier)`.
fn ref_classify_text_body(rest : StringView) -> (String, Bool) {
  match rest {
    "left" | "center" | "right" | "start" | "end" | "justify" =>
      return ("text-align", false)
    "wrap" | "nowrap" | "balance" | "pretty" => return ("text-wrap", false)
    "ellipsis" | "clip" => return ("truncate", false)
    _ => ()
  }
  let slash = find_top_level_slash_cu(rest)
  if slash >= 0 {
    let base = rest.clamped_view(end=slash)
    if is_text_size_base(base) {
      return ("text-size", true)
    }
    return ("text-color", false)
  }
  if is_text_size_base(rest) {
    ("text-size", false)
  } else {
    ("text-color", false)
  }
}

///|
fn ref_supersede(family : String, has_text_lh : Bool) -> Array[String] {
  if has_text_lh && family == "text-size" {
    return ["leading"]
  }
  match family {
    "size" => ["w", "h"]
    "p" => ["px", "py", "pt", "pr", "pb", "pl", "ps", "pe"]
    "px" => ["pr", "pl"]
    "py" => ["pt", "pb"]
    "p-safe" =>
      [
        "px-safe", "py-safe", "pt-safe", "pr-safe", "pb-safe", "pl-safe", "ps-safe",
        "pe-safe",
      ]
    "px-safe" => ["pr-safe", "pl-safe"]
    "py-safe" => ["pt-safe", "pb-safe"]
    "m" => ["mx", "my", "mt", "mr", "mb", "ml", "ms", "me"]
    "mx" => ["mr", "ml"]
    "my" => ["mt", "mb"]
    "gap" => ["gap-x", "gap-y"]
    "overflow" => ["overflow-x", "overflow-y"]
    "inset" =>
      ["inset-x", "inset-y", "top", "right", "bottom", "left", "start", "end"]
    "inset-x" => ["right", "left"]
    "inset-y" => ["top", "bottom"]
    "border" =>
      [
        "border-x", "border-y", "border-t", "border-r", "border-b", "border-l", "border-s",
        "border-e",
      ]
    "border-x" => ["border-r", "border-l"]
    "border-y" => ["border-t", "border-b"]
    "border-color" =>
      [
        "border-x-color", "border-y-color", "border-t-color", "border-r-color", "border-b-color",
        "border-l-color", "border-s-color", "border-e-color",
      ]
    "border-x-color" => ["border-r-color", "border-l-color"]
    "border-y-color" => ["border-t-color", "border-b-color"]
    "rounded" =>
      [
        "rounded-t", "rounded-r", "rounded-b", "rounded-l", "rounded-tl", "rounded-tr",
        "rounded-br", "rounded-bl", "rounded-s", "rounded-e", "rounded-ss", "rounded-se",
        "rounded-es", "rounded-ee",
      ]
    "rounded-t" => ["rounded-tl", "rounded-tr"]
    "rounded-r" => ["rounded-tr", "rounded-br"]
    "rounded-b" => ["rounded-br", "rounded-bl"]
    "rounded-l" => ["rounded-tl", "rounded-bl"]
    "rounded-s" => ["rounded-ss", "rounded-es"]
    "rounded-e" => ["rounded-se", "rounded-ee"]
    "break-normal" => ["overflow-wrap", "word-break"]
    "fvn-normal" =>
      [
        "fvn-ordinal", "fvn-slashed", "fvn-figure", "fvn-spacing", "fvn-fraction",
      ]
    "scroll-m" =>
      [
        "scroll-mx", "scroll-my", "scroll-mt", "scroll-mr", "scroll-mb", "scroll-ml",
        "scroll-ms", "scroll-me",
      ]
    "scroll-mx" => ["scroll-mr", "scroll-ml"]
    "scroll-my" => ["scroll-mt", "scroll-mb"]
    "scroll-p" =>
      [
        "scroll-px", "scroll-py", "scroll-pt", "scroll-pr", "scroll-pb", "scroll-pl",
        "scroll-ps", "scroll-pe",
      ]
    "scroll-px" => ["scroll-pr", "scroll-pl"]
    "scroll-py" => ["scroll-pt", "scroll-pb"]
    "overscroll" => ["overscroll-x", "overscroll-y"]
    "border-spacing" => ["border-spacing-x", "border-spacing-y"]
    _ => []
  }
}

///|
fn ref_strip_important_view(body : StringView) -> (StringView, Bool) {
  let len = body.length()
  if len > 1 && body.unsafe_get(0) == 33 {
    (body.clamped_view(start=1), true)
  } else if len > 1 && body.unsafe_get(len - 1) == 33 {
    (body.clamped_view(end=len - 1), true)
  } else {
    (body, false)
  }
}

///|
test "parity: classifier helpers match the tuple-returning originals" {
  for b in merge_parity_bodies() {
    let body = b[:]
    let (ref_family, ref_lh) = ref_body_family_view(body)
    let family = body_family(body)
    assert_eq(family, ref_family)
    let lh = family == "text-size" && has_text_lh_modifier(body)
    assert_eq(lh, ref_lh)
    assert_eq(
      supersede(family, lh) |> ro_to_array,
      ref_supersede(ref_family, ref_lh),
    )
    let (ref_unmarked, ref_imp) = ref_strip_important_view(body)
    assert_eq(unmark_important_view(body), ref_unmarked)
    assert_eq(is_important_view(body), ref_imp)
    for v in merge_variants {
      let token = if v.length() > 0 { v + ":" + b } else { b }
      let (ref_prefix, ref_body) = ref_split_prefix_body_view(token)
      let packed = scan_top_level_colons(token)
      let colon = if packed < 0 { -1 } else { packed & 0x3FFFFFFF }
      let got_body = if colon >= 0 { token[colon + 1:] } else { token[:] }
      let got_prefix = if colon > 0 { token[:colon] } else { "" }
      assert_eq(got_body, ref_body)
      assert_eq(got_prefix, ref_prefix)
      if got_prefix.length() > 0 {
        let canon = if (packed & 0x40000000) != 0 {
          canonicalize_prefix_colon(got_prefix)
        } else {
          token[:colon + 1].to_owned()
        }
        assert_eq(canon, ref_canonicalize_prefix_colon(ref_prefix))
      }
    }
  }
}

///|
test "parity: static supersede tables equal the allocated arrays" {
  for lit in merge_literals {
    assert_eq(supersede(lit, false) |> ro_to_array, ref_supersede(lit, false))
    assert_eq(supersede(lit, true) |> ro_to_array, ref_supersede(lit, true))
  }
}

///|
test "parity: virtual conflict key hashes and compares like the concatenated key" {
  let canons = ["", "a:", "hover:", "md:hover:", "zz-[a:", "x:y:", "[&:hover]:"]
  let fams = ["", "p", "b]", "zz-[a:b]", "hover:p", "y:p", "px", "a:p"]
  for ca in canons {
    for fa in fams {
      for cb in canons {
        for fb in fams {
          let same = ca + fa == cb + fb
          assert_eq(key_eq(ca, fa, cb, fb), same)
          if same {
            assert_eq(key_bucket(ca, fa), key_bucket(cb, fb))
          }
        }
      }
    }
  }
}

///|
test "parity: cn_merge equals the previous implementation (explicit edge cases)" {
  let cases = [
    "", " ", "\t\n\r ", "p-4", " p-4 ", "\tp-4\n", "!", ":", "::", ":p-4", "p-4:",
    "hover:", "hover: hover:", "[a:b]", "[a:b] [a:b]", "hover:zz-[a:b] hover:zz-[a:b]",
    "x:y:p y:x:p", "a:b:p b:a:p a:b:p", "p-4! p-2", "!p-4 p-2", "p-2 !p-4", "p-2! !p-4",
    "!p-4 p-2!", "text-lg/7 leading-3", "leading-3 text-lg/7", "text-lg leading-3",
    "leading-3 text-lg", "md:hover:p-2 hover:md:p-4", "px-2 py-1 p-4", "p-4 px-2 py-1",
    "rounded-tl-lg rounded-xl rounded-t-sm", "border-t-8 border-red-500 border-t-rose-500 border-2",
    "inset-0 top-2 inset-x-4 left-1", "size-10 w-4 h-2 size-2", "m-2 -mx-4 mt-1 m-0",
    "gap-3 gap-x-2 gap-y-4 gap-1", "overflow-hidden overflow-x-auto overflow-scroll",
    "normal-nums tabular-nums ordinal normal-nums", "break-normal break-words break-all break-normal",
    "scroll-m-2 scroll-mx-1 scroll-p-3 scroll-py-2 scroll-p-0", "overscroll-none overscroll-x-auto overscroll-contain",
    "border-spacing-2 border-spacing-x-1 border-spacing-0", "p-safe px-safe p-safe-0",
    "[padding:4px] p-2 [padding:8px]", "[color:red] text-blue-500", "-mt-2 mt-4 -mt-1",
    "p-1 p-2 p-3 p-4 p-5 p-6 p-7 p-8 p-9 p-10 p-11 p-12 p-13 p-14 p-15 p-16 p-17",
    "dark:md:p-2 dark:md:p-4 group-hover/card:bg-red-500 group-hover/card:bg-blue-500",
    "a b c d a b c d", "hover:p-2 focus:p-3 hover:p-4 focus:px-1 focus:p-0",
  ]
  for c in cases {
    assert_eq(cn_merge(c), ref_cn_merge(c))
    assert_eq(cn_merge_all([c, c]), ref_cn_merge_all([c, c]))
    assert_eq(cn_merge_all(["", c, ""]), ref_cn_merge_all(["", c, ""]))
  }
  assert_eq(cn_merge_all([]), ref_cn_merge_all([]))
  assert_eq(cn_merge_all(["", ""]), ref_cn_merge_all(["", ""]))
  assert_eq(cn_merge_all([" ", "\t"]), ref_cn_merge_all([" ", "\t"]))
}

///|
test "parity: cn_merge / cn_merge_all equal the previous implementation (generated corpus)" {
  let bodies = merge_parity_bodies()
  let rng : MergeRng = { s: 0x5EED_1234U, }
  let mut changed = 0
  for _ in 0..<20000 {
    let s = merge_random_input(rng, bodies)
    let got = cn_merge(s)
    assert_eq(got, ref_cn_merge(s))
    if got.length() < s.length() {
      changed += 1
    }
    let t = merge_random_input(rng, bodies)
    let u = merge_random_input(rng, bodies)
    let chunks = [s, "", t, u]
    assert_eq(cn_merge_all(chunks), ref_cn_merge_all(chunks))
  }
  // The corpus must exercise real conflict drops, not just pass-through.
  assert_true(changed > 2000)
  // One long class list (deep bucket chains, many stale entries).
  let long = StringBuilder()
  for i in 0..<600 {
    long.write_string(merge_random_input(rng, bodies))
    long.write_char(if i % 2 == 0 { ' ' } else { '\n' })
  }
  let long = long.to_string()
  assert_eq(cn_merge(long), ref_cn_merge(long))
}
