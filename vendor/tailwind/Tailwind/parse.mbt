/// - **Overlay**: builder-values — Tailwind v4 token parser, keyword utilities, and deterministic cascade sorter (`parse_tw_classes`).

///|
#inline
fn sv_cmp_str(a : StringView, b : String) -> Int32 {
  let la = a.length()
  let lb = b.length()
  let n = if la < lb { la } else { lb }
  for i in 0..<n {
    let ca = a.unsafe_get(i)
    let cb = b.unsafe_get(i)
    if ca != cb {
      return if ca < cb { -1 } else { 1 }
    }
  }
  if la < lb {
    -1
  } else if la > lb {
    1
  } else {
    0
  }
}

///|
fn[V] bsearch_sv_kv(table : ReadOnlyArray[(String, V)], key : StringView) -> V? {
  let mut lo = 0
  let mut hi = table.length() - 1
  while lo <= hi {
    let mid = lo + (hi - lo) / 2
    let entry = table[mid]
    let c = sv_cmp_str(key, entry.0)
    if c == 0 {
      return Some(entry.1)
    } else if c < 0 {
      hi = mid - 1
    } else {
      lo = mid + 1
    }
  }
  None
}

///|
fn[A, B] bsearch_sv_kv2_idx(
  table : ReadOnlyArray[(String, A, B)],
  key : StringView,
) -> Int32 {
  let mut lo = 0
  let mut hi = table.length() - 1
  while lo <= hi {
    let mid = lo + (hi - lo) / 2
    let c = sv_cmp_str(key, table[mid].0)
    if c == 0 {
      return mid
    } else if c < 0 {
      hi = mid - 1
    } else {
      lo = mid + 1
    }
  }
  -1
}

///|
fn bsearch_sv_set(table : ReadOnlyArray[String], key : StringView) -> Bool {
  let mut lo = 0
  let mut hi = table.length() - 1
  while lo <= hi {
    let mid = lo + (hi - lo) / 2
    let c = sv_cmp_str(key, table[mid])
    if c == 0 {
      return true
    } else if c < 0 {
      hi = mid - 1
    } else {
      lo = mid + 1
    }
  }
  false
}

