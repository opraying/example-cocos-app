/// - **Overlay**: builder-values — Visual, border, logical radius, shadow/inset-shadow, ring/inset-ring, gradient, filter, SVG, cursor, transition, animation, and misc utility parsers.

///|
fn parse_stop_pct(v : StringView) -> Double {
  match v.strip_suffix("%") {
    Some(p) => {
      let n = parse_bare_nonneg_num(p)
      if !n.is_nan() {
        (n / 100.0).clamp(min=0.0, max=1.0)
      } else {
        f64_nan
      }
    }
    None => f64_nan
  }
}

///|
priv enum ParsedCssColor {
  CssLiteral(String)
  CssTheme(String, Double)
}

///|
fn parse_css_color_or_theme(
  design : DesignSystemSpec,
  v : StringView,
) -> ParsedCssColor? {
  match parse_color_token(design, v) {
    Some(Static(c)) => Some(CssLiteral(@tokens.rgba_u32_to_css(c)))
    Some(Current(_)) => Some(CssLiteral("currentColor"))
    Some(Theme(name, a)) => Some(CssTheme(name, a))
    Some(CssVar(var_name, a)) =>
      Some(CssLiteral(css_var_color_expr(var_name, a)))
    None => None
  }
}

///|
fn parse_duration_ms(vs : StringView) -> Double {
  let ms = parse_bare_nonneg_num(vs)
  if !ms.is_nan() {
    return ms
  }
  match unwrap_bracket(vs) {
    Some(raw) => {
      let t = raw.trim()
      match t.strip_suffix("ms") {
        Some(n) => parse_double_nan(n)
        None =>
          match t.strip_suffix("s") {
            Some(n) => {
              let sec = parse_double_nan(n)
              if !sec.is_nan() {
                sec * 1000.0
              } else {
                f64_nan
              }
            }
            None => parse_double_nan(t)
          }
      }
    }
    None => f64_nan
  }
}

///|
let border_prefix_table : ReadOnlyArray[(String, BorderSideMask)] = [
  ("border-x-", Horizontal),
  ("border-y-", Vertical),
  ("border-t-", Top),
  ("border-r-", Right),
  ("border-b-", Bottom),
  ("border-l-", Left),
  ("border-s-", Start),
  ("border-e-", End),
  ("border-", All),
]

///|
let rounded_prefix_table : ReadOnlyArray[(String, CornerMask)] = [
  ("rounded-tl-", TopLeft),
  ("rounded-tr-", TopRight),
  ("rounded-br-", BottomRight),
  ("rounded-bl-", BottomLeft),
  ("rounded-ss-", StartStart),
  ("rounded-se-", StartEnd),
  ("rounded-es-", EndStart),
  ("rounded-ee-", EndEnd),
  ("rounded-t-", Top),
  ("rounded-r-", Right),
  ("rounded-b-", Bottom),
  ("rounded-l-", Left),
  ("rounded-s-", Start),
  ("rounded-e-", End),
  ("rounded-", All),
]

///|
fn parse_gradient_stop_into(
  design : DesignSystemSpec,
  vs : StringView,
  slot : Int32,
  out : Array[TwDecl],
) -> Bool {
  let p = parse_stop_pct(vs)
  if !p.is_nan() {
    out.push(
      if slot == 0 {
        SetGradientFromPos(p)
      } else if slot == 1 {
        SetGradientViaPos(p)
      } else {
        SetGradientToPos(p)
      },
    )
    return true
  }
  match parse_color_token(design, vs) {
    Some(Static(c)) => {
      out.push(
        if slot == 0 {
          SetGradientFrom(c, None)
        } else if slot == 1 {
          SetGradientVia(c, None)
        } else {
          SetGradientTo(c, None)
        },
      )
      true
    }
    Some(Theme(name, a)) => {
      out.push(
        if slot == 0 {
          SetGradientFromTheme(name, a)
        } else if slot == 1 {
          SetGradientViaTheme(name, a)
        } else {
          SetGradientToTheme(name, a)
        },
      )
      true
    }
    Some(Current(a)) => {
      out.push(
        if slot == 0 {
          SetGradientFromCurrent(a)
        } else if slot == 1 {
          SetGradientViaCurrent(a)
        } else {
          SetGradientToCurrent(a)
        },
      )
      true
    }
    Some(CssVar(var_name, a)) => {
      let prop = if slot == 0 {
        "--tw-gradient-from"
      } else if slot == 1 {
        "--tw-gradient-via"
      } else {
        "--tw-gradient-to"
      }
      out.push(SetCssProp(prop, css_var_color_expr(var_name, a)))
      true
    }
    None => false
  }
}

