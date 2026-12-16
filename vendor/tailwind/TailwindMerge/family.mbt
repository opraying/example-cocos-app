/// - **Overlay**: builder-values — Zero-alloc `StringView` Tailwind v4 utility conflict-family dispatcher.

///|
/// Classify a Tailwind v4 utility body (without variant prefix) into its conflict family.
/// Family names are static literals except for unknown utilities (the bare body itself).
fn body_family(body : StringView) -> String {
  let unmarked = unmark_important_view(body)
  let bare = if unmarked.length() > 1 && unmarked.unsafe_get(0) == 45 {
    unmarked.clamped_view(start=1)
  } else {
    unmarked
  }
  let len = bare.length()
  if len == 0 {
    return ""
  }
  let c0 = bare.unsafe_get(0)
  // Arbitrary CSS property `[prop:val]` -> map known properties to standard conflict groups
  if c0 == 91 && bare.unsafe_get(len - 1) == 93 {
    let colon = find_char_cu(bare, 58)
    if colon > 1 {
      let prop = bare.clamped_view(start=1, end=colon)
      return arbitrary_prop_family(prop)
    }
    return bare.to_owned()
  }
  match classify_v4_family(bare) {
    Some(fam) => return fam
    None => ()
  }
  match c0 {
    // 'a'
    97 =>
      match bare {
        "absolute" => "position"
        "antialiased" | "subpixel-antialiased" => "font-smoothing"
        "appearance-none" | "appearance-auto" => "appearance"
        _ =>
          if bare.has_prefix("aspect-") {
            "aspect"
          } else if bare.has_prefix("animate-") {
            "animate"
          } else if bare.has_prefix("align-") {
            "align"
          } else if bare.has_prefix("accent-") {
            "accent"
          } else if bare.has_prefix("auto-cols-") {
            "auto-cols"
          } else if bare.has_prefix("auto-rows-") {
            "auto-rows"
          } else if bare.has_prefix("arc-start-") {
            "arc-start"
          } else if bare.has_prefix("arc-sweep-") {
            "arc-sweep"
          } else if bare.has_prefix("arc-width-") {
            "arc-width"
          } else {
            bare.to_owned()
          }
      }
    // 'b'
    98 =>
      match bare {
        "block" => "display"
        "border" => "border"
        "box-border" | "box-content" => "box-sizing"
        "blur" => "blur"
        "backdrop-blur" => "backdrop-blur"
        "break-normal" => "break-normal"
        "break-words" => "overflow-wrap"
        "break-all" | "break-keep" => "word-break"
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
              "bg-gradient"
            } else {
              "bg"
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
                let part = if rlen > 2 {
                  rest.clamped_view(start=2)
                } else {
                  ""
                }
                return border_side_family(sc, !is_border_width_part(part))
              }
            }
            match rest {
              "solid" | "dashed" | "dotted" | "double" | "hidden" | "none" =>
                "border-style"
              _ =>
                if is_border_width_part(rest) {
                  "border"
                } else {
                  "border-color"
                }
            }
          } else if bare.has_prefix("basis-") {
            "basis"
          } else if bare.has_prefix("bottom-") {
            "bottom"
          } else if bare.has_prefix("blur-") {
            "blur"
          } else if bare.has_prefix("backdrop-blur-") {
            "backdrop-blur"
          } else if bare.has_prefix("brightness-") {
            "brightness"
          } else if bare.has_prefix("backface-") {
            "backface"
          } else {
            bare.to_owned()
          }
      }
    // 'c'
    99 =>
      match bare {
        "contents" => "display"
        "capitalize" => "text-transform"
        "collapse" => "visibility"
        _ =>
          if bare.has_prefix("col-span-") {
            "col-span"
          } else if bare.has_prefix("col-start-") {
            "col-start"
          } else if bare.has_prefix("col-end-") {
            "col-end"
          } else if bare.has_prefix("content-") {
            "content"
          } else if bare.has_prefix("cursor-") {
            "cursor"
          } else if bare.has_prefix("caret-") {
            "caret"
          } else if bare.has_prefix("contrast-") {
            "contrast"
          } else if bare.has_prefix("corner-") {
            "corner-curve"
          } else {
            bare.to_owned()
          }
      }
    // 'd'
    100 =>
      match bare {
        "divide-x" => "divide-x"
        "divide-y" => "divide-y"
        "divide-x-reverse" => "divide-x-reverse"
        "divide-y-reverse" => "divide-y-reverse"
        "divide-solid"
        | "divide-dashed"
        | "divide-dotted"
        | "divide-double"
        | "divide-none" => "divide-style"
        "diagonal-fractions" => "fvn-fraction"
        _ =>
          if bare.has_prefix("divide-x-") {
            "divide-x"
          } else if bare.has_prefix("divide-y-") {
            "divide-y"
          } else if bare.has_prefix("divide-") {
            "divide-color"
          } else if bare.has_prefix("decoration-") {
            let rest = bare.clamped_view(start=11)
            match rest {
              "solid" | "double" | "dotted" | "dashed" | "wavy" =>
                "decoration-style"
              "auto" | "from-font" => "decoration-thickness"
              _ =>
                if is_nonneg_num_view(rest) || is_arbitrary_length_view(rest) {
                  "decoration-thickness"
                } else {
                  "decoration-color"
                }
            }
          } else if bare.has_prefix("duration-") {
            "duration"
          } else if bare.has_prefix("delay-") {
            "delay"
          } else {
            bare.to_owned()
          }
      }
    // 'e'
    101 =>
      if bare.has_prefix("end-") {
        "end"
      } else if bare.has_prefix("ease-") {
        "ease"
      } else {
        bare.to_owned()
      }
    // 'f'
    102 =>
      match bare {
        "flex" | "flow-root" => "display"
        "fixed" => "position"
        "flex-row" | "flex-col" | "flex-row-reverse" | "flex-col-reverse" =>
          "flex-dir"
        "flex-wrap" | "flex-nowrap" | "flex-wrap-reverse" => "flex-wrap"
        "flex-1" | "flex-auto" | "flex-initial" | "flex-none" => "flex-basis"
        "font-thin"
        | "font-extralight"
        | "font-light"
        | "font-normal"
        | "font-medium"
        | "font-semibold"
        | "font-bold"
        | "font-extrabold"
        | "font-black" => "font-weight"
        "font-sans" | "font-mono" | "font-serif" | "font-display" =>
          "font-family"
        _ =>
          if bare.has_prefix("from-") {
            let rest = bare.clamped_view(start=5)
            if rest.has_suffix("%") {
              "from-pos"
            } else {
              "from"
            }
          } else if bare.has_prefix("fill-") {
            "fill"
          } else if bare.has_prefix("font-") {
            let rest = bare.clamped_view(start=5)
            if rest.has_prefix("[") &&
              is_nonneg_num_view(
                rest.clamped_view(start=1, end=rest.length() - 1),
              ) {
              "font-weight"
            } else {
              "font-family"
            }
          } else {
            bare.to_owned()
          }
      }
    // 'g'
    103 =>
      match bare {
        "grid" => "display"
        "grow" => "grow"
        "glass" => "glass"
        "grayscale" => "grayscale"
        _ =>
          if bare.has_prefix("gap-x-") {
            "gap-x"
          } else if bare.has_prefix("gap-y-") {
            "gap-y"
          } else if bare.has_prefix("gap-") {
            "gap"
          } else if bare.has_prefix("grow-") {
            "grow"
          } else if bare.has_prefix("grid-cols-") {
            "grid-cols"
          } else if bare.has_prefix("grid-rows-") {
            "grid-rows"
          } else if bare.has_prefix("grid-flow-") {
            "grid-flow"
          } else if bare.has_prefix("grayscale-") {
            "grayscale"
          } else if bare.has_prefix("glass-") {
            "glass"
          } else {
            bare.to_owned()
          }
      }
    // 'h'
    104 =>
      if bare == "hidden" {
        "display"
      } else if bare.has_prefix("h-") {
        "h"
      } else if bare.has_prefix("hue-rotate-") {
        "hue-rotate"
      } else {
        bare.to_owned()
      }
    // 'i'
    105 =>
      match bare {
        "inline" | "inline-block" | "inline-flex" | "inline-grid" => "display"
        "italic" => "font-style"
        "invisible" => "visibility"
        "isolate" | "isolation-auto" => "isolation"
        "invert" => "invert"
        "inset-ring" => "inset-ring-width"
        _ =>
          if bare.has_prefix("inset-ring-") {
            let rest = bare.clamped_view(start=11)
            if is_ring_width_rest(rest) {
              "inset-ring-width"
            } else {
              "inset-ring-color"
            }
          } else if bare.has_prefix("inset-shadow-") {
            let rest = bare.clamped_view(start=13)
            if is_inset_shadow_size_rest(rest) {
              "inset-shadow"
            } else {
              "inset-shadow-color"
            }
          } else if bare.has_prefix("inset-x-") {
            "inset-x"
          } else if bare.has_prefix("inset-y-") {
            "inset-y"
          } else if bare.has_prefix("inset-s-") {
            "start"
          } else if bare.has_prefix("inset-e-") {
            "end"
          } else if bare.has_prefix("inset-") {
            "inset"
          } else if bare.has_prefix("items-") {
            "items"
          } else if bare.has_prefix("indent-") {
            "indent"
          } else if bare.has_prefix("invert-") {
            "invert"
          } else {
            bare.to_owned()
          }
      }
    // 'j'
    106 =>
      if bare.has_prefix("justify-items-") {
        "justify-items"
      } else if bare.has_prefix("justify-self-") {
        "justify-self"
      } else if bare.has_prefix("justify-") {
        "justify"
      } else {
        bare.to_owned()
      }
    // 'l'
    108 =>
      match bare {
        "lowercase" => "text-transform"
        "ltr" => "direction"
        "line-through" | "no-line-through" => "underline"
        "lining-nums" => "fvn-figure"
        _ =>
          if bare.has_prefix("leading-") {
            "leading"
          } else if bare.has_prefix("left-") {
            "left"
          } else if bare.has_prefix("line-clamp-") {
            "line-clamp"
          } else {
            bare.to_owned()
          }
      }
    // 'm'
    109 =>
      if len >= 2 && bare.unsafe_get(1) == 45 {
        "m"
      } else if bare.has_prefix("mx-") {
        "mx"
      } else if bare.has_prefix("my-") {
        "my"
      } else if bare.has_prefix("mt-") {
        "mt"
      } else if bare.has_prefix("mr-") {
        "mr"
      } else if bare.has_prefix("mb-") {
        "mb"
      } else if bare.has_prefix("ml-") {
        "ml"
      } else if bare.has_prefix("ms-") {
        "ms"
      } else if bare.has_prefix("me-") {
        "me"
      } else if bare.has_prefix("min-w-") {
        "min-w"
      } else if bare.has_prefix("min-h-") {
        "min-h"
      } else if bare.has_prefix("max-w-") {
        "max-w"
      } else if bare.has_prefix("max-h-") {
        "max-h"
      } else if bare.has_prefix("mix-blend-") {
        "mix-blend"
      } else {
        bare.to_owned()
      }
    // 'n'
    110 =>
      match bare {
        "no-underline" => "underline"
        "not-italic" => "font-style"
        "normal-case" => "text-transform"
        "normal-nums" => "fvn-normal"
        _ => bare.to_owned()
      }
    // 'o'
    111 =>
      match bare {
        "overline" => "underline"
        "ordinal" => "fvn-ordinal"
        "oldstyle-nums" => "fvn-figure"
        "outline" => "outline-width"
        "overflow-ellipsis" => "truncate"
        _ =>
          if bare.has_prefix("opacity-") {
            "opacity"
          } else if bare.has_prefix("overflow-x-") {
            "overflow-x"
          } else if bare.has_prefix("overflow-y-") {
            "overflow-y"
          } else if bare.has_prefix("overflow-") {
            "overflow"
          } else if bare.has_prefix("origin-") {
            "origin"
          } else if bare.has_prefix("order-") {
            "order"
          } else if bare.has_prefix("outline-offset-") {
            "outline-offset"
          } else if bare.has_prefix("outline-") {
            let rest = bare.clamped_view(start=8)
            match rest {
              "solid" | "dashed" | "dotted" | "double" | "none" | "hidden" =>
                "outline-style"
              _ =>
                if is_nonneg_num_view(rest) || is_arbitrary_length_view(rest) {
                  "outline-width"
                } else {
                  "outline-color"
                }
            }
          } else if bare.has_prefix("object-") {
            match bare.clamped_view(start=7) {
              "contain" | "cover" | "fill" | "none" | "scale-down" =>
                "object-fit"
              _ => "object-position"
            }
          } else {
            bare.to_owned()
          }
      }
    // 'p'
    112 =>
      match bare {
        "p-safe" | "p-safe-0" => "p-safe"
        "px-safe" | "px-safe-0" => "px-safe"
        "py-safe" | "py-safe-0" => "py-safe"
        "pt-safe" | "pt-safe-0" => "pt-safe"
        "pr-safe" | "pr-safe-0" => "pr-safe"
        "pb-safe" | "pb-safe-0" => "pb-safe"
        "pl-safe" | "pl-safe-0" => "pl-safe"
        "ps-safe" | "ps-safe-0" => "ps-safe"
        "pe-safe" | "pe-safe-0" => "pe-safe"
        _ =>
          if len >= 2 && bare.unsafe_get(1) == 45 {
            "p"
          } else if bare.has_prefix("px-") {
            "px"
          } else if bare.has_prefix("py-") {
            "py"
          } else if bare.has_prefix("pt-") {
            "pt"
          } else if bare.has_prefix("pr-") {
            "pr"
          } else if bare.has_prefix("pb-") {
            "pb"
          } else if bare.has_prefix("pl-") {
            "pl"
          } else if bare.has_prefix("ps-") {
            "ps"
          } else if bare.has_prefix("pe-") {
            "pe"
          } else if bare.has_prefix("place-content-") {
            "place-content"
          } else if bare.has_prefix("place-items-") {
            "place-items"
          } else if bare.has_prefix("place-self-") {
            "place-self"
          } else if bare.has_prefix("pointer-events-") {
            "pointer-events"
          } else if bare.has_prefix("perspective-") {
            "perspective"
          } else if bare == "proportional-nums" {
            "fvn-spacing"
          } else {
            bare.to_owned()
          }
      }
    // 'r'
    114 =>
      match bare {
        "relative" => "position"
        "rtl" => "direction"
        "ring" => "ring-width"
        "ring-inset" => "ring-inset"
        "rounded" => "rounded"
        "resize" | "resize-none" | "resize-x" | "resize-y" => "resize"
        _ =>
          if bare.has_prefix("rounded-") {
            rounded_family_view(bare)
          } else if bare.has_prefix("ring-offset-") {
            let rest = bare.clamped_view(start=12)
            if is_nonneg_num_view(rest) || is_arbitrary_length_view(rest) {
              "ring-offset"
            } else {
              "ring-offset-color"
            }
          } else if bare.has_prefix("ring-") {
            let rest = bare.clamped_view(start=5)
            if is_ring_width_rest(rest) {
              "ring-width"
            } else {
              "ring-color"
            }
          } else if bare.has_prefix("right-") {
            "right"
          } else if bare.has_prefix("rotate-x-") {
            "rotate-x"
          } else if bare.has_prefix("rotate-y-") {
            "rotate-y"
          } else if bare.has_prefix("rotate-") {
            "rotate"
          } else if bare.has_prefix("row-span-") {
            "row-span"
          } else if bare.has_prefix("row-start-") {
            "row-start"
          } else if bare.has_prefix("row-end-") {
            "row-end"
          } else {
            bare.to_owned()
          }
      }
    // 's'
    115 =>
      match bare {
        "static" | "sticky" => "position"
        "subpixel-antialiased" => "font-smoothing"
        "shrink" => "shrink"
        "shadow" => "shadow"
        "sepia" => "sepia"
        "slashed-zero" => "fvn-slashed"
        "stacked-fractions" => "fvn-fraction"
        "space-x-reverse" => "space-x-reverse"
        "space-y-reverse" => "space-y-reverse"
        "select-none" | "select-text" | "select-all" | "select-auto" => "select"
        _ =>
          if bare.has_prefix("shadow-") {
            if is_shadow_size_rest(bare.clamped_view(start=7)) {
              "shadow"
            } else {
              "shadow-color"
            }
          } else if bare.has_prefix("size-") {
            "size"
          } else if bare.has_prefix("space-x-") {
            "space-x"
          } else if bare.has_prefix("space-y-") {
            "space-y"
          } else if bare.has_prefix("self-") {
            "self"
          } else if bare.has_prefix("shrink-") {
            "shrink"
          } else if bare.has_prefix("start-") {
            "start"
          } else if bare.has_prefix("scale-x-") {
            "scale-x"
          } else if bare.has_prefix("scale-y-") {
            "scale-y"
          } else if bare.has_prefix("scale-") {
            "scale"
          } else if bare.has_prefix("skew-x-") {
            "skew-x"
          } else if bare.has_prefix("skew-y-") {
            "skew-y"
          } else if bare.has_prefix("saturate-") {
            "saturate"
          } else if bare.has_prefix("sepia-") {
            "sepia"
          } else if bare.has_prefix("stroke-") {
            let rest = bare.clamped_view(start=7)
            if is_nonneg_num_view(rest) ||
              is_arbitrary_length_view(rest) ||
              rest.has_prefix("[number:") {
              "stroke-width"
            } else {
              "stroke-color"
            }
          } else {
            bare.to_owned()
          }
      }
    // 't'
    116 =>
      match bare {
        "table" | "table-row" | "table-cell" => "display"
        "truncate" => "truncate"
        "tabular-nums" => "fvn-spacing"
        "transition"
        | "transition-all"
        | "transition-colors"
        | "transition-opacity"
        | "transition-shadow"
        | "transition-transform"
        | "transition-none" => "transition"
        _ =>
          if bare.has_prefix("text-") {
            classify_text_body(bare.clamped_view(start=5))
          } else if bare.has_prefix("top-") {
            "top"
          } else if bare.has_prefix("tracking-") {
            "tracking"
          } else if bare.has_prefix("translate-x-") {
            "translate-x"
          } else if bare.has_prefix("translate-y-") {
            "translate-y"
          } else if bare.has_prefix("translate-z-") {
            "translate-z"
          } else if bare.has_prefix("translate-") {
            "translate"
          } else if bare.has_prefix("to-") {
            let rest = bare.clamped_view(start=3)
            if rest.has_suffix("%") {
              "to-pos"
            } else {
              "to"
            }
          } else {
            bare.to_owned()
          }
      }
    // 'u'
    117 =>
      match bare {
        "underline" => "underline"
        "uppercase" => "text-transform"
        _ =>
          if bare.has_prefix("underline-offset-") {
            "underline-offset"
          } else {
            bare.to_owned()
          }
      }
    // 'v'
    118 =>
      if bare == "visible" {
        "visibility"
      } else if bare.has_prefix("via-") {
        let rest = bare.clamped_view(start=4)
        if rest.has_suffix("%") {
          "via-pos"
        } else {
          "via"
        }
      } else {
        bare.to_owned()
      }
    // 'w'
    119 =>
      match bare {
        "wrap-break-word" | "wrap-anywhere" | "wrap-normal" => "overflow-wrap"
        _ =>
          if bare.has_prefix("w-") {
            "w"
          } else if bare.has_prefix("whitespace-") {
            "whitespace"
          } else if bare.has_prefix("will-change-") {
            "will-change"
          } else {
            bare.to_owned()
          }
      }
    // 'z'
    122 => if bare.has_prefix("z-") { "z" } else { bare.to_owned() }
    _ => bare.to_owned()
  }
}

///|
/// `border-{x,y,t,r,b,l,s,e}` width / color family for side code unit `sc`
/// (static literals: no per-token concatenation).
fn border_side_family(sc : UInt16, color : Bool) -> String {
  match (sc, color) {
    (120, false) => "border-x"
    (120, true) => "border-x-color"
    (121, false) => "border-y"
    (121, true) => "border-y-color"
    (116, false) => "border-t"
    (116, true) => "border-t-color"
    (114, false) => "border-r"
    (114, true) => "border-r-color"
    (98, false) => "border-b"
    (98, true) => "border-b-color"
    (108, false) => "border-l"
    (108, true) => "border-l-color"
    (115, false) => "border-s"
    (115, true) => "border-s-color"
    (101, false) => "border-e"
    _ => "border-e-color"
  }
}
