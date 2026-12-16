/// - **Overlay**: builder-values — Consumer-neutral CSS length, layout, typography, and interactivity value types.

///|
/// Consumer-neutral CSS length value supporting points, percentages, ch, viewport units, and intrinsic keywords.
#derive(Eq, Debug)
pub(all) enum CssLength {
  Auto
  None_
  Points(Double)
  Percent(Double)
  Ch(Double)
  Screen
  Svw
  Svh
  Lvw
  Lvh
  Dvw
  Dvh
  MinContent
  MaxContent
  FitContent
  Raw(String)
}

///|
/// Parse a CSS / Tailwind length keyword (`auto`, `none`, `screen`, `svw`..`dvh`, `min`, `max`, `fit`).
pub fn CssLength::parse_keyword(s : StringView) -> CssLength? {
  match s {
    "auto" => Some(Auto)
    "none" => Some(None_)
    "screen" => Some(Screen)
    "svw" => Some(Svw)
    "svh" => Some(Svh)
    "lvw" => Some(Lvw)
    "lvh" => Some(Lvh)
    "dvw" => Some(Dvw)
    "dvh" => Some(Dvh)
    "min" | "min-content" => Some(MinContent)
    "max" | "max-content" => Some(MaxContent)
    "fit" | "fit-content" => Some(FitContent)
    _ => None
  }
}

///|
/// Format a `CssLength` as a CSS value string (`auto`, `none`, `16px`, `50%`, `65ch`, `100vw`, `fit-content`, ...).
pub fn CssLength::to_css(self : CssLength) -> String {
  match self {
    Auto => "auto"
    None_ => "none"
    Points(p) => "\{p}px"
    Percent(pct) => "\{pct}%"
    Ch(v) => "\{v}ch"
    Screen => "100vw"
    Svw => "100svw"
    Svh => "100svh"
    Lvw => "100lvw"
    Lvh => "100lvh"
    Dvw => "100dvw"
    Dvh => "100dvh"
    MinContent => "min-content"
    MaxContent => "max-content"
    FitContent => "fit-content"
    Raw(s) => s
  }
}

///|
/// Consumer-neutral CSS `display` mode.
#derive(Eq, Debug)
pub(all) enum Display {
  Block
  Inline
  InlineBlock
  Flex
  InlineFlex
  Grid
  InlineGrid
  Contents
  FlowRoot
  Table
  TableRow
  TableCell
  NoneDisplay
}

///|
/// Parse a CSS / Tailwind display keyword.
pub fn Display::parse(name : StringView) -> Display? {
  match name {
    "block" => Some(Block)
    "inline" => Some(Inline)
    "inline-block" => Some(InlineBlock)
    "flex" => Some(Flex)
    "inline-flex" => Some(InlineFlex)
    "grid" => Some(Grid)
    "inline-grid" => Some(InlineGrid)
    "contents" => Some(Contents)
    "flow-root" => Some(FlowRoot)
    "table" => Some(Table)
    "table-row" => Some(TableRow)
    "table-cell" => Some(TableCell)
    "none" => Some(NoneDisplay)
    _ => None
  }
}

///|
/// Return the CSS keyword for this `Display` value.
pub fn Display::name(self : Display) -> String {
  match self {
    Block => "block"
    Inline => "inline"
    InlineBlock => "inline-block"
    Flex => "flex"
    InlineFlex => "inline-flex"
    Grid => "grid"
    InlineGrid => "inline-grid"
    Contents => "contents"
    FlowRoot => "flow-root"
    Table => "table"
    TableRow => "table-row"
    TableCell => "table-cell"
    NoneDisplay => "none"
  }
}

///|
/// Consumer-neutral CSS `position` mode.
#derive(Eq, Debug)
pub(all) enum Position {
  Static
  Relative
  Absolute
  Fixed
  Sticky
}

///|
/// Parse a CSS / Tailwind position keyword.
pub fn Position::parse(name : StringView) -> Position? {
  match name {
    "static" => Some(Static)
    "relative" => Some(Relative)
    "absolute" => Some(Absolute)
    "fixed" => Some(Fixed)
    "sticky" => Some(Sticky)
    _ => None
  }
}

