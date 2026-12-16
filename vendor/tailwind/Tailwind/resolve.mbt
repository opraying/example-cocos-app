/// - **Overlay**: builder-values — `CompiledClassList::apply_with_props`, `apply`, and `resolve` cascade evaluator.

///|
fn apply_one_decl(
  decl : TwDecl,
  ctx : TwContext,
  design : DesignSystemSpec,
  style : ResolvedStyle,
  props_opt : ClassProps?,
  parts_opt : AccumParts?,
  current : UInt32,
) -> Unit {
  match decl {
    SetDisplay(d) => style.display = Some(d)
    SetPosition(p) => style.position = Some(p)
    SetBoxSizing(bs) => style.box_sizing = Some(bs)
    SetOrder(o) => style.order = Some(o)
    SetZIndex(z) => style.z_index = z
    SetOverflow(mode) => {
      style.overflow_x = Some(mode)
      style.overflow_y = Some(mode)
      style.overflow_hidden = mode.clips_content()
    }
    SetOverflowX(mode) => {
      style.overflow_x = Some(mode)
      let y_clips = match style.overflow_y {
        Some(ym) => ym.clips_content()
        None => false
      }
      style.overflow_hidden = mode.clips_content() || y_clips
    }
    SetOverflowY(mode) => {
      style.overflow_y = Some(mode)
      let x_clips = match style.overflow_x {
        Some(xm) => xm.clips_content()
        None => false
      }
      style.overflow_hidden = mode.clips_content() || x_clips
    }
    SetVisibilityHidden(h) => style.hidden = h
    SetFlexDir(d) => style.flex_direction = Some(d)
    SetFlexWrap(w) => style.flex_wrap = Some(w)
    SetFlexGrow(g) => style.flex_grow = Some(g)
    SetFlexShrink(s) => style.flex_shrink = Some(s)
    SetFlexBasis(b) => style.flex_basis = Some(b)
    SetAlignItems(a) => style.align_items = Some(a)
    SetAlignSelf(a) => style.align_self = Some(a)
    SetAlignContent(a) => style.align_content = Some(a)
    SetJustifyContent(j) => style.justify_content = Some(j)
    SetJustifyItems(v) => style.justify_items = Some(v)
    SetJustifySelf(v) => style.justify_self = Some(v)
    SetPlaceContent(v) => style.place_content = Some(v)
    SetPlaceItems(v) => style.place_items = Some(v)
    SetPlaceSelf(v) => style.place_self = Some(v)
    SetWidth(l) => style.width = Some(l)
    SetHeight(l) => style.height = Some(l)
    SetMinWidth(l) => style.min_width = Some(l)
    SetMaxWidth(l) => style.max_width = Some(l)
    SetMinHeight(l) => style.min_height = Some(l)
    SetMaxHeight(l) => style.max_height = Some(l)
    SetAspectRatio(r) => style.aspect_ratio = r
    SetAspectRatioFraction(a, b) =>
      style.aspect_ratio = Some(a.to_double() / b.to_double())
    SetGridCols(c) => {
      style.grid_cols = c
      style.grid_cols_subgrid = false
    }
    SetGridRows(r) => {
      style.grid_rows = r
      style.grid_rows_subgrid = false
    }
    SetGridColsSubgrid => {
      style.grid_cols_subgrid = true
      style.grid_cols = None
      style.grid_col_tracks = None
    }
    SetGridRowsSubgrid => {
      style.grid_rows_subgrid = true
      style.grid_rows = None
      style.grid_row_tracks = None
    }
    SetGridAutoCols(v) => style.grid_auto_cols = Some(v)
    SetGridAutoRows(v) => style.grid_auto_rows = Some(v)
    SetColSpan(s) => style.col_span = s
    SetRowSpan(s) => style.row_span = s
    SetGridColStart(s) => style.grid_col_start = s
    SetGridRowStart(s) => style.grid_row_start = s
    SetGridColEnd(s) => style.grid_col_end = s
    SetGridRowEnd(s) => style.grid_row_end = s
    SetGridAutoFlow(f) => style.grid_auto_flow = Some(f)
    SetGridColTracks(ts) => {
      style.grid_col_tracks = Some(ts)
      style.grid_cols = None
      style.grid_cols_subgrid = false
    }
    SetGridRowTracks(ts) => {
      style.grid_row_tracks = Some(ts)
      style.grid_rows = None
      style.grid_rows_subgrid = false
    }
    SetMarginTop(l) => style.margin_top = Some(l)
    SetMarginRight(l) => style.margin_right = Some(l)
    SetMarginBottom(l) => style.margin_bottom = Some(l)
    SetMarginLeft(l) => style.margin_left = Some(l)
    SetMarginStart(l) => style.margin_start = Some(l)
    SetMarginEnd(l) => style.margin_end = Some(l)
    SetPaddingTop(l) => style.padding_top = Some(l)
    SetPaddingRight(l) => style.padding_right = Some(l)
    SetPaddingBottom(l) => style.padding_bottom = Some(l)
    SetPaddingLeft(l) => style.padding_left = Some(l)
    SetPaddingStart(l) => style.padding_start = Some(l)
    SetPaddingEnd(l) => style.padding_end = Some(l)
    SetSafeAreaPadding(side, on) =>
      match side {
        All => {
          style.safe_area_top = on
          style.safe_area_right = on
          style.safe_area_bottom = on
          style.safe_area_left = on
        }
        Horizontal => {
          style.safe_area_left = on
          style.safe_area_right = on
        }
        Vertical => {
          style.safe_area_top = on
          style.safe_area_bottom = on
        }
        Top => style.safe_area_top = on
        Right => style.safe_area_right = on
        Bottom => style.safe_area_bottom = on
        Left => style.safe_area_left = on
        Start =>
          if ctx.rtl {
            style.safe_area_right = on
          } else {
            style.safe_area_left = on
          }
        End =>
          if ctx.rtl {
            style.safe_area_left = on
          } else {
            style.safe_area_right = on
          }
      }
    SetRowGap(l) => style.row_gap = Some(l)
    SetColumnGap(l) => style.column_gap = Some(l)
    SetTop(l) => style.top = Some(l)
    SetRight(l) => style.right = Some(l)
    SetBottom(l) => style.bottom = Some(l)
    SetLeft(l) => style.left = Some(l)
    SetInsetStart(l) => style.inset_start = Some(l)
    SetInsetEnd(l) => style.inset_end = Some(l)
    SetBgColor(c) => style.background_color = RgbaColor::from_u32(c)
    SetBgCurrent(a) =>
      style.background_color = RgbaColor::from_u32(
        @tokens.rgba_u32_with_alpha(current, a),
      )
    SetBgTheme(name, a) => {
      let c = @tokens.rgba_u32_with_alpha(
        design.resolve_color(name, dark=ctx.dark).unwrap_or(0x00000000U),
        a,
      )
      style.background_color = RgbaColor::from_u32(c)
    }
    SetTextColor(opt) =>
      match opt {
        Some(c) => {
          style.text_color = Some(RgbaColor::from_u32(c))
          style.own_text_mask = style.own_text_mask | OWN_TEXT_COLOR
        }
        None => {
          style.text_color = None
          style.own_text_mask = style.own_text_mask & OWN_TEXT_COLOR.lnot()
        }
      }
    SetTextTheme(name, a) => {
      let c = @tokens.rgba_u32_with_alpha(
        design.resolve_color(name, dark=ctx.dark).unwrap_or(0x000000FFU),
        a,
      )
      style.text_color = Some(RgbaColor::from_u32(c))
      style.own_text_mask = style.own_text_mask | OWN_TEXT_COLOR
    }
    SetFontSize(fs) => {
      style.font_size = Some(fs)
      style.own_text_mask = style.own_text_mask | OWN_TEXT_FONT_SIZE
    }
    SetDefaultLineHeightPoints(_) =>
      style.own_text_mask = style.own_text_mask | OWN_TEXT_LINE_HEIGHT
    SetLineHeightMult(m) => {
      style.line_height = Some(m)
      style.line_height_points = None
      style.line_height_em = None
      style.own_text_mask = style.own_text_mask | OWN_TEXT_LINE_HEIGHT
    }
    SetLineHeightPoints(p) => {
      style.line_height = None
      style.line_height_points = Some(p)
      style.line_height_em = None
      style.own_text_mask = style.own_text_mask | OWN_TEXT_LINE_HEIGHT
    }
    SetLineHeightEm(em) => {
      style.line_height = None
      style.line_height_points = None
      style.line_height_em = Some(em)
      style.own_text_mask = style.own_text_mask | OWN_TEXT_LINE_HEIGHT
    }
    SetFontFamily(f) =>
      match f {
        Some(raw) => {
          style.font_family = Some(explicit_font_memo.normalize(raw))
          style.own_text_mask = style.own_text_mask | OWN_TEXT_FONT_FAMILY
        }
        None => {
          style.font_family = None
          style.own_text_mask = style.own_text_mask &
            OWN_TEXT_FONT_FAMILY.lnot()
        }
      }
    SetFontWeight(w) => {
      style.font_weight = Some(w)
      style.own_text_mask = style.own_text_mask | OWN_TEXT_FONT_WEIGHT
    }
    SetFontVariantNumeric(v) => style.font_variant_numeric = Some(v)
    SetItalic(b) => {
      style.italic = Some(b)
      style.own_text_mask = style.own_text_mask | OWN_TEXT_ITALIC
    }
    SetLetterSpacing(ls) => {
      style.letter_spacing = Some(ls)
      style.letter_spacing_em = None
      style.own_text_mask = style.own_text_mask | OWN_TEXT_LETTER_SPACING
    }
    SetLetterSpacingEm(em) => {
      style.letter_spacing_em = Some(em)
      style.own_text_mask = style.own_text_mask | OWN_TEXT_LETTER_SPACING
    }
    SetTextAlign(a) => {
      style.text_align = Some(a)
      style.own_text_mask = style.own_text_mask | OWN_TEXT_ALIGN
    }
    SetTextDecoration(td) => {
      style.text_decoration = Some(td)
      style.own_text_mask = style.own_text_mask | OWN_TEXT_DECORATION
    }
    SetTextDecorationColor(c) =>
      style.text_decoration_color = Some(RgbaColor::from_u32(c))
    SetTextDecorationColorCurrent(a) =>
      style.text_decoration_color = Some(
        RgbaColor::from_u32(@tokens.rgba_u32_with_alpha(current, a)),
      )
    SetTextDecorationColorTheme(name, a) => {
      let c = @tokens.rgba_u32_with_alpha(
        design.resolve_color(name, dark=ctx.dark).unwrap_or(0x000000FFU),
        a,
      )
      style.text_decoration_color = Some(RgbaColor::from_u32(c))
    }
    SetTextDecorationStyle(v) => style.text_decoration_style = Some(v)
    SetTextDecorationThickness(v) => style.text_decoration_thickness = Some(v)
    SetUnderlineOffset(v) => style.underline_offset = Some(v)
    SetTextIndent(l) => style.text_indent = Some(l)
    SetVerticalAlign(v) => style.vertical_align = Some(v)
    SetOverflowWrap(v) => style.overflow_wrap = Some(v)
    SetWordBreak(v) => style.word_break = Some(v)
    SetTextWrap(v) => style.text_wrap = Some(v)
    SetTextTransform(tt) => style.text_transform = Some(tt)
    SetTruncate(b) => {
      style.truncate = b
      if b {
        style.own_text_mask = style.own_text_mask | OWN_TEXT_MAX_LINES
      } else {
        style.own_text_mask = style.own_text_mask & OWN_TEXT_MAX_LINES.lnot()
      }
    }
    SetEllipsize(em) => style.ellipsize = Some(em)
    SetWhiteSpace(ws) => style.white_space = Some(ws)
    SetNumberOfLines(n) => {
      style.number_of_lines = Some(n)
      style.own_text_mask = style.own_text_mask | OWN_TEXT_MAX_LINES
    }
    SetOpacity(o) => style.opacity = o
    SetCornerRadius(_, _)
    | SetCornerCurve(_)
    | SetBorderWidth(_, _)
    | SetBorderColor(_, _)
    | SetBorderCurrent(_, _)
    | SetBorderTheme(_, _, _)
    | SetBorderStyle(_)
    | SetOutlineWidth(_)
    | SetOutlineOffset(_)
    | SetOutlineColor(_)
    | SetOutlineCurrent(_)
    | SetOutlineTheme(_, _)
    | SetOutlineStyle(_) =>
      match parts_opt {
        Some(parts) =>
          apply_parts_decl(decl, ctx, design, style, props_opt, parts, current)
        None => ()
      }
    SetTextShadow(ts) => style.text_shadow = Some(ts)
    SetTextShadowColor(c) => style.custom_props["--tw-text-shadow-color"] = c
    SetTextShadowColorTheme(name, a) => {
      let c = @tokens.rgba_u32_to_css(
        @tokens.rgba_u32_with_alpha(
          design.resolve_color(name, dark=ctx.dark).unwrap_or(0x000000FFU),
          a,
        ),
      )
      style.custom_props["--tw-text-shadow-color"] = c
    }
    SetMaskImage(m) => style.mask_image = Some(m)
    SetDropShadowColor(c) => style.custom_props["--tw-drop-shadow-color"] = c
    SetDropShadowColorTheme(name, a) => {
      let c = @tokens.rgba_u32_to_css(
        @tokens.rgba_u32_with_alpha(
          design.resolve_color(name, dark=ctx.dark).unwrap_or(0x000000FFU),
          a,
        ),
      )
      style.custom_props["--tw-drop-shadow-color"] = c
    }
    SetShadow(_)
    | SetShadowColor(_)
    | SetShadowColorTheme(_, _)
    | SetInsetShadow(_)
    | SetInsetShadowColor(_)
    | SetInsetShadowColorTheme(_, _)
    | SetRingWidth(_)
    | SetRingInset(_)
    | SetRingColor(_)
    | SetRingCurrent(_)
    | SetRingTheme(_, _)
    | SetRingOffset(_)
    | SetRingOffsetColor(_)
    | SetRingOffsetColorTheme(_, _)
    | SetInsetRingWidth(_)
    | SetInsetRingColor(_)
    | SetInsetRingCurrent(_)
    | SetInsetRingTheme(_, _)
    | SetGradientKind(_)
    | SetGradientSpec(_)
    | SetGradientCss(_, _)
    | SetGradientFrom(_, _)
    | SetGradientFromTheme(_, _)
    | SetGradientFromCurrent(_)
    | SetGradientVia(_, _)
    | SetGradientViaTheme(_, _)
    | SetGradientViaCurrent(_)
    | SetGradientTo(_, _)
    | SetGradientToTheme(_, _)
    | SetGradientToCurrent(_)
    | SetGradientFromPos(_)
    | SetGradientViaPos(_)
    | SetGradientToPos(_)
    | SetDropShadow(_)
    | SetBackdropBlur(_)
    | SetBackdropBrightness(_)
    | SetBackdropContrast(_)
    | SetBackdropGrayscale(_)
    | SetBackdropHueRotate(_)
    | SetBackdropInvert(_)
    | SetBackdropOpacity(_)
    | SetBackdropSaturate(_)
    | SetBackdropSepia(_)
    | SetBlur(_)
    | SetFilterBrightness(_)
    | SetFilterContrast(_)
    | SetFilterGrayscale(_)
    | SetFilterSaturate(_)
    | SetFilterSepia(_)
    | SetFilterHueRotate(_)
    | SetFilterInvert(_) =>
      match parts_opt {
        Some(parts) =>
          apply_parts_decl(decl, ctx, design, style, props_opt, parts, current)
        None => ()
      }
    SetCursor(c) => style.cursor = Some(c)
    SetPointerEvents(pe) => style.pointer_events = Some(pe)
    SetUserSelect(us) => {
      let mode : UserSelect = match us {
        Some(false) => None_
        Some(true) => Text
        None => Auto
      }
      match props_opt {
        Some(props) => {
          props.user_select = us
          props.user_select_mode = Some(mode)
        }
        None => ()
      }
      style.user_select = us
      style.user_select_mode = Some(mode)
      style.custom_props["user-select"] = mode.name()
    }
    SetUserSelectMode(mode) => {
      let legacy : Bool? = match mode {
        None_ => Some(false)
        Text => Some(true)
        Auto | All => None
      }
      match props_opt {
        Some(props) => {
          props.user_select = legacy
          props.user_select_mode = Some(mode)
        }
        None => ()
      }
      style.user_select = legacy
      style.user_select_mode = Some(mode)
      style.custom_props["user-select"] = mode.name()
    }
    SetTransformOp(_)
    | SetTransformNone
    | SetTransition(_, _, _)
    | SetTransitionDuration(_)
    | SetTransitionDelay(_) =>
      match parts_opt {
        Some(parts) =>
          apply_parts_decl(decl, ctx, design, style, props_opt, parts, current)
        None => ()
      }
    SetTransformOrigin(orig) => style.transform_origin = Some(orig)
    SetTransitionProperty(prop) => {
      style.transition_property = Some(prop)
      if prop == "none" {
        match parts_opt {
          Some(parts) => parts.trans_cleared = true
          None => ()
        }
      }
    }
    SetTransitionTiming(tf) => style.transition_timing = Some(tf)
    SetAnimation(anim) => style.animation = Some(anim)
    SetFill(v) => style.fill = Some(v)
    SetFillTheme(name, a) =>
      style.fill = Some(
        @tokens.rgba_u32_to_css(
          @tokens.rgba_u32_with_alpha(
            design.resolve_color(name, dark=ctx.dark).unwrap_or(0x000000FFU),
            a,
          ),
        ),
      )
    SetStroke(v) => style.stroke = Some(v)
    SetStrokeTheme(name, a) =>
      style.stroke = Some(
        @tokens.rgba_u32_to_css(
          @tokens.rgba_u32_with_alpha(
            design.resolve_color(name, dark=ctx.dark).unwrap_or(0x000000FFU),
            a,
          ),
        ),
      )
    SetStrokeWidth(v) => style.stroke_width = Some(v)
    SetObjectFit(v) => style.object_fit = Some(v)
    SetObjectPosition(v) => style.object_position = Some(v)
    SetMixBlendMode(v) => style.mix_blend_mode = Some(v)
    SetIsolation(v) => style.isolation = Some(v)
    SetAccentColor(v) => style.accent_color = Some(v)
    SetAccentColorTheme(name, a) =>
      style.accent_color = Some(
        @tokens.rgba_u32_to_css(
          @tokens.rgba_u32_with_alpha(
            design.resolve_color(name, dark=ctx.dark).unwrap_or(0x000000FFU),
            a,
          ),
        ),
      )
    SetCaretColor(v) => style.caret_color = Some(v)
    SetCaretColorTheme(name, a) =>
      style.caret_color = Some(
        @tokens.rgba_u32_to_css(
          @tokens.rgba_u32_with_alpha(
            design.resolve_color(name, dark=ctx.dark).unwrap_or(0x000000FFU),
            a,
          ),
        ),
      )
    SetAppearance(v) => style.appearance = Some(v)
    SetResize(v) => style.resize = Some(v)
    SetWillChange(v) => style.will_change = Some(v)
    SetCssProp(k, v) => {
      style.custom_props[k] = v
      apply_arbitrary_css_prop_typed(k, v, design, style, props_opt, parts_opt)
    }
    SetSpaceX(l) =>
      match props_opt {
        Some(props) => props.space_x = Some(l)
        None => ()
      }
    SetSpaceY(l) =>
      match props_opt {
        Some(props) => props.space_y = Some(l)
        None => ()
      }
    SetSpaceReverse(rx, ry) =>
      match props_opt {
        Some(props) => {
          if rx {
            props.space_reverse_x = true
          }
          if ry {
            props.space_reverse_y = true
          }
        }
        None => ()
      }
    SetDivideX(w) =>
      match props_opt {
        Some(props) => props.divide_x = Some(w)
        None => ()
      }
    SetDivideY(w) =>
      match props_opt {
        Some(props) => props.divide_y = Some(w)
        None => ()
      }
    SetDivideColor(c) =>
      match props_opt {
        Some(props) => props.divide_color = Some(c)
        None => ()
      }
    SetDivideColorTheme(name, a) =>
      match props_opt {
        Some(props) =>
          props.divide_color = Some(
            @tokens.rgba_u32_with_alpha(
              design.resolve_color(name, dark=ctx.dark).unwrap_or(0x000000FFU),
              a,
            ),
          )
        None => ()
      }
    SetDivideStyle(st) =>
      match props_opt {
        Some(props) => props.divide_style = Some(st)
        None => ()
      }
    SetDivideReverse(rx, ry) =>
      match props_opt {
        Some(props) => {
          if rx {
            props.divide_reverse_x = true
          }
          if ry {
            props.divide_reverse_y = true
          }
        }
        None => ()
      }
    SetContainer(cname) => {
      style.is_container = true
      if cname.length() > 0 {
        style.container_name = Some(cname)
      }
    }
  }
}