///|
/// Pure-constant keyword utility table: every value is a compile-time constant
/// (no 0-arg constructors of tagged enums or global refs) so MoonBit emits the
/// entire table as static rodata with zero `moonbit_init` code.
let keyword_utility_table : ReadOnlyArray[(String, TwDecl)] = [
  ("@container", SetContainer("")),
  ("absolute", SetPosition(Position::Absolute)),
  ("appearance-auto", SetAppearance("auto")),
  ("appearance-none", SetAppearance("none")),
  ("bg-gradient-to-b", SetGradientKind(Some(GradientKindSpec::Linear(180.0)))),
  ("bg-gradient-to-bl", SetGradientKind(Some(GradientKindSpec::Linear(225.0)))),
  ("bg-gradient-to-br", SetGradientKind(Some(GradientKindSpec::Linear(135.0)))),
  ("bg-gradient-to-l", SetGradientKind(Some(GradientKindSpec::Linear(270.0)))),
  ("bg-gradient-to-r", SetGradientKind(Some(GradientKindSpec::Linear(90.0)))),
  ("bg-gradient-to-t", SetGradientKind(Some(GradientKindSpec::Linear(0.0)))),
  ("bg-gradient-to-tl", SetGradientKind(Some(GradientKindSpec::Linear(315.0)))),
  ("bg-gradient-to-tr", SetGradientKind(Some(GradientKindSpec::Linear(45.0)))),
  ("bg-linear-to-b", SetGradientKind(Some(GradientKindSpec::Linear(180.0)))),
  ("bg-linear-to-bl", SetGradientKind(Some(GradientKindSpec::Linear(225.0)))),
  ("bg-linear-to-br", SetGradientKind(Some(GradientKindSpec::Linear(135.0)))),
  ("bg-linear-to-l", SetGradientKind(Some(GradientKindSpec::Linear(270.0)))),
  ("bg-linear-to-r", SetGradientKind(Some(GradientKindSpec::Linear(90.0)))),
  ("bg-linear-to-t", SetGradientKind(Some(GradientKindSpec::Linear(0.0)))),
  ("bg-linear-to-tl", SetGradientKind(Some(GradientKindSpec::Linear(315.0)))),
  ("bg-linear-to-tr", SetGradientKind(Some(GradientKindSpec::Linear(45.0)))),
  ("block", SetDisplay(Display::Block)),
  ("border-dashed", SetBorderStyle(BorderLineStyle::Dashed)),
  ("border-dotted", SetBorderStyle(BorderLineStyle::Dotted)),
  ("border-double", SetBorderStyle(BorderLineStyle::Double)),
  ("border-hidden", SetBorderStyle(BorderLineStyle::None)),
  ("border-none", SetBorderStyle(BorderLineStyle::None)),
  ("border-solid", SetBorderStyle(BorderLineStyle::Solid)),
  ("box-border", SetBoxSizing(BoxSizing::BorderBox)),
  ("box-content", SetBoxSizing(BoxSizing::ContentBox)),
  ("break-all", SetWordBreak("break-all")),
  ("break-keep", SetWordBreak("keep-all")),
  ("break-words", SetOverflowWrap("break-word")),
  ("capitalize", SetTextTransform(TextTransform::Capitalize)),
  ("col-end-auto", SetGridColEnd(Some(0))),
  ("col-span-full", SetColSpan(Some(-1))),
  ("collapse", SetVisibilityHidden(true)),
  ("content-around", SetAlignContent(AlignContent::SpaceAround)),
  ("content-between", SetAlignContent(AlignContent::SpaceBetween)),
  ("content-center", SetAlignContent(AlignContent::Center)),
  ("content-end", SetAlignContent(AlignContent::FlexEnd)),
  ("content-evenly", SetAlignContent(AlignContent::SpaceEvenly)),
  ("content-normal", SetAlignContent(AlignContent::Stretch)),
  ("content-start", SetAlignContent(AlignContent::FlexStart)),
  ("content-stretch", SetAlignContent(AlignContent::Stretch)),
  ("contents", SetDisplay(Display::Contents)),
  ("corner-bevel", SetCornerCurve(CornerCurve::Bevel)),
  ("corner-continuous", SetCornerCurve(CornerCurve::Continuous)),
  ("corner-round", SetCornerCurve(CornerCurve::Circular)),
  ("corner-square", SetCornerCurve(CornerCurve::Square)),
  ("corner-squircle", SetCornerCurve(CornerCurve::Continuous)),
  ("diagonal-fractions", SetFontVariantNumeric("diagonal-fractions")),
  ("divide-dashed", SetDivideStyle(BorderLineStyle::Dashed)),
  ("divide-dotted", SetDivideStyle(BorderLineStyle::Dotted)),
  ("divide-double", SetDivideStyle(BorderLineStyle::Double)),
  ("divide-none", SetDivideStyle(BorderLineStyle::None)),
  ("divide-solid", SetDivideStyle(BorderLineStyle::Solid)),
  ("divide-x-reverse", SetDivideReverse(true, false)),
  ("divide-y-reverse", SetDivideReverse(false, true)),
  ("fixed", SetPosition(Position::Fixed)),
  ("flex", SetDisplay(Display::Flex)),
  ("flex-col", SetFlexDir(FlexDirection::Column)),
  ("flex-col-reverse", SetFlexDir(FlexDirection::ColumnReverse)),
  ("flex-nowrap", SetFlexWrap(FlexWrap::NoWrap)),
  ("flex-row", SetFlexDir(FlexDirection::Row)),
  ("flex-row-reverse", SetFlexDir(FlexDirection::RowReverse)),
  ("flex-wrap", SetFlexWrap(FlexWrap::Wrap)),
  ("flex-wrap-reverse", SetFlexWrap(FlexWrap::WrapReverse)),
  ("flow-root", SetDisplay(Display::FlowRoot)),
  ("grayscale", SetFilterGrayscale(1.0)),
  ("grid", SetDisplay(Display::Grid)),
  ("grid-flow-col", SetGridAutoFlow(GridAutoFlowSpec::Column)),
  ("grid-flow-col-dense", SetGridAutoFlow(GridAutoFlowSpec::ColumnDense)),
  ("grid-flow-row", SetGridAutoFlow(GridAutoFlowSpec::Row)),
  ("grid-flow-row-dense", SetGridAutoFlow(GridAutoFlowSpec::RowDense)),
  ("grow", SetFlexGrow(1.0)),
  ("hidden", SetDisplay(Display::NoneDisplay)),
  ("inline", SetDisplay(Display::Inline)),
  ("inline-block", SetDisplay(Display::InlineBlock)),
  ("inline-flex", SetDisplay(Display::InlineFlex)),
  ("inline-grid", SetDisplay(Display::InlineGrid)),
  ("invert", SetFilterInvert(1.0)),
  ("invisible", SetVisibilityHidden(true)),
  ("isolate", SetIsolation("isolate")),
  ("isolation-auto", SetIsolation("auto")),
  ("italic", SetItalic(true)),
  ("items-baseline", SetAlignItems(AlignItems::Baseline)),
  ("items-center", SetAlignItems(AlignItems::Center)),
  ("items-end", SetAlignItems(AlignItems::FlexEnd)),
  ("items-start", SetAlignItems(AlignItems::FlexStart)),
  ("items-stretch", SetAlignItems(AlignItems::Stretch)),
  ("justify-around", SetJustifyContent(JustifyContent::SpaceAround)),
  ("justify-between", SetJustifyContent(JustifyContent::SpaceBetween)),
  ("justify-center", SetJustifyContent(JustifyContent::Center)),
  ("justify-end", SetJustifyContent(JustifyContent::FlexEnd)),
  ("justify-evenly", SetJustifyContent(JustifyContent::SpaceEvenly)),
  ("justify-items-center", SetJustifyItems("center")),
  ("justify-items-end", SetJustifyItems("end")),
  ("justify-items-normal", SetJustifyItems("normal")),
  ("justify-items-start", SetJustifyItems("start")),
  ("justify-items-stretch", SetJustifyItems("stretch")),
  ("justify-normal", SetJustifyContent(JustifyContent::Normal)),
  ("justify-self-auto", SetJustifySelf("auto")),
  ("justify-self-center", SetJustifySelf("center")),
  ("justify-self-end", SetJustifySelf("flex-end")),
  ("justify-self-start", SetJustifySelf("flex-start")),
  ("justify-self-stretch", SetJustifySelf("stretch")),
  ("justify-start", SetJustifyContent(JustifyContent::FlexStart)),
  ("justify-stretch", SetJustifyContent(JustifyContent::Stretch)),
  ("line-clamp-none", SetNumberOfLines(0)),
  ("line-through", SetTextDecoration(TextDecoration::LineThrough)),
  ("lining-nums", SetFontVariantNumeric("lining-nums")),
  ("lowercase", SetTextTransform(TextTransform::Lowercase)),
  ("mix-blend-color", SetMixBlendMode("color")),
  ("mix-blend-color-burn", SetMixBlendMode("color-burn")),
  ("mix-blend-color-dodge", SetMixBlendMode("color-dodge")),
  ("mix-blend-darken", SetMixBlendMode("darken")),
  ("mix-blend-difference", SetMixBlendMode("difference")),
  ("mix-blend-exclusion", SetMixBlendMode("exclusion")),
  ("mix-blend-hard-light", SetMixBlendMode("hard-light")),
  ("mix-blend-hue", SetMixBlendMode("hue")),
  ("mix-blend-lighten", SetMixBlendMode("lighten")),
  ("mix-blend-luminosity", SetMixBlendMode("luminosity")),
  ("mix-blend-multiply", SetMixBlendMode("multiply")),
  ("mix-blend-normal", SetMixBlendMode("normal")),
  ("mix-blend-overlay", SetMixBlendMode("overlay")),
  ("mix-blend-plus-darker", SetMixBlendMode("plus-darker")),
  ("mix-blend-plus-lighter", SetMixBlendMode("plus-lighter")),
  ("mix-blend-saturation", SetMixBlendMode("saturation")),
  ("mix-blend-screen", SetMixBlendMode("screen")),
  ("mix-blend-soft-light", SetMixBlendMode("soft-light")),
  ("no-underline", SetTextDecoration(TextDecoration::None_)),
  ("normal-case", SetTextTransform(TextTransform::None_)),
  ("normal-nums", SetFontVariantNumeric("normal")),
  ("not-italic", SetItalic(false)),
  ("oldstyle-nums", SetFontVariantNumeric("oldstyle-nums")),
  ("order-first", SetOrder(-9999)),
  ("order-last", SetOrder(9999)),
  ("order-none", SetOrder(0)),
  ("ordinal", SetFontVariantNumeric("ordinal")),
  ("outline-dashed", SetOutlineStyle(BorderLineStyle::Dashed)),
  ("outline-dotted", SetOutlineStyle(BorderLineStyle::Dotted)),
  ("outline-double", SetOutlineStyle(BorderLineStyle::Double)),
  ("outline-hidden", SetOutlineStyle(BorderLineStyle::None)),
  ("outline-none", SetOutlineStyle(BorderLineStyle::None)),
  ("outline-solid", SetOutlineStyle(BorderLineStyle::Solid)),
  ("overflow-auto", SetOverflow(OverflowMode::Auto)),
  ("overflow-clip", SetOverflow(OverflowMode::Clip)),
  ("overflow-hidden", SetOverflow(OverflowMode::Hidden)),
  ("overflow-scroll", SetOverflow(OverflowMode::Scroll)),
  ("overflow-visible", SetOverflow(OverflowMode::Visible)),
  ("overflow-x-auto", SetOverflowX(OverflowMode::Auto)),
  ("overflow-x-clip", SetOverflowX(OverflowMode::Clip)),
  ("overflow-x-hidden", SetOverflowX(OverflowMode::Hidden)),
  ("overflow-x-scroll", SetOverflowX(OverflowMode::Scroll)),
  ("overflow-x-visible", SetOverflowX(OverflowMode::Visible)),
  ("overflow-y-auto", SetOverflowY(OverflowMode::Auto)),
  ("overflow-y-clip", SetOverflowY(OverflowMode::Clip)),
  ("overflow-y-hidden", SetOverflowY(OverflowMode::Hidden)),
  ("overflow-y-scroll", SetOverflowY(OverflowMode::Scroll)),
  ("overflow-y-visible", SetOverflowY(OverflowMode::Visible)),
  ("overline", SetTextDecoration(TextDecoration::Overline)),
  ("perspective-distant", SetTransformOp(Perspective(1200.0))),
  ("perspective-dramatic", SetTransformOp(Perspective(100.0))),
  ("perspective-midrange", SetTransformOp(Perspective(800.0))),
  ("perspective-near", SetTransformOp(Perspective(300.0))),
  ("perspective-normal", SetTransformOp(Perspective(500.0))),
  ("place-content-around", SetPlaceContent("space-around")),
  ("place-content-baseline", SetPlaceContent("baseline")),
  ("place-content-between", SetPlaceContent("space-between")),
  ("place-content-center", SetPlaceContent("center")),
  ("place-content-end", SetPlaceContent("end")),
  ("place-content-evenly", SetPlaceContent("space-evenly")),
  ("place-content-start", SetPlaceContent("start")),
  ("place-content-stretch", SetPlaceContent("stretch")),
  ("place-items-baseline", SetPlaceItems("baseline")),
  ("place-items-center", SetPlaceItems("center")),
  ("place-items-end", SetPlaceItems("end")),
  ("place-items-start", SetPlaceItems("start")),
  ("place-items-stretch", SetPlaceItems("stretch")),
  ("place-self-auto", SetPlaceSelf("auto")),
  ("place-self-center", SetPlaceSelf("center")),
  ("place-self-end", SetPlaceSelf("end")),
  ("place-self-start", SetPlaceSelf("start")),
  ("place-self-stretch", SetPlaceSelf("stretch")),
  ("pointer-events-auto", SetPointerEvents(PointerEvents::Auto)),
  ("pointer-events-none", SetPointerEvents(PointerEvents::None_)),
  ("proportional-nums", SetFontVariantNumeric("proportional-nums")),
  ("relative", SetPosition(Position::Relative)),
  ("resize", SetResize("both")),
  ("resize-none", SetResize("none")),
  ("resize-x", SetResize("horizontal")),
  ("resize-y", SetResize("vertical")),
  ("ring-inset", SetRingInset(true)),
  ("row-end-auto", SetGridRowEnd(Some(0))),
  ("row-span-full", SetRowSpan(Some(-1))),
  ("select-all", SetUserSelectMode(UserSelect::All)),
  ("select-auto", SetUserSelectMode(UserSelect::Auto)),
  ("select-none", SetUserSelectMode(UserSelect::None_)),
  ("select-text", SetUserSelectMode(UserSelect::Text)),
  ("self-auto", SetAlignSelf(AlignSelf::Auto)),
  ("self-baseline", SetAlignSelf(AlignSelf::Baseline)),
  ("self-center", SetAlignSelf(AlignSelf::Center)),
  ("self-end", SetAlignSelf(AlignSelf::FlexEnd)),
  ("self-start", SetAlignSelf(AlignSelf::FlexStart)),
  ("self-stretch", SetAlignSelf(AlignSelf::Stretch)),
  ("sepia", SetFilterSepia(1.0)),
  ("shrink", SetFlexShrink(1.0)),
  ("slashed-zero", SetFontVariantNumeric("slashed-zero")),
  ("space-x-reverse", SetSpaceReverse(true, false)),
  ("space-y-reverse", SetSpaceReverse(false, true)),
  ("stacked-fractions", SetFontVariantNumeric("stacked-fractions")),
  ("static", SetPosition(Position::Static)),
  ("sticky", SetPosition(Position::Sticky)),
  ("table", SetDisplay(Display::Table)),
  ("table-cell", SetDisplay(Display::TableCell)),
  ("table-row", SetDisplay(Display::TableRow)),
  ("tabular-nums", SetFontVariantNumeric("tabular-nums")),
  ("text-balance", SetTextWrap("balance")),
  ("text-center", SetTextAlign(TextAlign::Center)),
  ("text-clip", SetEllipsize(EllipsizeMode::Clip)),
  ("text-ellipsis", SetEllipsize(EllipsizeMode::Tail)),
  ("text-end", SetTextAlign(TextAlign::End)),
  ("text-justify", SetTextAlign(TextAlign::Justify)),
  ("text-left", SetTextAlign(TextAlign::Left)),
  ("text-nowrap", SetTextWrap("nowrap")),
  ("text-pretty", SetTextWrap("pretty")),
  ("text-right", SetTextAlign(TextAlign::Right)),
  ("text-start", SetTextAlign(TextAlign::Start)),
  ("text-wrap", SetTextWrap("wrap")),
  ("underline", SetTextDecoration(TextDecoration::Underline)),
  ("uppercase", SetTextTransform(TextTransform::Uppercase)),
  ("visible", SetVisibilityHidden(false)),
  ("whitespace-normal", SetWhiteSpace(WhiteSpace::Normal)),
  ("whitespace-nowrap", SetWhiteSpace(WhiteSpace::Nowrap)),
  ("whitespace-pre", SetWhiteSpace(WhiteSpace::Pre)),
  ("whitespace-pre-line", SetWhiteSpace(WhiteSpace::PreLine)),
  ("whitespace-pre-wrap", SetWhiteSpace(WhiteSpace::PreWrap)),
  ("wrap-anywhere", SetOverflowWrap("anywhere")),
  ("wrap-break-word", SetOverflowWrap("break-word")),
  ("wrap-normal", SetOverflowWrap("normal")),
]

