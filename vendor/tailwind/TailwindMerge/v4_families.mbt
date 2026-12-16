/// - **Overlay**: builder-values — Tailwind v4.3.2 conflict-family classifiers and arbitrary-property-to-utility conflict mapping.

///|
fn is_arbitrary_color_view(s : StringView) -> Bool {
  s.has_prefix("[#") ||
  s.has_prefix("[rgb") ||
  s.has_prefix("[hsl") ||
  s.has_prefix("[oklch") ||
  s.has_prefix("[oklab") ||
  s.has_prefix("[lab") ||
  s.has_prefix("[lch") ||
  s.has_prefix("[hwb") ||
  s.has_prefix("[color:") ||
  s.has_prefix("[color-mix")
}

///|
fn is_text_shadow_size_rest(rest : StringView) -> Bool {
  match rest {
    "2xs" | "xs" | "sm" | "md" | "lg" | "none" => true
    _ => rest.has_prefix("[") && !is_arbitrary_color_view(rest)
  }
}

///|
fn is_drop_shadow_size_rest(rest : StringView) -> Bool {
  match rest {
    "xs" | "sm" | "md" | "lg" | "xl" | "2xl" | "none" => true
    _ => rest.has_prefix("[") && !is_arbitrary_color_view(rest)
  }
}

///|
/// Map an arbitrary CSS property name (inside `[prop:val]`) to its standard Tailwind conflict family.
fn arbitrary_prop_family(prop : StringView) -> String {
  match prop {
    "padding" => "p"
    "padding-inline" => "px"
    "padding-block" => "py"
    "padding-top" => "pt"
    "padding-right" => "pr"
    "padding-bottom" => "pb"
    "padding-left" => "pl"
    "padding-inline-start" => "ps"
    "padding-inline-end" => "pe"
    "margin" => "m"
    "margin-inline" => "mx"
    "margin-block" => "my"
    "margin-top" => "mt"
    "margin-right" => "mr"
    "margin-bottom" => "mb"
    "margin-left" => "ml"
    "margin-inline-start" => "ms"
    "margin-inline-end" => "me"
    "color" => "text-color"
    "background-color" => "bg"
    "background-size" => "bg-size"
    "background-position" => "bg-pos"
    "background-repeat" => "bg-repeat"
    "background-attachment" => "bg-attachment"
    "background-clip" => "bg-clip"
    "background-origin" => "bg-origin"
    "background-blend-mode" => "bg-blend"
    "width" => "w"
    "height" => "h"
    "min-width" => "min-w"
    "max-width" => "max-w"
    "min-height" => "min-h"
    "max-height" => "max-h"
    "display" => "display"
    "position" => "position"
    "z-index" => "z"
    "opacity" => "opacity"
    "font-size" => "text-size"
    "font-weight" => "font-weight"
    "font-family" => "font-family"
    "font-stretch" => "font-stretch"
    "line-height" => "leading"
    "letter-spacing" => "tracking"
    "text-align" => "text-align"
    "text-shadow" => "text-shadow"
    "border-radius" => "rounded"
    "border-width" => "border"
    "border-color" => "border-color"
    "border-style" => "border-style"
    "border-collapse" => "border-collapse"
    "border-spacing" => "border-spacing"
    "gap" => "gap"
    "row-gap" => "gap-y"
    "column-gap" => "gap-x"
    "top" => "top"
    "right" => "right"
    "bottom" => "bottom"
    "left" => "left"
    "inset" => "inset"
    "overflow" => "overflow"
    "overflow-x" => "overflow-x"
    "overflow-y" => "overflow-y"
    "overscroll-behavior" => "overscroll"
    "overscroll-behavior-x" => "overscroll-x"
    "overscroll-behavior-y" => "overscroll-y"
    "box-shadow" => "shadow"
    "mask-image" => "mask-image"
    "mask-size" => "mask-size"
    "mask-position" => "mask-pos"
    "mask-repeat" => "mask-repeat"
    "mask-clip" => "mask-clip"
    "mask-origin" => "mask-origin"
    "mask-composite" => "mask-composite"
    "mask-mode" => "mask-mode"
    "cursor" => "cursor"
    "pointer-events" => "pointer-events"
    "user-select" => "select"
    "list-style-type" => "list-type"
    "list-style-position" => "list-pos"
    "float" => "float"
    "clear" => "clear"
    "columns" => "columns"
    "table-layout" => "table-layout"
    "caption-side" => "caption-side"
    "content" => "content"
    "hyphens" => "hyphens"
    "field-sizing" => "field-sizing"
    "color-scheme" => "scheme"
    "backface-visibility" => "backface"
    "transform-style" => "transform-style"
    "perspective-origin" => "perspective-origin"
    "scroll-behavior" => "scroll-behavior"
    "touch-action" => "touch"
    "forced-color-adjust" => "forced-color-adjust"
    _ => "[" + prop.to_owned() + "]"
  }
}

