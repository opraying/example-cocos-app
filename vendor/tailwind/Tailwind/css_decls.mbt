/// - **Overlay**: builder-values — Tailwind v4 CSS declaration formatter for `TwDecl` with W3C CSSOM parity.

///|
const TW_SHADOW_CHAIN : String = "var(--tw-inset-shadow, 0 0 #0000), var(--tw-inset-ring-shadow, 0 0 #0000), var(--tw-ring-offset-shadow, 0 0 #0000), var(--tw-ring-shadow, 0 0 #0000), var(--tw-shadow, 0 0 #0000)"

///|
const TW_FILTER_CHAIN : String = "var(--tw-blur, ) var(--tw-brightness, ) var(--tw-contrast, ) var(--tw-grayscale, ) var(--tw-hue-rotate, ) var(--tw-invert, ) var(--tw-saturate, ) var(--tw-sepia, ) var(--tw-drop-shadow, )"

///|
const TW_BACKDROP_FILTER_CHAIN : String = "var(--tw-backdrop-blur, ) var(--tw-backdrop-brightness, ) var(--tw-backdrop-contrast, ) var(--tw-backdrop-grayscale, ) var(--tw-backdrop-hue-rotate, ) var(--tw-backdrop-invert, ) var(--tw-backdrop-opacity, ) var(--tw-backdrop-saturate, ) var(--tw-backdrop-sepia, )"

///|
const TW_FVN_CHAIN : String = "var(--tw-ordinal, ) var(--tw-slashed-zero, ) var(--tw-numeric-figure, ) var(--tw-numeric-spacing, ) var(--tw-numeric-fraction, )"

///|
fn write_theme_color_expr(
  out : StringBuilder,
  name : String,
  alpha : Double,
) -> Unit {
  if alpha >= 0.9999 {
    out.write_string("var(--color-")
    out.write_string(name)
    out.write_char(')')
  } else {
    let pct = (alpha * 1000.0).round() / 10.0
    out.write_string("color-mix(in oklab, var(--color-")
    out.write_string(name)
    out.write_string(") ")
    Show::output(pct, out)
    out.write_string("%, transparent)")
  }
}

///|
fn css_height_length(l : CssLength) -> String {
  match l {
    Screen => "100vh"
    _ => l.to_css()
  }
}

///|
fn write_shadow_layers_var(
  out : StringBuilder,
  layers : Array[BoxShadowSpec],
  color_var : String,
  default_inset : Bool,
) -> Unit {
  if layers.length() == 0 {
    out.write_string(
      if default_inset {
        "inset 0 0 #0000"
      } else {
        "0 0 #0000"
      },
    )
    return
  }
  for i = 0; i < layers.length(); i = i + 1 {
    if i > 0 {
      out.write_string(", ")
    }
    let l = layers[i]
    if l.inset || default_inset {
      out.write_string("inset ")
    }
    Show::output(l.dx, out)
    out.write_string("px ")
    Show::output(l.dy, out)
    out.write_string("px ")
    Show::output(l.blur, out)
    out.write_string("px ")
    Show::output(l.spread, out)
    out.write_string("px ")
    let rgba = l.color_css()
    // An inset layer painted by a token inside an outer shadow is a
    // highlight or indicator: recoloring the shadow leaves it alone.
    if l.inset && !default_inset && l.token.length() > 0 {
      out.write_string(rgba)
    } else {
      out.write_string("var(")
      out.write_string(color_var)
      out.write_string(", ")
      out.write_string(rgba)
      out.write_char(')')
    }
  }
}

///|
fn is_child_combinator_decl(decl : TwDecl) -> Bool {
  match decl {
    SetSpaceX(_)
    | SetSpaceY(_)
    | SetSpaceReverse(_, _)
    | SetDivideX(_)
    | SetDivideY(_)
    | SetDivideColor(_)
    | SetDivideColorTheme(_, _)
    | SetDivideStyle(_)
    | SetDivideReverse(_, _) => true
    _ => false
  }
}

///|
fn decl_emits_css(decl : TwDecl) -> Bool {
  match decl {
    SetTransition(dur, del, None) => !(dur == 0.0 && del == 0.0)
    SetSpaceReverse(rx, ry) => rx || ry
    SetDivideReverse(rx, ry) => rx || ry
    _ => true
  }
}

///|
#inline
fn write_sep(out : StringBuilder, wrote : Bool) -> Unit {
  if wrote {
    out.write_char(' ')
  }
}

///|
#inline
fn write_prop_str(
  out : StringBuilder,
  wrote : Bool,
  prop : String,
  val : String,
  imp : String,
) -> Bool {
  write_sep(out, wrote)
  out.write_string(prop)
  out.write_string(": ")
  out.write_string(val)
  out.write_string(imp)
  out.write_char(';')
  true
}

///|
#inline
fn write_prop_raw(
  out : StringBuilder,
  wrote : Bool,
  prop : String,
  val : String,
) -> Bool {
  write_sep(out, wrote)
  out.write_string(prop)
  out.write_string(": ")
  out.write_string(val)
  out.write_char(';')
  true
}

///|
#inline
fn write_prop_i32(
  out : StringBuilder,
  wrote : Bool,
  prop : String,
  val : Int32,
  imp : String,
) -> Bool {
  write_sep(out, wrote)
  out.write_string(prop)
  out.write_string(": ")
  Show::output(val, out)
  out.write_string(imp)
  out.write_char(';')
  true
}

///|
#inline
fn write_prop_f64(
  out : StringBuilder,
  wrote : Bool,
  prop : String,
  val : Double,
  unit : String,
  imp : String,
) -> Bool {
  write_sep(out, wrote)
  out.write_string(prop)
  out.write_string(": ")
  Show::output(val, out)
  out.write_string(unit)
  out.write_string(imp)
  out.write_char(';')
  true
}

///|
#inline
fn write_prop_theme_color(
  out : StringBuilder,
  wrote : Bool,
  prop : String,
  name : String,
  alpha : Double,
  imp : String,
) -> Bool {
  write_sep(out, wrote)
  out.write_string(prop)
  out.write_string(": ")
  write_theme_color_expr(out, name, alpha)
  out.write_string(imp)
  out.write_char(';')
  true
}

///|
#inline
fn write_radius_prop(
  out : StringBuilder,
  wrote : Bool,
  prop : String,
  rv : Double,
  imp : String,
) -> Bool {
  write_sep(out, wrote)
  out.write_string(prop)
  out.write_string(": ")
  if rv >= 9999.0 {
    out.write_string("calc(infinity * 1px)")
  } else {
    Show::output(rv, out)
    out.write_string("px")
  }
  out.write_string(imp)
  out.write_char(';')
  true
}

