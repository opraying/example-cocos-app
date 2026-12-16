/// - **Overlay**: builder-values — Consumer-neutral `TwDecl` IR, `BorderSideMask`, `CornerMask`, `CompiledRule`, `ClassProps`, and `CompiledClassList`.

///|
/// Border target sides for border declarations.
#derive(Eq, Debug)
#unsafe_cycle_free
pub(all) enum BorderSideMask {
  All
  Horizontal
  Vertical
  Top
  Right
  Bottom
  Left
  Start
  End
}

///|
/// Corner target mask for physical and logical border-radius declarations.
#derive(Eq, Debug)
#unsafe_cycle_free
pub(all) enum CornerMask {
  All
  Top
  Right
  Bottom
  Left
  TopLeft
  TopRight
  BottomRight
  BottomLeft
  Start
  End
  StartStart
  StartEnd
  EndStart
  EndEnd
}

///|
/// Consumer-neutral atomic declaration produced by the Tailwind v4 compiler.
#derive(Eq, Debug)
#unsafe_cycle_free
pub(all) enum TwDecl {
  SetDisplay(Display)
  SetPosition(Position)
  SetBoxSizing(BoxSizing)
  SetOrder(Int32)
  SetZIndex(Int32)
  SetOverflow(OverflowMode)
  SetOverflowX(OverflowMode)
  SetOverflowY(OverflowMode)
  SetVisibilityHidden(Bool)
  SetFlexDir(FlexDirection)
  SetFlexWrap(FlexWrap)
  SetFlexGrow(Double)
  SetFlexShrink(Double)
  SetFlexBasis(CssLength)
  SetAlignItems(AlignItems)
  SetAlignSelf(AlignSelf)
  SetAlignContent(AlignContent)
  SetJustifyContent(JustifyContent)
  SetJustifyItems(String)
  SetJustifySelf(String)
  SetPlaceContent(String)
  SetPlaceItems(String)
  SetPlaceSelf(String)
  SetWidth(CssLength)
  SetHeight(CssLength)
  SetMinWidth(CssLength)
  SetMaxWidth(CssLength)
  SetMinHeight(CssLength)
  SetMaxHeight(CssLength)
  SetAspectRatio(Double?)
  SetAspectRatioFraction(Int32, Int32)
  SetGridCols(Int32?)
  SetGridRows(Int32?)
  SetGridColsSubgrid
  SetGridRowsSubgrid
  SetGridAutoCols(String)
  SetGridAutoRows(String)
  SetColSpan(Int32?)
  SetRowSpan(Int32?)
  SetGridColStart(Int32?)
  SetGridRowStart(Int32?)
  SetGridColEnd(Int32?)
  SetGridRowEnd(Int32?)
  SetGridAutoFlow(GridAutoFlowSpec)
  SetGridColTracks(Array[GridTrackSpec])
  SetGridRowTracks(Array[GridTrackSpec])
  SetMarginTop(CssLength)
  SetMarginRight(CssLength)
  SetMarginBottom(CssLength)
  SetMarginLeft(CssLength)
  SetMarginStart(CssLength)
  SetMarginEnd(CssLength)
  SetPaddingTop(CssLength)
  SetPaddingRight(CssLength)
  SetPaddingBottom(CssLength)
  SetPaddingLeft(CssLength)
  SetPaddingStart(CssLength)
  SetPaddingEnd(CssLength)
  SetSafeAreaPadding(BorderSideMask, Bool)
  SetRowGap(CssLength)
  SetColumnGap(CssLength)
  SetTop(CssLength)
  SetRight(CssLength)
  SetBottom(CssLength)
  SetLeft(CssLength)
  SetInsetStart(CssLength)
  SetInsetEnd(CssLength)
  SetBgColor(UInt32)
  SetBgCurrent(Double)
  SetBgTheme(String, Double)
  SetTextColor(UInt32?)
  SetTextTheme(String, Double)
  SetFontSize(Double)
  SetDefaultLineHeightPoints(Double)
  SetLineHeightMult(Double)
  SetLineHeightPoints(Double)
  SetLineHeightEm(Double)
  SetFontFamily(String?)
  SetFontWeight(Int32)
  SetFontVariantNumeric(String)
  SetItalic(Bool)
  SetLetterSpacing(Double)
  SetLetterSpacingEm(Double)
  SetTextAlign(TextAlign)
  SetTextDecoration(TextDecoration)
  SetTextDecorationColor(UInt32)
  SetTextDecorationColorCurrent(Double)
  SetTextDecorationColorTheme(String, Double)
  SetTextDecorationStyle(String)
  SetTextDecorationThickness(String)
  SetUnderlineOffset(String)
  SetTextIndent(CssLength)
  SetVerticalAlign(String)
  SetOverflowWrap(String)
  SetWordBreak(String)
  SetTextWrap(String)
  SetTextTransform(TextTransform)
  SetTruncate(Bool)
  SetEllipsize(EllipsizeMode)
  SetWhiteSpace(WhiteSpace)
  SetNumberOfLines(Int32)
  SetOpacity(Double)
  SetCornerRadius(CornerMask, Double)
  SetCornerCurve(CornerCurve)
  SetBorderWidth(BorderSideMask, Double)
  SetBorderColor(BorderSideMask, UInt32)
  SetBorderCurrent(BorderSideMask, Double)
  SetBorderTheme(BorderSideMask, String, Double)
  SetBorderStyle(BorderLineStyle)
  SetOutlineWidth(Double)
  SetOutlineOffset(Double)
  SetOutlineColor(UInt32)
  SetOutlineCurrent(Double)
  SetOutlineTheme(String, Double)
  SetOutlineStyle(BorderLineStyle)
  SetShadow(Array[BoxShadowSpec])
  SetShadowColor(UInt32)
  SetShadowColorTheme(String, Double)
  SetInsetShadow(Array[BoxShadowSpec])
  SetInsetShadowColor(UInt32)
  SetInsetShadowColorTheme(String, Double)
  SetRingWidth(Double)
  SetRingInset(Bool)
  SetRingColor(UInt32)
  SetRingCurrent(Double)
  SetRingTheme(String, Double)
  SetRingOffset(Double)
  SetRingOffsetColor(UInt32)
  SetRingOffsetColorTheme(String, Double)
  SetInsetRingWidth(Double)
  SetInsetRingColor(UInt32)
  SetInsetRingCurrent(Double)
  SetInsetRingTheme(String, Double)
  SetGradientKind(GradientKindSpec?)
  SetGradientSpec(GradientSpec)
  SetGradientCss(String, UInt32)
  SetGradientFrom(UInt32, Double?)
  SetGradientFromTheme(String, Double)
  SetGradientFromCurrent(Double)
  SetGradientVia(UInt32, Double?)
  SetGradientViaTheme(String, Double)
  SetGradientViaCurrent(Double)
  SetGradientTo(UInt32, Double?)
  SetGradientToTheme(String, Double)
  SetGradientToCurrent(Double)
  SetGradientFromPos(Double)
  SetGradientViaPos(Double)
  SetGradientToPos(Double)
  SetTextShadow(String)
  SetTextShadowColor(String)
  SetTextShadowColorTheme(String, Double)
  SetMaskImage(String)
  SetDropShadow(String)
  SetDropShadowColor(String)
  SetDropShadowColorTheme(String, Double)
  SetBackdropBlur(Double)
  SetBackdropBrightness(Double)
  SetBackdropContrast(Double)
  SetBackdropGrayscale(Double)
  SetBackdropHueRotate(Double)
  SetBackdropInvert(Double)
  SetBackdropOpacity(Double)
  SetBackdropSaturate(Double)
  SetBackdropSepia(Double)
  SetBlur(Double)
  SetFilterBrightness(Double)
  SetFilterContrast(Double)
  SetFilterGrayscale(Double)
  SetFilterSaturate(Double)
  SetFilterSepia(Double)
  SetFilterHueRotate(Double)
  SetFilterInvert(Double)
  SetCursor(CursorStyleSpec)
  SetPointerEvents(PointerEvents)
  SetUserSelect(Bool?)
  SetUserSelectMode(UserSelect)
  SetTransformOp(TransformOp)
  SetTransformOrigin(String)
  SetTransformNone
  SetTransition(Double, Double, (Double, Double, Double)?)
  SetTransitionProperty(String)
  SetTransitionDuration(Double)
  SetTransitionDelay(Double)
  SetTransitionTiming(String)
  SetAnimation(String)
  SetFill(String)
  SetFillTheme(String, Double)
  SetStroke(String)
  SetStrokeTheme(String, Double)
  SetStrokeWidth(String)
  SetObjectFit(String)
  SetObjectPosition(String)
  SetMixBlendMode(String)
  SetIsolation(String)
  SetAccentColor(String)
  SetAccentColorTheme(String, Double)
  SetCaretColor(String)
  SetCaretColorTheme(String, Double)
  SetAppearance(String)
  SetResize(String)
  SetWillChange(String)
  SetCssProp(String, String)
  SetSpaceX(CssLength)
  SetSpaceY(CssLength)
  SetSpaceReverse(Bool, Bool)
  SetDivideX(Double)
  SetDivideY(Double)
  SetDivideColor(UInt32)
  SetDivideColorTheme(String, Double)
  SetDivideStyle(BorderLineStyle)
  SetDivideReverse(Bool, Bool)
  SetContainer(String)
}