///|
/// Classify v4.3.2 utility families using fast first-code-unit dispatch.
fn classify_v4_family(bare : StringView) -> String? {
  if bare.length() < 4 {
    return None
  }
  match bare.unsafe_get(0) {
    // 'b' -> backdrop-*, bg-*, border-spacing-*, border-collapse/separate, break-before/after/inside-*
    98 => {
      if bare.has_prefix("backdrop-") {
        if bare == "backdrop-grayscale" ||
          bare.has_prefix("backdrop-grayscale-") {
          return Some("backdrop-grayscale")
        }
        if bare == "backdrop-invert" || bare.has_prefix("backdrop-invert-") {
          return Some("backdrop-invert")
        }
        if bare == "backdrop-sepia" || bare.has_prefix("backdrop-sepia-") {
          return Some("backdrop-sepia")
        }
        if bare.has_prefix("backdrop-brightness-") {
          return Some("backdrop-brightness")
        }
        if bare.has_prefix("backdrop-contrast-") {
          return Some("backdrop-contrast")
        }
        if bare.has_prefix("backdrop-hue-rotate-") {
          return Some("backdrop-hue-rotate")
        }
        if bare.has_prefix("backdrop-opacity-") {
          return Some("backdrop-opacity")
        }
        if bare.has_prefix("backdrop-saturate-") {
          return Some("backdrop-saturate")
        }
        return None
      }
      if bare.has_prefix("bg-") {
        match bare {
          "bg-auto" | "bg-cover" | "bg-contain" => return Some("bg-size")
          "bg-center"
          | "bg-top"
          | "bg-bottom"
          | "bg-left"
          | "bg-right"
          | "bg-left-top"
          | "bg-left-bottom"
          | "bg-right-top"
          | "bg-right-bottom"
          | "bg-top-left"
          | "bg-top-right"
          | "bg-bottom-left"
          | "bg-bottom-right" => return Some("bg-pos")
          "bg-repeat"
          | "bg-no-repeat"
          | "bg-repeat-x"
          | "bg-repeat-y"
          | "bg-repeat-round"
          | "bg-repeat-space" => return Some("bg-repeat")
          "bg-fixed" | "bg-local" | "bg-scroll" => return Some("bg-attachment")
          "bg-clip-border"
          | "bg-clip-padding"
          | "bg-clip-content"
          | "bg-clip-text" => return Some("bg-clip")
          "bg-origin-border" | "bg-origin-padding" | "bg-origin-content" =>
            return Some("bg-origin")
          _ =>
            if bare.has_prefix("bg-blend-") {
              return Some("bg-blend")
            } else if bare.has_prefix("bg-size-") {
              return Some("bg-size")
            } else if bare.has_prefix("bg-position-") {
              return Some("bg-pos")
            }
        }
        return None
      }
      if bare == "border-collapse" || bare == "border-separate" {
        return Some("border-collapse")
      }
      if bare.has_prefix("border-spacing-x-") {
        return Some("border-spacing-x")
      }
      if bare.has_prefix("border-spacing-y-") {
        return Some("border-spacing-y")
      }
      if bare.has_prefix("border-spacing-") {
        return Some("border-spacing")
      }
      if bare.has_prefix("break-before-") {
        return Some("break-before")
      }
      if bare.has_prefix("break-after-") {
        return Some("break-after")
      }
      if bare.has_prefix("break-inside-") {
        return Some("break-inside")
      }
      None
    }
    // 'c' -> columns-*, clear-*, caption-*
    99 =>
      if bare.has_prefix("columns-") {
        Some("columns")
      } else if bare.has_prefix("clear-") {
        Some("clear")
      } else if bare == "caption-top" || bare == "caption-bottom" {
        Some("caption-side")
      } else {
        None
      }
    // 'd' -> drop-shadow-*
    100 =>
      if bare.has_prefix("drop-shadow-") {
        let rest = bare.clamped_view(start=12)
        Some(
          if is_drop_shadow_size_rest(rest) {
            "drop-shadow"
          } else {
            "drop-shadow-color"
          },
        )
      } else {
        None
      }
    // 'f' -> float-*, font-stretch-*, field-sizing-*, forced-color-adjust-*
    102 =>
      if bare.has_prefix("float-") {
        Some("float")
      } else if bare.has_prefix("font-stretch-") {
        Some("font-stretch")
      } else if bare.has_prefix("field-sizing-") {
        Some("field-sizing")
      } else if bare.has_prefix("forced-color-adjust-") {
        Some("forced-color-adjust")
      } else {
        None
      }
    // 'h' -> hyphens-*
    104 => if bare.has_prefix("hyphens-") { Some("hyphens") } else { None }
    // 'l' -> list-*
    108 =>
      if bare.has_prefix("list-") {
        if bare == "list-inside" || bare == "list-outside" {
          Some("list-pos")
        } else {
          Some("list-type")
        }
      } else {
        None
      }
    // 'm' -> mask-*
    109 =>
      if bare.has_prefix("mask-") {
        match bare {
          "mask-auto" | "mask-cover" | "mask-contain" => Some("mask-size")
          "mask-center"
          | "mask-top"
          | "mask-bottom"
          | "mask-left"
          | "mask-right"
          | "mask-top-left"
          | "mask-top-right"
          | "mask-bottom-left"
          | "mask-bottom-right" => Some("mask-pos")
          "mask-repeat"
          | "mask-no-repeat"
          | "mask-repeat-x"
          | "mask-repeat-y"
          | "mask-repeat-round"
          | "mask-repeat-space" => Some("mask-repeat")
          "mask-no-clip" => Some("mask-clip")
          "mask-add" | "mask-subtract" | "mask-intersect" | "mask-exclude" =>
            Some("mask-composite")
          "mask-alpha"
          | "mask-luminance"
          | "mask-match"
          | "mask-match-source" => Some("mask-mode")
          "mask-circle" | "mask-ellipse" => Some("mask-shape")
          _ =>
            if bare.has_prefix("mask-size-") {
              Some("mask-size")
            } else if bare.has_prefix("mask-position-") {
              Some("mask-pos")
            } else if bare.has_prefix("mask-clip-") {
              Some("mask-clip")
            } else if bare.has_prefix("mask-origin-") {
              Some("mask-origin")
            } else if bare.has_prefix("mask-composite-") {
              Some("mask-composite")
            } else {
              Some("mask-image")
            }
        }
      } else {
        None
      }
    // 'n' -> not-sr-only
    110 => if bare == "not-sr-only" { Some("sr") } else { None }
    // 'o' -> overscroll-*
    111 =>
      if bare.has_prefix("overscroll-x-") {
        Some("overscroll-x")
      } else if bare.has_prefix("overscroll-y-") {
        Some("overscroll-y")
      } else if bare.has_prefix("overscroll-") {
        Some("overscroll")
      } else {
        None
      }
    // 'p' -> perspective-origin-*
    112 =>
      if bare.has_prefix("perspective-origin-") {
        Some("perspective-origin")
      } else {
        None
      }
    // 'r' -> rotate-z-*
    114 => if bare.has_prefix("rotate-z-") { Some("rotate-z") } else { None }
    // 's' -> scroll-*, snap-*, scale-z-*, scheme-*, sr-only
    115 =>
      if bare == "sr-only" {
        Some("sr")
      } else if bare.has_prefix("scroll-") {
        if bare == "scroll-auto" || bare == "scroll-smooth" {
          Some("scroll-behavior")
        } else if bare.has_prefix("scroll-mx-") {
          Some("scroll-mx")
        } else if bare.has_prefix("scroll-my-") {
          Some("scroll-my")
        } else if bare.has_prefix("scroll-mt-") {
          Some("scroll-mt")
        } else if bare.has_prefix("scroll-mr-") {
          Some("scroll-mr")
        } else if bare.has_prefix("scroll-mb-") {
          Some("scroll-mb")
        } else if bare.has_prefix("scroll-ml-") {
          Some("scroll-ml")
        } else if bare.has_prefix("scroll-ms-") {
          Some("scroll-ms")
        } else if bare.has_prefix("scroll-me-") {
          Some("scroll-me")
        } else if bare.has_prefix("scroll-m-") {
          Some("scroll-m")
        } else if bare.has_prefix("scroll-px-") {
          Some("scroll-px")
        } else if bare.has_prefix("scroll-py-") {
          Some("scroll-py")
        } else if bare.has_prefix("scroll-pt-") {
          Some("scroll-pt")
        } else if bare.has_prefix("scroll-pr-") {
          Some("scroll-pr")
        } else if bare.has_prefix("scroll-pb-") {
          Some("scroll-pb")
        } else if bare.has_prefix("scroll-pl-") {
          Some("scroll-pl")
        } else if bare.has_prefix("scroll-ps-") {
          Some("scroll-ps")
        } else if bare.has_prefix("scroll-pe-") {
          Some("scroll-pe")
        } else if bare.has_prefix("scroll-p-") {
          Some("scroll-p")
        } else {
          None
        }
      } else if bare.has_prefix("snap-") {
        match bare {
          "snap-none" | "snap-x" | "snap-y" | "snap-both" => Some("snap-type")
          "snap-mandatory" | "snap-proximity" => Some("snap-strictness")
          "snap-start" | "snap-end" | "snap-center" | "snap-align-none" =>
            Some("snap-align")
          "snap-normal" | "snap-always" => Some("snap-stop")
          _ => None
        }
      } else if bare.has_prefix("scale-z-") {
        Some("scale-z")
      } else if bare.has_prefix("scheme-") {
        Some("scheme")
      } else {
        None
      }
    // 't' -> text-shadow-*, touch-*, table-auto/fixed, transform-3d/flat
    116 =>
      if bare.has_prefix("text-shadow-") {
        let rest = bare.clamped_view(start=12)
        Some(
          if is_text_shadow_size_rest(rest) {
            "text-shadow"
          } else {
            "text-shadow-color"
          },
        )
      } else if bare.has_prefix("touch-") {
        Some("touch")
      } else if bare == "table-auto" || bare == "table-fixed" {
        Some("table-layout")
      } else if bare == "transform-3d" || bare == "transform-flat" {
        Some("transform-style")
      } else {
        None
      }
    _ => None
  }
}