///|
fn write_css_decl(
  out : StringBuilder,
  decl : TwDecl,
  design : DesignSystemSpec,
  imp : String,
  wrote_in : Bool,
) -> Bool {
  let mut w = wrote_in
  match decl {
    SetDisplay(d) => write_prop_str(out, w, "display", d.name(), imp)
    SetPosition(p) => write_prop_str(out, w, "position", p.name(), imp)
    SetBoxSizing(bs) => write_prop_str(out, w, "box-sizing", bs.name(), imp)
    SetOrder(o) => write_prop_i32(out, w, "order", o, imp)
    SetZIndex(z) => write_prop_i32(out, w, "z-index", z, imp)
    SetOverflow(m) => write_prop_str(out, w, "overflow", m.name(), imp)
    SetOverflowX(m) => write_prop_str(out, w, "overflow-x", m.name(), imp)
    SetOverflowY(m) => write_prop_str(out, w, "overflow-y", m.name(), imp)
    SetVisibilityHidden(h) =>
      write_prop_str(
        out,
        w,
        "visibility",
        if h {
          "hidden"
        } else {
          "visible"
        },
        imp,
      )
    SetFlexDir(d) => write_prop_str(out, w, "flex-direction", d.name(), imp)
    SetFlexWrap(w_mode) =>
      write_prop_str(out, w, "flex-wrap", w_mode.name(), imp)
    SetFlexGrow(g) => write_prop_f64(out, w, "flex-grow", g, "", imp)
    SetFlexShrink(s) => write_prop_f64(out, w, "flex-shrink", s, "", imp)
    SetFlexBasis(b) => write_prop_str(out, w, "flex-basis", b.to_css(), imp)
    SetAlignItems(a) => write_prop_str(out, w, "align-items", a.name(), imp)
    SetAlignSelf(a) => write_prop_str(out, w, "align-self", a.name(), imp)
    SetAlignContent(a) => write_prop_str(out, w, "align-content", a.name(), imp)
    SetJustifyContent(j) =>
      write_prop_str(out, w, "justify-content", j.name(), imp)
    SetJustifyItems(v) => write_prop_str(out, w, "justify-items", v, imp)
    SetJustifySelf(v) => write_prop_str(out, w, "justify-self", v, imp)
    SetPlaceContent(v) => write_prop_str(out, w, "place-content", v, imp)
    SetPlaceItems(v) => write_prop_str(out, w, "place-items", v, imp)
    SetPlaceSelf(v) => write_prop_str(out, w, "place-self", v, imp)
    SetWidth(l) => write_prop_str(out, w, "width", l.to_css(), imp)
    SetHeight(l) => write_prop_str(out, w, "height", css_height_length(l), imp)
    SetMinWidth(l) => write_prop_str(out, w, "min-width", l.to_css(), imp)
    SetMaxWidth(l) => write_prop_str(out, w, "max-width", l.to_css(), imp)
    SetMinHeight(l) =>
      write_prop_str(out, w, "min-height", css_height_length(l), imp)
    SetMaxHeight(l) =>
      write_prop_str(out, w, "max-height", css_height_length(l), imp)
    SetAspectRatio(r) =>
      match r {
        Some(v) => write_prop_f64(out, w, "aspect-ratio", v, "", imp)
        None => write_prop_str(out, w, "aspect-ratio", "auto", imp)
      }
    SetAspectRatioFraction(a, b) => {
      write_sep(out, w)
      out.write_string("aspect-ratio: ")
      Show::output(a, out)
      out.write_string(" / ")
      Show::output(b, out)
      out.write_string(imp)
      out.write_char(';')
      true
    }
    SetGridCols(c) =>
      match c {
        Some(n) => {
          write_sep(out, w)
          out.write_string("grid-template-columns: repeat(")
          Show::output(n, out)
          out.write_string(", minmax(0, 1fr))")
          out.write_string(imp)
          out.write_char(';')
          true
        }
        None => write_prop_str(out, w, "grid-template-columns", "none", imp)
      }
    SetGridRows(r) =>
      match r {
        Some(n) => {
          write_sep(out, w)
          out.write_string("grid-template-rows: repeat(")
          Show::output(n, out)
          out.write_string(", minmax(0, 1fr))")
          out.write_string(imp)
          out.write_char(';')
          true
        }
        None => write_prop_str(out, w, "grid-template-rows", "none", imp)
      }
    SetGridColsSubgrid =>
      write_prop_str(out, w, "grid-template-columns", "subgrid", imp)
    SetGridRowsSubgrid =>
      write_prop_str(out, w, "grid-template-rows", "subgrid", imp)
    SetGridAutoCols(v) => write_prop_str(out, w, "grid-auto-columns", v, imp)
    SetGridAutoRows(v) => write_prop_str(out, w, "grid-auto-rows", v, imp)
    SetColSpan(s) =>
      match s {
        Some(-1) => write_prop_str(out, w, "grid-column", "1 / -1", imp)
        Some(n) => {
          write_sep(out, w)
          out.write_string("grid-column: span ")
          Show::output(n, out)
          out.write_string(" / span ")
          Show::output(n, out)
          out.write_string(imp)
          out.write_char(';')
          true
        }
        None => write_prop_str(out, w, "grid-column", "auto", imp)
      }
    SetRowSpan(s) =>
      match s {
        Some(-1) => write_prop_str(out, w, "grid-row", "1 / -1", imp)
        Some(n) => {
          write_sep(out, w)
          out.write_string("grid-row: span ")
          Show::output(n, out)
          out.write_string(" / span ")
          Show::output(n, out)
          out.write_string(imp)
          out.write_char(';')
          true
        }
        None => write_prop_str(out, w, "grid-row", "auto", imp)
      }
    SetGridColStart(s) =>
      match s {
        Some(n) => write_prop_i32(out, w, "grid-column-start", n, imp)
        None => write_prop_str(out, w, "grid-column-start", "auto", imp)
      }
    SetGridRowStart(s) =>
      match s {
        Some(n) => write_prop_i32(out, w, "grid-row-start", n, imp)
        None => write_prop_str(out, w, "grid-row-start", "auto", imp)
      }
    SetGridColEnd(s) =>
      match s {
        Some(n) if n > 0 => write_prop_i32(out, w, "grid-column-end", n, imp)
        _ => write_prop_str(out, w, "grid-column-end", "auto", imp)
      }
    SetGridRowEnd(s) =>
      match s {
        Some(n) if n > 0 => write_prop_i32(out, w, "grid-row-end", n, imp)
        _ => write_prop_str(out, w, "grid-row-end", "auto", imp)
      }
    SetGridAutoFlow(f) =>
      write_prop_str(out, w, "grid-auto-flow", f.name(), imp)
    SetGridColTracks(ts) => {
      write_sep(out, w)
      out.write_string("grid-template-columns: ")
      for i = 0; i < ts.length(); i = i + 1 {
        if i > 0 {
          out.write_char(' ')
        }
        out.write_string(ts[i].to_css())
      }
      out.write_string(imp)
      out.write_char(';')
      true
    }
    SetGridRowTracks(ts) => {
      write_sep(out, w)
      out.write_string("grid-template-rows: ")
      for i = 0; i < ts.length(); i = i + 1 {
        if i > 0 {
          out.write_char(' ')
        }
        out.write_string(ts[i].to_css())
      }
      out.write_string(imp)
      out.write_char(';')
      true
    }
    SetMarginTop(l) => write_prop_str(out, w, "margin-top", l.to_css(), imp)
    SetMarginRight(l) => write_prop_str(out, w, "margin-right", l.to_css(), imp)
    SetMarginBottom(l) =>
      write_prop_str(out, w, "margin-bottom", l.to_css(), imp)
    SetMarginLeft(l) => write_prop_str(out, w, "margin-left", l.to_css(), imp)
    SetMarginStart(l) =>
      write_prop_str(out, w, "margin-inline-start", l.to_css(), imp)
    SetMarginEnd(l) =>
      write_prop_str(out, w, "margin-inline-end", l.to_css(), imp)
    SetPaddingTop(l) => write_prop_str(out, w, "padding-top", l.to_css(), imp)
    SetPaddingRight(l) =>
      write_prop_str(out, w, "padding-right", l.to_css(), imp)
    SetPaddingBottom(l) =>
      write_prop_str(out, w, "padding-bottom", l.to_css(), imp)
    SetPaddingLeft(l) => write_prop_str(out, w, "padding-left", l.to_css(), imp)
    SetPaddingStart(l) =>
      write_prop_str(out, w, "padding-inline-start", l.to_css(), imp)
    SetPaddingEnd(l) =>
      write_prop_str(out, w, "padding-inline-end", l.to_css(), imp)
    SetSafeAreaPadding(side, on) => {
      let top_v = if on { "env(safe-area-inset-top, 0px)" } else { "0px" }
      let right_v = if on { "env(safe-area-inset-right, 0px)" } else { "0px" }
      let bottom_v = if on { "env(safe-area-inset-bottom, 0px)" } else { "0px" }
      let left_v = if on { "env(safe-area-inset-left, 0px)" } else { "0px" }
      match side {
        All => {
          w = write_prop_str(out, w, "padding-top", top_v, imp)
          w = write_prop_str(out, w, "padding-right", right_v, imp)
          w = write_prop_str(out, w, "padding-bottom", bottom_v, imp)
          write_prop_str(out, w, "padding-left", left_v, imp)
        }
        Horizontal => {
          w = write_prop_str(out, w, "padding-left", left_v, imp)
          write_prop_str(out, w, "padding-right", right_v, imp)
        }
        Vertical => {
          w = write_prop_str(out, w, "padding-top", top_v, imp)
          write_prop_str(out, w, "padding-bottom", bottom_v, imp)
        }
        Top => write_prop_str(out, w, "padding-top", top_v, imp)
        Right => write_prop_str(out, w, "padding-right", right_v, imp)
        Bottom => write_prop_str(out, w, "padding-bottom", bottom_v, imp)
        Left => write_prop_str(out, w, "padding-left", left_v, imp)
        Start => write_prop_str(out, w, "padding-inline-start", left_v, imp)
        End => write_prop_str(out, w, "padding-inline-end", right_v, imp)
      }
    }
    SetRowGap(l) => write_prop_str(out, w, "row-gap", l.to_css(), imp)
    SetColumnGap(l) => write_prop_str(out, w, "column-gap", l.to_css(), imp)
    SetTop(l) => write_prop_str(out, w, "top", l.to_css(), imp)
    SetRight(l) => write_prop_str(out, w, "right", l.to_css(), imp)
    SetBottom(l) => write_prop_str(out, w, "bottom", l.to_css(), imp)
    SetLeft(l) => write_prop_str(out, w, "left", l.to_css(), imp)
    SetInsetStart(l) =>
      write_prop_str(out, w, "inset-inline-start", l.to_css(), imp)
    SetInsetEnd(l) =>
      write_prop_str(out, w, "inset-inline-end", l.to_css(), imp)
    SetBgColor(c) =>
      write_prop_str(
        out,
        w,
        "background-color",
        @tokens.rgba_u32_to_css(c),
        imp,
      )
    SetBgCurrent(_) =>
      write_prop_str(out, w, "background-color", "currentColor", imp)
    SetBgTheme(name, a) =>
      write_prop_theme_color(out, w, "background-color", name, a, imp)
    SetTextColor(opt) =>
      match opt {
        Some(c) =>
          write_prop_str(out, w, "color", @tokens.rgba_u32_to_css(c), imp)
        None => write_prop_str(out, w, "color", "currentColor", imp)
      }
    SetTextTheme(name, a) =>
      write_prop_theme_color(out, w, "color", name, a, imp)
    SetFontSize(fs) => write_prop_f64(out, w, "font-size", fs, "px", imp)
    SetDefaultLineHeightPoints(lh) => {
      write_sep(out, w)
      out.write_string("line-height: var(--tw-leading, ")
      Show::output(lh, out)
      out.write_string("px)")
      out.write_string(imp)
      out.write_char(';')
      true
    }
    SetLineHeightMult(m) => {
      w = write_prop_f64(out, w, "--tw-leading", m, "", "")
      write_prop_f64(out, w, "line-height", m, "", imp)
    }
    SetLineHeightPoints(p) => {
      w = write_prop_f64(out, w, "--tw-leading", p, "px", "")
      write_prop_f64(out, w, "line-height", p, "px", imp)
    }
    SetLineHeightEm(e) => {
      w = write_prop_f64(out, w, "--tw-leading", e, "em", "")
      write_prop_f64(out, w, "line-height", e, "em", imp)
    }
    SetFontFamily(opt) =>
      match opt {
        Some(f) => write_prop_str(out, w, "font-family", f, imp)
        None => write_prop_str(out, w, "font-family", "inherit", imp)
      }
    SetFontWeight(wt) => write_prop_i32(out, w, "font-weight", wt, imp)
    SetFontVariantNumeric(v) =>
      match v {
        "normal" =>
          write_prop_str(out, w, "font-variant-numeric", "normal", imp)
        "ordinal" => {
          w = write_prop_raw(out, w, "--tw-ordinal", "ordinal")
          write_prop_str(out, w, "font-variant-numeric", TW_FVN_CHAIN, imp)
        }
        "slashed-zero" => {
          w = write_prop_raw(out, w, "--tw-slashed-zero", "slashed-zero")
          write_prop_str(out, w, "font-variant-numeric", TW_FVN_CHAIN, imp)
        }
        "lining-nums" | "oldstyle-nums" => {
          w = write_prop_raw(out, w, "--tw-numeric-figure", v)
          write_prop_str(out, w, "font-variant-numeric", TW_FVN_CHAIN, imp)
        }
        "proportional-nums" | "tabular-nums" => {
          w = write_prop_raw(out, w, "--tw-numeric-spacing", v)
          write_prop_str(out, w, "font-variant-numeric", TW_FVN_CHAIN, imp)
        }
        "diagonal-fractions" | "stacked-fractions" => {
          w = write_prop_raw(out, w, "--tw-numeric-fraction", v)
          write_prop_str(out, w, "font-variant-numeric", TW_FVN_CHAIN, imp)
        }
        _ => write_prop_str(out, w, "font-variant-numeric", v, imp)
      }
    SetItalic(b) =>
      write_prop_str(
        out,
        w,
        "font-style",
        if b {
          "italic"
        } else {
          "normal"
        },
        imp,
      )
    SetLetterSpacing(ls) =>
      write_prop_f64(out, w, "letter-spacing", ls, "px", imp)
    SetLetterSpacingEm(em) =>
      write_prop_f64(out, w, "letter-spacing", em, "em", imp)
    SetTextAlign(a) => write_prop_str(out, w, "text-align", a.name(), imp)
    SetTextDecoration(td) =>
      write_prop_str(out, w, "text-decoration-line", td.name(), imp)
    SetTextDecorationColor(c) =>
      write_prop_str(
        out,
        w,
        "text-decoration-color",
        @tokens.rgba_u32_to_css(c),
        imp,
      )
    SetTextDecorationColorCurrent(_) =>
      write_prop_str(out, w, "text-decoration-color", "currentColor", imp)
    SetTextDecorationColorTheme(name, a) =>
      write_prop_theme_color(out, w, "text-decoration-color", name, a, imp)
    SetTextDecorationStyle(v) =>
      write_prop_str(out, w, "text-decoration-style", v, imp)
    SetTextDecorationThickness(v) =>
      write_prop_str(out, w, "text-decoration-thickness", v, imp)
    SetUnderlineOffset(v) =>
      write_prop_str(out, w, "text-underline-offset", v, imp)
    SetTextIndent(l) => write_prop_str(out, w, "text-indent", l.to_css(), imp)
    SetVerticalAlign(v) => write_prop_str(out, w, "vertical-align", v, imp)
    SetOverflowWrap(v) => write_prop_str(out, w, "overflow-wrap", v, imp)
    SetWordBreak(v) => write_prop_str(out, w, "word-break", v, imp)
    SetTextWrap(v) => write_prop_str(out, w, "text-wrap", v, imp)
    SetTextTransform(tt) =>
      write_prop_str(out, w, "text-transform", tt.name(), imp)
    SetTruncate(_) => {
      w = write_prop_str(out, w, "overflow", "hidden", imp)
      write_prop_str(out, w, "text-overflow", "ellipsis", imp)
    }
    SetEllipsize(em) => write_prop_str(out, w, "text-overflow", em.name(), imp)
    SetWhiteSpace(ws) => write_prop_str(out, w, "white-space", ws.name(), imp)
    SetNumberOfLines(n) =>
      if n <= 0 {
        w = write_prop_str(out, w, "overflow", "visible", imp)
        w = write_prop_str(out, w, "display", "block", imp)
        w = write_prop_str(out, w, "-webkit-box-orient", "horizontal", imp)
        write_prop_str(out, w, "-webkit-line-clamp", "unset", imp)
      } else {
        w = write_prop_str(out, w, "overflow", "hidden", imp)
        w = write_prop_str(out, w, "display", "-webkit-box", imp)
        w = write_prop_str(out, w, "-webkit-box-orient", "vertical", imp)
        write_prop_i32(out, w, "-webkit-line-clamp", n, imp)
      }
    SetOpacity(o) => write_prop_f64(out, w, "opacity", o, "", imp)
    SetCornerRadius(mask, r) => {
      let rv = if design.tokens.corner_curve == Square { 0.0 } else { r }
      match mask {
        All => write_radius_prop(out, w, "border-radius", rv, imp)
        Top => {
          w = write_radius_prop(out, w, "border-top-left-radius", rv, imp)
          write_radius_prop(out, w, "border-top-right-radius", rv, imp)
        }
        Right => {
          w = write_radius_prop(out, w, "border-top-right-radius", rv, imp)
          write_radius_prop(out, w, "border-bottom-right-radius", rv, imp)
        }
        Bottom => {
          w = write_radius_prop(out, w, "border-bottom-right-radius", rv, imp)
          write_radius_prop(out, w, "border-bottom-left-radius", rv, imp)
        }
        Left => {
          w = write_radius_prop(out, w, "border-top-left-radius", rv, imp)
          write_radius_prop(out, w, "border-bottom-left-radius", rv, imp)
        }
        TopLeft => write_radius_prop(out, w, "border-top-left-radius", rv, imp)
        TopRight =>
          write_radius_prop(out, w, "border-top-right-radius", rv, imp)
        BottomRight =>
          write_radius_prop(out, w, "border-bottom-right-radius", rv, imp)
        BottomLeft =>
          write_radius_prop(out, w, "border-bottom-left-radius", rv, imp)
        Start => {
          w = write_radius_prop(out, w, "border-start-start-radius", rv, imp)
          write_radius_prop(out, w, "border-end-start-radius", rv, imp)
        }
        End => {
          w = write_radius_prop(out, w, "border-start-end-radius", rv, imp)
          write_radius_prop(out, w, "border-end-end-radius", rv, imp)
        }
        StartStart =>
          write_radius_prop(out, w, "border-start-start-radius", rv, imp)
        StartEnd =>
          write_radius_prop(out, w, "border-start-end-radius", rv, imp)
        EndStart =>
          write_radius_prop(out, w, "border-end-start-radius", rv, imp)
        EndEnd => write_radius_prop(out, w, "border-end-end-radius", rv, imp)
      }
    }
    SetCornerCurve(c) => {
      write_sep(out, w)
      out.write_string("/* corner-curve: ")
      out.write_string(c.name())
      out.write_string(" */")
      true
    }
    SetBorderWidth(side, bw) =>
      match side {
        All => {
          w = write_prop_str(
            out, w, "border-style", "var(--tw-border-style, solid)", imp,
          )
          write_prop_f64(out, w, "border-width", bw, "px", imp)
        }
        Horizontal => {
          w = write_prop_str(
            out, w, "border-inline-style", "var(--tw-border-style, solid)", imp,
          )
          w = write_prop_f64(out, w, "border-left-width", bw, "px", imp)
          write_prop_f64(out, w, "border-right-width", bw, "px", imp)
        }
        Vertical => {
          w = write_prop_str(
            out, w, "border-block-style", "var(--tw-border-style, solid)", imp,
          )
          w = write_prop_f64(out, w, "border-top-width", bw, "px", imp)
          write_prop_f64(out, w, "border-bottom-width", bw, "px", imp)
        }
        Top => {
          w = write_prop_str(
            out, w, "border-top-style", "var(--tw-border-style, solid)", imp,
          )
          write_prop_f64(out, w, "border-top-width", bw, "px", imp)
        }
        Right => {
          w = write_prop_str(
            out, w, "border-right-style", "var(--tw-border-style, solid)", imp,
          )
          write_prop_f64(out, w, "border-right-width", bw, "px", imp)
        }
        Bottom => {
          w = write_prop_str(
            out, w, "border-bottom-style", "var(--tw-border-style, solid)", imp,
          )
          write_prop_f64(out, w, "border-bottom-width", bw, "px", imp)
        }
        Left => {
          w = write_prop_str(
            out, w, "border-left-style", "var(--tw-border-style, solid)", imp,
          )
          write_prop_f64(out, w, "border-left-width", bw, "px", imp)
        }
        Start => {
          w = write_prop_str(
            out, w, "border-inline-start-style", "var(--tw-border-style, solid)",
            imp,
          )
          write_prop_f64(out, w, "border-inline-start-width", bw, "px", imp)
        }
        End => {
          w = write_prop_str(
            out, w, "border-inline-end-style", "var(--tw-border-style, solid)", imp,
          )
          write_prop_f64(out, w, "border-inline-end-width", bw, "px", imp)
        }
      }
    SetBorderColor(side, c) => {
      let cs = @tokens.rgba_u32_to_css(c)
      match side {
        All => write_prop_str(out, w, "border-color", cs, imp)
        Horizontal => {
          w = write_prop_str(out, w, "border-left-color", cs, imp)
          write_prop_str(out, w, "border-right-color", cs, imp)
        }
        Vertical => {
          w = write_prop_str(out, w, "border-top-color", cs, imp)
          write_prop_str(out, w, "border-bottom-color", cs, imp)
        }
        Top => write_prop_str(out, w, "border-top-color", cs, imp)
        Right => write_prop_str(out, w, "border-right-color", cs, imp)
        Bottom => write_prop_str(out, w, "border-bottom-color", cs, imp)
        Left => write_prop_str(out, w, "border-left-color", cs, imp)
        Start => write_prop_str(out, w, "border-inline-start-color", cs, imp)
        End => write_prop_str(out, w, "border-inline-end-color", cs, imp)
      }
    }
    SetBorderCurrent(_, _) =>
      write_prop_str(out, w, "border-color", "currentColor", imp)
    SetBorderTheme(side, name, a) =>
      match side {
        All => write_prop_theme_color(out, w, "border-color", name, a, imp)
        Horizontal => {
          w = write_prop_theme_color(out, w, "border-left-color", name, a, imp)
          write_prop_theme_color(out, w, "border-right-color", name, a, imp)
        }
        Vertical => {
          w = write_prop_theme_color(out, w, "border-top-color", name, a, imp)
          write_prop_theme_color(out, w, "border-bottom-color", name, a, imp)
        }
        Top => write_prop_theme_color(out, w, "border-top-color", name, a, imp)
        Right =>
          write_prop_theme_color(out, w, "border-right-color", name, a, imp)
        Bottom =>
          write_prop_theme_color(out, w, "border-bottom-color", name, a, imp)
        Left =>
          write_prop_theme_color(out, w, "border-left-color", name, a, imp)
        Start =>
          write_prop_theme_color(
            out, w, "border-inline-start-color", name, a, imp,
          )
        End =>
          write_prop_theme_color(
            out, w, "border-inline-end-color", name, a, imp,
          )
      }
    SetBorderStyle(st) => {
      w = write_prop_raw(out, w, "--tw-border-style", st.name())
      write_prop_str(out, w, "border-style", st.name(), imp)
    }
    SetOutlineWidth(ow) => {
      w = write_prop_str(
        out, w, "outline-style", "var(--tw-outline-style, solid)", imp,
      )
      write_prop_f64(out, w, "outline-width", ow, "px", imp)
    }
    SetOutlineOffset(o) =>
      write_prop_f64(out, w, "outline-offset", o, "px", imp)
    SetOutlineColor(c) =>
      write_prop_str(out, w, "outline-color", @tokens.rgba_u32_to_css(c), imp)
    SetOutlineCurrent(_) =>
      write_prop_str(out, w, "outline-color", "currentColor", imp)
    SetOutlineTheme(name, a) =>
      write_prop_theme_color(out, w, "outline-color", name, a, imp)
    SetOutlineStyle(st) => {
      w = write_prop_raw(out, w, "--tw-outline-style", st.name())
      write_prop_str(out, w, "outline-style", st.name(), imp)
    }
    SetShadow(layers) => {
      write_sep(out, w)
      out.write_string("--tw-shadow: ")
      write_shadow_layers_var(out, layers, "--tw-shadow-color", false)
      out.write_char(';')
      write_prop_str(out, true, "box-shadow", TW_SHADOW_CHAIN, imp)
    }
    SetShadowColor(c) =>
      write_prop_str(
        out,
        w,
        "--tw-shadow-color",
        @tokens.rgba_u32_to_css(c),
        imp,
      )
    SetShadowColorTheme(name, a) =>
      write_prop_theme_color(out, w, "--tw-shadow-color", name, a, imp)
    SetInsetShadow(layers) => {
      write_sep(out, w)
      out.write_string("--tw-inset-shadow: ")
      write_shadow_layers_var(out, layers, "--tw-inset-shadow-color", true)
      out.write_char(';')
      write_prop_str(out, true, "box-shadow", TW_SHADOW_CHAIN, imp)
    }
    SetInsetShadowColor(c) =>
      write_prop_str(
        out,
        w,
        "--tw-inset-shadow-color",
        @tokens.rgba_u32_to_css(c),
        imp,
      )
    SetInsetShadowColorTheme(name, a) =>
      write_prop_theme_color(out, w, "--tw-inset-shadow-color", name, a, imp)
    SetRingWidth(rw) => {
      write_sep(out, w)
      out.write_string("--tw-ring-shadow: var(--tw-ring-inset, ) 0 0 0 calc(")
      Show::output(rw, out)
      out.write_string(
        "px + var(--tw-ring-offset-width, 0px)) var(--tw-ring-color, currentcolor);",
      )
      write_prop_str(out, true, "box-shadow", TW_SHADOW_CHAIN, imp)
    }
    SetRingInset(_) => write_prop_raw(out, w, "--tw-ring-inset", "inset")
    SetRingColor(c) =>
      write_prop_str(out, w, "--tw-ring-color", @tokens.rgba_u32_to_css(c), imp)
    SetRingCurrent(_) =>
      write_prop_str(out, w, "--tw-ring-color", "currentcolor", imp)
    SetRingTheme(name, a) =>
      write_prop_theme_color(out, w, "--tw-ring-color", name, a, imp)
    SetRingOffset(rw) => {
      w = write_prop_f64(out, w, "--tw-ring-offset-width", rw, "px", "")
      write_prop_raw(
        out, w, "--tw-ring-offset-shadow", "var(--tw-ring-inset, ) 0 0 0 var(--tw-ring-offset-width) var(--tw-ring-offset-color, #fff)",
      )
    }
    SetRingOffsetColor(c) =>
      write_prop_str(
        out,
        w,
        "--tw-ring-offset-color",
        @tokens.rgba_u32_to_css(c),
        imp,
      )
    SetRingOffsetColorTheme(name, a) =>
      write_prop_theme_color(out, w, "--tw-ring-offset-color", name, a, imp)
    SetInsetRingWidth(rw) => {
      write_sep(out, w)
      out.write_string("--tw-inset-ring-shadow: inset 0 0 0 ")
      Show::output(rw, out)
      out.write_string("px var(--tw-inset-ring-color, currentcolor);")
      write_prop_str(out, true, "box-shadow", TW_SHADOW_CHAIN, imp)
    }
    SetInsetRingColor(c) =>
      write_prop_str(
        out,
        w,
        "--tw-inset-ring-color",
        @tokens.rgba_u32_to_css(c),
        imp,
      )
    SetInsetRingCurrent(_) =>
      write_prop_str(out, w, "--tw-inset-ring-color", "currentcolor", imp)
    SetInsetRingTheme(name, a) =>
      write_prop_theme_color(out, w, "--tw-inset-ring-color", name, a, imp)
    SetGradientKind(opt) =>
      match opt {
        Some(Linear(a)) => {
          w = write_prop_f64(out, w, "--tw-gradient-position", a, "deg", "")
          write_prop_str(
            out, w, "background-image", "linear-gradient(var(--tw-gradient-position), var(--tw-gradient-stops, var(--tw-gradient-from, transparent) var(--tw-gradient-from-position, 0%), var(--tw-gradient-to, transparent) var(--tw-gradient-to-position, 100%)))",
            imp,
          )
        }
        Some(LinearIn(a, interp)) => {
          write_sep(out, w)
          out.write_string("--tw-gradient-position: ")
          Show::output(a, out)
          out.write_string("deg ")
          out.write_string(interp)
          out.write_char(';')
          write_prop_str(
            out, true, "background-image", "linear-gradient(var(--tw-gradient-position), var(--tw-gradient-stops, var(--tw-gradient-from, transparent) var(--tw-gradient-from-position, 0%), var(--tw-gradient-to, transparent) var(--tw-gradient-to-position, 100%)))",
            imp,
          )
        }
        Some(Radial) =>
          write_prop_str(
            out, w, "background-image", "radial-gradient(var(--tw-gradient-stops, var(--tw-gradient-from, transparent) var(--tw-gradient-from-position, 0%), var(--tw-gradient-to, transparent) var(--tw-gradient-to-position, 100%)))",
            imp,
          )
        Some(RadialCustom(prelude)) => {
          w = write_prop_raw(out, w, "--tw-gradient-position", prelude)
          write_prop_str(
            out, w, "background-image", "radial-gradient(var(--tw-gradient-position), var(--tw-gradient-stops, var(--tw-gradient-from, transparent) var(--tw-gradient-from-position, 0%), var(--tw-gradient-to, transparent) var(--tw-gradient-to-position, 100%)))",
            imp,
          )
        }
        Some(Conic) =>
          write_prop_str(
            out, w, "background-image", "conic-gradient(var(--tw-gradient-stops, var(--tw-gradient-from, transparent) var(--tw-gradient-from-position, 0%), var(--tw-gradient-to, transparent) var(--tw-gradient-to-position, 100%)))",
            imp,
          )
        Some(ConicFrom(a, interp)) => {
          write_sep(out, w)
          out.write_string("--tw-gradient-position: from ")
          Show::output(a, out)
          out.write_string("deg")
          if interp.length() > 0 {
            out.write_char(' ')
            out.write_string(interp)
          }
          out.write_char(';')
          write_prop_str(
            out, true, "background-image", "conic-gradient(var(--tw-gradient-position), var(--tw-gradient-stops, var(--tw-gradient-from, transparent) var(--tw-gradient-from-position, 0%), var(--tw-gradient-to, transparent) var(--tw-gradient-to-position, 100%)))",
            imp,
          )
        }
        None => write_prop_str(out, w, "background-image", "none", imp)
      }
    SetGradientSpec(g) =>
      write_prop_str(out, w, "background-image", g.to_css(), imp)
    SetGradientCss(raw, _) => {
      write_sep(out, w)
      out.write_string("background-image: ")
      match raw.strip_prefix("image:") {
        Some(rest) => out.write_view(rest.trim())
        None => out.write_string(raw)
      }
      out.write_string(imp)
      out.write_char(';')
      true
    }
    SetGradientFrom(c, _) => {
      w = write_prop_raw(
        out,
        w,
        "--tw-gradient-from",
        @tokens.rgba_u32_to_css(c),
      )
      write_prop_raw(
        out, w, "--tw-gradient-stops", "var(--tw-gradient-via-stops, var(--tw-gradient-from) var(--tw-gradient-from-position, 0%), var(--tw-gradient-to, transparent) var(--tw-gradient-to-position, 100%))",
      )
    }
    SetGradientFromTheme(name, a) => {
      write_sep(out, w)
      out.write_string("--tw-gradient-from: ")
      write_theme_color_expr(out, name, a)
      out.write_char(';')
      write_prop_raw(
        out, true, "--tw-gradient-stops", "var(--tw-gradient-via-stops, var(--tw-gradient-from) var(--tw-gradient-from-position, 0%), var(--tw-gradient-to, transparent) var(--tw-gradient-to-position, 100%))",
      )
    }
    SetGradientFromCurrent(_) => {
      w = write_prop_raw(out, w, "--tw-gradient-from", "currentColor")
      write_prop_raw(
        out, w, "--tw-gradient-stops", "var(--tw-gradient-via-stops, var(--tw-gradient-from) var(--tw-gradient-from-position, 0%), var(--tw-gradient-to, transparent) var(--tw-gradient-to-position, 100%))",
      )
    }
    SetGradientVia(c, _) => {
      w = write_prop_raw(
        out,
        w,
        "--tw-gradient-via",
        @tokens.rgba_u32_to_css(c),
      )
      w = write_prop_raw(
        out, w, "--tw-gradient-via-stops", "var(--tw-gradient-from, transparent) var(--tw-gradient-from-position, 0%), var(--tw-gradient-via) var(--tw-gradient-via-position, 50%), var(--tw-gradient-to, transparent) var(--tw-gradient-to-position, 100%)",
      )
      write_prop_raw(
        out, w, "--tw-gradient-stops", "var(--tw-gradient-via-stops)",
      )
    }
    SetGradientViaTheme(name, a) => {
      write_sep(out, w)
      out.write_string("--tw-gradient-via: ")
      write_theme_color_expr(out, name, a)
      out.write_char(';')
      w = write_prop_raw(
        out, true, "--tw-gradient-via-stops", "var(--tw-gradient-from, transparent) var(--tw-gradient-from-position, 0%), var(--tw-gradient-via) var(--tw-gradient-via-position, 50%), var(--tw-gradient-to, transparent) var(--tw-gradient-to-position, 100%)",
      )
      write_prop_raw(
        out, w, "--tw-gradient-stops", "var(--tw-gradient-via-stops)",
      )
    }
    SetGradientViaCurrent(_) => {
      w = write_prop_raw(out, w, "--tw-gradient-via", "currentColor")
      w = write_prop_raw(
        out, w, "--tw-gradient-via-stops", "var(--tw-gradient-from, transparent) var(--tw-gradient-from-position, 0%), var(--tw-gradient-via) var(--tw-gradient-via-position, 50%), var(--tw-gradient-to, transparent) var(--tw-gradient-to-position, 100%)",
      )
      write_prop_raw(
        out, w, "--tw-gradient-stops", "var(--tw-gradient-via-stops)",
      )
    }
    SetGradientTo(c, _) => {
      w = write_prop_raw(out, w, "--tw-gradient-to", @tokens.rgba_u32_to_css(c))
      write_prop_raw(
        out, w, "--tw-gradient-stops", "var(--tw-gradient-via-stops, var(--tw-gradient-from, transparent) var(--tw-gradient-from-position, 0%), var(--tw-gradient-to) var(--tw-gradient-to-position, 100%))",
      )
    }
    SetGradientToTheme(name, a) => {
      write_sep(out, w)
      out.write_string("--tw-gradient-to: ")
      write_theme_color_expr(out, name, a)
      out.write_char(';')
      write_prop_raw(
        out, true, "--tw-gradient-stops", "var(--tw-gradient-via-stops, var(--tw-gradient-from, transparent) var(--tw-gradient-from-position, 0%), var(--tw-gradient-to) var(--tw-gradient-to-position, 100%))",
      )
    }
    SetGradientToCurrent(_) => {
      w = write_prop_raw(out, w, "--tw-gradient-to", "currentColor")
      write_prop_raw(
        out, w, "--tw-gradient-stops", "var(--tw-gradient-via-stops, var(--tw-gradient-from, transparent) var(--tw-gradient-from-position, 0%), var(--tw-gradient-to) var(--tw-gradient-to-position, 100%))",
      )
    }
    SetGradientFromPos(p) =>
      write_prop_f64(out, w, "--tw-gradient-from-position", p * 100.0, "%", "")
    SetGradientViaPos(p) =>
      write_prop_f64(out, w, "--tw-gradient-via-position", p * 100.0, "%", "")
    SetGradientToPos(p) =>
      write_prop_f64(out, w, "--tw-gradient-to-position", p * 100.0, "%", "")
    SetTextShadow(ts) => write_prop_str(out, w, "text-shadow", ts, imp)
    SetTextShadowColor(c) => write_prop_raw(out, w, "--tw-text-shadow-color", c)
    SetTextShadowColorTheme(name, a) =>
      write_prop_theme_color(out, w, "--tw-text-shadow-color", name, a, "")
    SetMaskImage(m) => write_prop_str(out, w, "mask-image", m, imp)
    SetDropShadow(ds) =>
      if ds == "none" {
        w = write_prop_raw(out, w, "--tw-drop-shadow", " ")
        write_prop_str(out, w, "filter", TW_FILTER_CHAIN, imp)
      } else {
        write_sep(out, w)
        out.write_string("--tw-drop-shadow: drop-shadow(")
        out.write_string(ds)
        out.write_string(");")
        write_prop_str(out, true, "filter", TW_FILTER_CHAIN, imp)
      }
    SetDropShadowColor(c) => write_prop_raw(out, w, "--tw-drop-shadow-color", c)
    SetDropShadowColorTheme(name, a) =>
      write_prop_theme_color(out, w, "--tw-drop-shadow-color", name, a, "")
    SetBackdropBlur(r) =>
      if r <= 0.0 {
        w = write_prop_raw(out, w, "--tw-backdrop-blur", " ")
        write_prop_str(out, w, "backdrop-filter", "none", imp)
      } else {
        write_sep(out, w)
        out.write_string("--tw-backdrop-blur: blur(")
        Show::output(r, out)
        out.write_string("px);")
        write_prop_str(
          out,
          true,
          "backdrop-filter",
          TW_BACKDROP_FILTER_CHAIN,
          imp,
        )
      }
    SetBackdropBrightness(v) => {
      write_sep(out, w)
      out.write_string("--tw-backdrop-brightness: brightness(")
      Show::output(v, out)
      out.write_string(");")
      write_prop_str(
        out,
        true,
        "backdrop-filter",
        TW_BACKDROP_FILTER_CHAIN,
        imp,
      )
    }
    SetBackdropContrast(v) => {
      write_sep(out, w)
      out.write_string("--tw-backdrop-contrast: contrast(")
      Show::output(v, out)
      out.write_string(");")
      write_prop_str(
        out,
        true,
        "backdrop-filter",
        TW_BACKDROP_FILTER_CHAIN,
        imp,
      )
    }
    SetBackdropGrayscale(v) => {
      write_sep(out, w)
      out.write_string("--tw-backdrop-grayscale: grayscale(")
      Show::output(v, out)
      out.write_string(");")
      write_prop_str(
        out,
        true,
        "backdrop-filter",
        TW_BACKDROP_FILTER_CHAIN,
        imp,
      )
    }
    SetBackdropHueRotate(v) => {
      write_sep(out, w)
      out.write_string("--tw-backdrop-hue-rotate: hue-rotate(")
      Show::output(v, out)
      out.write_string("deg);")
      write_prop_str(
        out,
        true,
        "backdrop-filter",
        TW_BACKDROP_FILTER_CHAIN,
        imp,
      )
    }
    SetBackdropInvert(v) => {
      write_sep(out, w)
      out.write_string("--tw-backdrop-invert: invert(")
      Show::output(v, out)
      out.write_string(");")
      write_prop_str(
        out,
        true,
        "backdrop-filter",
        TW_BACKDROP_FILTER_CHAIN,
        imp,
      )
    }
    SetBackdropOpacity(v) => {
      write_sep(out, w)
      out.write_string("--tw-backdrop-opacity: opacity(")
      Show::output(v, out)
      out.write_string(");")
      write_prop_str(
        out,
        true,
        "backdrop-filter",
        TW_BACKDROP_FILTER_CHAIN,
        imp,
      )
    }
    SetBackdropSaturate(v) => {
      write_sep(out, w)
      out.write_string("--tw-backdrop-saturate: saturate(")
      Show::output(v, out)
      out.write_string(");")
      write_prop_str(
        out,
        true,
        "backdrop-filter",
        TW_BACKDROP_FILTER_CHAIN,
        imp,
      )
    }
    SetBackdropSepia(v) => {
      write_sep(out, w)
      out.write_string("--tw-backdrop-sepia: sepia(")
      Show::output(v, out)
      out.write_string(");")
      write_prop_str(
        out,
        true,
        "backdrop-filter",
        TW_BACKDROP_FILTER_CHAIN,
        imp,
      )
    }
    SetBlur(r) =>
      if r <= 0.0 {
        w = write_prop_raw(out, w, "--tw-blur", " ")
        write_prop_str(out, w, "filter", "none", imp)
      } else {
        write_sep(out, w)
        out.write_string("--tw-blur: blur(")
        Show::output(r, out)
        out.write_string("px);")
        write_prop_str(out, true, "filter", TW_FILTER_CHAIN, imp)
      }
    SetFilterBrightness(v) => {
      write_sep(out, w)
      out.write_string("--tw-brightness: brightness(")
      Show::output(v, out)
      out.write_string(");")
      write_prop_str(out, true, "filter", TW_FILTER_CHAIN, imp)
    }
    SetFilterContrast(v) => {
      write_sep(out, w)
      out.write_string("--tw-contrast: contrast(")
      Show::output(v, out)
      out.write_string(");")
      write_prop_str(out, true, "filter", TW_FILTER_CHAIN, imp)
    }
    SetFilterGrayscale(v) => {
      write_sep(out, w)
      out.write_string("--tw-grayscale: grayscale(")
      Show::output(v, out)
      out.write_string(");")
      write_prop_str(out, true, "filter", TW_FILTER_CHAIN, imp)
    }
    SetFilterSaturate(v) => {
      write_sep(out, w)
      out.write_string("--tw-saturate: saturate(")
      Show::output(v, out)
      out.write_string(");")
      write_prop_str(out, true, "filter", TW_FILTER_CHAIN, imp)
    }
    SetFilterSepia(v) => {
      write_sep(out, w)
      out.write_string("--tw-sepia: sepia(")
      Show::output(v, out)
      out.write_string(");")
      write_prop_str(out, true, "filter", TW_FILTER_CHAIN, imp)
    }
    SetFilterHueRotate(v) => {
      write_sep(out, w)
      out.write_string("--tw-hue-rotate: hue-rotate(")
      Show::output(v, out)
      out.write_string("deg);")
      write_prop_str(out, true, "filter", TW_FILTER_CHAIN, imp)
    }
    SetFilterInvert(v) => {
      write_sep(out, w)
      out.write_string("--tw-invert: invert(")
      Show::output(v, out)
      out.write_string(");")
      write_prop_str(out, true, "filter", TW_FILTER_CHAIN, imp)
    }
    SetCursor(c) => write_prop_str(out, w, "cursor", c.name(), imp)
    SetPointerEvents(pe) =>
      write_prop_str(out, w, "pointer-events", pe.name(), imp)
    SetUserSelect(us) => {
      let kw = match us {
        Some(true) => "text"
        Some(false) => "none"
        None => "auto"
      }
      write_prop_str(out, w, "user-select", kw, imp)
    }
    SetUserSelectMode(mode) =>
      write_prop_str(out, w, "user-select", mode.name(), imp)
    SetTransformOp(op) =>
      match op {
        TranslateX(v) => {
          w = write_prop_f64(out, w, "--tw-translate-x", v, "px", "")
          write_prop_str(
            out, w, "translate", "var(--tw-translate-x, 0) var(--tw-translate-y, 0)",
            imp,
          )
        }
        TranslateY(v) => {
          w = write_prop_f64(out, w, "--tw-translate-y", v, "px", "")
          write_prop_str(
            out, w, "translate", "var(--tw-translate-x, 0) var(--tw-translate-y, 0)",
            imp,
          )
        }
        TranslateZ(v) => {
          w = write_prop_f64(out, w, "--tw-translate-z", v, "px", "")
          write_prop_str(
            out, w, "translate", "var(--tw-translate-x, 0) var(--tw-translate-y, 0) var(--tw-translate-z, 0)",
            imp,
          )
        }
        TranslateXPercent(pct) => {
          w = write_prop_f64(out, w, "--tw-translate-x", pct, "%", "")
          write_prop_str(
            out, w, "translate", "var(--tw-translate-x, 0) var(--tw-translate-y, 0)",
            imp,
          )
        }
        TranslateYPercent(pct) => {
          w = write_prop_f64(out, w, "--tw-translate-y", pct, "%", "")
          write_prop_str(
            out, w, "translate", "var(--tw-translate-x, 0) var(--tw-translate-y, 0)",
            imp,
          )
        }
        ScaleX(s) => {
          w = write_prop_f64(out, w, "--tw-scale-x", s * 100.0, "%", "")
          write_prop_str(
            out, w, "scale", "var(--tw-scale-x, 1) var(--tw-scale-y, 1)", imp,
          )
        }
        ScaleY(s) => {
          w = write_prop_f64(out, w, "--tw-scale-y", s * 100.0, "%", "")
          write_prop_str(
            out, w, "scale", "var(--tw-scale-x, 1) var(--tw-scale-y, 1)", imp,
          )
        }
        ScaleZ(s) => {
          w = write_prop_f64(out, w, "--tw-scale-z", s * 100.0, "%", "")
          write_prop_str(
            out, w, "scale", "var(--tw-scale-x, 1) var(--tw-scale-y, 1) var(--tw-scale-z, 1)",
            imp,
          )
        }
        RotateDeg(a) => write_prop_f64(out, w, "rotate", a, "deg", imp)
        RotateX(a) => {
          write_sep(out, w)
          out.write_string("--tw-rotate-x: rotateX(")
          Show::output(a, out)
          out.write_string("deg);")
          write_prop_str(
            out, true, "transform", "var(--tw-rotate-x, ) var(--tw-rotate-y, ) var(--tw-rotate-z, ) var(--tw-skew-x, ) var(--tw-skew-y, )",
            imp,
          )
        }
        RotateY(a) => {
          write_sep(out, w)
          out.write_string("--tw-rotate-y: rotateY(")
          Show::output(a, out)
          out.write_string("deg);")
          write_prop_str(
            out, true, "transform", "var(--tw-rotate-x, ) var(--tw-rotate-y, ) var(--tw-rotate-z, ) var(--tw-skew-x, ) var(--tw-skew-y, )",
            imp,
          )
        }
        RotateZ(a) => {
          write_sep(out, w)
          out.write_string("--tw-rotate-z: rotateZ(")
          Show::output(a, out)
          out.write_string("deg);")
          write_prop_str(
            out, true, "transform", "var(--tw-rotate-x, ) var(--tw-rotate-y, ) var(--tw-rotate-z, ) var(--tw-skew-x, ) var(--tw-skew-y, )",
            imp,
          )
        }
        SkewX(a) => {
          write_sep(out, w)
          out.write_string("--tw-skew-x: skewX(")
          Show::output(a, out)
          out.write_string("deg);")
          write_prop_str(
            out, true, "transform", "var(--tw-rotate-x, ) var(--tw-rotate-y, ) var(--tw-rotate-z, ) var(--tw-skew-x, ) var(--tw-skew-y, )",
            imp,
          )
        }
        SkewY(a) => {
          write_sep(out, w)
          out.write_string("--tw-skew-y: skewY(")
          Show::output(a, out)
          out.write_string("deg);")
          write_prop_str(
            out, true, "transform", "var(--tw-rotate-x, ) var(--tw-rotate-y, ) var(--tw-rotate-z, ) var(--tw-skew-x, ) var(--tw-skew-y, )",
            imp,
          )
        }
        Perspective(p) => write_prop_f64(out, w, "perspective", p, "px", imp)
      }
    SetTransformOrigin(orig) =>
      write_prop_str(out, w, "transform-origin", orig, imp)
    SetTransformNone => write_prop_str(out, w, "transform", "none", imp)
    SetTransition(_, del, Some((stiffness, damping, mass))) => {
      // `ease-spring-*`: the token's physics become a sampled `linear()`
      // easing that runs for the spring's own settle time.
      let tf = @tokens.spring_linear_easing_css(stiffness, damping, mass)
      let dur = @tokens.spring_settle_ms(stiffness, damping, mass).round()
      w = write_prop_raw(out, w, "--tw-ease", tf)
      w = write_prop_f64(out, w, "--tw-duration", dur, "ms", "")
      w = write_prop_str(out, w, "transition-timing-function", tf, imp)
      w = write_prop_f64(out, w, "transition-duration", dur, "ms", imp)
      if del > 0.0 {
        w = write_prop_f64(out, w, "transition-delay", del, "ms", imp)
      }
      w
    }
    SetTransition(dur, del, None) =>
      if dur == 0.0 && del == 0.0 {
        w
      } else if del > 0.0 {
        w = write_prop_str(
          out, w, "transition-timing-function", "var(--tw-ease, cubic-bezier(0.4, 0, 0.2, 1))",
          imp,
        )
        write_sep(out, w)
        out.write_string("transition-duration: var(--tw-duration, ")
        Show::output(dur, out)
        out.write_string("ms)")
        out.write_string(imp)
        out.write_char(';')
        write_prop_f64(out, true, "transition-delay", del, "ms", imp)
      } else {
        w = write_prop_str(
          out, w, "transition-timing-function", "var(--tw-ease, cubic-bezier(0.4, 0, 0.2, 1))",
          imp,
        )
        write_sep(out, w)
        out.write_string("transition-duration: var(--tw-duration, ")
        Show::output(dur, out)
        out.write_string("ms)")
        out.write_string(imp)
        out.write_char(';')
        true
      }
    SetTransitionProperty(prop) =>
      write_prop_str(out, w, "transition-property", prop, imp)
    SetTransitionDuration(dur) => {
      w = write_prop_f64(out, w, "--tw-duration", dur, "ms", "")
      write_prop_f64(out, w, "transition-duration", dur, "ms", imp)
    }
    SetTransitionDelay(del) =>
      write_prop_f64(out, w, "transition-delay", del, "ms", imp)
    SetTransitionTiming(tf) => {
      w = write_prop_raw(out, w, "--tw-ease", tf)
      write_prop_str(out, w, "transition-timing-function", tf, imp)
    }
    SetAnimation(anim) => write_prop_str(out, w, "animation", anim, imp)
    SetFill(v) => write_prop_str(out, w, "fill", v, imp)
    SetFillTheme(name, a) =>
      write_prop_theme_color(out, w, "fill", name, a, imp)
    SetStroke(v) => write_prop_str(out, w, "stroke", v, imp)
    SetStrokeTheme(name, a) =>
      write_prop_theme_color(out, w, "stroke", name, a, imp)
    SetStrokeWidth(v) => write_prop_str(out, w, "stroke-width", v, imp)
    SetObjectFit(v) => write_prop_str(out, w, "object-fit", v, imp)
    SetObjectPosition(v) => write_prop_str(out, w, "object-position", v, imp)
    SetMixBlendMode(v) => write_prop_str(out, w, "mix-blend-mode", v, imp)
    SetIsolation(v) => write_prop_str(out, w, "isolation", v, imp)
    SetAccentColor(v) => write_prop_str(out, w, "accent-color", v, imp)
    SetAccentColorTheme(name, a) =>
      write_prop_theme_color(out, w, "accent-color", name, a, imp)
    SetCaretColor(v) => write_prop_str(out, w, "caret-color", v, imp)
    SetCaretColorTheme(name, a) =>
      write_prop_theme_color(out, w, "caret-color", name, a, imp)
    SetAppearance(v) => write_prop_str(out, w, "appearance", v, imp)
    SetResize(v) => write_prop_str(out, w, "resize", v, imp)
    SetWillChange(v) => write_prop_str(out, w, "will-change", v, imp)
    SetCssProp(k, v) => write_prop_str(out, w, k, v, imp)
    SetSpaceX(l) => {
      let lv = l.to_css()
      w = write_prop_raw(out, w, "--tw-space-x-reverse", "0")
      write_sep(out, w)
      out.write_string("margin-inline-start: calc(")
      out.write_string(lv)
      out.write_string(" * var(--tw-space-x-reverse))")
      out.write_string(imp)
      out.write_string("; margin-inline-end: calc(")
      out.write_string(lv)
      out.write_string(" * calc(1 - var(--tw-space-x-reverse)))")
      out.write_string(imp)
      out.write_char(';')
      true
    }
    SetSpaceY(l) => {
      let lv = l.to_css()
      w = write_prop_raw(out, w, "--tw-space-y-reverse", "0")
      write_sep(out, w)
      out.write_string("margin-block-start: calc(")
      out.write_string(lv)
      out.write_string(" * var(--tw-space-y-reverse))")
      out.write_string(imp)
      out.write_string("; margin-block-end: calc(")
      out.write_string(lv)
      out.write_string(" * calc(1 - var(--tw-space-y-reverse)))")
      out.write_string(imp)
      out.write_char(';')
      true
    }
    SetSpaceReverse(rx, ry) => {
      if rx {
        w = write_prop_raw(out, w, "--tw-space-x-reverse", "1")
      }
      if ry {
        w = write_prop_raw(out, w, "--tw-space-y-reverse", "1")
      }
      w
    }
    SetDivideX(dw) => {
      w = write_prop_raw(out, w, "--tw-divide-x-reverse", "0")
      w = write_prop_str(
        out, w, "border-inline-style", "var(--tw-border-style, solid)", imp,
      )
      write_sep(out, w)
      out.write_string("border-inline-start-width: calc(")
      Show::output(dw, out)
      out.write_string("px * var(--tw-divide-x-reverse))")
      out.write_string(imp)
      out.write_string("; border-inline-end-width: calc(")
      Show::output(dw, out)
      out.write_string("px * calc(1 - var(--tw-divide-x-reverse)))")
      out.write_string(imp)
      out.write_char(';')
      true
    }
    SetDivideY(dw) => {
      w = write_prop_raw(out, w, "--tw-divide-y-reverse", "0")
      w = write_prop_str(
        out, w, "border-top-style", "var(--tw-border-style, solid)", imp,
      )
      w = write_prop_str(
        out, w, "border-bottom-style", "var(--tw-border-style, solid)", imp,
      )
      write_sep(out, w)
      out.write_string("border-top-width: calc(")
      Show::output(dw, out)
      out.write_string("px * var(--tw-divide-y-reverse))")
      out.write_string(imp)
      out.write_string("; border-bottom-width: calc(")
      Show::output(dw, out)
      out.write_string("px * calc(1 - var(--tw-divide-y-reverse)))")
      out.write_string(imp)
      out.write_char(';')
      true
    }
    SetDivideColor(c) =>
      write_prop_str(out, w, "border-color", @tokens.rgba_u32_to_css(c), imp)
    SetDivideColorTheme(name, a) =>
      write_prop_theme_color(out, w, "border-color", name, a, imp)
    SetDivideStyle(st) => {
      w = write_prop_raw(out, w, "--tw-border-style", st.name())
      write_prop_str(out, w, "border-style", st.name(), imp)
    }
    SetDivideReverse(rx, ry) => {
      if rx {
        w = write_prop_raw(out, w, "--tw-divide-x-reverse", "1")
      }
      if ry {
        w = write_prop_raw(out, w, "--tw-divide-y-reverse", "1")
      }
      w
    }
    SetContainer(cname) =>
      if cname.length() > 0 {
        w = write_prop_str(out, w, "container-type", "inline-size", imp)
        write_prop_str(out, w, "container-name", cname, imp)
      } else {
        write_prop_str(out, w, "container-type", "inline-size", imp)
      }
  }
}
