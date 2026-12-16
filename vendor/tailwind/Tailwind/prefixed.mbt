/// - **Overlay**: builder-values — Prefixed Tailwind v4 sizing, flex, grid, alignment, decoration, and typography parsers.

///|
fn parse_grid_auto_track(vs : StringView) -> String? {
  match vs {
    "auto" => Some("auto")
    "min" => Some("min-content")
    "max" => Some("max-content")
    "fr" => Some("minmax(0, 1fr)")
    _ => unwrap_bracket(vs)
  }
}

///|
fn parse_decoration_utility_into(
  design : DesignSystemSpec,
  vs : StringView,
  out : Array[TwDecl],
) -> Bool {
  match vs {
    "solid" | "double" | "dotted" | "dashed" | "wavy" => {
      out.push(SetTextDecorationStyle(vs.to_owned()))
      return true
    }
    "auto" | "from-font" => {
      out.push(SetTextDecorationThickness(vs.to_owned()))
      return true
    }
    _ => ()
  }
  match parse_bare_nonneg_int(vs) {
    Some(n) => {
      out.push(SetTextDecorationThickness("\{n}px"))
      return true
    }
    None => ()
  }
  match unwrap_bracket(vs) {
    Some(raw) =>
      if starts_with(raw, "length:") {
        out.push(SetTextDecorationThickness(strip_hint(raw, "length")))
        return true
      } else if !starts_with(raw, "#") &&
        !starts_with(raw, "rgb") &&
        !starts_with(raw, "hsl") &&
        !starts_with(raw, "oklch") &&
        !starts_with(raw, "color:") &&
        !parse_css_length_px(raw).is_nan() {
        out.push(SetTextDecorationThickness(raw))
        return true
      }
    None => ()
  }
  match parse_color_token(design, vs) {
    Some(Static(c)) => {
      out.push(SetTextDecorationColor(c))
      true
    }
    Some(Current(a)) => {
      out.push(SetTextDecorationColorCurrent(a))
      true
    }
    Some(Theme(name, a)) => {
      out.push(SetTextDecorationColorTheme(name, a))
      true
    }
    Some(CssVar(var_name, a)) => {
      out.push(
        SetCssProp("text-decoration-color", css_var_color_expr(var_name, a)),
      )
      true
    }
    None => false
  }
}

///|
priv enum SizeProp {
  MinW
  MaxW
  MinH
  MaxH
  W
  H
  Basis
  Size
}

///|
let size_prop_table : ReadOnlyArray[(String, SizeProp)] = [
  ("min-w-", MinW),
  ("max-w-", MaxW),
  ("min-h-", MinH),
  ("max-h-", MaxH),
  ("w-", W),
  ("h-", H),
  ("basis-", Basis),
  ("size-", Size),
]

///|
priv enum GridPosProp {
  ColSpan
  ColStart
  ColEnd
  RowSpan
  RowStart
  RowEnd
}

///|
let grid_pos_table : ReadOnlyArray[(String, GridPosProp)] = [
  ("col-span-", ColSpan),
  ("col-start-", ColStart),
  ("col-end-", ColEnd),
  ("row-span-", RowSpan),
  ("row-start-", RowStart),
  ("row-end-", RowEnd),
]

///|
let align_keyword_table : ReadOnlyArray[String] = [
  "baseline", "bottom", "middle", "sub", "super", "text-bottom", "text-top", "top",
]

///|
fn parse_aspect_fraction_into(s : StringView, out : Array[TwDecl]) -> Bool {
  match s.split_once("/") {
    Some((a_s, b_s)) =>
      match (parse_bare_nonneg_int(a_s), parse_bare_nonneg_int(b_s)) {
        (Some(a), Some(b)) if a > 0 && b > 0 => {
          out.push(SetAspectRatioFraction(a, b))
          true
        }
        _ => false
      }
    None => false
  }
}

///|
fn parse_grid_template_into(
  vs : StringView,
  is_cols : Bool,
  out : Array[TwDecl],
) -> Bool {
  match parse_bare_nonneg_int(vs) {
    Some(n) if n > 0 => {
      out.push(
        if is_cols {
          SetGridCols(Some(n))
        } else {
          SetGridRows(Some(n))
        },
      )
      true
    }
    _ =>
      match unwrap_bracket(vs) {
        Some(raw) =>
          match parse_grid_track_list(raw) {
            Some(ts) => {
              out.push(
                if is_cols {
                  SetGridColTracks(ts)
                } else {
                  SetGridRowTracks(ts)
                },
              )
              true
            }
            None => false
          }
        None => false
      }
  }
}

