/// - **Overlay**: builder-values — Tailwind CSS v4.3.2 utilities (`text-shadow`, `mask-*`, `drop-shadow`, `backdrop-*`, `bg-*`, 3D transforms, `scroll-*`/`snap-*`, `columns-*`, `list-*`, `table-*`, `sr-only`, `content-*`, gradients).

///|
fn parse_gradient_interp(mod_s : StringView) -> String? {
  match mod_s {
    "srgb" => Some("in srgb")
    "hsl" => Some("in hsl")
    "oklab" => Some("in oklab")
    "oklch" => Some("in oklch")
    "longer" => Some("in oklch longer hue")
    "shorter" => Some("in oklch shorter hue")
    "increasing" => Some("in oklch increasing hue")
    "decreasing" => Some("in oklch decreasing hue")
    _ => None
  }
}

///|
fn parse_gradient_v4(u : StringView, neg : Bool, out : Array[TwDecl]) -> Bool {
  // Split optional interpolation modifier outside brackets
  let mut slash_idx = -1
  let mut i = u.length() - 1
  while i >= 0 {
    let cu = u.unsafe_get(i)
    if cu == 93 {
      break
    }
    if cu == 47 {
      slash_idx = i
      break
    }
    i = i - 1
  }
  let (base, interp_opt) : (StringView, String?) = if slash_idx >= 0 {
    let right = u.clamped_view(start=slash_idx + 1)
    match parse_gradient_interp(right) {
      Some(interp) => (u.clamped_view(end=slash_idx), Some(interp))
      None => return false
    }
  } else {
    (u, None)
  }
  let dir_opt = match base.strip_prefix("bg-linear-to-") {
    Some(d) => Some(d)
    None => base.strip_prefix("bg-gradient-to-")
  }
  match dir_opt {
    Some(dir) => {
      if neg {
        return false
      }
      let deg = match dir {
        "t" => 0.0
        "tr" => 45.0
        "r" => 90.0
        "br" => 135.0
        "b" => 180.0
        "bl" => 225.0
        "l" => 270.0
        "tl" => 315.0
        _ => return false
      }
      let kind = match interp_opt {
        Some(interp) => GradientKindSpec::LinearIn(deg, interp)
        None => GradientKindSpec::Linear(deg)
      }
      out.push(SetGradientKind(Some(kind)))
      return true
    }
    None => ()
  }
  match base.strip_prefix("bg-linear-") {
    Some(rest) => {
      let d = parse_angle_deg(rest, neg)
      return if !d.is_nan() {
        let kind = match interp_opt {
          Some(interp) => GradientKindSpec::LinearIn(d, interp)
          None => GradientKindSpec::Linear(d)
        }
        out.push(SetGradientKind(Some(kind)))
        true
      } else {
        false
      }
    }
    None => ()
  }
  if base == "bg-radial" && !neg {
    let kind = match interp_opt {
      Some(interp) => GradientKindSpec::RadialCustom(interp)
      None => GradientKindSpec::Radial
    }
    out.push(SetGradientKind(Some(kind)))
    return true
  }
  match base.strip_prefix("bg-radial-") {
    Some(vs) if !neg =>
      return match unwrap_bracket(vs) {
        Some(raw) => {
          let prelude = match interp_opt {
            Some(interp) => "\{raw} \{interp}"
            None => raw
          }
          out.push(
            SetGradientKind(Some(GradientKindSpec::RadialCustom(prelude))),
          )
          true
        }
        None => false
      }
    _ => ()
  }
  if base == "bg-conic" && !neg {
    let kind = match interp_opt {
      Some(interp) => GradientKindSpec::ConicFrom(0.0, interp)
      None => GradientKindSpec::Conic
    }
    out.push(SetGradientKind(Some(kind)))
    return true
  }
  match base.strip_prefix("bg-conic-") {
    Some(rest) => {
      let d = parse_angle_deg(rest, neg)
      if !d.is_nan() {
        let interp = interp_opt.unwrap_or("")
        out.push(SetGradientKind(Some(GradientKindSpec::ConicFrom(d, interp))))
        true
      } else {
        false
      }
    }
    None => false
  }
}