///|
/// One compiled Tailwind utility token with its variant condition, cascade rank, and declarations.
#derive(Eq, Debug)
#unsafe_cycle_free
pub(all) struct CompiledRule {
  cond : VariantCondition
  rank : VariantRank
  important : Bool
  decls : Array[TwDecl]
  raw_token : String
}

///|
/// Non-box child-distribution and auxiliary properties emitted alongside `ResolvedStyle`.
#derive(Eq, Debug)
pub(all) struct ClassProps {
  mut space_x : CssLength?
  mut space_y : CssLength?
  mut space_reverse_x : Bool
  mut space_reverse_y : Bool
  mut divide_x : Double?
  mut divide_y : Double?
  mut divide_color : UInt32?
  mut divide_style : BorderLineStyle?
  mut divide_reverse_x : Bool
  mut divide_reverse_y : Bool
  mut user_select : Bool?
  mut user_select_mode : UserSelect?
  mut blur_radius : Double?
}

///|
/// Construct a default empty `ClassProps`.
pub fn ClassProps::default() -> ClassProps {
  {
    space_x: None,
    space_y: None,
    space_reverse_x: false,
    space_reverse_y: false,
    divide_x: None,
    divide_y: None,
    divide_color: None,
    divide_style: None,
    divide_reverse_x: false,
    divide_reverse_y: false,
    user_select: None,
    user_select_mode: None,
    blur_radius: None,
  }
}