///|
/// Keyword utilities whose declarations contain 0-arg tagged-enum constructors
/// (e.g. `None`, `SetTransformNone`) or fresh mutable arrays. Keeping them in a
/// unit-enum table preserves static rodata for both tables with zero `moonbit_init`.
priv enum SpecialKeyword {
  AspectAuto
  BgConic
  BgNone
  BgRadial
  GridColsNone
  GridColsSubgrid
  GridRowsNone
  GridRowsSubgrid
  InsetShadowNone
  ShadowNone
  TransformNone
}

///|
let special_keyword_table : ReadOnlyArray[(String, SpecialKeyword)] = [
  ("aspect-auto", AspectAuto),
  ("bg-conic", BgConic),
  ("bg-none", BgNone),
  ("bg-radial", BgRadial),
  ("grid-cols-none", GridColsNone),
  ("grid-cols-subgrid", GridColsSubgrid),
  ("grid-rows-none", GridRowsNone),
  ("grid-rows-subgrid", GridRowsSubgrid),
  ("inset-shadow-none", InsetShadowNone),
  ("shadow-none", ShadowNone),
  ("transform-none", TransformNone),
]

///|
priv enum MultiKeyword {
  BreakNormal
  Flex1
  FlexAuto
  FlexInitial
  FlexNone
  TransitionNone
  Truncate
}