///|
fn CompiledClassList::apply_with_props_core(
  self : CompiledClassList,
  ctx : TwContext,
  design : DesignSystemSpec,
  style : ResolvedStyle,
  props_opt : ClassProps?,
) -> UInt32 {
  let mut css_flags = 0U
  let mut current = ctx.current_color
  let mut explicit_lh = false
  let mut local_space_x : CssLength? = None
  let mut local_space_y : CssLength? = None
  let need_text_scan = self.has_text_color &&
    ((self.deps & TW_DEP_CURRENT_COLOR) != 0U || self.has_parts)
  let parts_opt : AccumParts? = if self.has_parts {
    Some(AccumParts::empty())
  } else {
    None
  }
  if !need_text_scan {
    for rule in self.rules {
      if !rule.cond.matches(ctx) {
        continue
      }
      for decl in rule.decls {
        apply_one_decl(decl, ctx, design, style, props_opt, parts_opt, current)
        match decl {
          SetLineHeightMult(_) | SetLineHeightPoints(_) | SetLineHeightEm(_) =>
            explicit_lh = true
          SetDefaultLineHeightPoints(lh) =>
            if !explicit_lh {
              style.line_height = None
              style.line_height_points = Some(lh)
              style.line_height_em = None
            }
          SetSpaceX(l) => if props_opt is None { local_space_x = Some(l) }
          SetSpaceY(l) => if props_opt is None { local_space_y = Some(l) }
          _ => ()
        }
      }
    }
  } else if self.rules.length() <= 64 {
    let n_rules = self.rules.length()
    let mut matched_mask = 0UL
    for i = 0; i < n_rules; i = i + 1 {
      let rule = self.rules[i]
      if !rule.cond.matches(ctx) {
        continue
      }
      matched_mask = matched_mask | (1UL << i)
      for decl in rule.decls {
        match decl {
          SetTextColor(Some(c)) => current = c
          SetTextTheme(name, a) =>
            match design.resolve_color(name, dark=ctx.dark) {
              Some(c) => current = @tokens.rgba_u32_with_alpha(c, a)
              None => ()
            }
          _ => ()
        }
      }
    }
    for i = 0; i < n_rules; i = i + 1 {
      if (matched_mask & (1UL << i)) == 0UL {
        continue
      }
      let rule = self.rules[i]
      for decl in rule.decls {
        apply_one_decl(decl, ctx, design, style, props_opt, parts_opt, current)
        match decl {
          SetLineHeightMult(_) | SetLineHeightPoints(_) | SetLineHeightEm(_) =>
            explicit_lh = true
          SetDefaultLineHeightPoints(lh) =>
            if !explicit_lh {
              style.line_height = None
              style.line_height_points = Some(lh)
              style.line_height_em = None
            }
          SetSpaceX(l) => if props_opt is None { local_space_x = Some(l) }
          SetSpaceY(l) => if props_opt is None { local_space_y = Some(l) }
          _ => ()
        }
      }
    }
  } else {
    let matched : Array[CompiledRule] = Array(capacity=self.rules.length())
    for rule in self.rules {
      if !rule.cond.matches(ctx) {
        continue
      }
      matched.push(rule)
      for decl in rule.decls {
        match decl {
          SetTextColor(Some(c)) => current = c
          SetTextTheme(name, a) =>
            match design.resolve_color(name, dark=ctx.dark) {
              Some(c) => current = @tokens.rgba_u32_with_alpha(c, a)
              None => ()
            }
          _ => ()
        }
      }
    }
    for rule in matched {
      for decl in rule.decls {
        apply_one_decl(decl, ctx, design, style, props_opt, parts_opt, current)
        match decl {
          SetLineHeightMult(_) | SetLineHeightPoints(_) | SetLineHeightEm(_) =>
            explicit_lh = true
          SetDefaultLineHeightPoints(lh) =>
            if !explicit_lh {
              style.line_height = None
              style.line_height_points = Some(lh)
              style.line_height_em = None
            }
          SetSpaceX(l) => if props_opt is None { local_space_x = Some(l) }
          SetSpaceY(l) => if props_opt is None { local_space_y = Some(l) }
          _ => ()
        }
      }
    }
  }
  // W3C CSS initial value for flex-direction on flex containers is Row (never clobbers explicit flex-col)
  match style.display {
    Some(Display::Flex) | Some(Display::InlineFlex) =>
      if style.flex_direction is None {
        style.flex_direction = Some(FlexDirection::Row)
      }
    _ => ()
  }
  // Finalize accumulated parts onto `style` (only when `has_parts` allocated `AccumParts`)
  match parts_opt {
    None => ()
    Some(parts) => {
      match parts.corners {
        Some(cr) => {
          style.corner_radii = Some(cr)
          style.border_radius = cr.tl.max(cr.tr).max(cr.br).max(cr.bl)
        }
        None => ()
      }
      match parts.borders {
        Some(bs) => {
          style.border_sides = Some(bs)
          style.border_width = bs.top_width
            .max(bs.right_width)
            .max(bs.bottom_width)
            .max(bs.left_width)
          style.border_color = RgbaColor::from_u32(bs.top_color)
        }
        None => ()
      }
      if parts.shadows is Some(_) ||
        parts.inset_shadows is Some(_) ||
        !parts.ring_width.is_nan() ||
        !parts.inset_ring_width.is_nan() {
        let layers : Array[BoxShadowSpec] = []
        match parts.inset_shadows {
          Some(ish) =>
            for l in ish {
              let col = match parts.inset_shadow_color {
                Some(sc) => sc
                None => l.color
              }
              layers.push({ ..l, color: col, inset: true, })
            }
          None => ()
        }
        let inset_ring_w = if parts.inset_ring_width.is_nan() {
          0.0
        } else {
          parts.inset_ring_width
        }
        if inset_ring_w > 0.0 {
          layers.push(
            BoxShadowSpec::new(
              spread=inset_ring_w,
              color=parts.inset_ring_color.unwrap_or(current),
              inset=true,
            ),
          )
        }
        let ring_w = if parts.ring_width.is_nan() {
          0.0
        } else {
          parts.ring_width
        }
        let ring_off = if parts.ring_offset.is_nan() {
          0.0
        } else {
          parts.ring_offset
        }
        if ring_w > 0.0 {
          if ring_off > 0.0 {
            layers.push(
              BoxShadowSpec::new(
                spread=ring_off,
                color=parts.ring_offset_color.unwrap_or(0xFFFFFFFFU),
                inset=parts.ring_inset,
              ),
            )
          }
          layers.push(
            BoxShadowSpec::new(
              spread=ring_w + ring_off,
              color=parts.ring_color.unwrap_or(current),
              inset=parts.ring_inset,
            ),
          )
        }
        match parts.shadows {
          Some(sh) =>
            for l in sh {
              let col = match parts.shadow_color {
                Some(sc) => sc
                None =>
                  if l.token.length() > 0 {
                    design
                    .resolve_color(l.token, dark=ctx.dark)
                    .unwrap_or(l.color)
                  } else {
                    l.color
                  }
              }
              layers.push({ ..l, color: col, token: "", })
            }
          None => ()
        }
        style.box_shadows = layers
        css_flags = css_flags | 1U
      }
      if parts.outline_touched {
        if !parts.outline_width.is_nan() {
          style.outline_width = parts.outline_width
        }
        if !parts.outline_offset.is_nan() {
          style.outline_offset = parts.outline_offset
        }
        match parts.outline_color {
          Some(c) => style.outline_color = RgbaColor::from_u32(c)
          None => ()
        }
        let w = style.outline_width
        let st = match parts.outline_style {
          Some(s) => s
          None =>
            match style.outline {
              Some(prev) => prev.style
              None =>
                if w > 0.0 {
                  BorderLineStyle::Solid
                } else {
                  BorderLineStyle::None
                }
            }
        }
        if w > 0.0 && st != BorderLineStyle::None {
          style.outline = Some({
            width: w,
            offset: style.outline_offset,
            color: style.outline_color.to_u32(),
            style: st,
          })
        } else {
          style.outline = None
        }
      }
      if parts.gradient_cleared {
        style.gradient = None
        style.background_image = None
      } else {
        match parts.gradient_override {
          Some(g) => {
            style.gradient = Some(g)
            css_flags = css_flags | 2U
          }
          None =>
            match parts.gradient_kind {
              Some(kind) => {
                let stops : Array[GradientStop] = []
                let from_c = parts.from_color.unwrap_or(0x00000000U)
                let fp = if parts.from_pos.is_nan() {
                  0.0
                } else {
                  parts.from_pos
                }
                stops.push(GradientStop::new(from_c, fp))
                match parts.via_color {
                  Some(c) => {
                    let vp = if parts.via_pos.is_nan() {
                      0.5
                    } else {
                      parts.via_pos
                    }
                    stops.push(GradientStop::new(c, vp))
                  }
                  None => ()
                }
                let to_c = match parts.to_color {
                  Some(tc) => tc
                  None =>
                    match parts.from_color {
                      Some(fc) => @tokens.rgba_u32_with_alpha(fc, 0.0)
                      None => 0x00000000U
                    }
                }
                let tp = if parts.to_pos.is_nan() { 1.0 } else { parts.to_pos }
                stops.push(GradientStop::new(to_c, tp))
                let g : GradientSpec = { kind, stops, }
                style.gradient = Some(g)
                css_flags = css_flags | 2U
              }
              None => ()
            }
        }
      }
      match parts.filter {
        Some(f) => {
          match
            (f.drop_shadow, style.custom_props.get("--tw-drop-shadow-color")) {
            (Some(ds), Some(cs)) if ds.contains("var(--tw-drop-shadow-color") => {
              let override_col = if cs == "currentColor" {
                Some(current)
              } else {
                @tokens.parse_css_color(cs)
              }
              match @tokens.parse_drop_shadow(ds, color_override=override_col) {
                Some(op) => upsert_filter_op(f, op)
                None => ()
              }
            }
            _ => ()
          }
          if !f.is_empty() {
            style.filter = Some(f)
            css_flags = css_flags | 4U
          }
        }
        None => ()
      }
      match parts.backdrop_filter {
        Some(bf) if !bf.is_empty() => {
          style.backdrop_filter = Some(bf)
          css_flags = css_flags | 8U
        }
        _ => ()
      }
      if parts.transforms_cleared {
        style.transforms = []
      } else if parts.transforms.length() > 0 {
        style.transforms = parts.transforms
      }
      if parts.trans_cleared {
        style.transition = None
      } else if !parts.trans_dur.is_nan() ||
        !parts.trans_del.is_nan() ||
        parts.trans_spring is Some(_) {
        let dur = if parts.trans_dur.is_nan() { 150.0 } else { parts.trans_dur }
        let del = if parts.trans_del.is_nan() { 0.0 } else { parts.trans_del }
        style.transition = Some(
          TransitionSpec::new(
            duration_ms=dur,
            delay_ms=del,
            spring=parts.trans_spring,
          ),
        )
      }
    }
  }
  match style.letter_spacing_em {
    Some(em) => {
      let fs = match style.font_size {
        Some(s) if s > 0.0 => s
        _ => 14.0
      }
      style.letter_spacing = Some(em * fs)
    }
    None => ()
  }
  if style.font_family is None {
    match design.tokens.fonts.get("sans") {
      Some(def_font) => {
        let norm = default_font_memo.normalize(def_font)
        if norm != "" && norm != "sans" {
          style.font_family = Some(norm)
        }
      }
      None => ()
    }
  }
  let sx_eff = match props_opt {
    Some(props) => props.space_x
    None => local_space_x
  }
  match sx_eff {
    Some(l) if !(l is Auto) =>
      if style.column_gap is None {
        style.column_gap = Some(l)
      }
    _ => ()
  }
  let sy_eff = match props_opt {
    Some(props) => props.space_y
    None => local_space_y
  }
  match sy_eff {
    Some(l) if !(l is Auto) =>
      if style.row_gap is None {
        style.row_gap = Some(l)
      }
    _ => ()
  }
  apply_safe_area_padding(style, ctx.safe_area, ctx.rtl)
  css_flags
}