///|
fn parse_sizing_flex_grid_typo(
  design : DesignSystemSpec,
  u : StringView,
  out : Array[TwDecl],
) -> Bool {
  if u.length() < 2 {
    return false
  }
  let sidx = match_prefix_table_idx(size_prop_table, u)
  if sidx >= 0 {
    let (pre, prop) = size_prop_table[sidx]
    let vs = u.clamped_view(start=pre.length())
    match prop {
      MaxW if vs == "none" => {
        out.push(SetMaxWidth(CssLength::None_))
        return true
      }
      MaxH if vs == "none" => {
        out.push(SetMaxHeight(CssLength::None_))
        return true
      }
      Size if vs == "screen" => return false
      _ =>
        return match parse_size_val(design, vs) {
          Some(l) => {
            match prop {
              MinW => out.push(SetMinWidth(l))
              MaxW => out.push(SetMaxWidth(l))
              MinH => out.push(SetMinHeight(l))
              MaxH => out.push(SetMaxHeight(l))
              W => out.push(SetWidth(l))
              H => out.push(SetHeight(l))
              Basis => out.push(SetFlexBasis(l))
              Size => {
                out.push(SetWidth(l))
                out.push(SetHeight(l))
              }
            }
            true
          }
          None => false
        }
    }
  }
  let gidx = match_prefix_table_idx(grid_pos_table, u)
  if gidx >= 0 {
    let (pre, prop) = grid_pos_table[gidx]
    let vs = u.clamped_view(start=pre.length())
    return match parse_bare_nonneg_int(vs) {
      Some(n) if n > 0 => {
        out.push(
          match prop {
            ColSpan => SetColSpan(Some(n))
            ColStart => SetGridColStart(Some(n))
            ColEnd => SetGridColEnd(Some(n))
            RowSpan => SetRowSpan(Some(n))
            RowStart => SetGridRowStart(Some(n))
            RowEnd => SetGridRowEnd(Some(n))
          },
        )
        true
      }
      _ => false
    }
  }
  match u.unsafe_get(0) {
    // 's' -> shrink-*
    115 =>
      match u.strip_prefix("shrink-") {
        Some(vs) => {
          let n = parse_bare_nonneg_num(vs)
          if !n.is_nan() {
            out.push(SetFlexShrink(n))
            true
          } else {
            false
          }
        }
        None => false
      }
    // 'a' -> aspect-*, align-*, auto-cols-*, auto-rows-*
    97 =>
      if u.strip_prefix("aspect-") is Some(vs) {
        if vs == "video" {
          out.push(SetAspectRatioFraction(16, 9))
          return true
        }
        match @tokens.aspect_ratio_value(vs) {
          Some(r) => {
            out.push(SetAspectRatio(Some(r)))
            true
          }
          None =>
            if parse_aspect_fraction_into(vs, out) {
              true
            } else {
              match unwrap_bracket(vs) {
                Some(raw) => {
                  let clean = raw.replace(old=" ", new="")
                  if parse_aspect_fraction_into(clean, out) {
                    true
                  } else {
                    let r = parse_double_nan(clean)
                    if !r.is_nan() && r > 0.0 {
                      out.push(SetAspectRatio(Some(r)))
                      true
                    } else {
                      false
                    }
                  }
                }
                None => false
              }
            }
        }
      } else if u.strip_prefix("align-") is Some(vs) {
        if bsearch_sv_set(align_keyword_table, vs) {
          out.push(SetVerticalAlign(vs.to_owned()))
          true
        } else {
          match unwrap_bracket(vs) {
            Some(raw) => {
              out.push(SetVerticalAlign(raw))
              true
            }
            None => false
          }
        }
      } else if u.strip_prefix("auto-cols-") is Some(vs) {
        match parse_grid_auto_track(vs) {
          Some(v) => {
            out.push(SetGridAutoCols(v))
            true
          }
          None => false
        }
      } else if u.strip_prefix("auto-rows-") is Some(vs) {
        match parse_grid_auto_track(vs) {
          Some(v) => {
            out.push(SetGridAutoRows(v))
            true
          }
          None => false
        }
      } else {
        false
      }
    // 'f' -> flex-*, font-*
    102 =>
      if u.strip_prefix("flex-") is Some(vs) {
        let mut num = parse_bare_nonneg_num(vs)
        if num.is_nan() {
          match unwrap_bracket(vs) {
            Some(raw) => num = parse_double_nan(raw.trim())
            None => ()
          }
        }
        if !num.is_nan() {
          out.push(SetFlexGrow(num))
          out.push(SetFlexShrink(1.0))
          out.push(SetFlexBasis(CssLength::Points(0.0)))
          true
        } else {
          false
        }
      } else if u.strip_prefix("font-") is Some(vs) {
        match @tokens.font_weight_value(vs) {
          Some(w) => {
            out.push(SetFontWeight(w))
            return true
          }
          None => ()
        }
        match design.resolve_font(vs) {
          Some(f) => {
            out.push(SetFontFamily(Some(f)))
            return true
          }
          None => ()
        }
        match unwrap_paren_var(vs) {
          Some((hint, var_name)) =>
            if hint is Some("family-name") || hint is None {
              match design.resolve_font(var_name) {
                Some(f) => {
                  out.push(SetFontFamily(Some(f)))
                  return true
                }
                None => ()
              }
            }
          None => ()
        }
        match unwrap_bracket(vs) {
          Some(raw) => {
            if starts_with(raw, "family-name:") {
              out.push(SetFontFamily(Some(strip_hint(raw, "family-name"))))
            } else {
              match parse_bare_nonneg_int(raw) {
                Some(w) => out.push(SetFontWeight(w))
                None => out.push(SetFontFamily(Some(raw)))
              }
            }
            true
          }
          None => false
        }
      } else {
        false
      }
    // 'g' -> grow-*, grid-cols-*, grid-rows-*
    103 =>
      if u.strip_prefix("grow-") is Some(vs) {
        let n = parse_bare_nonneg_num(vs)
        if !n.is_nan() {
          out.push(SetFlexGrow(n))
          true
        } else {
          false
        }
      } else if u.strip_prefix("grid-cols-") is Some(vs) {
        parse_grid_template_into(vs, true, out)
      } else if u.strip_prefix("grid-rows-") is Some(vs) {
        parse_grid_template_into(vs, false, out)
      } else {
        false
      }
    // 'd' -> divide-*, decoration-*
    100 =>
      if u.strip_prefix("divide-x-") is Some(vs) {
        match parse_bare_nonneg_int(vs) {
          Some(w) => {
            out.push(SetDivideX(w.to_double()))
            true
          }
          None => false
        }
      } else if u.strip_prefix("divide-y-") is Some(vs) {
        match parse_bare_nonneg_int(vs) {
          Some(w) => {
            out.push(SetDivideY(w.to_double()))
            true
          }
          None => false
        }
      } else if u.strip_prefix("divide-") is Some(vs) {
        match parse_color_token(design, vs) {
          Some(Static(c)) => {
            out.push(SetDivideColor(c))
            true
          }
          Some(Theme(name, a)) => {
            out.push(SetDivideColorTheme(name, a))
            true
          }
          _ => false
        }
      } else if u.strip_prefix("decoration-") is Some(vs) {
        parse_decoration_utility_into(design, vs, out)
      } else {
        false
      }
    // 't' -> text-*
    116 =>
      match u.strip_prefix("text-") {
        Some(vs) => parse_text_utility_into(design, vs, out)
        None => false
      }
    // 'l' -> leading-*, line-clamp-*
    108 =>
      if u.strip_prefix("leading-") is Some(vs) {
        match parse_line_height_decl(design, vs) {
          Some(d) => {
            out.push(d)
            true
          }
          None => false
        }
      } else if u.strip_prefix("line-clamp-") is Some(vs) {
        match parse_bare_nonneg_int(vs) {
          Some(n) => {
            out.push(SetNumberOfLines(n))
            true
          }
          None => false
        }
      } else {
        false
      }
    _ => false
  }
}