///|
/// Return the CSS keyword for this `Position` value.
pub fn Position::name(self : Position) -> String {
  match self {
    Static => "static"
    Relative => "relative"
    Absolute => "absolute"
    Fixed => "fixed"
    Sticky => "sticky"
  }
}

///|
/// CSS `flex-direction` value.
#derive(Eq, Debug)
pub(all) enum FlexDirection {
  Row
  RowReverse
  Column
  ColumnReverse
}

///|
/// Return the CSS keyword for this `FlexDirection` value.
pub fn FlexDirection::name(self : FlexDirection) -> String {
  match self {
    Row => "row"
    RowReverse => "row-reverse"
    Column => "column"
    ColumnReverse => "column-reverse"
  }
}

///|
/// CSS `flex-wrap` value.
#derive(Eq, Debug)
pub(all) enum FlexWrap {
  NoWrap
  Wrap
  WrapReverse
}

///|
/// Return the CSS keyword for this `FlexWrap` value.
pub fn FlexWrap::name(self : FlexWrap) -> String {
  match self {
    NoWrap => "nowrap"
    Wrap => "wrap"
    WrapReverse => "wrap-reverse"
  }
}

///|
/// CSS `align-items` value.
#derive(Eq, Debug)
pub(all) enum AlignItems {
  FlexStart
  Center
  FlexEnd
  Stretch
  Baseline
}

///|
/// Return the CSS keyword for this `AlignItems` value.
pub fn AlignItems::name(self : AlignItems) -> String {
  match self {
    FlexStart => "flex-start"
    Center => "center"
    FlexEnd => "flex-end"
    Stretch => "stretch"
    Baseline => "baseline"
  }
}

///|
/// CSS `align-self` value.
#derive(Eq, Debug)
pub(all) enum AlignSelf {
  Auto
  FlexStart
  Center
  FlexEnd
  Stretch
  Baseline
}

///|
/// Return the CSS keyword for this `AlignSelf` value.
pub fn AlignSelf::name(self : AlignSelf) -> String {
  match self {
    Auto => "auto"
    FlexStart => "flex-start"
    Center => "center"
    FlexEnd => "flex-end"
    Stretch => "stretch"
    Baseline => "baseline"
  }
}

///|
/// CSS `align-content` value.
#derive(Eq, Debug)
pub(all) enum AlignContent {
  FlexStart
  Center
  FlexEnd
  SpaceBetween
  SpaceAround
  SpaceEvenly
  Stretch
}

///|
/// Return the CSS keyword for this `AlignContent` value.
pub fn AlignContent::name(self : AlignContent) -> String {
  match self {
    FlexStart => "flex-start"
    Center => "center"
    FlexEnd => "flex-end"
    SpaceBetween => "space-between"
    SpaceAround => "space-around"
    SpaceEvenly => "space-evenly"
    Stretch => "stretch"
  }
}

///|
/// CSS `justify-content` value.
#derive(Eq, Debug)
pub(all) enum JustifyContent {
  FlexStart
  Center
  FlexEnd
  SpaceBetween
  SpaceAround
  SpaceEvenly
  Stretch
  Normal
}

///|
/// Return the CSS keyword for this `JustifyContent` value.
pub fn JustifyContent::name(self : JustifyContent) -> String {
  match self {
    FlexStart => "flex-start"
    Center => "center"
    FlexEnd => "flex-end"
    SpaceBetween => "space-between"
    SpaceAround => "space-around"
    SpaceEvenly => "space-evenly"
    Stretch => "stretch"
    Normal => "normal"
  }
}

///|
/// Explicit CSS grid track sizing (`fr`, `px`, `%`, `auto`).
#derive(Eq, Debug)
pub(all) enum GridTrackSpec {
  Fr(Double)
  Px(Double)
  Percent(Double)
  Auto
}

///|
/// Format this `GridTrackSpec` as a CSS grid track value.
pub fn GridTrackSpec::to_css(self : GridTrackSpec) -> String {
  match self {
    Fr(v) => "\{v}fr"
    Px(v) => "\{v}px"
    Percent(v) => "\{v * 100.0}%"
    Auto => "auto"
  }
}

