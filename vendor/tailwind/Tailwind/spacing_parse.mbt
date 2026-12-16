/// - **Overlay**: builder-values — Prefixed Tailwind v4 utility parsers (spacing, sizing, flex, grid, alignment, typography, logical properties, transforms).

///|
#inline
fn starts_with(s : StringView, prefix : String) -> Bool {
  s.has_prefix(prefix)
}

///|
#inline
fn ends_with(s : StringView, suffix : String) -> Bool {
  s.has_suffix(suffix)
}

///|
fn slice_after(s : String, prefix : String) -> String {
  s.clamped_view(start=prefix.length()).to_owned()
}

///|
fn strip_prefix_str(s : String, prefix : String) -> String? {
  if s.has_prefix(prefix) {
    Some(s.clamped_view(start=prefix.length()).to_owned())
  } else {
    None
  }
}

///|
fn[V] match_prefix_table_idx(
  table : ReadOnlyArray[(String, V)],
  u : StringView,
) -> Int32 {
  if u.length() == 0 {
    return -1
  }
  let c0 = u.unsafe_get(0)
  for i in 0..<table.length() {
    let pre = table[i].0
    if pre.unsafe_get(0) == c0 && u.has_prefix(pre) {
      return i
    }
  }
  -1
}

///|
fn parse_signed_int_val(vs : StringView, neg : Bool) -> Int32? {
  match parse_bare_nonneg_int(vs) {
    Some(n) => Some(if neg { -n } else { n })
    None =>
      match unwrap_bracket(vs) {
        Some(raw) =>
          match parse_int_opt(raw.trim()) {
            Some(n) => Some(if neg { -n } else { n })
            None => None
          }
        None => None
      }
  }
}

///|
priv enum LengthProp {
  PadX
  PadY
  PadTop
  PadRight
  PadBottom
  PadLeft
  PadStart
  PadEnd
  PadAll
  GapX
  GapY
  GapAll
  MarginX
  MarginY
  MarginTop
  MarginRight
  MarginBottom
  MarginLeft
  MarginStart
  MarginEnd
  MarginAll
  SpaceX
  SpaceY
  InsetX
  InsetY
  InsetStart
  InsetEnd
  InsetAll
  InsetTop
  InsetRight
  InsetBottom
  InsetLeft
  Indent
}

///|
/// Pure-static prefix table: `(prefix, prop, allow_neg, allow_auto, allow_pct)`.
/// More specific prefixes precede shorter prefixes sharing the same start.
let length_prop_table : ReadOnlyArray[(String, LengthProp, Bool, Bool, Bool)] = [
  ("px-", PadX, false, false, false),
  ("py-", PadY, false, false, false),
  ("pt-", PadTop, false, false, false),
  ("pr-", PadRight, false, false, false),
  ("pb-", PadBottom, false, false, false),
  ("pl-", PadLeft, false, false, false),
  ("ps-", PadStart, false, false, false),
  ("pe-", PadEnd, false, false, false),
  ("p-", PadAll, false, false, false),
  ("gap-x-", GapX, false, false, false),
  ("gap-y-", GapY, false, false, false),
  ("gap-", GapAll, false, false, false),
  ("mx-", MarginX, true, true, false),
  ("my-", MarginY, true, true, false),
  ("mt-", MarginTop, true, true, false),
  ("mr-", MarginRight, true, true, false),
  ("mb-", MarginBottom, true, true, false),
  ("ml-", MarginLeft, true, true, false),
  ("ms-", MarginStart, true, true, false),
  ("me-", MarginEnd, true, true, false),
  ("m-", MarginAll, true, true, false),
  ("space-x-", SpaceX, true, false, false),
  ("space-y-", SpaceY, true, false, false),
  ("start-", InsetStart, true, true, true),
  ("inset-x-", InsetX, true, true, true),
  ("inset-y-", InsetY, true, true, true),
  ("inset-s-", InsetStart, true, true, true),
  ("inset-e-", InsetEnd, true, true, true),
  ("inset-", InsetAll, true, true, true),
  ("indent-", Indent, true, false, false),
  ("top-", InsetTop, true, true, true),
  ("right-", InsetRight, true, true, true),
  ("bottom-", InsetBottom, true, true, true),
  ("left-", InsetLeft, true, true, true),
  ("end-", InsetEnd, true, true, true),
]