///|
fn adjust_shadow_layers(
  layers : Array[BoxShadowSpec],
  alpha_opt : Double?,
) -> Array[BoxShadowSpec] {
  match alpha_opt {
    Some(a) =>
      layers.map(fn(l) {
        { ..l, color: @tokens.rgba_u32_with_alpha(l.color, a), }
      })
    None => layers.copy()
  }
}

///|
fn parse_blur_px(vs : StringView) -> Double {
  match @tokens.blur_px(vs) {
    Some(r) => r
    None =>
      match unwrap_bracket(vs) {
        Some(raw) => parse_css_length_px(raw)
        None => f64_nan
      }
  }
}

///|
fn parse_ring_utility_into(
  design : DesignSystemSpec,
  vs : StringView,
  is_inset : Bool,
  out : Array[TwDecl],
) -> Bool {
  match parse_bare_nonneg_int(vs) {
    Some(n) => {
      out.push(
        if is_inset {
          SetInsetRingWidth(n.to_double())
        } else {
          SetRingWidth(n.to_double())
        },
      )
      return true
    }
    None => ()
  }
  match unwrap_bracket(vs) {
    Some(raw) if !starts_with(raw, "#") && !starts_with(raw, "rgb") => {
      let w = parse_css_length_px(strip_hint(raw, "length"))
      if !w.is_nan() {
        out.push(if is_inset { SetInsetRingWidth(w) } else { SetRingWidth(w) })
        return true
      }
    }
    _ => ()
  }
  match parse_color_token(design, vs) {
    Some(Static(c)) => {
      out.push(if is_inset { SetInsetRingColor(c) } else { SetRingColor(c) })
      true
    }
    Some(Current(a)) => {
      out.push(
        if is_inset {
          SetInsetRingCurrent(a)
        } else {
          SetRingCurrent(a)
        },
      )
      true
    }
    Some(Theme(name, a)) => {
      out.push(
        if is_inset {
          SetInsetRingTheme(name, a)
        } else {
          SetRingTheme(name, a)
        },
      )
      true
    }
    Some(CssVar(var_name, a)) => {
      out.push(
        SetCssProp(
          if is_inset {
            "--tw-inset-ring-color"
          } else {
            "--tw-ring-color"
          },
          css_var_color_expr(var_name, a),
        ),
      )
      true
    }
    None => false
  }
}

///|
priv enum PctFilterKind {
  Brightness
  Contrast
  Grayscale
  Invert
  Saturate
  Sepia
}

///|
/// Pure-static table: `(prefix, kind, clamp_01)`.
let pct_filter_table : ReadOnlyArray[(String, PctFilterKind, Bool)] = [
  ("brightness-", Brightness, false),
  ("contrast-", Contrast, false),
  ("grayscale-", Grayscale, true),
  ("invert-", Invert, true),
  ("saturate-", Saturate, false),
  ("sepia-", Sepia, true),
]

///|
/// Sorted keyword table shared by `origin-*` and `perspective-origin-*`.
let origin_keyword_table : ReadOnlyArray[(String, String)] = [
  ("bottom", "bottom"),
  ("bottom-left", "bottom left"),
  ("bottom-right", "bottom right"),
  ("center", "center"),
  ("left", "left"),
  ("right", "right"),
  ("top", "top"),
  ("top-left", "top left"),
  ("top-right", "top right"),
]

///|
priv enum ObjectKeyword {
  Fit(String)
  Pos(String)
}