///|
fn add_safe_area_to_length(cur : CssLength?, inset : Double) -> CssLength? {
  if inset <= 0.0 {
    return cur
  }
  match cur {
    None => Some(CssLength::Points(inset))
    Some(CssLength::Points(px)) => Some(CssLength::Points(px + inset))
    Some(other) => Some(other)
  }
}

///|
fn apply_safe_area_padding(
  style : ResolvedStyle,
  safe_area : (Double, Double, Double, Double),
  rtl : Bool,
) -> Unit {
  if !style.has_safe_area_padding() || safe_area == (0.0, 0.0, 0.0, 0.0) {
    return
  }
  let (raw_t, raw_r, raw_b, raw_l) = safe_area
  let sa_t = if raw_t > 0.0 { raw_t } else { 0.0 }
  let sa_r = if raw_r > 0.0 { raw_r } else { 0.0 }
  let sa_b = if raw_b > 0.0 { raw_b } else { 0.0 }
  let sa_l = if raw_l > 0.0 { raw_l } else { 0.0 }
  if style.safe_area_top && sa_t > 0.0 {
    style.padding_top = add_safe_area_to_length(style.padding_top, sa_t)
  }
  if style.safe_area_bottom && sa_b > 0.0 {
    style.padding_bottom = add_safe_area_to_length(style.padding_bottom, sa_b)
  }
  if style.safe_area_left && sa_l > 0.0 {
    if !rtl && style.padding_start is Some(_) {
      style.padding_start = add_safe_area_to_length(style.padding_start, sa_l)
    } else if rtl && style.padding_end is Some(_) {
      style.padding_end = add_safe_area_to_length(style.padding_end, sa_l)
    } else {
      style.padding_left = add_safe_area_to_length(style.padding_left, sa_l)
    }
  }
  if style.safe_area_right && sa_r > 0.0 {
    if rtl && style.padding_start is Some(_) {
      style.padding_start = add_safe_area_to_length(style.padding_start, sa_r)
    } else if !rtl && style.padding_end is Some(_) {
      style.padding_end = add_safe_area_to_length(style.padding_end, sa_r)
    } else {
      style.padding_right = add_safe_area_to_length(style.padding_right, sa_r)
    }
  }
}