///|
fn parse_text_shadow_utility_into(
  design : DesignSystemSpec,
  vs : StringView,
  out : Array[TwDecl],
) -> Bool {
  match vs {
    "2xs" => {
      out.push(
        SetTextShadow(
          "0px 1px 0px var(--tw-text-shadow-color, rgb(0 0 0 / 0.15))",
        ),
      )
      return true
    }
    "xs" => {
      out.push(
        SetTextShadow(
          "0px 1px 1px var(--tw-text-shadow-color, rgb(0 0 0 / 0.2))",
        ),
      )
      return true
    }
    "sm" => {
      out.push(
        SetTextShadow(
          "0px 1px 0px var(--tw-text-shadow-color, rgb(0 0 0 / 0.075)), 0px 1px 1px var(--tw-text-shadow-color, rgb(0 0 0 / 0.075)), 0px 2px 2px var(--tw-text-shadow-color, rgb(0 0 0 / 0.075))",
        ),
      )
      return true
    }
    "md" => {
      out.push(
        SetTextShadow(
          "0px 1px 1px var(--tw-text-shadow-color, rgb(0 0 0 / 0.1)), 0px 1px 2px var(--tw-text-shadow-color, rgb(0 0 0 / 0.1)), 0px 2px 4px var(--tw-text-shadow-color, rgb(0 0 0 / 0.1))",
        ),
      )
      return true
    }
    "lg" => {
      out.push(
        SetTextShadow(
          "0px 1px 2px var(--tw-text-shadow-color, rgb(0 0 0 / 0.1)), 0px 3px 2px var(--tw-text-shadow-color, rgb(0 0 0 / 0.1)), 0px 4px 8px var(--tw-text-shadow-color, rgb(0 0 0 / 0.1))",
        ),
      )
      return true
    }
    "none" => {
      out.push(SetTextShadow("none"))
      return true
    }
    _ => ()
  }
  match unwrap_bracket(vs) {
    Some(raw) => {
      if starts_with(raw, "color:") {
        out.push(SetTextShadowColor(slice_after(raw, "color:")))
      } else if @tokens.parse_css_color(raw) is Some(c) {
        out.push(SetTextShadowColor(@tokens.rgba_u32_to_css(c)))
      } else {
        out.push(SetTextShadow(raw))
      }
      return true
    }
    None => ()
  }
  match parse_css_color_or_theme(design, vs) {
    Some(CssLiteral(c)) => {
      out.push(SetTextShadowColor(c))
      true
    }
    Some(CssTheme(name, a)) => {
      out.push(SetTextShadowColorTheme(name, a))
      true
    }
    None => false
  }
}

///|
fn parse_drop_shadow_utility_into(
  design : DesignSystemSpec,
  vs : StringView,
  out : Array[TwDecl],
) -> Bool {
  match vs {
    "xs" => {
      out.push(
        SetDropShadow(
          "0 1px 1px var(--tw-drop-shadow-color, rgb(0 0 0 / 0.05))",
        ),
      )
      return true
    }
    "sm" => {
      out.push(
        SetDropShadow(
          "0 1px 2px var(--tw-drop-shadow-color, rgb(0 0 0 / 0.15))",
        ),
      )
      return true
    }
    "md" => {
      out.push(
        SetDropShadow(
          "0 3px 3px var(--tw-drop-shadow-color, rgb(0 0 0 / 0.12))",
        ),
      )
      return true
    }
    "lg" => {
      out.push(
        SetDropShadow(
          "0 4px 4px var(--tw-drop-shadow-color, rgb(0 0 0 / 0.15))",
        ),
      )
      return true
    }
    "xl" => {
      out.push(
        SetDropShadow("0 9px 7px var(--tw-drop-shadow-color, rgb(0 0 0 / 0.1))"),
      )
      return true
    }
    "2xl" => {
      out.push(
        SetDropShadow(
          "0 25px 25px var(--tw-drop-shadow-color, rgb(0 0 0 / 0.15))",
        ),
      )
      return true
    }
    "none" => {
      out.push(SetDropShadow("none"))
      return true
    }
    _ => ()
  }
  match unwrap_bracket(vs) {
    Some(raw) => {
      if starts_with(raw, "color:") {
        out.push(SetDropShadowColor(slice_after(raw, "color:")))
      } else if @tokens.parse_css_color(raw) is Some(c) {
        out.push(SetDropShadowColor(@tokens.rgba_u32_to_css(c)))
      } else {
        out.push(SetDropShadow(raw))
      }
      return true
    }
    None => ()
  }
  match parse_css_color_or_theme(design, vs) {
    Some(CssLiteral(c)) => {
      out.push(SetDropShadowColor(c))
      true
    }
    Some(CssTheme(name, a)) => {
      out.push(SetDropShadowColorTheme(name, a))
      true
    }
    None => false
  }
}