///|
let keyword_multi_table : ReadOnlyArray[(String, MultiKeyword)] = [
  ("break-normal", BreakNormal),
  ("flex-1", Flex1),
  ("flex-auto", FlexAuto),
  ("flex-initial", FlexInitial),
  ("flex-none", FlexNone),
  ("transition-none", TransitionNone),
  ("truncate", Truncate),
]

///|
fn parse_keyword_utility_into(
  u : StringView,
  head : Int32,
  out : Array[TwDecl],
) -> Bool {
  match utility_head_lookup(head, HEAD_KEYWORD, keyword_utility_table) {
    Some(decl) => {
      out.push(decl)
      return true
    }
    None => ()
  }
  match utility_head_lookup(head, HEAD_SPECIAL, special_keyword_table) {
    Some(sp) => {
      out.push(
        match sp {
          AspectAuto => SetAspectRatio(None)
          BgConic => SetGradientKind(Some(GradientKindSpec::Conic))
          BgNone => SetGradientKind(None)
          BgRadial => SetGradientKind(Some(GradientKindSpec::Radial))
          GridColsNone => SetGridCols(None)
          GridColsSubgrid => SetGridColsSubgrid
          GridRowsNone => SetGridRows(None)
          GridRowsSubgrid => SetGridRowsSubgrid
          InsetShadowNone => SetInsetShadow([])
          ShadowNone => SetShadow([])
          TransformNone => SetTransformNone
        },
      )
      return true
    }
    None => ()
  }
  match utility_head_lookup(head, HEAD_MULTI, keyword_multi_table) {
    Some(mk) => {
      match mk {
        BreakNormal => {
          out.push(SetOverflowWrap("normal"))
          out.push(SetWordBreak("normal"))
        }
        Flex1 => {
          out.push(SetFlexGrow(1.0))
          out.push(SetFlexShrink(1.0))
          out.push(SetFlexBasis(CssLength::Percent(0.0)))
        }
        FlexAuto => {
          out.push(SetFlexGrow(1.0))
          out.push(SetFlexShrink(1.0))
          out.push(SetFlexBasis(CssLength::Auto))
        }
        FlexInitial => {
          out.push(SetFlexGrow(0.0))
          out.push(SetFlexShrink(1.0))
          out.push(SetFlexBasis(CssLength::Auto))
        }
        FlexNone => {
          out.push(SetFlexGrow(0.0))
          out.push(SetFlexShrink(0.0))
          out.push(SetFlexBasis(CssLength::Auto))
        }
        TransitionNone => {
          out.push(SetTransitionProperty("none"))
          out.push(SetTransition(0.0, 0.0, None))
        }
        Truncate => {
          out.push(SetTruncate(true))
          out.push(SetNumberOfLines(1))
          out.push(SetEllipsize(EllipsizeMode::Tail))
          out.push(SetWhiteSpace(WhiteSpace::Nowrap))
          out.push(SetOverflow(OverflowMode::Hidden))
        }
      }
      return true
    }
    None => ()
  }
  match u.strip_prefix("@container/") {
    Some(cname) if cname.length() > 0 => {
      out.push(SetContainer(cname.to_owned()))
      true
    }
    _ => false
  }
}

///|
priv enum BareDefault {
  Outline
  Shadow
}

///|
priv enum BareUtilityAction {
  Fixed(TwDecl)
  Default(BareDefault)
  BorderWidth(BorderSideMask)
  CornerRadius(CornerMask)
  Transition(String)
}