///|
/// Apply all matching rules in `self` onto `style` and `props` using `ctx` and
/// `design`, updating structured typed fields only (omitting CSS string
/// formatting of `box_shadow`, `background_image`, `filter_css`, and
/// `backdrop_filter_css` so native backends can DCE CSS serializers).
pub fn CompiledClassList::apply_with_props_typed(
  self : CompiledClassList,
  ctx : TwContext,
  design : DesignSystemSpec,
  style : ResolvedStyle,
  props : ClassProps,
) -> Unit {
  ignore(self.apply_with_props_core(ctx, design, style, Some(props)))
}

///|
fn CompiledClassList::apply_with_css_core(
  self : CompiledClassList,
  ctx : TwContext,
  design : DesignSystemSpec,
  style : ResolvedStyle,
  props_opt : ClassProps?,
) -> Unit {
  let flags = self.apply_with_props_core(ctx, design, style, props_opt)
  if (flags & 1U) != 0U {
    style.box_shadow = Some(@tokens.box_shadows_to_css(style.box_shadows))
  }
  if (flags & 2U) != 0U {
    match style.gradient {
      Some(g) => style.background_image = Some(g.to_css())
      None => ()
    }
  }
  if (flags & 4U) != 0U {
    match style.filter {
      Some(f) => style.filter_css = Some(f.to_css())
      None => ()
    }
  }
  if (flags & 8U) != 0U {
    match style.backdrop_filter {
      Some(bf) => style.backdrop_filter_css = Some(bf.to_css())
      None => ()
    }
  }
}