///|
let scroll_spacing_prefixes : ReadOnlyArray[(String, String)] = [
  ("scroll-mx-", "scroll-margin-inline"),
  ("scroll-my-", "scroll-margin-block"),
  ("scroll-mt-", "scroll-margin-top"),
  ("scroll-mr-", "scroll-margin-right"),
  ("scroll-mb-", "scroll-margin-bottom"),
  ("scroll-ml-", "scroll-margin-left"),
  ("scroll-ms-", "scroll-margin-inline-start"),
  ("scroll-me-", "scroll-margin-inline-end"),
  ("scroll-m-", "scroll-margin"),
  ("scroll-px-", "scroll-padding-inline"),
  ("scroll-py-", "scroll-padding-block"),
  ("scroll-pt-", "scroll-padding-top"),
  ("scroll-pr-", "scroll-padding-right"),
  ("scroll-pb-", "scroll-padding-bottom"),
  ("scroll-pl-", "scroll-padding-left"),
  ("scroll-ps-", "scroll-padding-inline-start"),
  ("scroll-pe-", "scroll-padding-inline-end"),
  ("scroll-p-", "scroll-padding"),
]

///|
fn parse_scroll_spacing_into(
  design : DesignSystemSpec,
  u : StringView,
  neg : Bool,
  out : Array[TwDecl],
) -> Bool {
  for i in 0..<scroll_spacing_prefixes.length() {
    let (pre, prop) = scroll_spacing_prefixes[i]
    if u.has_prefix(pre) {
      if neg && starts_with(pre, "scroll-p") {
        return false
      }
      return match
        parse_length_val(
          design,
          u.clamped_view(start=pre.length()),
          neg,
          false,
          false,
        ) {
        Some(l) => {
          out.push(SetCssProp(prop, l.to_css()))
          true
        }
        None => false
      }
    }
  }
  false
}