///|
fn emit_length_prop_into(
  prop : LengthProp,
  l : CssLength,
  out : Array[TwDecl],
) -> Unit {
  match prop {
    PadX => {
      out.push(SetPaddingLeft(l))
      out.push(SetPaddingRight(l))
    }
    PadY => {
      out.push(SetPaddingTop(l))
      out.push(SetPaddingBottom(l))
    }
    PadTop => out.push(SetPaddingTop(l))
    PadRight => out.push(SetPaddingRight(l))
    PadBottom => out.push(SetPaddingBottom(l))
    PadLeft => out.push(SetPaddingLeft(l))
    PadStart => out.push(SetPaddingStart(l))
    PadEnd => out.push(SetPaddingEnd(l))
    PadAll => {
      out.push(SetPaddingTop(l))
      out.push(SetPaddingRight(l))
      out.push(SetPaddingBottom(l))
      out.push(SetPaddingLeft(l))
    }
    GapX => out.push(SetColumnGap(l))
    GapY => out.push(SetRowGap(l))
    GapAll => {
      out.push(SetRowGap(l))
      out.push(SetColumnGap(l))
    }
    MarginX => {
      out.push(SetMarginLeft(l))
      out.push(SetMarginRight(l))
    }
    MarginY => {
      out.push(SetMarginTop(l))
      out.push(SetMarginBottom(l))
    }
    MarginTop => out.push(SetMarginTop(l))
    MarginRight => out.push(SetMarginRight(l))
    MarginBottom => out.push(SetMarginBottom(l))
    MarginLeft => out.push(SetMarginLeft(l))
    MarginStart => out.push(SetMarginStart(l))
    MarginEnd => out.push(SetMarginEnd(l))
    MarginAll => {
      out.push(SetMarginTop(l))
      out.push(SetMarginRight(l))
      out.push(SetMarginBottom(l))
      out.push(SetMarginLeft(l))
    }
    SpaceX => out.push(SetSpaceX(l))
    SpaceY => out.push(SetSpaceY(l))
    InsetX => {
      out.push(SetLeft(l))
      out.push(SetRight(l))
    }
    InsetY => {
      out.push(SetTop(l))
      out.push(SetBottom(l))
    }
    InsetStart => out.push(SetInsetStart(l))
    InsetEnd => out.push(SetInsetEnd(l))
    InsetAll => {
      out.push(SetTop(l))
      out.push(SetRight(l))
      out.push(SetBottom(l))
      out.push(SetLeft(l))
    }
    InsetTop => out.push(SetTop(l))
    InsetRight => out.push(SetRight(l))
    InsetBottom => out.push(SetBottom(l))
    InsetLeft => out.push(SetLeft(l))
    Indent => out.push(SetTextIndent(l))
  }
}

///|
priv enum TranslateAxis {
  X
  Y
  Z
  Both
}

///|
let translate_prefix_table : ReadOnlyArray[(String, TranslateAxis)] = [
  ("translate-x-", X),
  ("translate-y-", Y),
  ("translate-z-", Z),
  ("translate-", Both),
]

///|
fn parse_translate_utility_into(
  design : DesignSystemSpec,
  axis : TranslateAxis,
  vs : StringView,
  neg : Bool,
  out : Array[TwDecl],
) -> Bool {
  let allow_pct = !(axis is Z)
  match parse_length_val(design, vs, neg, false, allow_pct) {
    Some(CssLength::Points(p)) => {
      match axis {
        X => out.push(SetTransformOp(TranslateX(p)))
        Y => out.push(SetTransformOp(TranslateY(p)))
        Z => out.push(SetTransformOp(TranslateZ(p)))
        Both => {
          out.push(SetTransformOp(TranslateX(p)))
          out.push(SetTransformOp(TranslateY(p)))
        }
      }
      true
    }
    Some(CssLength::Percent(pct)) =>
      match axis {
        X => {
          out.push(SetTransformOp(TranslateXPercent(pct)))
          true
        }
        Y => {
          out.push(SetTransformOp(TranslateYPercent(pct)))
          true
        }
        Z => false
        Both => {
          out.push(SetTransformOp(TranslateXPercent(pct)))
          out.push(SetTransformOp(TranslateYPercent(pct)))
          true
        }
      }
    _ => false
  }
}