///|
/// Apply all matching rules in `self` onto `style` and `props` using `ctx` and `design`.
pub fn CompiledClassList::apply_with_props(
  self : CompiledClassList,
  ctx : TwContext,
  design : DesignSystemSpec,
  style : ResolvedStyle,
  props : ClassProps,
) -> Unit {
  self.apply_with_css_core(ctx, design, style, Some(props))
}

///|
/// Apply all matching rules in `self` onto `style` for `ctx` and `design`.
pub fn CompiledClassList::apply(
  self : CompiledClassList,
  ctx : TwContext,
  style : ResolvedStyle,
  design~ : DesignSystemSpec = default_design_system(),
) -> Unit {
  self.apply_with_css_core(ctx, design, style, None)
}

///|
/// Return the exact CSS cascade ownership bitmask (`OWN_TEXT_*`) of typography
/// properties explicitly declared by matching rules in `self` under `ctx`.
pub fn CompiledClassList::own_text_mask(
  self : CompiledClassList,
  ctx : TwContext,
) -> Int32 {
  let mut mask = 0
  for rule in self.rules {
    if !rule.cond.matches(ctx) {
      continue
    }
    for decl in rule.decls {
      match decl {
        SetTextColor(Some(_)) | SetTextTheme(_, _) =>
          mask = mask | OWN_TEXT_COLOR
        SetTextColor(None) => mask = mask & OWN_TEXT_COLOR.lnot()
        SetFontSize(_) => mask = mask | OWN_TEXT_FONT_SIZE
        SetFontWeight(_) => mask = mask | OWN_TEXT_FONT_WEIGHT
        SetFontFamily(Some(_)) => mask = mask | OWN_TEXT_FONT_FAMILY
        SetFontFamily(None) => mask = mask & OWN_TEXT_FONT_FAMILY.lnot()
        SetItalic(_) => mask = mask | OWN_TEXT_ITALIC
        SetDefaultLineHeightPoints(_)
        | SetLineHeightMult(_)
        | SetLineHeightPoints(_)
        | SetLineHeightEm(_) => mask = mask | OWN_TEXT_LINE_HEIGHT
        SetLetterSpacing(_) | SetLetterSpacingEm(_) =>
          mask = mask | OWN_TEXT_LETTER_SPACING
        SetTextAlign(_) => mask = mask | OWN_TEXT_ALIGN
        SetNumberOfLines(_) | SetTruncate(true) =>
          mask = mask | OWN_TEXT_MAX_LINES
        SetTruncate(false) => mask = mask & OWN_TEXT_MAX_LINES.lnot()
        SetTextDecoration(_) => mask = mask | OWN_TEXT_DECORATION
        SetCssProp("font-weight", _) => mask = mask | OWN_TEXT_FONT_WEIGHT
        SetCssProp("letter-spacing", _) => mask = mask | OWN_TEXT_LETTER_SPACING
        _ => ()
      }
    }
  }
  mask
}

///|
/// Resolve a CSS custom property name against `design.tokens.vars`, falling back
/// to `design.resolve_number` (`<num>px`) for numeric tokens like `--lift-x`/`--press-y`.
fn lookup_design_var_or_num(
  design : DesignSystemSpec,
  name : StringView,
) -> String? {
  match design.resolve_var(name) {
    Some(v) => Some(v)
    None => design.resolve_number(name).map(fn(n) { "\{n}px" })
  }
}

///|
/// Resolve a CSS atom, expanding `var(--name[, fallback])` against `design`.
fn resolve_css_var_atom(design : DesignSystemSpec, raw : StringView) -> String {
  let t = raw.trim()
  match t.strip_prefix("var(") {
    Some(rest) =>
      match rest.strip_suffix(")") {
        Some(inner) =>
          match inner.split_once(",") {
            Some((lhs, rhs)) => {
              let name = lhs.trim()
              if starts_with(name, "--") {
                match lookup_design_var_or_num(design, name) {
                  Some(v) => v
                  None => rhs.trim().to_owned()
                }
              } else {
                rhs.trim().to_owned()
              }
            }
            None => {
              let name = inner.trim()
              if starts_with(name, "--") {
                lookup_design_var_or_num(design, name).unwrap_or("")
              } else {
                ""
              }
            }
          }
        None => t.to_owned()
      }
    None => t.to_owned()
  }
}

///|
/// Split a CSS value on top-level ASCII whitespace and `_` separators outside `(...)`.
fn split_top_level_css_atoms(s : StringView) -> Array[StringView] {
  let out : Array[StringView] = []
  let len = s.length()
  let mut i = 0
  let mut depth = 0
  let is_sep = fn(cu : UInt16, d : Int32) -> Bool {
    d == 0 && (is_ws_cu(cu) || cu == 95)
  }
  while i < len {
    while i < len && is_sep(s.unsafe_get(i), depth) {
      i = i + 1
    }
    if i >= len {
      break
    }
    let start = i
    while i < len {
      let cu = s.unsafe_get(i)
      if cu == 40 {
        depth = depth + 1
      } else if cu == 41 && depth > 0 {
        depth = depth - 1
      } else if is_sep(cu, depth) {
        break
      }
      i = i + 1
    }
    out.push(s.clamped_view(start~, end=i))
  }
  out
}