///|
let v4_css_prop_table : ReadOnlyArray[(String, String, String)] = [
  ("backface-hidden", "backface-visibility", "hidden"),
  ("backface-visible", "backface-visibility", "visible"),
  ("border-collapse", "border-collapse", "collapse"),
  ("border-separate", "border-collapse", "separate"),
  ("break-after-all", "break-after", "all"),
  ("break-after-auto", "break-after", "auto"),
  ("break-after-avoid", "break-after", "avoid"),
  ("break-after-avoid-page", "break-after", "avoid-page"),
  ("break-after-column", "break-after", "column"),
  ("break-after-left", "break-after", "left"),
  ("break-after-page", "break-after", "page"),
  ("break-after-right", "break-after", "right"),
  ("break-before-all", "break-before", "all"),
  ("break-before-auto", "break-before", "auto"),
  ("break-before-avoid", "break-before", "avoid"),
  ("break-before-avoid-page", "break-before", "avoid-page"),
  ("break-before-column", "break-before", "column"),
  ("break-before-left", "break-before", "left"),
  ("break-before-page", "break-before", "page"),
  ("break-before-right", "break-before", "right"),
  ("break-inside-auto", "break-inside", "auto"),
  ("break-inside-avoid", "break-inside", "avoid"),
  ("break-inside-avoid-column", "break-inside", "avoid-column"),
  ("break-inside-avoid-page", "break-inside", "avoid-page"),
  ("caption-bottom", "caption-side", "bottom"),
  ("caption-top", "caption-side", "top"),
  ("clear-both", "clear", "both"),
  ("clear-end", "clear", "inline-end"),
  ("clear-left", "clear", "left"),
  ("clear-none", "clear", "none"),
  ("clear-right", "clear", "right"),
  ("clear-start", "clear", "inline-start"),
  ("field-sizing-content", "field-sizing", "content"),
  ("field-sizing-fixed", "field-sizing", "fixed"),
  ("float-end", "float", "inline-end"),
  ("float-left", "float", "left"),
  ("float-none", "float", "none"),
  ("float-right", "float", "right"),
  ("float-start", "float", "inline-start"),
  ("forced-color-adjust-auto", "forced-color-adjust", "auto"),
  ("forced-color-adjust-none", "forced-color-adjust", "none"),
  ("hyphens-auto", "hyphens", "auto"),
  ("hyphens-manual", "hyphens", "manual"),
  ("hyphens-none", "hyphens", "none"),
  ("list-decimal", "list-style-type", "decimal"),
  ("list-disc", "list-style-type", "disc"),
  ("list-inside", "list-style-position", "inside"),
  ("list-none", "list-style-type", "none"),
  ("list-outside", "list-style-position", "outside"),
  ("overscroll-auto", "overscroll-behavior", "auto"),
  ("overscroll-contain", "overscroll-behavior", "contain"),
  ("overscroll-none", "overscroll-behavior", "none"),
  ("overscroll-x-auto", "overscroll-behavior-x", "auto"),
  ("overscroll-x-contain", "overscroll-behavior-x", "contain"),
  ("overscroll-x-none", "overscroll-behavior-x", "none"),
  ("overscroll-y-auto", "overscroll-behavior-y", "auto"),
  ("overscroll-y-contain", "overscroll-behavior-y", "contain"),
  ("overscroll-y-none", "overscroll-behavior-y", "none"),
  ("scheme-dark", "color-scheme", "dark"),
  ("scheme-light", "color-scheme", "light"),
  ("scheme-light-dark", "color-scheme", "light dark"),
  ("scheme-normal", "color-scheme", "normal"),
  ("scheme-only-dark", "color-scheme", "only dark"),
  ("scheme-only-light", "color-scheme", "only light"),
  ("scroll-auto", "scroll-behavior", "auto"),
  ("scroll-smooth", "scroll-behavior", "smooth"),
  ("snap-align-none", "scroll-snap-align", "none"),
  ("snap-always", "scroll-snap-stop", "always"),
  (
    "snap-both", "scroll-snap-type", "both var(--tw-scroll-snap-strictness, proximity)",
  ),
  ("snap-center", "scroll-snap-align", "center"),
  ("snap-end", "scroll-snap-align", "end"),
  ("snap-mandatory", "--tw-scroll-snap-strictness", "mandatory"),
  ("snap-none", "scroll-snap-type", "none"),
  ("snap-normal", "scroll-snap-stop", "normal"),
  ("snap-proximity", "--tw-scroll-snap-strictness", "proximity"),
  ("snap-start", "scroll-snap-align", "start"),
  (
    "snap-x", "scroll-snap-type", "x var(--tw-scroll-snap-strictness, proximity)",
  ),
  (
    "snap-y", "scroll-snap-type", "y var(--tw-scroll-snap-strictness, proximity)",
  ),
  ("table-auto", "table-layout", "auto"),
  ("table-fixed", "table-layout", "fixed"),
  ("touch-auto", "touch-action", "auto"),
  ("touch-manipulation", "touch-action", "manipulation"),
  ("touch-none", "touch-action", "none"),
  ("touch-pan-down", "touch-action", "pan-down"),
  ("touch-pan-left", "touch-action", "pan-left"),
  ("touch-pan-right", "touch-action", "pan-right"),
  ("touch-pan-up", "touch-action", "pan-up"),
  ("touch-pan-x", "touch-action", "pan-x"),
  ("touch-pan-y", "touch-action", "pan-y"),
  ("touch-pinch-zoom", "touch-action", "pinch-zoom"),
  ("transform-3d", "transform-style", "preserve-3d"),
  ("transform-flat", "transform-style", "flat"),
]

///|
let font_stretch_table : ReadOnlyArray[String] = [
  "condensed", "expanded", "extra-condensed", "extra-expanded", "normal", "semi-condensed",
  "semi-expanded", "ultra-condensed", "ultra-expanded",
]