///|
fn safe_area_side_for_length_prop(prop : LengthProp) -> BorderSideMask? {
  match prop {
    PadAll => Some(All)
    PadX => Some(Horizontal)
    PadY => Some(Vertical)
    PadTop => Some(Top)
    PadRight => Some(Right)
    PadBottom => Some(Bottom)
    PadLeft => Some(Left)
    PadStart => Some(Start)
    PadEnd => Some(End)
    _ => None
  }
}

///|
fn parse_spacing_inset_transform(
  design : DesignSystemSpec,
  u : StringView,
  neg : Bool,
  out : Array[TwDecl],
) -> Bool {
  if u.length() < 2 {
    return false
  }
  let c0 = u.unsafe_get(0)
  for i in 0..<length_prop_table.length() {
    let (pre, prop, allow_neg, allow_auto, allow_pct) = length_prop_table[i]
    if pre.unsafe_get(0) == c0 && u.has_prefix(pre) {
      if neg && !allow_neg {
        return false
      }
      if prop is InsetAll &&
        (starts_with(u, "inset-ring") || starts_with(u, "inset-shadow")) {
        return false
      }
      let vs = u.clamped_view(start=pre.length())
      if !neg {
        match safe_area_side_for_length_prop(prop) {
          Some(side) =>
            if vs == "safe" {
              out.push(SetSafeAreaPadding(side, true))
              return true
            } else if vs == "safe-0" {
              out.push(SetSafeAreaPadding(side, false))
              return true
            }
          None => ()
        }
      }
      return match parse_length_val(design, vs, neg, allow_auto, allow_pct) {
        Some(l) => {
          emit_length_prop_into(prop, l, out)
          true
        }
        None => false
      }
    }
  }
  match c0 {
    // 's' -> scale-*, skew-*
    115 =>
      if u.strip_prefix("scale-x-") is Some(vs) {
        let s = parse_scale_factor(design, vs, neg)
        if !s.is_nan() {
          out.push(SetTransformOp(ScaleX(s)))
          true
        } else {
          false
        }
      } else if u.strip_prefix("scale-y-") is Some(vs) {
        let s = parse_scale_factor(design, vs, neg)
        if !s.is_nan() {
          out.push(SetTransformOp(ScaleY(s)))
          true
        } else {
          false
        }
      } else if u.strip_prefix("scale-") is Some(vs) {
        let s = parse_scale_factor(design, vs, neg)
        if !s.is_nan() {
          out.push(SetTransformOp(ScaleX(s)))
          out.push(SetTransformOp(ScaleY(s)))
          true
        } else {
          false
        }
      } else if u.strip_prefix("skew-x-") is Some(vs) {
        let a = parse_angle_deg(vs, neg)
        if !a.is_nan() {
          out.push(SetTransformOp(SkewX(a)))
          true
        } else {
          false
        }
      } else if u.strip_prefix("skew-y-") is Some(vs) {
        let a = parse_angle_deg(vs, neg)
        if !a.is_nan() {
          out.push(SetTransformOp(SkewY(a)))
          true
        } else {
          false
        }
      } else {
        false
      }
    // 't' -> translate-*, tracking-*
    116 => {
      let tidx = match_prefix_table_idx(translate_prefix_table, u)
      if tidx >= 0 {
        let (pre, axis) = translate_prefix_table[tidx]
        return parse_translate_utility_into(
          design,
          axis,
          u.clamped_view(start=pre.length()),
          neg,
          out,
        )
      }
      match u.strip_prefix("tracking-") {
        Some(vs) => {
          let sign = if neg { -1.0 } else { 1.0 }
          match @tokens.tracking_em(vs) {
            Some(em) => {
              out.push(SetLetterSpacingEm(sign * em))
              true
            }
            None =>
              match unwrap_paren_var(vs) {
                Some((hint, var_name)) =>
                  if hint is None || hint is Some("length") {
                    match design.resolve_number(var_name) {
                      Some(v) => {
                        out.push(SetLetterSpacing(sign * v))
                        true
                      }
                      None => {
                        out.push(
                          SetCssProp(
                            "letter-spacing",
                            if neg {
                              "calc(var(\{var_name}) * -1)"
                            } else {
                              "var(\{var_name})"
                            },
                          ),
                        )
                        true
                      }
                    }
                  } else {
                    false
                  }
                None =>
                  match unwrap_bracket(vs) {
                    Some(raw) => {
                      let s = strip_hint_view(raw, "length").trim()
                      match unwrap_var_fn(s) {
                        Some(var_name) =>
                          match design.resolve_number(var_name) {
                            Some(v) => {
                              out.push(SetLetterSpacing(sign * v))
                              true
                            }
                            None => false
                          }
                        None =>
                          match s.strip_suffix("em") {
                            Some(n) if !s.has_suffix("rem") => {
                              let em = parse_double_nan(n)
                              if !em.is_nan() {
                                out.push(SetLetterSpacingEm(sign * em))
                                true
                              } else {
                                false
                              }
                            }
                            _ => {
                              let px = parse_css_length_px(s)
                              if !px.is_nan() {
                                out.push(SetLetterSpacing(sign * px))
                                true
                              } else {
                                false
                              }
                            }
                          }
                      }
                    }
                    None => false
                  }
              }
          }
        }
        None => false
      }
    }
    // 'r' -> rotate-*
    114 =>
      match u.strip_prefix("rotate-") {
        Some(vs) => {
          let a = parse_angle_deg(vs, neg)
          if !a.is_nan() {
            out.push(SetTransformOp(RotateDeg(a)))
            true
          } else {
            false
          }
        }
        None => false
      }
    // 'z' -> z-*
    122 =>
      match u.strip_prefix("z-") {
        Some(vs) =>
          if vs == "auto" && !neg {
            out.push(SetZIndex(0))
            true
          } else {
            match parse_signed_int_val(vs, neg) {
              Some(n) => {
                out.push(SetZIndex(n))
                true
              }
              None => false
            }
          }
        None => false
      }
    // 'h' -> hue-rotate-*
    104 =>
      match u.strip_prefix("hue-rotate-") {
        Some(vs) => {
          let a = parse_angle_deg(vs, neg)
          if !a.is_nan() {
            out.push(SetFilterHueRotate(a))
            true
          } else {
            false
          }
        }
        None => false
      }
    // 'o' -> order-*, outline-offset-*
    111 =>
      if u.strip_prefix("order-") is Some(vs) {
        match parse_signed_int_val(vs, neg) {
          Some(n) => {
            out.push(SetOrder(n))
            true
          }
          None => false
        }
      } else if u.strip_prefix("outline-offset-") is Some(vs) {
        let sign = if neg { -1.0 } else { 1.0 }
        let n = parse_bare_nonneg_num(vs)
        if !n.is_nan() {
          out.push(SetOutlineOffset(sign * n))
          true
        } else {
          match unwrap_bracket(vs) {
            Some(raw) => {
              let px = parse_css_length_px(strip_hint_view(raw, "length"))
              if !px.is_nan() {
                out.push(SetOutlineOffset(sign * px))
                true
              } else {
                false
              }
            }
            None => false
          }
        }
      } else {
        false
      }
    // 'u' -> underline-offset-*
    117 =>
      match u.strip_prefix("underline-offset-") {
        Some(vs) =>
          if vs == "auto" && !neg {
            out.push(SetUnderlineOffset("auto"))
            true
          } else {
            match parse_bare_nonneg_int(vs) {
              Some(n) => {
                let v = if neg { -n } else { n }
                out.push(SetUnderlineOffset("\{v}px"))
                true
              }
              None =>
                match unwrap_bracket(vs) {
                  Some(raw) => {
                    out.push(
                      SetUnderlineOffset(
                        if neg {
                          "calc(\{raw} * -1)"
                        } else {
                          raw
                        },
                      ),
                    )
                    true
                  }
                  None => false
                }
            }
          }
        None => false
      }
    _ => false
  }
}