///|
/// Parse a unitless multiplier or `%` factor (e.g. `"1.25"` -> `1.25`, `"180%"` -> `1.8`).
fn parse_css_factor_num(raw : StringView) -> Double? {
  let t = raw.trim()
  match t.strip_suffix("%") {
    Some(p) => {
      let v = parse_double_nan(p)
      if !v.is_nan() {
        Some(v / 100.0)
      } else {
        None
      }
    }
    None => {
      let v = parse_double_nan(t)
      if !v.is_nan() {
        Some(v)
      } else {
        None
      }
    }
  }
}

///|
fn parse_css_angle_deg(raw : StringView) -> Double? {
  let t = raw.trim().to_owned().to_lower()
  if t.length() == 0 {
    return None
  }
  if t == "0" || t == "+0" || t == "-0" {
    return Some(0.0)
  }
  match t.strip_suffix("deg") {
    Some(n) => {
      let v = parse_double_nan(n)
      return if !v.is_nan() { Some(v) } else { None }
    }
    None => ()
  }
  match t.strip_suffix("turn") {
    Some(n) => {
      let v = parse_double_nan(n)
      return if !v.is_nan() { Some(v * 360.0) } else { None }
    }
    None => ()
  }
  match t.strip_suffix("grad") {
    Some(n) => {
      let v = parse_double_nan(n)
      return if !v.is_nan() { Some(v * 0.9) } else { None }
    }
    None => ()
  }
  match t.strip_suffix("rad") {
    Some(n) => {
      let v = parse_double_nan(n)
      return if !v.is_nan() { Some(v * 57.29577951308232) } else { None }
    }
    None => ()
  }
  let v = parse_double_nan(t)
  if !v.is_nan() && v == 0.0 {
    Some(0.0)
  } else {
    None
  }
}

///|
/// Parse space-separated CSS filter functions into a `FilterSpec`, populating
/// both the ordered `ops` pipeline and the legacy flat fields.
fn parse_css_filter_into(rv : StringView, target : FilterSpec) -> Unit {
  for tok in split_top_level_css_atoms(rv) {
    match tok.split_once("(") {
      Some((fn_name, rest)) =>
        match rest.strip_suffix(")") {
          Some(arg) =>
            match fn_name.trim().to_owned().to_lower() {
              "blur" => {
                let px = parse_css_length_px(arg)
                if !px.is_nan() && px >= 0.0 {
                  target.blur_px = Some(px)
                  target.ops.push(Blur(px))
                }
              }
              "brightness" =>
                if parse_css_factor_num(arg) is Some(v) && v >= 0.0 {
                  target.brightness = Some(v)
                  target.ops.push(Brightness(v))
                }
              "saturate" =>
                if parse_css_factor_num(arg) is Some(v) && v >= 0.0 {
                  target.saturate = Some(v)
                  target.ops.push(Saturate(v))
                }
              "contrast" =>
                if parse_css_factor_num(arg) is Some(v) && v >= 0.0 {
                  target.contrast = Some(v)
                  target.ops.push(Contrast(v))
                }
              "opacity" =>
                if parse_css_factor_num(arg) is Some(v) && v >= 0.0 {
                  let clamped = v.clamp(min=0.0, max=1.0)
                  target.opacity = Some(clamped)
                  target.ops.push(Opacity(clamped))
                }
              "grayscale" =>
                if parse_css_factor_num(arg) is Some(v) && v >= 0.0 {
                  let clamped = v.clamp(min=0.0, max=1.0)
                  target.grayscale = Some(clamped)
                  target.ops.push(Grayscale(clamped))
                }
              "sepia" =>
                if parse_css_factor_num(arg) is Some(v) && v >= 0.0 {
                  let clamped = v.clamp(min=0.0, max=1.0)
                  target.sepia = Some(clamped)
                  target.ops.push(Sepia(clamped))
                }
              "invert" =>
                if parse_css_factor_num(arg) is Some(v) && v >= 0.0 {
                  let clamped = v.clamp(min=0.0, max=1.0)
                  target.invert = Some(clamped)
                  target.ops.push(Invert(clamped))
                }
              "hue-rotate" =>
                if parse_css_angle_deg(arg) is Some(deg) {
                  target.hue_rotate_deg = Some(deg)
                  target.ops.push(HueRotate(deg))
                }
              "drop-shadow" => {
                let raw_ds = arg.trim().to_owned()
                if raw_ds.length() > 0 && raw_ds != "none" {
                  target.drop_shadow = Some(raw_ds)
                  if @tokens.parse_drop_shadow(raw_ds) is Some(op) {
                    target.ops.push(op)
                  }
                }
              }
              _ => ()
            }
          None => ()
        }
      None => ()
    }
  }
}

///|
fn expand_css_atoms(design : DesignSystemSpec, v : StringView) -> Array[String] {
  let raw_atoms = split_top_level_css_atoms(v)
  let out : Array[String] = []
  for a in raw_atoms {
    let rv = resolve_css_var_atom(design, a)
    let sub = split_top_level_css_atoms(rv)
    if sub.length() == 0 {
      out.push("")
    } else {
      for s in sub {
        out.push(s.to_owned())
      }
    }
  }
  out
}

///|
fn split_top_level_css_commas(s : StringView) -> Array[StringView] {
  let out : Array[StringView] = []
  let len = s.length()
  let mut start = 0
  let mut depth = 0
  for i in 0..<len {
    let cu = s.unsafe_get(i)
    if cu == 40 {
      depth = depth + 1
    } else if cu == 41 && depth > 0 {
      depth = depth - 1
    } else if cu == 44 && depth == 0 {
      out.push(s.clamped_view(start~, end=i).trim())
      start = i + 1
    }
  }
  if start <= len {
    let tail = s.clamped_view(start~, end=len).trim()
    if !tail.is_empty() || out.length() > 0 {
      out.push(tail)
    }
  }
  out
}

///|
fn parse_translate_atom(raw : StringView, is_y : Bool) -> TransformOp? {
  let t = raw.trim()
  if t.is_empty() || t == "none" {
    return None
  }
  match t.strip_suffix("%") {
    Some(p) => {
      let pct = parse_double_nan(p)
      return if !pct.is_nan() {
        Some(if is_y { TranslateYPercent(pct) } else { TranslateXPercent(pct) })
      } else {
        None
      }
    }
    None => ()
  }
  let px = parse_css_length_px(t)
  if !px.is_nan() {
    Some(if is_y { TranslateY(px) } else { TranslateX(px) })
  } else {
    None
  }
}

///|
fn parse_translate_z_atom(raw : StringView) -> TransformOp? {
  let t = raw.trim()
  if t.is_empty() || t == "none" || t.has_suffix("%") {
    return None
  }
  let px = parse_css_length_px(t)
  if !px.is_nan() {
    Some(TranslateZ(px))
  } else {
    None
  }
}