///|
/// CSS `grid-auto-flow` placement mode.
#derive(Eq, Debug)
pub(all) enum GridAutoFlowSpec {
  Row
  Column
  RowDense
  ColumnDense
}

///|
/// Return the CSS keyword for this `GridAutoFlowSpec` value.
pub fn GridAutoFlowSpec::name(self : GridAutoFlowSpec) -> String {
  match self {
    Row => "row"
    Column => "column"
    RowDense => "row dense"
    ColumnDense => "column dense"
  }
}

///|
/// Per-axis CSS `overflow` mode.
#derive(Eq, Debug)
pub(all) enum OverflowMode {
  Visible
  Hidden
  Clip
  Scroll
  Auto
}

///|
/// Parse a CSS overflow keyword.
pub fn OverflowMode::parse(s : StringView) -> OverflowMode? {
  match s {
    "visible" => Some(Visible)
    "hidden" => Some(Hidden)
    "clip" => Some(Clip)
    "scroll" => Some(Scroll)
    "auto" => Some(Auto)
    _ => None
  }
}

///|
/// Return the CSS keyword for this `OverflowMode`.
pub fn OverflowMode::name(self : OverflowMode) -> String {
  match self {
    Visible => "visible"
    Hidden => "hidden"
    Clip => "clip"
    Scroll => "scroll"
    Auto => "auto"
  }
}

///|
/// Return `true` when this overflow mode clips overflowing content.
pub fn OverflowMode::clips_content(self : OverflowMode) -> Bool {
  match self {
    Visible => false
    Hidden | Clip | Scroll | Auto => true
  }
}

///|
/// CSS `text-align` mode.
#derive(Eq, Debug)
pub(all) enum TextAlign {
  Left
  Right
  Start
  Center
  End
  Justify
}

///|
/// Parse a CSS / Tailwind text-align keyword.
pub fn TextAlign::parse(name : StringView) -> TextAlign? {
  match name {
    "left" => Some(Left)
    "right" => Some(Right)
    "start" => Some(Start)
    "center" => Some(Center)
    "end" => Some(End)
    "justify" => Some(Justify)
    _ => None
  }
}

///|
/// Return the CSS keyword for this `TextAlign`.
pub fn TextAlign::name(self : TextAlign) -> String {
  match self {
    Left => "left"
    Right => "right"
    Start => "start"
    Center => "center"
    End => "end"
    Justify => "justify"
  }
}

///|
/// CSS `text-decoration-line` mode.
#derive(Eq, Debug)
pub(all) enum TextDecoration {
  None_
  Underline
  Overline
  LineThrough
  UnderlineLineThrough
}

///|
/// Return `TextDecoration::None_`.
pub fn TextDecoration::none() -> TextDecoration {
  None_
}

///|
/// Return `TextDecoration::Underline`.
pub fn TextDecoration::underline() -> TextDecoration {
  Underline
}

///|
/// Return `TextDecoration::Overline`.
pub fn TextDecoration::overline() -> TextDecoration {
  Overline
}

///|
/// Return `TextDecoration::LineThrough`.
pub fn TextDecoration::line_through() -> TextDecoration {
  LineThrough
}

///|
/// Return the CSS `text-decoration-line` keyword.
pub fn TextDecoration::name(self : TextDecoration) -> String {
  match self {
    None_ => "none"
    Underline => "underline"
    Overline => "overline"
    LineThrough => "line-through"
    UnderlineLineThrough => "underline line-through"
  }
}

///|
/// CSS `box-sizing` mode.
#derive(Eq, Debug)
pub(all) enum BoxSizing {
  BorderBox
  ContentBox
}

///|
/// Return the CSS `box-sizing` keyword.
pub fn BoxSizing::name(self : BoxSizing) -> String {
  match self {
    BorderBox => "border-box"
    ContentBox => "content-box"
  }
}

///|
/// CSS `text-transform` mode.
#derive(Eq, Debug)
pub(all) enum TextTransform {
  None_
  Uppercase
  Lowercase
  Capitalize
}

///|
/// Return the CSS `text-transform` keyword.
pub fn TextTransform::name(self : TextTransform) -> String {
  match self {
    None_ => "none"
    Uppercase => "uppercase"
    Lowercase => "lowercase"
    Capitalize => "capitalize"
  }
}