///|
let bare_utility_table : ReadOnlyArray[(String, BareUtilityAction)] = [
  ("backdrop-blur", Fixed(SetBackdropBlur(8.0))),
  ("blur", Fixed(SetBlur(8.0))),
  ("border", BorderWidth(All)),
  ("border-b", BorderWidth(Bottom)),
  ("border-e", BorderWidth(End)),
  ("border-l", BorderWidth(Left)),
  ("border-r", BorderWidth(Right)),
  ("border-s", BorderWidth(Start)),
  ("border-t", BorderWidth(Top)),
  ("border-x", BorderWidth(Horizontal)),
  ("border-y", BorderWidth(Vertical)),
  ("divide-x", Fixed(SetDivideX(1.0))),
  ("divide-y", Fixed(SetDivideY(1.0))),
  ("inset-ring", Fixed(SetInsetRingWidth(1.0))),
  ("outline", Default(Outline)),
  ("ring", Fixed(SetRingWidth(1.0))),
  ("rounded", CornerRadius(All)),
  ("rounded-b", CornerRadius(Bottom)),
  ("rounded-bl", CornerRadius(BottomLeft)),
  ("rounded-br", CornerRadius(BottomRight)),
  ("rounded-e", CornerRadius(End)),
  ("rounded-ee", CornerRadius(EndEnd)),
  ("rounded-es", CornerRadius(EndStart)),
  ("rounded-l", CornerRadius(Left)),
  ("rounded-r", CornerRadius(Right)),
  ("rounded-s", CornerRadius(Start)),
  ("rounded-se", CornerRadius(StartEnd)),
  ("rounded-ss", CornerRadius(StartStart)),
  ("rounded-t", CornerRadius(Top)),
  ("rounded-tl", CornerRadius(TopLeft)),
  ("rounded-tr", CornerRadius(TopRight)),
  ("shadow", Default(Shadow)),
  (
    "transition",
    Transition(
      "color, background-color, border-color, outline-color, text-decoration-color, fill, stroke, opacity, box-shadow, transform, translate, scale, rotate, filter, backdrop-filter",
    ),
  ),
  ("transition-all", Transition("all")),
  (
    "transition-colors",
    Transition(
      "color, background-color, border-color, outline-color, text-decoration-color, fill, stroke",
    ),
  ),
  ("transition-opacity", Transition("opacity")),
  ("transition-shadow", Transition("box-shadow")),
  ("transition-transform", Transition("transform, translate, scale, rotate")),
]

///|
fn parse_bare_utility_into(
  design : DesignSystemSpec,
  head : Int32,
  out : Array[TwDecl],
) -> Bool {
  match utility_head_lookup(head, HEAD_BARE, bare_utility_table) {
    None => false
    Some(Fixed(decl)) => {
      out.push(decl)
      true
    }
    Some(Default(Outline)) => {
      out.push(SetOutlineWidth(1.0))
      true
    }
    Some(Default(Shadow)) => {
      out.push(SetShadow(design.resolve_shadow("").unwrap_or([])))
      true
    }
    Some(BorderWidth(mask)) => {
      let def_bw = design.tokens.border_widths.get("default").unwrap_or(1.0)
      out.push(SetBorderWidth(mask, def_bw))
      true
    }
    Some(CornerRadius(mask)) => {
      let def_r = design.tokens.radii.get("sm").unwrap_or(4.0)
      out.push(SetCornerRadius(mask, def_r))
      true
    }
    Some(Transition(prop)) => {
      let def_dur = design.tokens.durations.get("normal").unwrap_or(150.0)
      out.push(SetTransitionProperty(prop))
      out.push(SetTransition(def_dur, 0.0, None))
      true
    }
  }
}

///|
priv enum SizeKeyword {
  Dvh
  Dvw
  Fit
  Lvh
  Lvw
  Max
  Min
  Prose
  Screen
  Svh
  Svw
}

///|
let size_keyword_table : ReadOnlyArray[(String, SizeKeyword)] = [
  ("dvh", Dvh),
  ("dvw", Dvw),
  ("fit", Fit),
  ("lvh", Lvh),
  ("lvw", Lvw),
  ("max", Max),
  ("min", Min),
  ("prose", Prose),
  ("screen", Screen),
  ("svh", Svh),
  ("svw", Svw),
]

///|
fn parse_size_val(design : DesignSystemSpec, v : StringView) -> CssLength? {
  match bsearch_sv_kv(size_keyword_table, v) {
    Some(kw) =>
      Some(
        match kw {
          Dvh => CssLength::Dvh
          Dvw => CssLength::Dvw
          Fit => CssLength::FitContent
          Lvh => CssLength::Lvh
          Lvw => CssLength::Lvw
          Max => CssLength::MaxContent
          Min => CssLength::MinContent
          Prose => CssLength::Ch(65.0)
          Screen => CssLength::Screen
          Svh => CssLength::Svh
          Svw => CssLength::Svw
        },
      )
    None =>
      match @tokens.container_px(v) {
        Some(cw) => Some(CssLength::Points(cw))
        None => parse_length_val(design, v, false, true, true)
      }
  }
}

///|
fn parse_line_height_decl(design : DesignSystemSpec, v : StringView) -> TwDecl? {
  match @tokens.leading_multiple(v) {
    Some(m) => return Some(SetLineHeightMult(m))
    None => ()
  }
  let n = parse_bare_nonneg_num(v)
  if !n.is_nan() {
    return Some(SetLineHeightPoints(n * design.tokens.spacing_unit))
  }
  match unwrap_bracket(v) {
    Some(raw) => {
      let t = raw.trim()
      match t.strip_suffix("%") {
        Some(p) => {
          let pct = parse_double_nan(p)
          return if !pct.is_nan() {
            Some(SetLineHeightEm(pct / 100.0))
          } else {
            None
          }
        }
        None => ()
      }
      match t.strip_suffix("em") {
        Some(e) if !t.has_suffix("rem") => {
          let em = parse_double_nan(e)
          return if !em.is_nan() { Some(SetLineHeightEm(em)) } else { None }
        }
        _ => ()
      }
      // A bare number is a unitless multiplier (`leading-[1.3333]` ->
      // `line-height: 1.3333`), not a pixel length.
      let m = parse_double_nan(t)
      if !m.is_nan() {
        return Some(SetLineHeightMult(m))
      }
      let px = parse_css_length_px(t)
      if !px.is_nan() {
        return Some(SetLineHeightPoints(px))
      }
    }
    None => ()
  }
  None
}

///|
fn find_top_level_slash(s : StringView) -> Int32 {
  let len = s.length()
  let mut depth = 0
  let mut i = 0
  while i < len {
    let cu = s.unsafe_get(i)
    if cu == 91 || cu == 40 {
      depth = depth + 1
    } else if cu == 93 || cu == 41 {
      if depth > 0 {
        depth = depth - 1
      }
    } else if cu == 47 && depth == 0 {
      return i
    }
    i = i + 1
  }
  -1
}

