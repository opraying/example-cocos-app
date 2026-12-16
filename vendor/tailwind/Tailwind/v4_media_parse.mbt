/// - **Overlay**: builder-values — Tailwind CSS v4.3.2 mask, backdrop filter chain, and background utility parsers.

///|
let mask_css_prop_table : ReadOnlyArray[(String, String, String)] = [
  ("mask-add", "mask-composite", "add"),
  ("mask-alpha", "mask-mode", "alpha"),
  ("mask-auto", "mask-size", "auto"),
  ("mask-bottom", "mask-position", "bottom"),
  ("mask-bottom-left", "mask-position", "bottom left"),
  ("mask-bottom-right", "mask-position", "bottom right"),
  ("mask-center", "mask-position", "center"),
  ("mask-circle", "--tw-mask-radial-shape", "circle"),
  ("mask-clip-border", "mask-clip", "border-box"),
  ("mask-clip-content", "mask-clip", "content-box"),
  ("mask-clip-fill", "mask-clip", "fill-box"),
  ("mask-clip-padding", "mask-clip", "padding-box"),
  ("mask-clip-stroke", "mask-clip", "stroke-box"),
  ("mask-clip-view", "mask-clip", "view-box"),
  ("mask-composite-add", "mask-composite", "add"),
  ("mask-composite-exclude", "mask-composite", "exclude"),
  ("mask-composite-intersect", "mask-composite", "intersect"),
  ("mask-composite-subtract", "mask-composite", "subtract"),
  ("mask-contain", "mask-size", "contain"),
  ("mask-cover", "mask-size", "cover"),
  ("mask-ellipse", "--tw-mask-radial-shape", "ellipse"),
  ("mask-exclude", "mask-composite", "exclude"),
  ("mask-intersect", "mask-composite", "intersect"),
  ("mask-left", "mask-position", "left"),
  ("mask-luminance", "mask-mode", "luminance"),
  ("mask-match", "mask-mode", "match-source"),
  ("mask-match-source", "mask-mode", "match-source"),
  ("mask-no-clip", "mask-clip", "no-clip"),
  ("mask-no-repeat", "mask-repeat", "no-repeat"),
  ("mask-origin-border", "mask-origin", "border-box"),
  ("mask-origin-content", "mask-origin", "content-box"),
  ("mask-origin-fill", "mask-origin", "fill-box"),
  ("mask-origin-padding", "mask-origin", "padding-box"),
  ("mask-origin-stroke", "mask-origin", "stroke-box"),
  ("mask-origin-view", "mask-origin", "view-box"),
  ("mask-repeat", "mask-repeat", "repeat"),
  ("mask-repeat-round", "mask-repeat", "round"),
  ("mask-repeat-space", "mask-repeat", "space"),
  ("mask-repeat-x", "mask-repeat", "repeat-x"),
  ("mask-repeat-y", "mask-repeat", "repeat-y"),
  ("mask-right", "mask-position", "right"),
  ("mask-subtract", "mask-composite", "subtract"),
  ("mask-top", "mask-position", "top"),
  ("mask-top-left", "mask-position", "top left"),
  ("mask-top-right", "mask-position", "top right"),
]