///|
let columns_keyword_table : ReadOnlyArray[(String, String)] = [
  ("2xl", "42rem"),
  ("2xs", "18rem"),
  ("3xl", "48rem"),
  ("3xs", "16rem"),
  ("4xl", "56rem"),
  ("5xl", "64rem"),
  ("6xl", "72rem"),
  ("7xl", "80rem"),
  ("auto", "auto"),
  ("lg", "32rem"),
  ("md", "28rem"),
  ("sm", "24rem"),
  ("xl", "36rem"),
  ("xs", "20rem"),
]

///|
fn parse_v4_utilities(
  design : DesignSystemSpec,
  u : StringView,
  neg : Bool,
  out : Array[TwDecl],
) -> Bool {
  // Gradients with interpolation modifiers, radial arbitrary, conic angles
  if starts_with(u, "bg-linear") ||
    starts_with(u, "bg-gradient-") ||
    starts_with(u, "bg-radial") ||
    starts_with(u, "bg-conic") {
    if parse_gradient_v4(u, neg, out) {
      return true
    }
  }
  // 3D transforms (support negative)
  if u.strip_prefix("rotate-x-") is Some(vs) {
    let d = parse_angle_deg(vs, neg)
    return if !d.is_nan() {
      out.push(SetTransformOp(TransformOp::RotateX(d)))
      true
    } else {
      false
    }
  }
  if u.strip_prefix("rotate-y-") is Some(vs) {
    let d = parse_angle_deg(vs, neg)
    return if !d.is_nan() {
      out.push(SetTransformOp(TransformOp::RotateY(d)))
      true
    } else {
      false
    }
  }
  if u.strip_prefix("rotate-z-") is Some(vs) {
    let d = parse_angle_deg(vs, neg)
    return if !d.is_nan() {
      out.push(SetTransformOp(TransformOp::RotateZ(d)))
      true
    } else {
      false
    }
  }
  if u.strip_prefix("scale-z-") is Some(vs) {
    let s = parse_scale_factor(design, vs, neg)
    return if !s.is_nan() {
      out.push(SetTransformOp(TransformOp::ScaleZ(s)))
      true
    } else {
      false
    }
  }
  // Scroll margin/padding (scroll-m* supports negative)
  if starts_with(u, "scroll-m") || starts_with(u, "scroll-p") {
    if parse_scroll_spacing_into(design, u, neg, out) {
      return true
    }
  }
  // Mask (mask-linear supports negative angles)
  if starts_with(u, "mask-") {
    if parse_mask_utility(u, neg, out) {
      return true
    }
  }
  // Backdrop composable filter chain (backdrop-hue-rotate supports negative)
  if starts_with(u, "backdrop-") {
    if parse_backdrop_v4(u, neg, out) {
      return true
    }
  }
  if neg {
    return false
  }
  // Keywords: field-sizing, scheme, 3d, snap, scroll, touch, overscroll, float, clear, table, caption, break-*, list-*, hyphens, forced-color-adjust
  let kidx = bsearch_sv_kv2_idx(v4_css_prop_table, u)
  if kidx >= 0 {
    let (_, prop, val) = v4_css_prop_table[kidx]
    out.push(SetCssProp(prop, val))
    return true
  }
  // Text shadow & drop shadow
  if u.strip_prefix("text-shadow-") is Some(vs) {
    return parse_text_shadow_utility_into(design, vs, out)
  }
  if u.strip_prefix("drop-shadow-") is Some(vs) {
    return parse_drop_shadow_utility_into(design, vs, out)
  }
  // Background extras
  if starts_with(u, "bg-") {
    if parse_bg_extras(u, out) {
      return true
    }
  }
  // Perspective origin
  if u.strip_prefix("perspective-origin-") is Some(vs) {
    let val = match bsearch_sv_kv(origin_keyword_table, vs) {
      Some(v) => Some(v)
      None => unwrap_bracket(vs)
    }
    return match val {
      Some(v) => {
        out.push(SetCssProp("perspective-origin", v))
        true
      }
      None => false
    }
  }
  // Font stretch
  if u.strip_prefix("font-stretch-") is Some(vs) {
    let val = if bsearch_sv_set(font_stretch_table, vs) || ends_with(vs, "%") {
      Some(vs.to_owned())
    } else {
      unwrap_bracket(vs)
    }
    return match val {
      Some(v) => {
        out.push(SetCssProp("font-stretch", v))
        true
      }
      None => false
    }
  }
  // Columns
  if u.strip_prefix("columns-") is Some(vs) {
    let val = match bsearch_sv_kv(columns_keyword_table, vs) {
      Some(v) => Some(v)
      None =>
        match parse_bare_nonneg_int(vs) {
          Some(n) if n > 0 => Some(n.to_string())
          _ => unwrap_bracket(vs)
        }
    }
    return match val {
      Some(v) => {
        out.push(SetCssProp("columns", v))
        true
      }
      None => false
    }
  }
  // Border spacing
  if starts_with(u, "border-spacing-") {
    let (axis, vs) = if u.strip_prefix("border-spacing-x-") is Some(r) {
      (1, r)
    } else if u.strip_prefix("border-spacing-y-") is Some(r) {
      (2, r)
    } else {
      (0, u.clamped_view(start="border-spacing-".length()))
    }
    return match parse_length_val(design, vs, false, false, false) {
      Some(l) => {
        let lv = l.to_css()
        if axis == 0 {
          out.push(SetCssProp("border-spacing", "\{lv} \{lv}"))
        } else {
          let var_name = if axis == 1 {
            "--tw-border-spacing-x"
          } else {
            "--tw-border-spacing-y"
          }
          out.push(SetCssProp(var_name, lv))
          out.push(
            SetCssProp(
              "border-spacing", "var(--tw-border-spacing-x, 0) var(--tw-border-spacing-y, 0)",
            ),
          )
        }
        true
      }
      None => false
    }
  }
  // Content
  if u.strip_prefix("content-") is Some(vs) {
    if vs == "none" {
      out.push(SetCssProp("content", "none"))
      return true
    }
    return match unwrap_bracket(vs) {
      Some(raw) => {
        out.push(SetCssProp("content", raw))
        true
      }
      None => false
    }
  }
  // List arbitrary (exact list-* keywords are already handled by v4_css_prop_table)
  if u.strip_prefix("list-") is Some(vs) {
    return match unwrap_bracket(vs) {
      Some(raw) => {
        out.push(SetCssProp("list-style-type", raw))
        true
      }
      None => false
    }
  }
  match u {
    "sr-only" => {
      out.push(SetPosition(Position::Absolute))
      out.push(SetWidth(CssLength::Points(1.0)))
      out.push(SetHeight(CssLength::Points(1.0)))
      out.push(SetPaddingTop(CssLength::Points(0.0)))
      out.push(SetPaddingRight(CssLength::Points(0.0)))
      out.push(SetPaddingBottom(CssLength::Points(0.0)))
      out.push(SetPaddingLeft(CssLength::Points(0.0)))
      out.push(SetMarginTop(CssLength::Points(-1.0)))
      out.push(SetMarginRight(CssLength::Points(-1.0)))
      out.push(SetMarginBottom(CssLength::Points(-1.0)))
      out.push(SetMarginLeft(CssLength::Points(-1.0)))
      out.push(SetOverflow(OverflowMode::Hidden))
      out.push(SetCssProp("clip-path", "inset(50%)"))
      out.push(SetWhiteSpace(WhiteSpace::Nowrap))
      out.push(SetBorderWidth(BorderSideMask::All, 0.0))
      true
    }
    "not-sr-only" => {
      out.push(SetPosition(Position::Static))
      out.push(SetWidth(CssLength::Auto))
      out.push(SetHeight(CssLength::Auto))
      out.push(SetPaddingTop(CssLength::Points(0.0)))
      out.push(SetPaddingRight(CssLength::Points(0.0)))
      out.push(SetPaddingBottom(CssLength::Points(0.0)))
      out.push(SetPaddingLeft(CssLength::Points(0.0)))
      out.push(SetMarginTop(CssLength::Points(0.0)))
      out.push(SetMarginRight(CssLength::Points(0.0)))
      out.push(SetMarginBottom(CssLength::Points(0.0)))
      out.push(SetMarginLeft(CssLength::Points(0.0)))
      out.push(SetOverflow(OverflowMode::Visible))
      out.push(SetCssProp("clip-path", "none"))
      out.push(SetWhiteSpace(WhiteSpace::Normal))
      true
    }
    _ => false
  }
}