///|
fn parse_text_utility_into(
  design : DesignSystemSpec,
  v : StringView,
  out : Array[TwDecl],
) -> Bool {
  let slash = find_top_level_slash(v)
  let (base, lh_opt) : (StringView, StringView?) = if slash >= 0 {
    let b = v.clamped_view(end=slash)
    let l = v.clamped_view(start=slash + 1)
    let is_bracket_or_len = starts_with(b, "(length:") ||
      (
        starts_with(b, "[") &&
        !starts_with(b, "[#") &&
        !starts_with(b, "[rgb") &&
        !starts_with(b, "[hsl") &&
        !starts_with(b, "[oklch") &&
        !starts_with(b, "[color:")
      )
    if is_bracket_or_len ||
      (!starts_with(b, "[") && design.tokens.text_scale.contains(b.to_owned())) {
      (b, Some(l))
    } else {
      (v, None)
    }
  } else {
    (v, None)
  }
  if !starts_with(base, "[") && !starts_with(base, "(") {
    match design.tokens.text_scale.get(base.to_owned()) {
      Some(entry) => {
        match lh_opt {
          Some(lh_str) =>
            match parse_line_height_decl(design, lh_str) {
              Some(lh_decl) => {
                out.push(SetFontSize(entry.font_size))
                out.push(lh_decl)
              }
              None => return false
            }
          None => {
            out.push(SetFontSize(entry.font_size))
            out.push(SetDefaultLineHeightPoints(entry.line_height))
          }
        }
        return true
      }
      None => ()
    }
  }
  match unwrap_paren_var(base) {
    Some((hint, var_name)) =>
      if hint is Some("length") {
        return match design.resolve_number(var_name) {
          Some(fs) => {
            out.push(SetFontSize(fs))
            true
          }
          None => false
        }
      }
    None => ()
  }
  match unwrap_bracket(base) {
    Some(raw) => {
      if starts_with(raw, "length:") {
        let fs = parse_css_length_px(strip_hint_view(raw, "length"))
        return if !fs.is_nan() {
          out.push(SetFontSize(fs))
          match lh_opt {
            Some(lh_str) =>
              match parse_line_height_decl(design, lh_str) {
                Some(d) => out.push(d)
                None => ()
              }
            None => ()
          }
          true
        } else {
          false
        }
      }
      if !starts_with(raw, "color:") {
        let fs = parse_css_length_px(raw)
        if !fs.is_nan() {
          match lh_opt {
            Some(lh_str) =>
              match parse_line_height_decl(design, lh_str) {
                Some(d) => {
                  out.push(SetFontSize(fs))
                  out.push(d)
                }
                None => return false
              }
            None => out.push(SetFontSize(fs))
          }
          return true
        }
      }
    }
    None => ()
  }
  match parse_color_token(design, v) {
    Some(Static(c)) => {
      out.push(SetTextColor(Some(c)))
      true
    }
    Some(Current(_)) => {
      out.push(SetTextColor(None))
      true
    }
    Some(Theme(name, alpha)) => {
      out.push(SetTextTheme(name, alpha))
      true
    }
    Some(CssVar(var_name, alpha)) => {
      out.push(SetCssProp("color", css_var_color_expr(var_name, alpha)))
      true
    }
    None => false
  }
}

///|
fn parse_border_utility_into(
  design : DesignSystemSpec,
  side : BorderSideMask,
  v : StringView,
  out : Array[TwDecl],
) -> Bool {
  let w = parse_border_width_px(design, v)
  if !w.is_nan() {
    out.push(SetBorderWidth(side, w))
    return true
  }
  match parse_color_token(design, v) {
    Some(Static(c)) => {
      out.push(SetBorderColor(side, c))
      true
    }
    Some(Current(a)) => {
      out.push(SetBorderCurrent(side, a))
      true
    }
    Some(Theme(name, a)) => {
      out.push(SetBorderTheme(side, name, a))
      true
    }
    Some(CssVar(var_name, a)) => {
      let prop = match side {
        All => "border-color"
        Horizontal => "border-inline-color"
        Vertical => "border-block-color"
        Top => "border-top-color"
        Right => "border-right-color"
        Bottom => "border-bottom-color"
        Left => "border-left-color"
        Start => "border-inline-start-color"
        End => "border-inline-end-color"
      }
      out.push(SetCssProp(prop, css_var_color_expr(var_name, a)))
      true
    }
    None => false
  }
}

///|
fn parse_arbitrary_css_prop_into(u : StringView, out : Array[TwDecl]) -> Bool {
  let ulen = u.length()
  if ulen < 5 || u.unsafe_get(0) != 91 || u.unsafe_get(ulen - 1) != 93 {
    return false
  }
  match unwrap_bracket(u) {
    Some(raw) =>
      match raw.split_once(":") {
        Some((prop_v, val_v)) => {
          let prop = prop_v.trim()
          let val = val_v.trim()
          if prop.length() > 0 && val.length() > 0 {
            out.push(SetCssProp(prop.to_owned(), val.to_owned()))
            true
          } else {
            false
          }
        }
        None => false
      }
    None => false
  }
}

///|
/// Table tags packed into `utility_head_index` values (`tag << 16 | index`).
const HEAD_KEYWORD : Int32 = 0

///|
const HEAD_SPECIAL : Int32 = 1

///|
const HEAD_MULTI : Int32 = 2

///|
const HEAD_BARE : Int32 = 3

///|
/// Exact-match index over `keyword_utility_table`, `special_keyword_table`,
/// `keyword_multi_table` and `bare_utility_table` (all strictly sorted, so
/// keys are unique per table). Lower-priority tables are inserted first so a
/// key present in several tables maps to the one the sequential lookups in
/// `parse_keyword_utility` / `parse_bare_utility` would hit first.
let utility_head_index : Map[StringView, Int32] = build_utility_head_index()