///|
fn parse_mask_utility(u : StringView, neg : Bool, out : Array[TwDecl]) -> Bool {
  if u == "mask-none" && !neg {
    out.push(SetMaskImage("none"))
    return true
  }
  match u.strip_prefix("mask-linear-") {
    Some(vs) => {
      let d = parse_angle_deg(vs, neg)
      if !d.is_nan() {
        out.push(
          SetMaskImage(
            "linear-gradient(\{d}deg, var(--tw-mask-linear-from-color, black) var(--tw-mask-linear-from-position, 0%), var(--tw-mask-linear-to-color, transparent) var(--tw-mask-linear-to-position, 100%))",
          ),
        )
        return true
      }
      if !neg {
        match vs.strip_prefix("from-") {
          Some(p) => {
            out.push(SetCssProp("--tw-mask-linear-from-position", p.to_owned()))
            return true
          }
          None => ()
        }
        match vs.strip_prefix("to-") {
          Some(p) => {
            out.push(SetCssProp("--tw-mask-linear-to-position", p.to_owned()))
            return true
          }
          None => ()
        }
      }
      return false
    }
    None => ()
  }
  if neg {
    return false
  }
  if u == "mask-radial" {
    out.push(
      SetMaskImage(
        "radial-gradient(var(--tw-mask-radial-from-color, black) var(--tw-mask-radial-from-position, 0%), var(--tw-mask-radial-to-color, transparent) var(--tw-mask-radial-to-position, 100%))",
      ),
    )
    return true
  }
  match u.strip_prefix("mask-radial-") {
    Some(vs) => {
      match unwrap_bracket(vs) {
        Some(raw) => {
          out.push(
            SetMaskImage(
              "radial-gradient(\{raw}, var(--tw-mask-radial-from-color, black), var(--tw-mask-radial-to-color, transparent))",
            ),
          )
          return true
        }
        None => ()
      }
      match vs.strip_prefix("at-") {
        Some(at_v) => {
          let pos = at_v.to_owned().replace_all(old="-", new=" ")
          out.push(
            SetMaskImage(
              "radial-gradient(at \{pos}, var(--tw-mask-radial-from-color, black), var(--tw-mask-radial-to-color, transparent))",
            ),
          )
          return true
        }
        None => ()
      }
      match vs.strip_prefix("from-") {
        Some(p) => {
          out.push(SetCssProp("--tw-mask-radial-from-position", p.to_owned()))
          return true
        }
        None => ()
      }
      match vs.strip_prefix("to-") {
        Some(p) => {
          out.push(SetCssProp("--tw-mask-radial-to-position", p.to_owned()))
          return true
        }
        None => return false
      }
    }
    None => ()
  }
  let midx = bsearch_sv_kv2_idx(mask_css_prop_table, u)
  if midx >= 0 {
    let (_, prop, val) = mask_css_prop_table[midx]
    out.push(SetCssProp(prop, val))
    return true
  }
  match u.strip_prefix("mask-size-") {
    Some(vs) =>
      return match unwrap_bracket(vs) {
        Some(raw) => {
          out.push(SetCssProp("mask-size", raw))
          true
        }
        None => false
      }
    None => ()
  }
  match u.strip_prefix("mask-position-") {
    Some(vs) =>
      return match unwrap_bracket(vs) {
        Some(raw) => {
          out.push(SetCssProp("mask-position", raw))
          true
        }
        None => false
      }
    None => ()
  }
  match u.strip_prefix("mask-") {
    Some(vs) =>
      match unwrap_bracket(vs) {
        Some(raw) => {
          out.push(SetMaskImage(raw))
          true
        }
        None => false
      }
    None => false
  }
}

///|
fn parse_backdrop_v4(u : StringView, neg : Bool, out : Array[TwDecl]) -> Bool {
  match u.strip_prefix("backdrop-hue-rotate-") {
    Some(vs) => {
      let d = parse_angle_deg(vs, neg)
      return if !d.is_nan() {
        out.push(SetBackdropHueRotate(d))
        true
      } else {
        false
      }
    }
    None => ()
  }
  if neg {
    return false
  }
  match u {
    "backdrop-grayscale" => {
      out.push(SetBackdropGrayscale(1.0))
      return true
    }
    "backdrop-invert" => {
      out.push(SetBackdropInvert(1.0))
      return true
    }
    "backdrop-sepia" => {
      out.push(SetBackdropSepia(1.0))
      return true
    }
    _ => ()
  }
  match u.strip_prefix("backdrop-brightness-") {
    Some(vs) => {
      let n = parse_bare_nonneg_num(vs)
      return if !n.is_nan() {
        out.push(SetBackdropBrightness(n / 100.0))
        true
      } else {
        false
      }
    }
    None => ()
  }
  match u.strip_prefix("backdrop-contrast-") {
    Some(vs) => {
      let n = parse_bare_nonneg_num(vs)
      return if !n.is_nan() {
        out.push(SetBackdropContrast(n / 100.0))
        true
      } else {
        false
      }
    }
    None => ()
  }
  match u.strip_prefix("backdrop-grayscale-") {
    Some(vs) => {
      let n = parse_bare_nonneg_num(vs)
      return if !n.is_nan() {
        out.push(SetBackdropGrayscale((n / 100.0).clamp(min=0.0, max=1.0)))
        true
      } else {
        false
      }
    }
    None => ()
  }
  match u.strip_prefix("backdrop-invert-") {
    Some(vs) => {
      let n = parse_bare_nonneg_num(vs)
      return if !n.is_nan() {
        out.push(SetBackdropInvert((n / 100.0).clamp(min=0.0, max=1.0)))
        true
      } else {
        false
      }
    }
    None => ()
  }
  match u.strip_prefix("backdrop-opacity-") {
    Some(vs) => {
      let n = parse_bare_nonneg_num(vs)
      return if !n.is_nan() {
        out.push(SetBackdropOpacity((n / 100.0).clamp(min=0.0, max=1.0)))
        true
      } else {
        false
      }
    }
    None => ()
  }
  match u.strip_prefix("backdrop-saturate-") {
    Some(vs) => {
      let n = parse_bare_nonneg_num(vs)
      return if !n.is_nan() {
        out.push(SetBackdropSaturate(n / 100.0))
        true
      } else {
        false
      }
    }
    None => ()
  }
  match u.strip_prefix("backdrop-sepia-") {
    Some(vs) => {
      let n = parse_bare_nonneg_num(vs)
      return if !n.is_nan() {
        out.push(SetBackdropSepia((n / 100.0).clamp(min=0.0, max=1.0)))
        true
      } else {
        false
      }
    }
    None => ()
  }
  false
}