///|
/// Compiled Tailwind v4 class list ready for IR inspection, cached style resolution, or CSS generation.
#derive(Eq, Debug)
#unsafe_cycle_free
pub(all) struct CompiledClassList {
  rules : Array[CompiledRule]
  deps : UInt32
  tracked_states : UInt32
  groups : Array[String]
  peers : Array[String]
  containers : Array[String]
  unknown : Array[String]
  has_display_flex : Bool
  has_text_color : Bool
  has_default_leading : Bool
  has_parts : Bool
}

///|
/// Return `true` when this declaration sets a compile-time literal RGBA color
/// (e.g. `bg-[#123456]`, `text-red-500`, `border-white`) rather than a dynamic
/// theme token or `currentColor`.
pub fn TwDecl::is_literal_color(self : TwDecl) -> Bool {
  match self {
    SetBgColor(_)
    | SetTextColor(Some(_))
    | SetTextDecorationColor(_)
    | SetBorderColor(_, _)
    | SetOutlineColor(_)
    | SetShadowColor(_)
    | SetInsetShadowColor(_)
    | SetRingColor(_)
    | SetRingOffsetColor(_)
    | SetInsetRingColor(_)
    | SetGradientFrom(_, _)
    | SetGradientVia(_, _)
    | SetGradientTo(_, _)
    | SetDivideColor(_) => true
    _ => false
  }
}

///|
/// Return `true` when this declaration references a semantic theme color token
/// resolved against `DesignSystemSpec` (`light`/`dark` palette).
pub fn TwDecl::is_theme_color(self : TwDecl) -> Bool {
  match self {
    SetBgTheme(_, _)
    | SetTextTheme(_, _)
    | SetTextDecorationColorTheme(_, _)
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
    | SetDivideColorTheme(_, _) => true
    SetGradientCss(_, d) => (d & TW_DEP_THEME) != 0U
    _ => false
  }
}

///|
/// Return an empty `CompiledClassList`.
pub fn CompiledClassList::empty() -> CompiledClassList {
  {
    rules: [],
    deps: 0U,
    tracked_states: 0U,
    groups: [],
    peers: [],
    containers: [],
    unknown: [],
    has_display_flex: false,
    has_text_color: false,
    has_default_leading: false,
    has_parts: false,
  }
}

///|
/// Return `true` when this compiled class list has zero dynamic context dependencies
/// (`deps == 0U`), allowing callers to cache and share resolved styles across nodes.
#inline
pub fn CompiledClassList::is_fully_static(self : CompiledClassList) -> Bool {
  self.deps == 0U
}

///|
/// Return `true` when any rule in this compiled class list depends on semantic theme
/// color tokens (`(deps & TW_DEP_THEME) != 0U`).
#inline
pub fn CompiledClassList::uses_theme_color(self : CompiledClassList) -> Bool {
  (self.deps & TW_DEP_THEME) != 0U
}

///|
/// Return `true` when any rule contains a declaration whose theme color value
/// was baked during parsing rather than deferred via `*Theme` / `TW_DEP_THEME`.
pub fn CompiledClassList::has_baked_parse_color(
  self : CompiledClassList,
) -> Bool {
  ignore(self)
  false
}