///|
/// Parse space-separated CSS `transform` functions into an ordered list of
/// `TransformOp` values, preserving explicit multi-op sequences in source order.
fn parse_css_transform_list(
  design : DesignSystemSpec,
  rv : StringView,
) -> Array[TransformOp] {
  let out : Array[TransformOp] = []
  for tok in split_top_level_css_atoms(rv) {
    match tok.split_once("(") {
      Some((fn_name, rest)) =>
        match rest.strip_suffix(")") {
          Some(raw_arg) => {
            let name = fn_name.trim().to_owned().to_lower()
            let args = split_top_level_css_commas(raw_arg)
            match name {
              "translatex" =>
                if args.length() == 1 {
                  let a0 = resolve_css_var_atom(design, args[0])
                  if parse_translate_atom(a0, false) is Some(op) {
                    out.push(op)
                  }
                }
              "translatey" =>
                if args.length() == 1 {
                  let a0 = resolve_css_var_atom(design, args[0])
                  if parse_translate_atom(a0, true) is Some(op) {
                    out.push(op)
                  }
                }
              "translatez" =>
                if args.length() == 1 {
                  let a0 = resolve_css_var_atom(design, args[0])
                  if parse_translate_z_atom(a0) is Some(op) {
                    out.push(op)
                  }
                }
              "translate" =>
                if args.length() == 1 {
                  let a0 = resolve_css_var_atom(design, args[0])
                  if parse_translate_atom(a0, false) is Some(op) {
                    out.push(op)
                  }
                } else if args.length() == 2 {
                  let a0 = resolve_css_var_atom(design, args[0])
                  let a1 = resolve_css_var_atom(design, args[1])
                  match
                    (
                      parse_translate_atom(a0, false),
                      parse_translate_atom(a1, true),
                    ) {
                    (Some(ox), Some(oy)) => {
                      out.push(ox)
                      out.push(oy)
                    }
                    _ => ()
                  }
                }
              "translate3d" =>
                if args.length() == 3 {
                  let a0 = resolve_css_var_atom(design, args[0])
                  let a1 = resolve_css_var_atom(design, args[1])
                  let a2 = resolve_css_var_atom(design, args[2])
                  match
                    (
                      parse_translate_atom(a0, false),
                      parse_translate_atom(a1, true),
                      parse_translate_z_atom(a2),
                    ) {
                    (Some(ox), Some(oy), Some(oz)) => {
                      out.push(ox)
                      out.push(oy)
                      out.push(oz)
                    }
                    _ => ()
                  }
                }
              "scalex" =>
                if args.length() == 1 {
                  let a0 = resolve_css_var_atom(design, args[0])
                  if parse_css_factor_num(a0) is Some(s) {
                    out.push(ScaleX(s))
                  }
                }
              "scaley" =>
                if args.length() == 1 {
                  let a0 = resolve_css_var_atom(design, args[0])
                  if parse_css_factor_num(a0) is Some(s) {
                    out.push(ScaleY(s))
                  }
                }
              "scalez" =>
                if args.length() == 1 {
                  let a0 = resolve_css_var_atom(design, args[0])
                  if parse_css_factor_num(a0) is Some(s) {
                    out.push(ScaleZ(s))
                  }
                }
              "scale" =>
                if args.length() == 1 {
                  let a0 = resolve_css_var_atom(design, args[0])
                  if parse_css_factor_num(a0) is Some(s) {
                    out.push(ScaleX(s))
                    out.push(ScaleY(s))
                  }
                } else if args.length() == 2 {
                  let a0 = resolve_css_var_atom(design, args[0])
                  let a1 = resolve_css_var_atom(design, args[1])
                  match (parse_css_factor_num(a0), parse_css_factor_num(a1)) {
                    (Some(sx), Some(sy)) => {
                      out.push(ScaleX(sx))
                      out.push(ScaleY(sy))
                    }
                    _ => ()
                  }
                }
              "scale3d" =>
                if args.length() == 3 {
                  let a0 = resolve_css_var_atom(design, args[0])
                  let a1 = resolve_css_var_atom(design, args[1])
                  let a2 = resolve_css_var_atom(design, args[2])
                  match
                    (
                      parse_css_factor_num(a0),
                      parse_css_factor_num(a1),
                      parse_css_factor_num(a2),
                    ) {
                    (Some(sx), Some(sy), Some(sz)) => {
                      out.push(ScaleX(sx))
                      out.push(ScaleY(sy))
                      out.push(ScaleZ(sz))
                    }
                    _ => ()
                  }
                }
              "rotate" =>
                if args.length() == 1 {
                  let a0 = resolve_css_var_atom(design, args[0])
                  if parse_css_angle_deg(a0) is Some(deg) {
                    out.push(RotateDeg(deg))
                  }
                }
              "rotatex" =>
                if args.length() == 1 {
                  let a0 = resolve_css_var_atom(design, args[0])
                  if parse_css_angle_deg(a0) is Some(deg) {
                    out.push(RotateX(deg))
                  }
                }
              "rotatey" =>
                if args.length() == 1 {
                  let a0 = resolve_css_var_atom(design, args[0])
                  if parse_css_angle_deg(a0) is Some(deg) {
                    out.push(RotateY(deg))
                  }
                }
              "rotatez" =>
                if args.length() == 1 {
                  let a0 = resolve_css_var_atom(design, args[0])
                  if parse_css_angle_deg(a0) is Some(deg) {
                    out.push(RotateZ(deg))
                  }
                }
              "skewx" =>
                if args.length() == 1 {
                  let a0 = resolve_css_var_atom(design, args[0])
                  if parse_css_angle_deg(a0) is Some(deg) {
                    out.push(SkewX(deg))
                  }
                }
              "skewy" =>
                if args.length() == 1 {
                  let a0 = resolve_css_var_atom(design, args[0])
                  if parse_css_angle_deg(a0) is Some(deg) {
                    out.push(SkewY(deg))
                  }
                }
              "skew" =>
                if args.length() == 1 {
                  let a0 = resolve_css_var_atom(design, args[0])
                  if parse_css_angle_deg(a0) is Some(deg) {
                    out.push(SkewX(deg))
                  }
                } else if args.length() == 2 {
                  let a0 = resolve_css_var_atom(design, args[0])
                  let a1 = resolve_css_var_atom(design, args[1])
                  match (parse_css_angle_deg(a0), parse_css_angle_deg(a1)) {
                    (Some(ax), Some(ay)) => {
                      out.push(SkewX(ax))
                      out.push(SkewY(ay))
                    }
                    _ => ()
                  }
                }
              "perspective" =>
                if args.length() == 1 {
                  let a0 = resolve_css_var_atom(design, args[0])
                  let px = parse_css_length_px(a0)
                  if !px.is_nan() && px >= 0.0 {
                    out.push(Perspective(px))
                  }
                }
              _ => ()
            }
          }
          None => ()
        }
      None => ()
    }
  }
  out
}