///|
let bg_extra_prop_table : ReadOnlyArray[(String, String, String)] = [
  ("bg-auto", "background-size", "auto"),
  ("bg-bottom", "background-position", "bottom"),
  ("bg-bottom-left", "background-position", "left bottom"),
  ("bg-bottom-right", "background-position", "right bottom"),
  ("bg-center", "background-position", "center"),
  ("bg-clip-border", "background-clip", "border-box"),
  ("bg-clip-content", "background-clip", "content-box"),
  ("bg-clip-padding", "background-clip", "padding-box"),
  ("bg-clip-text", "background-clip", "text"),
  ("bg-contain", "background-size", "contain"),
  ("bg-cover", "background-size", "cover"),
  ("bg-fixed", "background-attachment", "fixed"),
  ("bg-left", "background-position", "left"),
  ("bg-left-bottom", "background-position", "left bottom"),
  ("bg-left-top", "background-position", "left top"),
  ("bg-local", "background-attachment", "local"),
  ("bg-no-repeat", "background-repeat", "no-repeat"),
  ("bg-origin-border", "background-origin", "border-box"),
  ("bg-origin-content", "background-origin", "content-box"),
  ("bg-origin-padding", "background-origin", "padding-box"),
  ("bg-repeat", "background-repeat", "repeat"),
  ("bg-repeat-round", "background-repeat", "round"),
  ("bg-repeat-space", "background-repeat", "space"),
  ("bg-repeat-x", "background-repeat", "repeat-x"),
  ("bg-repeat-y", "background-repeat", "repeat-y"),
  ("bg-right", "background-position", "right"),
  ("bg-right-bottom", "background-position", "right bottom"),
  ("bg-right-top", "background-position", "right top"),
  ("bg-scroll", "background-attachment", "scroll"),
  ("bg-top", "background-position", "top"),
  ("bg-top-left", "background-position", "left top"),
  ("bg-top-right", "background-position", "right top"),
]

///|
fn parse_bg_extras(u : StringView, out : Array[TwDecl]) -> Bool {
  let bidx = bsearch_sv_kv2_idx(bg_extra_prop_table, u)
  if bidx >= 0 {
    let (_, prop, val) = bg_extra_prop_table[bidx]
    out.push(SetCssProp(prop, val))
    return true
  }
  match u.strip_prefix("bg-blend-") {
    Some(mode) =>
      match mode {
        "normal"
        | "multiply"
        | "screen"
        | "overlay"
        | "darken"
        | "lighten"
        | "color-dodge"
        | "color-burn"
        | "hard-light"
        | "soft-light"
        | "difference"
        | "exclusion"
        | "hue"
        | "saturation"
        | "color"
        | "luminosity" => {
          out.push(SetCssProp("background-blend-mode", mode.to_owned()))
          true
        }
        _ => false
      }
    None =>
      match u.strip_prefix("bg-size-") {
        Some(vs) =>
          match unwrap_bracket(vs) {
            Some(raw) => {
              out.push(SetCssProp("background-size", raw))
              true
            }
            None => false
          }
        None =>
          match u.strip_prefix("bg-position-") {
            Some(vs) =>
              match unwrap_bracket(vs) {
                Some(raw) => {
                  out.push(SetCssProp("background-position", raw))
                  true
                }
                None => false
              }
            None => false
          }
      }
  }
}