///|
fn build_utility_head_index() -> Map[StringView, Int32] {
  let m : Map[StringView, Int32] = Map(
    [],
    capacity=keyword_utility_table.length() +
      special_keyword_table.length() +
      keyword_multi_table.length() +
      bare_utility_table.length(),
  )
  for i in 0..<bare_utility_table.length() {
    m[bare_utility_table[i].0] = (HEAD_BARE << 16) | i
  }
  for i in 0..<keyword_multi_table.length() {
    m[keyword_multi_table[i].0] = (HEAD_MULTI << 16) | i
  }
  for i in 0..<special_keyword_table.length() {
    m[special_keyword_table[i].0] = (HEAD_SPECIAL << 16) | i
  }
  for i in 0..<keyword_utility_table.length() {
    m[keyword_utility_table[i].0] = (HEAD_KEYWORD << 16) | i
  }
  m
}

///|
/// Value of `table` addressed by a `utility_head_index` entry, when that entry
/// belongs to `tag` (`head < 0`: not an exact-match keyword).
#inline
fn[V] utility_head_lookup(
  head : Int32,
  tag : Int32,
  table : ReadOnlyArray[(String, V)],
) -> V? {
  if head >= 0 && head >> 16 == tag {
    Some(table[head & 0xFFFF].1)
  } else {
    None
  }
}

///|
fn parse_utility_decls(
  design : DesignSystemSpec,
  utility_view : StringView,
) -> Array[TwDecl]? {
  if utility_view.length() == 0 {
    return None
  }
  let out : Array[TwDecl] = Array(capacity=1)
  if utility_view.unsafe_get(0) == 91 {
    return if parse_arbitrary_css_prop_into(utility_view, out) {
      Some(out)
    } else {
      None
    }
  }
  // One hashed lookup over the four exact-match tables replaces four binary
  // searches per token.
  let head = utility_head_index.get(utility_view).unwrap_or(-1)
  if parse_keyword_utility_into(utility_view, head, out) ||
    parse_bare_utility_into(design, head, out) {
    return Some(out)
  }
  let (neg, u) = if utility_view.unsafe_get(0) == 45 {
    (true, utility_view.clamped_view(start=1))
  } else {
    (false, utility_view)
  }
  if parse_spacing_inset_transform(design, u, neg, out) {
    return Some(out)
  }
  if neg {
    return if parse_v4_utilities(design, u, true, out) {
      Some(out)
    } else {
      None
    }
  }
  if parse_sizing_flex_grid_typo(design, u, out) {
    return Some(out)
  }
  if u.length() > 0 &&
    u.unsafe_get(0) == 98 &&
    (
      starts_with(u, "bg-linear") ||
      starts_with(u, "bg-gradient-") ||
      starts_with(u, "bg-radial") ||
      starts_with(u, "bg-conic")
    ) {
    if parse_gradient_v4(u, false, out) {
      return Some(out)
    }
  }
  if parse_visual_effects_utility(design, u, out) ||
    parse_v4_utilities(design, u, false, out) {
    Some(out)
  } else {
    None
  }
}

///|
priv enum ParsedToken {
  Rule(CompiledRule)
  Group(String)
  Peer(String)
}

///|
fn parse_single_token_view(
  design : DesignSystemSpec,
  token_view : StringView,
) -> ParsedToken? {
  let len = token_view.length()
  if len == 0 {
    return None
  }
  // Single-pass scan for last top-level ':' (avoids Array allocation on variant tokens)
  let mut last_colon = -1
  let mut depth = 0
  let mut i = 0
  while i < len {
    let cu = token_view.unsafe_get(i)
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
    let mut u_view = token_view
    let mut important = false
    if len > 1 && token_view.unsafe_get(0) == 33 {
      u_view = token_view.clamped_view(start=1)
      important = true
    } else if len > 1 && token_view.unsafe_get(len - 1) == 33 {
      u_view = token_view.clamped_view(end=len - 1)
      important = true
    }
    if !important {
      if u_view == "group" {
        return Some(Group(""))
      }
      if starts_with(u_view, "group/") && u_view.length() > 6 {
        return Some(Group(u_view.clamped_view(start=6).to_owned()))
      }
      if u_view == "peer" {
        return Some(Peer(""))
      }
      if starts_with(u_view, "peer/") && u_view.length() > 5 {
        return Some(Peer(u_view.clamped_view(start=5).to_owned()))
      }
    }
    return match parse_utility_decls(design, u_view) {
      Some(decls) =>
        Some(
          Rule({
            cond: VariantCondition::default(),
            rank: VariantRank::empty(),
            important,
            decls,
            raw_token: token_view.to_owned(),
          }),
        )
      None => None
    }
  }
  let mut u_view = token_view.clamped_view(start=last_colon + 1)
  if u_view.length() == 0 {
    return None
  }
  let mut important = false
  let ulen = u_view.length()
  if ulen > 1 && u_view.unsafe_get(0) == 33 {
    u_view = u_view.clamped_view(start=1)
    important = true
  } else if ulen > 1 && u_view.unsafe_get(ulen - 1) == 33 {
    u_view = u_view.clamped_view(end=ulen - 1)
    important = true
  }
  let cond = VariantCondition::default()
  let rank = VariantRank::empty()
  let mut seg_start = 0
  let mut vdepth = 0
  let mut j = 0
  while j <= last_colon {
    let is_sep = if j == last_colon {
      true
    } else {
      let cu = token_view.unsafe_get(j)
      if cu == 91 || cu == 40 {
        vdepth = vdepth + 1
        false
      } else if cu == 93 || cu == 41 {
        if vdepth > 0 {
          vdepth = vdepth - 1
        }
        false
      } else {
        cu == 58 && vdepth == 0
      }
    }
    if is_sep {
      let seg = token_view.clamped_view(start=seg_start, end=j)
      match parse_variant(seg, cond) {
        Some(rk) => rank.add(rk)
        None => return None
      }
      seg_start = j + 1
    }
    j = j + 1
  }
  if (cond.states & TW_STATE_INTERACTION) != 0U {
    cond.not_states = cond.not_states | TW_STATE_DISABLED
  }
  match parse_utility_decls(design, u_view) {
    Some(decls) =>
      Some(
        Rule({ cond, rank, important, decls, raw_token: token_view.to_owned(), }),
      )
    None => None
  }
}