///|
/// Project arbitrary `[prop:val]` / `var(--...)` declarations into typed
/// `ResolvedStyle` & `ClassProps` fields so native backends receive design tokens.
fn apply_arbitrary_css_prop_typed(
  k : String,
  v : String,
  design : DesignSystemSpec,
  style : ResolvedStyle,
  props_opt : ClassProps?,
  parts_opt : AccumParts?,
) -> Unit {
  match k {
    "user-select" =>
      match UserSelect::parse(v) {
        Some(mode) => {
          let legacy : Bool? = match mode {
            None_ => Some(false)
            Text => Some(true)
            Auto | All => None
          }
          match props_opt {
            Some(props) => {
              props.user_select = legacy
              props.user_select_mode = Some(mode)
            }
            None => ()
          }
          style.user_select = legacy
          style.user_select_mode = Some(mode)
        }
        None => ()
      }
    "text-transform" => {
      let rv = resolve_css_var_atom(design, v)
      match rv.trim() {
        "uppercase" => style.text_transform = Some(TextTransform::Uppercase)
        "lowercase" => style.text_transform = Some(TextTransform::Lowercase)
        "capitalize" => style.text_transform = Some(TextTransform::Capitalize)
        "none" => style.text_transform = Some(TextTransform::None_)
        _ => ()
      }
    }
    "font-weight" => {
      let rv = resolve_css_var_atom(design, v)
      let trimmed = rv.trim()
      let w_opt = match @tokens.font_weight_value(trimmed) {
        Some(w) => Some(w)
        None =>
          match parse_int_opt(trimmed) {
            Some(n) if n >= 100 && n <= 1000 => Some(n)
            _ => None
          }
      }
      if w_opt is Some(w) {
        style.font_weight = Some(w)
        style.own_text_mask = style.own_text_mask | OWN_TEXT_FONT_WEIGHT
      }
    }
    "letter-spacing" => {
      let rv = resolve_css_var_atom(design, v)
      let trimmed = rv.trim()
      if trimmed == "normal" {
        style.letter_spacing = Some(0.0)
        style.letter_spacing_em = None
        style.own_text_mask = style.own_text_mask | OWN_TEXT_LETTER_SPACING
      } else {
        match trimmed.strip_suffix("em") {
          Some(e) if !trimmed.has_suffix("rem") => {
            let em = parse_double_nan(e)
            if !em.is_nan() {
              style.letter_spacing_em = Some(em)
              style.own_text_mask = style.own_text_mask |
                OWN_TEXT_LETTER_SPACING
            }
          }
          _ => {
            let px = parse_css_length_px(trimmed)
            if !px.is_nan() {
              style.letter_spacing = Some(px)
              style.letter_spacing_em = None
              style.own_text_mask = style.own_text_mask |
                OWN_TEXT_LETTER_SPACING
            }
          }
        }
      }
    }
    "text-shadow" => {
      let rv = resolve_css_var_atom(design, v)
      let trimmed = rv.trim()
      if trimmed.is_empty() || trimmed == "none" {
        style.text_shadow = None
      } else {
        style.text_shadow = Some(trimmed.to_owned())
      }
    }
    "backdrop-filter" => {
      let rv = resolve_css_var_atom(design, v)
      let trimmed = rv.trim()
      if parts_opt is Some(parts) {
        if trimmed.is_empty() || trimmed == "none" {
          parts.backdrop_filter = None
        } else {
          let fresh = FilterSpec::default()
          parse_css_filter_into(trimmed, fresh)
          parts.backdrop_filter = Some(fresh)
        }
      }
    }
    "filter" => {
      let rv = resolve_css_var_atom(design, v)
      let trimmed = rv.trim()
      if parts_opt is Some(parts) {
        if trimmed.is_empty() || trimmed == "none" {
          parts.filter = None
        } else {
          let fresh = FilterSpec::default()
          parse_css_filter_into(trimmed, fresh)
          parts.filter = Some(fresh)
        }
      }
    }
    "scale" =>
      if parts_opt is Some(parts) {
        let atoms = expand_css_atoms(design, v)
        if atoms.length() == 1 && atoms[0] == "none" {
          let r1 = remove_transform_slot(parts, ScaleX(1.0))
          let r2 = remove_transform_slot(parts, ScaleY(1.0))
          let r3 = remove_transform_slot(parts, ScaleZ(1.0))
          if (r1 || r2 || r3) && parts.transforms.length() == 0 {
            parts.transforms_cleared = true
          }
        } else if atoms.length() == 1 {
          if parse_css_factor_num(atoms[0]) is Some(s) {
            upsert_transform_op(parts, ScaleX(s))
            upsert_transform_op(parts, ScaleY(s))
          }
        } else if atoms.length() == 2 {
          match
            (parse_css_factor_num(atoms[0]), parse_css_factor_num(atoms[1])) {
            (Some(sx), Some(sy)) => {
              upsert_transform_op(parts, ScaleX(sx))
              upsert_transform_op(parts, ScaleY(sy))
            }
            _ => ()
          }
        } else if atoms.length() == 3 {
          match
            (
              parse_css_factor_num(atoms[0]),
              parse_css_factor_num(atoms[1]),
              parse_css_factor_num(atoms[2]),
            ) {
            (Some(sx), Some(sy), Some(sz)) => {
              upsert_transform_op(parts, ScaleX(sx))
              upsert_transform_op(parts, ScaleY(sy))
              upsert_transform_op(parts, ScaleZ(sz))
            }
            _ => ()
          }
        }
      }
    "translate" =>
      if parts_opt is Some(parts) {
        let atoms = expand_css_atoms(design, v)
        if atoms.length() == 1 && atoms[0] == "none" {
          let r1 = remove_transform_slot(parts, TranslateX(0.0))
          let r2 = remove_transform_slot(parts, TranslateY(0.0))
          let r3 = remove_transform_slot(parts, TranslateZ(0.0))
          if (r1 || r2 || r3) && parts.transforms.length() == 0 {
            parts.transforms_cleared = true
          }
        } else if atoms.length() == 1 {
          if parse_translate_atom(atoms[0], false) is Some(op_x) {
            upsert_transform_op(parts, op_x)
            ignore(remove_transform_slot(parts, TranslateY(0.0)))
            ignore(remove_transform_slot(parts, TranslateZ(0.0)))
          }
        } else if atoms.length() >= 2 {
          if parse_translate_atom(atoms[0], false) is Some(op_x) {
            upsert_transform_op(parts, op_x)
          }
          if parse_translate_atom(atoms[1], true) is Some(op_y) {
            upsert_transform_op(parts, op_y)
          }
          if atoms.length() >= 3 {
            if parse_translate_z_atom(atoms[2]) is Some(op_z) {
              upsert_transform_op(parts, op_z)
            }
          } else {
            ignore(remove_transform_slot(parts, TranslateZ(0.0)))
          }
        }
      }
    "rotate" =>
      if parts_opt is Some(parts) {
        let atoms = expand_css_atoms(design, v)
        if atoms.length() == 1 && atoms[0] == "none" {
          let r1 = remove_transform_slot(parts, RotateDeg(0.0))
          let r2 = remove_transform_slot(parts, RotateX(0.0))
          let r3 = remove_transform_slot(parts, RotateY(0.0))
          if (r1 || r2 || r3) && parts.transforms.length() == 0 {
            parts.transforms_cleared = true
          }
        } else if atoms.length() == 1 {
          if parse_css_angle_deg(atoms[0]) is Some(deg) {
            upsert_transform_op(parts, RotateDeg(deg))
          }
        } else if atoms.length() == 2 {
          let a0_low = atoms[0].to_lower()
          let a1_low = atoms[1].to_lower()
          let parsed : TransformOp? = match a0_low {
            "x" => parse_css_angle_deg(atoms[1]).map(fn(d) { RotateX(d) })
            "y" => parse_css_angle_deg(atoms[1]).map(fn(d) { RotateY(d) })
            "z" => parse_css_angle_deg(atoms[1]).map(fn(d) { RotateZ(d) })
            _ =>
              match a1_low {
                "x" => parse_css_angle_deg(atoms[0]).map(fn(d) { RotateX(d) })
                "y" => parse_css_angle_deg(atoms[0]).map(fn(d) { RotateY(d) })
                "z" => parse_css_angle_deg(atoms[0]).map(fn(d) { RotateZ(d) })
                _ => None
              }
          }
          if parsed is Some(op) {
            upsert_transform_op(parts, op)
          }
        }
      }
    "transform" =>
      if parts_opt is Some(parts) {
        let rv = resolve_css_var_atom(design, v)
        let trimmed = rv.trim()
        if trimmed == "none" {
          parts.transforms.clear()
          parts.transforms_cleared = true
        } else if !trimmed.is_empty() {
          let parsed = parse_css_transform_list(design, trimmed)
          if parsed.length() > 0 {
            parts.transforms.clear()
            for op in parsed {
              parts.transforms.push(op)
            }
            parts.transforms_cleared = false
          }
        }
      }
    _ => ()
  }
}

///|
/// Resolve all matching rules in `self` into a fresh `ResolvedStyle` for `ctx` and `design`.
pub fn CompiledClassList::resolve(
  self : CompiledClassList,
  ctx : TwContext,
  design~ : DesignSystemSpec = default_design_system(),
) -> ResolvedStyle {
  let style = ResolvedStyle::default()
  self.apply(ctx, style, design~)
  style
}

///|
/// One-entry memo for `@tokens.normalize_font_family_stack`, a pure function of
/// its input. Resolving a style normalizes the design's default `sans` stack
/// (and any `font-*` stack) on every call; the input is almost always the same
/// immutable string, so the split/trim/join work runs once per distinct stack.
priv struct FontStackMemo {
  mut k0 : String
  mut v0 : String
  mut k1 : String
  mut v1 : String
  mut k2 : String
  mut v2 : String
  mut k3 : String
  mut v3 : String
  mut next_slot : Int32
}

///|
fn FontStackMemo::new() -> FontStackMemo {
  {
    k0: "",
    v0: "",
    k1: "",
    v1: "",
    k2: "",
    v2: "",
    k3: "",
    v3: "",
    next_slot: 0,
  }
}

///|
let default_font_memo : FontStackMemo = FontStackMemo::new()

///|
let explicit_font_memo : FontStackMemo = FontStackMemo::new()

///|
fn FontStackMemo::normalize(self : FontStackMemo, raw : String) -> String {
  if self.k0.length() > 0 && (physical_equal(self.k0, raw) || self.k0 == raw) {
    return self.v0
  }
  if self.k1.length() > 0 && (physical_equal(self.k1, raw) || self.k1 == raw) {
    return self.v1
  }
  if self.k2.length() > 0 && (physical_equal(self.k2, raw) || self.k2 == raw) {
    return self.v2
  }
  if self.k3.length() > 0 && (physical_equal(self.k3, raw) || self.k3 == raw) {
    return self.v3
  }
  let v = @tokens.normalize_font_family_stack(raw)
  match self.next_slot {
    0 => {
      self.k0 = raw
      self.v0 = v
    }
    1 => {
      self.k1 = raw
      self.v1 = v
    }
    2 => {
      self.k2 = raw
      self.v2 = v
    }
    _ => {
      self.k3 = raw
      self.v3 = v
    }
  }
  self.next_slot = (self.next_slot + 1) & 3
  v
}