///|
/// Text overflow truncation mode.
#derive(Eq, Debug)
pub(all) enum EllipsizeMode {
  Tail
  Clip
}

///|
/// Return the CSS `text-overflow` keyword.
pub fn EllipsizeMode::name(self : EllipsizeMode) -> String {
  match self {
    Tail => "ellipsis"
    Clip => "clip"
  }
}

///|
/// CSS `white-space` mode.
#derive(Eq, Debug)
pub(all) enum WhiteSpace {
  Normal
  Nowrap
  Pre
  PreLine
  PreWrap
}

///|
/// Parse a CSS `white-space` keyword.
pub fn WhiteSpace::parse(name : StringView) -> WhiteSpace? {
  match name {
    "normal" => Some(Normal)
    "nowrap" => Some(Nowrap)
    "pre" => Some(Pre)
    "pre-line" => Some(PreLine)
    "pre-wrap" => Some(PreWrap)
    _ => None
  }
}

///|
/// Return the CSS keyword for this `WhiteSpace`.
pub fn WhiteSpace::name(self : WhiteSpace) -> String {
  match self {
    Normal => "normal"
    Nowrap => "nowrap"
    Pre => "pre"
    PreLine => "pre-line"
    PreWrap => "pre-wrap"
  }
}

///|
/// CSS `pointer-events` mode.
#derive(Eq, Debug)
pub(all) enum PointerEvents {
  Auto
  None_
}

///|
/// Return the CSS keyword for this `PointerEvents` value.
pub fn PointerEvents::name(self : PointerEvents) -> String {
  match self {
    Auto => "auto"
    None_ => "none"
  }
}

///|
/// CSS `user-select` mode (`none`, `text`, `auto`, `all`).
#derive(Eq, Debug)
pub(all) enum UserSelect {
  None_
  Text
  Auto
  All
}

///|
/// Return the CSS keyword for this `UserSelect` value.
pub fn UserSelect::name(self : UserSelect) -> String {
  match self {
    None_ => "none"
    Text => "text"
    Auto => "auto"
    All => "all"
  }
}

///|
/// Parse a CSS `user-select` keyword (`none`, `text`, `auto`, `all`).
pub fn UserSelect::parse(s : StringView) -> UserSelect? {
  match s {
    "none" => Some(None_)
    "text" => Some(Text)
    "auto" => Some(Auto)
    "all" => Some(All)
    _ => None
  }
}

///|
/// Pointer cursor style.
#derive(Eq, Debug)
pub(all) enum CursorStyleSpec {
  Auto
  Default
  Pointer
  Text
  NotAllowed
  Grab
  Grabbing
  ColResize
  RowResize
  Crosshair
  Move
  ZoomIn
  ZoomOut
  None
}

///|
/// Parse a CSS / Tailwind cursor keyword.
pub fn CursorStyleSpec::parse(s : StringView) -> CursorStyleSpec? {
  match s {
    "auto" => Some(Auto)
    "default" => Some(Default)
    "pointer" => Some(Pointer)
    "text" => Some(Text)
    "not-allowed" => Some(NotAllowed)
    "grab" => Some(Grab)
    "grabbing" => Some(Grabbing)
    "col-resize" => Some(ColResize)
    "row-resize" => Some(RowResize)
    "crosshair" => Some(Crosshair)
    "move" => Some(Move)
    "zoom-in" => Some(ZoomIn)
    "zoom-out" => Some(ZoomOut)
    "none" => Some(None)
    _ => Option::None
  }
}

///|
/// Return the CSS keyword for this `CursorStyleSpec`.
pub fn CursorStyleSpec::name(self : CursorStyleSpec) -> String {
  match self {
    Auto => "auto"
    Default => "default"
    Pointer => "pointer"
    Text => "text"
    NotAllowed => "not-allowed"
    Grab => "grab"
    Grabbing => "grabbing"
    ColResize => "col-resize"
    RowResize => "row-resize"
    Crosshair => "crosshair"
    Move => "move"
    ZoomIn => "zoom-in"
    ZoomOut => "zoom-out"
    None => "none"
  }
}