///|
fn decl_deps(d : TwDecl) -> UInt32 {
  match d {
    SetBorderTheme(Start | End, _, _) => TW_DEP_DARK | TW_DEP_THEME | TW_DEP_RTL
    SetBgTheme(_, _)
    | SetTextTheme(_, _)
    | SetBorderTheme(_, _, _)
    | SetOutlineTheme(_, _)
    | SetShadowColorTheme(_, _)
    | SetInsetShadowColorTheme(_, _)
    | SetRingTheme(_, _)
    | SetRingOffsetColorTheme(_, _)
    | SetInsetRingTheme(_, _)
    | SetGradientFromTheme(_, _)
    | SetGradientViaTheme(_, _)
    | SetGradientToTheme(_, _)
    | SetTextShadowColorTheme(_, _)
    | SetDropShadowColorTheme(_, _)
    | SetFillTheme(_, _)
    | SetStrokeTheme(_, _)
    | SetAccentColorTheme(_, _)
    | SetCaretColorTheme(_, _)
    | SetDivideColorTheme(_, _)
    | SetTextDecorationColorTheme(_, _) => TW_DEP_DARK | TW_DEP_THEME
    SetBorderCurrent(Start | End, _) | SetBorderWidth(Start | End, _) =>
      TW_DEP_CURRENT_COLOR | TW_DEP_RTL
    SetBgCurrent(_)
    | SetBorderCurrent(_, _)
    | SetBorderWidth(_, _)
    | SetBorderStyle(_)
    | SetOutlineCurrent(_)
    | SetRingCurrent(_)
    | SetRingWidth(_)
    | SetInsetRingCurrent(_)
    | SetInsetRingWidth(_)
    | SetGradientFromCurrent(_)
    | SetGradientViaCurrent(_)
    | SetGradientToCurrent(_)
    | SetTextDecorationColorCurrent(_) => TW_DEP_CURRENT_COLOR
    SetShadow(layers) | SetInsetShadow(layers) => {
      let mut dep = 0U
      for l in layers {
        if l.token.length() > 0 {
          dep = TW_DEP_DARK | TW_DEP_THEME
          break
        }
      }
      dep
    }
    SetMarginStart(_)
    | SetMarginEnd(_)
    | SetPaddingStart(_)
    | SetPaddingEnd(_)
    | SetInsetStart(_)
    | SetInsetEnd(_)
    | SetBorderColor(Start | End, _)
    | SetCornerRadius(
      Start
      | End
      | StartStart
      | StartEnd
      | EndStart
      | EndEnd,
      _,
    ) => TW_DEP_RTL
    SetGradientCss(_, d) => d
    SetSafeAreaPadding(Start | End, _) => TW_DEP_SAFE_AREA | TW_DEP_RTL
    SetSafeAreaPadding(_, _) => TW_DEP_SAFE_AREA
    SetCssProp(_, v) =>
      if v.contains("var(") {
        TW_DEP_THEME | TW_DEP_DARK
      } else {
        0U
      }
    _ => 0U
  }
}

///|
#inline
fn is_ws_cu(cu : UInt16) -> Bool {
  cu == 32 || cu == 9 || cu == 10 || cu == 13
}

///|
/// Parse a Tailwind v4 class string against `design` without caching, returning
/// cascade-ordered `CompiledClassList`.
#inline(never)
pub fn parse_tw_classes(
  cls : StringView,
  design~ : DesignSystemSpec = default_design_system(),
) -> CompiledClassList {
  let rules : Array[CompiledRule] = []
  let groups : Array[String] = []
  let peers : Array[String] = []
  let containers : Array[String] = []
  let unknown : Array[String] = []
  let mut deps = 0U
  let mut tracked = 0U
  let mut has_display_flex = false
  let mut has_text_color = false
  let mut has_default_leading = false
  let mut has_parts = false
  let len = cls.length()
  let mut i = 0
  while i < len {
    while i < len && is_ws_cu(cls.unsafe_get(i)) {
      i = i + 1
    }
    if i >= len {
      break
    }
    let start = i
    while i < len && !is_ws_cu(cls.unsafe_get(i)) {
      i = i + 1
    }
    let tok_view = cls.clamped_view(start~, end=i)
    match parse_single_token_view(design, tok_view) {
      Some(Group(g)) => {
        tracked = tracked |
          TW_STATE_PRESSED |
          TW_STATE_HOVERED |
          TW_STATE_FOCUS_WITHIN
        groups.push(g)
      }
      Some(Peer(p)) => {
        tracked = tracked |
          TW_STATE_PRESSED |
          TW_STATE_HOVERED |
          TW_STATE_FOCUSED |
          TW_STATE_CHECKED |
          TW_STATE_DISABLED
        peers.push(p)
      }
      Some(Rule(r)) => {
        deps = deps | r.cond.deps()
        tracked = tracked | (r.cond.states & (TW_STATE_DISABLED ^ 0xFFFFFFFFU))
        for d in r.decls {
          deps = deps | decl_deps(d)
          match d {
            SetDisplay(Display::Flex) | SetDisplay(Display::InlineFlex) =>
              has_display_flex = true
            SetContainer(cname) => containers.push(cname)
            SetTextColor(Some(_)) | SetTextTheme(_, _) => has_text_color = true
            SetDefaultLineHeightPoints(_) => has_default_leading = true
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
            | SetOutlineStyle(_)
            | SetShadow(_)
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
            | SetFilterInvert(_)
            | SetTransformOp(_)
            | SetTransformNone
            | SetTransition(_, _, _)
            | SetTransitionDuration(_)
            | SetTransitionDelay(_)
            | SetCssProp(
              "backdrop-filter"
              | "filter"
              | "scale"
              | "translate"
              | "rotate"
              | "transform",
              _,
            ) => has_parts = true
            _ => ()
          }
        }
        rules.push(r)
      }
      None => unknown.push(tok_view.to_owned())
    }
  }
  // Stable insertion sort by Tailwind v4 cascade: non-important before important, then VariantRank
  let n = rules.length()
  let mut idx = 1
  while idx < n {
    let cur = rules[idx]
    let mut j = idx
    while j > 0 {
      let prev = rules[j - 1]
      let swap = if prev.important != cur.important {
        prev.important && !cur.important
      } else {
        prev.rank.compare(cur.rank) > 0
      }
      if !swap {
        break
      }
      rules[j] = prev
      j = j - 1
    }
    rules[j] = cur
    idx = idx + 1
  }
  {
    rules,
    deps,
    tracked_states: tracked,
    groups,
    peers,
    containers,
    unknown,
    has_display_flex,
    has_text_color,
    has_default_leading,
    has_parts,
  }
}