///|
let object_keyword_table : ReadOnlyArray[(String, ObjectKeyword)] = [
  ("bottom", Pos("bottom")),
  ("bottom-left", Pos("left bottom")),
  ("bottom-right", Pos("right bottom")),
  ("center", Pos("center")),
  ("contain", Fit("contain")),
  ("cover", Fit("cover")),
  ("fill", Fit("fill")),
  ("left", Pos("left")),
  ("left-bottom", Pos("left bottom")),
  ("left-top", Pos("left top")),
  ("none", Fit("none")),
  ("right", Pos("right")),
  ("right-bottom", Pos("right bottom")),
  ("right-top", Pos("right top")),
  ("scale-down", Fit("scale-down")),
  ("top", Pos("top")),
  ("top-left", Pos("left top")),
  ("top-right", Pos("right top")),
]

///|
let will_change_table : ReadOnlyArray[(String, String)] = [
  ("auto", "auto"),
  ("contents", "contents"),
  ("scroll", "scroll-position"),
  ("transform", "transform"),
]

///|
fn parse_visual_effects_utility(
  design : DesignSystemSpec,
  u : StringView,
  out : Array[TwDecl],
) -> Bool {
  if u.length() < 2 {
    return false
  }
  let c0 = u.unsafe_get(0)
  for i in 0..<pct_filter_table.length() {
    let (pre, kind, clamp01) = pct_filter_table[i]
    if pre.unsafe_get(0) == c0 && u.has_prefix(pre) {
      let vs = u.clamped_view(start=pre.length())
      let n = parse_bare_nonneg_num(vs)
      return if !n.is_nan() {
        let ratio = n / 100.0
        let v = if clamp01 { ratio.clamp(min=0.0, max=1.0) } else { ratio }
        out.push(
          match kind {
            Brightness => SetFilterBrightness(v)
            Contrast => SetFilterContrast(v)
            Grayscale => SetFilterGrayscale(v)
            Invert => SetFilterInvert(v)
            Saturate => SetFilterSaturate(v)
            Sepia => SetFilterSepia(v)
          },
        )
        true
      } else {
        false
      }
    }
  }
  match c0 {
    // 'b' -> bg-*, border-*, backdrop-blur-*, blur-*
    98 =>
      if u.strip_prefix("bg-linear-") is Some(vs) {
        let d = parse_angle_deg(vs, false)
        if !d.is_nan() {
          out.push(SetGradientKind(Some(GradientKindSpec::Linear(d))))
          true
        } else {
          false
        }
      } else if u.strip_prefix("bg-conic-") is Some(vs) {
        if !parse_angle_deg(vs, false).is_nan() {
          out.push(SetGradientKind(Some(GradientKindSpec::Conic)))
          true
        } else {
          false
        }
      } else if u.strip_prefix("bg-") is Some(vs) {
        match parse_color_token(design, vs) {
          Some(Static(c)) => {
            out.push(SetBgColor(c))
            true
          }
          Some(Current(a)) => {
            out.push(SetBgCurrent(a))
            true
          }
          Some(Theme(name, a)) => {
            out.push(SetBgTheme(name, a))
            true
          }
          Some(CssVar(var_name, a)) => {
            out.push(
              SetCssProp("background-color", css_var_color_expr(var_name, a)),
            )
            true
          }
          None =>
            match unwrap_bracket(vs) {
              Some(raw) =>
                match @tokens.parse_css_gradient_with_deps(raw, design~) {
                  Some((spec, uses_theme, uses_current)) => {
                    if !uses_theme && !uses_current {
                      out.push(SetGradientSpec(spec))
                    } else {
                      let mut gdeps = 0U
                      if uses_theme {
                        gdeps = gdeps | TW_DEP_DARK | TW_DEP_THEME
                      }
                      if uses_current {
                        gdeps = gdeps | TW_DEP_CURRENT_COLOR
                      }
                      out.push(SetGradientCss(raw, gdeps))
                    }
                    true
                  }
                  None => false
                }
              None => false
            }
        }
      } else if starts_with(u, "border-") {
        let bidx = match_prefix_table_idx(border_prefix_table, u)
        if bidx >= 0 {
          let (pre, side) = border_prefix_table[bidx]
          parse_border_utility_into(
            design,
            side,
            u.clamped_view(start=pre.length()),
            out,
          )
        } else {
          false
        }
      } else if u.strip_prefix("backdrop-blur-") is Some(vs) {
        let r = parse_blur_px(vs)
        if !r.is_nan() {
          out.push(SetBackdropBlur(r))
          true
        } else {
          false
        }
      } else if u.strip_prefix("blur-") is Some(vs) {
        let r = parse_blur_px(vs)
        if !r.is_nan() {
          out.push(SetBlur(r))
          true
        } else {
          false
        }
      } else {
        false
      }
    // 'f' -> from-*, fill-*
    102 =>
      if u.strip_prefix("from-") is Some(vs) {
        parse_gradient_stop_into(design, vs, 0, out)
      } else if u.strip_prefix("fill-") is Some(vs) {
        if vs == "none" {
          out.push(SetFill("none"))
          true
        } else {
          match parse_css_color_or_theme(design, vs) {
            Some(CssLiteral(c)) => {
              out.push(SetFill(c))
              true
            }
            Some(CssTheme(name, a)) => {
              out.push(SetFillTheme(name, a))
              true
            }
            None => false
          }
        }
      } else {
        false
      }
    // 'v' -> via-*
    118 =>
      match u.strip_prefix("via-") {
        Some(vs) => parse_gradient_stop_into(design, vs, 1, out)
        None => false
      }
    // 't' -> to-*
    116 =>
      match u.strip_prefix("to-") {
        Some(vs) => parse_gradient_stop_into(design, vs, 2, out)
        None => false
      }
    // 'r' -> rounded-*, ring-*
    114 =>
      if starts_with(u, "rounded-") {
        let ridx = match_prefix_table_idx(rounded_prefix_table, u)
        if ridx >= 0 {
          let (pre, mask) = rounded_prefix_table[ridx]
          let r = parse_radius_px(design, u.clamped_view(start=pre.length()))
          if !r.is_nan() {
            out.push(SetCornerRadius(mask, r))
            true
          } else {
            false
          }
        } else {
          false
        }
      } else if u.strip_prefix("ring-offset-") is Some(vs) {
        match parse_bare_nonneg_int(vs) {
          Some(n) => {
            out.push(SetRingOffset(n.to_double()))
            return true
          }
          None => ()
        }
        match parse_color_token(design, vs) {
          Some(Static(c)) => {
            out.push(SetRingOffsetColor(c))
            true
          }
          Some(Theme(name, a)) => {
            out.push(SetRingOffsetColorTheme(name, a))
            true
          }
          _ => false
        }
      } else if u.strip_prefix("ring-") is Some(vs) {
        parse_ring_utility_into(design, vs, false, out)
      } else {
        false
      }
    // 'i' -> inset-ring-*, inset-shadow-*
    105 =>
      if u.strip_prefix("inset-ring-") is Some(vs) {
        parse_ring_utility_into(design, vs, true, out)
      } else if u.strip_prefix("inset-shadow-") is Some(vs) {
        let (base, alpha_opt) = match vs.split_once("/") {
          Some((b, m)) => {
            let a = parse_alpha_modifier(m)
            (b, if !a.is_nan() { Some(a) } else { None })
          }
          None => (vs, None)
        }
        match @tokens.inset_shadow_spec(base) {
          Some(layers) => {
            out.push(SetInsetShadow(adjust_shadow_layers(layers, alpha_opt)))
            return true
          }
          None => ()
        }
        match parse_color_token(design, vs) {
          Some(Static(c)) => {
            out.push(SetInsetShadowColor(c))
            true
          }
          Some(Theme(name, a)) => {
            out.push(SetInsetShadowColorTheme(name, a))
            true
          }
          _ => false
        }
      } else {
        false
      }
    // 'o' -> outline-*, opacity-*, origin-*, object-*
    111 =>
      if u.strip_prefix("outline-") is Some(vs) {
        let w = parse_bare_nonneg_num(vs)
        if !w.is_nan() {
          out.push(SetOutlineWidth(w))
          return true
        }
        match unwrap_bracket(vs) {
          Some(raw) if !starts_with(raw, "#") &&
            !starts_with(raw, "rgb") &&
            !starts_with(raw, "hsl") &&
            !starts_with(raw, "oklch") &&
            !starts_with(raw, "var(") &&
            !starts_with(raw, "color:") => {
            let bw = parse_css_length_px(strip_hint_view(raw, "length"))
            if !bw.is_nan() && bw >= 0.0 {
              out.push(SetOutlineWidth(bw))
              return true
            }
          }
          _ => ()
        }
        match parse_color_token(design, vs) {
          Some(Static(c)) => {
            out.push(SetOutlineColor(c))
            true
          }
          Some(Current(a)) => {
            out.push(SetOutlineCurrent(a))
            true
          }
          Some(Theme(name, a)) => {
            out.push(SetOutlineTheme(name, a))
            true
          }
          Some(CssVar(var_name, a)) => {
            out.push(
              SetCssProp("outline-color", css_var_color_expr(var_name, a)),
            )
            true
          }
          None => false
        }
      } else if u.strip_prefix("opacity-") is Some(vs) {
        let n = parse_bare_nonneg_num(vs)
        if !n.is_nan() {
          out.push(SetOpacity((n / 100.0).clamp(min=0.0, max=1.0)))
          true
        } else {
          match unwrap_bracket(vs) {
            Some(raw) => {
              let o = parse_double_nan(raw.trim())
              if !o.is_nan() {
                out.push(SetOpacity(o.clamp(min=0.0, max=1.0)))
                true
              } else {
                false
              }
            }
            None => false
          }
        }
      } else if u.strip_prefix("origin-") is Some(vs) {
        match bsearch_sv_kv(origin_keyword_table, vs) {
          Some(v) => {
            out.push(SetTransformOrigin(v))
            true
          }
          None =>
            match unwrap_bracket(vs) {
              Some(raw) => {
                out.push(SetTransformOrigin(raw))
                true
              }
              None => false
            }
        }
      } else if u.strip_prefix("object-") is Some(vs) {
        match bsearch_sv_kv(object_keyword_table, vs) {
          Some(Fit(v)) => {
            out.push(SetObjectFit(v))
            true
          }
          Some(Pos(v)) => {
            out.push(SetObjectPosition(v))
            true
          }
          None =>
            match unwrap_bracket(vs) {
              Some(raw) => {
                out.push(SetObjectPosition(raw))
                true
              }
              None => false
            }
        }
      } else {
        false
      }
    // 's' -> shadow-*, stroke-*
    115 =>
      if u.strip_prefix("shadow-") is Some(vs) {
        let (base, alpha_opt) = match vs.split_once("/") {
          Some((b, m)) => {
            let a = parse_alpha_modifier(m)
            (b, if !a.is_nan() { Some(a) } else { None })
          }
          None => (vs, None)
        }
        match unwrap_paren_var(base) {
          Some((hint, var_name)) =>
            if hint is None || hint is Some("shadow") {
              match design.resolve_shadow(var_name) {
                Some(layers) => {
                  out.push(SetShadow(adjust_shadow_layers(layers, alpha_opt)))
                  return true
                }
                None => ()
              }
            }
          None => ()
        }
        match design.resolve_shadow(base) {
          Some(layers) => {
            out.push(SetShadow(adjust_shadow_layers(layers, alpha_opt)))
            return true
          }
          None => ()
        }
        match unwrap_bracket(base) {
          Some(raw) =>
            match @tokens.parse_box_shadows(raw) {
              Some(layers) => {
                out.push(SetShadow(layers))
                return true
              }
              None => ()
            }
          None => ()
        }
        match parse_color_token(design, vs) {
          Some(Static(c)) => {
            out.push(SetShadowColor(c))
            true
          }
          Some(Theme(name, a)) => {
            out.push(SetShadowColorTheme(name, a))
            true
          }
          _ => false
        }
      } else if u.strip_prefix("stroke-") is Some(vs) {
        if vs == "none" {
          out.push(SetStroke("none"))
          return true
        }
        if !parse_bare_nonneg_num(vs).is_nan() {
          out.push(SetStrokeWidth(vs.to_owned()))
          return true
        }
        match unwrap_bracket(vs) {
          Some(raw) if starts_with(raw, "length:") ||
            starts_with(raw, "number:") ||
            !parse_css_length_px(raw).is_nan() => {
            out.push(
              SetStrokeWidth(strip_hint(strip_hint(raw, "length"), "number")),
            )
            return true
          }
          _ => ()
        }
        match parse_css_color_or_theme(design, vs) {
          Some(CssLiteral(c)) => {
            out.push(SetStroke(c))
            true
          }
          Some(CssTheme(name, a)) => {
            out.push(SetStrokeTheme(name, a))
            true
          }
          None => false
        }
      } else {
        false
      }
    // 'c' -> cursor-*, caret-*
    99 =>
      if u.strip_prefix("cursor-") is Some(vs) {
        match CursorStyleSpec::parse(vs) {
          Some(c) => {
            out.push(SetCursor(c))
            true
          }
          None => false
        }
      } else if u.strip_prefix("caret-") is Some(vs) {
        match parse_css_color_or_theme(design, vs) {
          Some(CssLiteral(c)) => {
            out.push(SetCaretColor(c))
            true
          }
          Some(CssTheme(name, a)) => {
            out.push(SetCaretColorTheme(name, a))
            true
          }
          None => false
        }
      } else {
        false
      }
    // 'd' -> duration-*, delay-*
    100 =>
      // Numeric / arbitrary values first, then the design system's named
      // duration tokens (`duration-fast`, `duration-normal`, `duration-slow`).
      if u.strip_prefix("duration-") is Some(vs) {
        let ms = parse_duration_ms(vs)
        if !ms.is_nan() {
          out.push(SetTransitionDuration(ms))
          true
        } else {
          match design.tokens.durations.get(vs.to_owned()) {
            Some(ms2) => {
              out.push(SetTransitionDuration(ms2))
              true
            }
            None => false
          }
        }
      } else if u.strip_prefix("delay-") is Some(vs) {
        let ms = parse_duration_ms(vs)
        if !ms.is_nan() {
          out.push(SetTransitionDelay(ms))
          true
        } else {
          match design.tokens.durations.get(vs.to_owned()) {
            Some(ms2) => {
              out.push(SetTransitionDelay(ms2))
              true
            }
            None => false
          }
        }
      } else {
        false
      }
    // 'e' -> ease-*
    101 =>
      if u.strip_prefix("ease-spring-") is Some(vs) {
        match design.tokens.springs.get(vs.to_owned()) {
          Some(sp) => {
            out.push(SetTransition(250.0, 0.0, Some(sp)))
            true
          }
          None => false
        }
      } else if u.strip_prefix("ease-") is Some(vs) {
        match @tokens.ease_timing_css(vs) {
          Some(tf) => {
            out.push(SetTransitionTiming(tf))
            true
          }
          None =>
            match unwrap_bracket(vs) {
              Some(raw) => {
                out.push(SetTransitionTiming(raw))
                true
              }
              None => false
            }
        }
      } else {
        false
      }
    // 'a' -> animate-*, accent-*
    97 =>
      if u.strip_prefix("animate-") is Some(vs) {
        match @tokens.animate_css(vs) {
          Some(anim) => {
            out.push(SetAnimation(anim))
            true
          }
          None =>
            match unwrap_bracket(vs) {
              Some(raw) => {
                out.push(SetAnimation(raw))
                true
              }
              None => false
            }
        }
      } else if u.strip_prefix("accent-") is Some(vs) {
        if vs == "auto" {
          out.push(SetAccentColor("auto"))
          true
        } else {
          match parse_css_color_or_theme(design, vs) {
            Some(CssLiteral(c)) => {
              out.push(SetAccentColor(c))
              true
            }
            Some(CssTheme(name, a)) => {
              out.push(SetAccentColorTheme(name, a))
              true
            }
            None => false
          }
        }
      } else {
        false
      }
    // 'w' -> will-change-*
    119 =>
      match u.strip_prefix("will-change-") {
        Some(vs) =>
          match bsearch_sv_kv(will_change_table, vs) {
            Some(v) => {
              out.push(SetWillChange(v))
              true
            }
            None =>
              match unwrap_bracket(vs) {
                Some(raw) => {
                  out.push(SetWillChange(raw))
                  true
                }
                None => false
              }
          }
        None => false
      }
    _ => false
  }
}
